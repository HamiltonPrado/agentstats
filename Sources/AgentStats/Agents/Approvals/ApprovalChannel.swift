import Foundation
import Security

/// A ligação entre o hook e a app: um socket local, só do utilizador.
/// Nada passa por ficheiros: quem escreve ficheiros no Mac (o próprio agente, por exemplo) podia responder a si mesmo.
/// Cada lado confirma que o outro é a AgentStats com a mesma assinatura.
enum ApprovalChannel {
    static var path: String { AppPaths.support("approvals.sock").path }
    static let maxMessage = 1_000_000

    static func address(_ path: String) -> sockaddr_un? {
        var a = sockaddr_un()
        a.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: a.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &a.sun_path) { $0.copyBytes(from: bytes) }
        return a
    }

    static func withAddress(_ path: String, _ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
        guard var a = address(path) else { return -1 }
        return withUnsafePointer(to: &a) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }

    /// Do outro lado está mesmo a AgentStats, assinada como esta?
    static func peerIsAgentStats(_ fd: Int32) -> Bool {
        var token = audit_token_t()
        var size = socklen_t(MemoryLayout<audit_token_t>.size)
        guard getsockopt(fd, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &size) == 0 else { return false }
        let data = withUnsafeBytes(of: &token) { Data($0) }
        var me: SecCode?, myStatic: SecStaticCode?, requirement: SecRequirement?, peer: SecCode?
        guard SecCodeCopySelf([], &me) == errSecSuccess, let me,
              SecCodeCopyStaticCode(me, [], &myStatic) == errSecSuccess, let myStatic,
              SecCodeCopyDesignatedRequirement(myStatic, [], &requirement) == errSecSuccess, let requirement,
              SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributeAudit: data] as CFDictionary, [], &peer) == errSecSuccess,
              let peer else { return false }
        return SecCodeCheckValidity(peer, [], requirement) == errSecSuccess
    }

    static func quiet(_ fd: Int32) {
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
    }

    static func send(_ data: Data, to fd: Int32) -> Bool {
        var sent = 0
        let bytes = [UInt8](data)
        while sent < bytes.count {
            let n = bytes[sent...].withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
            if n < 0 && errno == EINTR { continue }
            guard n > 0 else { return false }
            sent += n
        }
        return true
    }
}

/// O lado da app: recebe pedidos e guarda a ligação aberta até haver resposta.
/// Todo o estado é usado só em `queue`.
final class ApprovalServer: @unchecked Sendable {
    private final class Connection {
        let source: DispatchSourceRead
        var buffer = Data()
        var asked = false
        init(source: DispatchSourceRead) { self.source = source }
    }

    private let queue = DispatchQueue(label: "local.agentstats.approvals")
    private let path: String
    private let trusted: @Sendable (Int32) -> Bool
    private let onRequest: @Sendable (ApprovalRequest) -> Void
    /// A ligação fechou-se: respondido no agente, tempo esgotado ou sessão terminada.
    private let onGone: @Sendable (UUID) -> Void
    private var listener: DispatchSourceRead?
    private var connections: [UUID: Connection] = [:]
    /// O ficheiro do socket que esta app criou.
    private var inode: ino_t = 0
    private static let maxConnections = 20

    init(path: String = ApprovalChannel.path,
         trusted: @escaping @Sendable (Int32) -> Bool = ApprovalChannel.peerIsAgentStats,
         onRequest: @escaping @Sendable (ApprovalRequest) -> Void, onGone: @escaping @Sendable (UUID) -> Void) {
        self.path = path
        self.trusted = trusted
        self.onRequest = onRequest
        self.onGone = onGone
    }

    private static func inode(_ path: String) -> ino_t? {
        var info = stat()
        return lstat(path, &info) == 0 ? info.st_ino : nil
    }

    /// Fica à escuta. Chamar outra vez confirma que o socket ainda lá está e volta a criá-lo se for preciso.
    @discardableResult
    func start() -> Bool {
        queue.sync {
            if listener != nil {
                if Self.inode(path) == inode { return true }
                // O ficheiro desapareceu ou foi trocado: ninguém nos encontra. As ligações abertas ficam.
                listener?.cancel()
                listener = nil
            }
            let folder = (path as NSString).deletingLastPathComponent
            try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            let fd = socket(AF_UNIX, SOCK_STREAM, 0)
            guard fd >= 0 else { return false }
            ApprovalChannel.quiet(fd)
            unlink(path)
            guard ApprovalChannel.withAddress(path, { bind(fd, $0, $1) }) == 0,
                  chmod(path, 0o600) == 0, listen(fd, 8) == 0 else {
                close(fd)
                Log.readers.error("socket das aprovações: errno \(errno)")
                return false
            }
            _ = fcntl(fd, F_SETFL, O_NONBLOCK)
            let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
            source.setEventHandler { [weak self] in self?.accept(fd) }
            source.setCancelHandler { close(fd) }
            listener = source
            inode = Self.inode(path) ?? 0
            source.resume()
            return true
        }
    }

    func stop() {
        queue.sync {
            if let l = listener {
                l.cancel()
                listener = nil
                if Self.inode(path) == inode { unlink(path) }
            }
            for id in connections.keys { drop(id) }
        }
    }

    /// Responde e fecha. Se entretanto a ligação já se foi, não faz nada.
    func answer(_ id: UUID, _ decision: ApprovalDecision, delivered: @escaping @Sendable (Bool) -> Void = { _ in }) {
        queue.async { [self] in
            guard let c = connections[id], c.asked else { delivered(false); return }
            delivered(ApprovalChannel.send(Data((decision.rawValue + "\n").utf8), to: Int32(c.source.handle)))
            drop(id)
        }
    }

    private func accept(_ listening: Int32) {
        let fd = Darwin.accept(listening, nil, nil)
        guard fd >= 0 else { return }
        ApprovalChannel.quiet(fd)
        guard connections.count < Self.maxConnections, trusted(fd) else { close(fd); return }
        _ = fcntl(fd, F_SETFL, O_NONBLOCK)
        let id = UUID()
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        connections[id] = Connection(source: source)
        source.setEventHandler { [weak self] in self?.receive(id, fd) }
        source.setCancelHandler { close(fd) }
        source.resume()
    }

    private func receive(_ id: UUID, _ fd: Int32) {
        guard let c = connections[id] else { return }
        var chunk = [UInt8](repeating: 0, count: 65_536)
        let n = read(fd, &chunk, chunk.count)
        if n < 0 && (errno == EAGAIN || errno == EINTR) { return }
        // Fim da ligação, ou mais dados depois do pedido (o hook só manda uma linha).
        guard n > 0, !c.asked else { drop(id); return }
        c.buffer.append(contentsOf: chunk[0..<n])
        guard c.buffer.count <= ApprovalChannel.maxMessage else { drop(id); return }
        guard c.buffer.last == UInt8(ascii: "\n") else { return }
        guard let request = ApprovalRequest.parse(c.buffer, id: id) else { drop(id); return }
        c.asked = true
        c.buffer = Data()
        onRequest(request)
    }

    private func drop(_ id: UUID) {
        guard let c = connections.removeValue(forKey: id) else { return }
        c.source.cancel()
        onGone(id)
    }
}
