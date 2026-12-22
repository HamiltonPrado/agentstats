import Testing
@testable import AgentStats

// As contas dos leitores, com contadores inventados: nada lê o Mac.

@Suite struct CPUReaderTests {
    @Test func busyTimeOverTotalPerCoreAndOverall() {
        // user, system, idle, nice
        let before: [[UInt64]] = [[100, 50, 850, 0], [0, 0, 1000, 0]]
        let after: [[UInt64]] = [[160, 70, 910, 10], [10, 10, 1080, 0]]
        let s = CPUReader.sample(current: after, previous: before)
        #expect(s.cores.count == 2)
        #expect(abs(s.cores[0] - 0.6) < 1e-9)   // 90 ocupado em 150
        #expect(abs(s.cores[1] - 0.2) < 1e-9)   // 20 em 100
        #expect(abs(s.user - 80.0 / 250) < 1e-9)   // o nice conta como utilizador
        #expect(abs(s.system - 30.0 / 250) < 1e-9)
        #expect(abs(s.total - 110.0 / 250) < 1e-9)
    }

    @Test func firstReadingOrChangedCoreCountIsZero() {
        let now: [[UInt64]] = [[10, 10, 10, 0], [10, 10, 10, 0]]
        let s = CPUReader.sample(current: now, previous: [])
        #expect(s.cores == [0, 0])
        #expect(s.total == 0)
    }

    @Test func countersThatGoBackwardsNeverGoNegative() {
        let s = CPUReader.sample(current: [[5, 5, 100, 0]], previous: [[50, 50, 50, 0]])
        #expect(s.cores == [0])
        #expect(s.total == 0)
    }
}

@Suite struct MemoryReaderTests {
    @Test func purgeableCountsAsCacheNotApps() {
        var s = MemorySample()
        s.total = 16 * 1024
        let pages = MemoryReader.Pages(anonymous: 500, purgeable: 100, wired: 200, compressor: 50, external: 300, free: 80)
        MemoryReader.apply(pages, pageSize: 16, to: &s)
        #expect(s.app == 400 * 16)
        #expect(s.wired == 200 * 16)
        #expect(s.compressed == 50 * 16)
        #expect(s.cached == 400 * 16)
        #expect(s.free == 80 * 16)
        #expect(s.used == 650 * 16)
    }

    @Test func morePurgeableThanInternalIsZeroApps() {
        var s = MemorySample()
        MemoryReader.apply(MemoryReader.Pages(anonymous: 10, purgeable: 40, wired: 0, compressor: 0, external: 0, free: 0),
                           pageSize: 16, to: &s)
        #expect(s.app == 0)
        #expect(s.cached == 40 * 16)
    }
}

@Suite struct NetworkReaderTests {
    @Test func countsOnlyInterfacesSeenBefore() {
        let d = NetworkReader.delta(current: ["en0": (1500, 700), "en1": (999, 999)], previous: ["en0": (1000, 200)])
        #expect(d.down == 500)
        #expect(d.up == 500)
    }

    @Test func survivesThe32BitWrap() {
        let d = NetworkReader.delta(current: ["en0": (100, 0)], previous: ["en0": (UInt32.max - 99, 0)])
        #expect(d.down == 200)
    }
}

@Suite struct DiskReaderTests {
    @Test func bytesPerSecond() {
        #expect(DiskReader.rate(now: 3_000, before: 1_000, seconds: 2) == 1_000)
    }

    @Test func aCounterThatGoesBackIsZero() {
        #expect(DiskReader.rate(now: 10, before: 1_000, seconds: 2) == 0)
    }
}

@Suite struct SystemProcessTests {
    @Test func systemPiecesAreToldApartFromCommands() {
        #expect(ProcessReader.isSystem(path: "/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer"))
        #expect(ProcessReader.isSystem(path: "/usr/libexec/logd"))
        #expect(!ProcessReader.isSystem(path: "/usr/bin/python3"))
        #expect(!ProcessReader.isSystem(path: "/opt/homebrew/bin/node"))
        #expect(!ProcessReader.isSystem(path: ""))
    }
}

@Suite struct BarReadingsTests {
    private func r(_ cpu: Double, down: Double = 0, gpu: Double? = nil, ram: Double = 0) -> BarReadings {
        BarReadings(cpu: cpu, ram: ram, gpu: gpu, temp: nil, up: 0, down: down)
    }

    @Test func showsTheAverageOfTheWholeWindowNotTheLastSample() throws {
        var a = BarAverage()
        let first = a.add(r(0.5), interval: 0.7, window: 4)
        #expect(first?.cpu == 0.5)   // a primeira sai logo
        let early = a.add(r(0.9, down: 100, gpu: 1, ram: 0.3), interval: 2, window: 4)
        #expect(early == nil)
        let last = a.add(r(0.1, down: 300, gpu: 0, ram: 0.6), interval: 2, window: 4)
        let shown = try #require(last)
        #expect(abs(shown.cpu - 0.5) < 1e-9)
        #expect(abs(shown.down - 200) < 1e-9)
        #expect(shown.gpu == 0.5)
        #expect(shown.ram == 0.6)    // a memória é a de agora
    }

    @Test func longerSamplesWeighMoreAndEmptyOnesNothing() throws {
        var a = BarAverage()
        _ = a.add(r(0), interval: 1, window: 0)
        let empty = a.add(r(1), interval: 0, window: 4)
        #expect(empty == nil)
        _ = a.add(r(1), interval: 1, window: 4)
        let last = a.add(r(0), interval: 3, window: 4)
        let shown = try #require(last)
        #expect(abs(shown.cpu - 0.25) < 1e-9)
    }

    @Test func theBarFollowsThePanelWhenOpen() {
        #expect(BarAverage.window(refresh: 2, panelOpen: true) == 0)
        #expect(BarAverage.window(refresh: 1, panelOpen: false) == 2)
        #expect(BarAverage.window(refresh: 2, panelOpen: false) == 4)
        #expect(BarAverage.window(refresh: 5, panelOpen: false) == 5)
    }

    @Test func gpuIsTheAverageOfManyReadings() async throws {
        final class Source: @unchecked Sendable {   // só é lida na fila do GPUSampler
            var n = 0
            func next() -> Double? { n += 1; return n % 2 == 0 ? 1 : 0 }
        }
        let source = Source()
        let g = GPUSampler(reader: { source.next() })
        #expect(g.average(continuous: true) == 0)     // uma só leitura
        try await Task.sleep(for: .seconds(1.3))
        let mean = try #require(g.average(continuous: false))
        #expect(mean > 0.2 && mean < 0.8)
        #expect(GPUSampler(reader: { nil }).average(continuous: false) == nil)
    }

    @Test func readingsTakenTooCloseTogetherAreNotMeasuredAgain() async {
        let sampler = Sampler()
        let ask = SampleRequest(temps: false, battery: false, agents: false, usage: false, energy: false, disabled: ["disk", "gpu"])
        let a = await sampler.sample(ask)
        let b = await sampler.sample(ask)
        #expect(a.interval == 0 && b.interval == 0)
        try? await Task.sleep(for: .seconds(0.6))
        let c = await sampler.sample(ask)
        #expect(c.interval >= 0.5)
    }
}
