# AgentStats

[Português](README.md) · [English](README.en.md) · [Español](README.es.md) · [Français](README.fr.md)

![CI](https://github.com/HamiltonPrado/agentstats/actions/workflows/ci.yml/badge.svg)
![Latest release](https://img.shields.io/github/v/release/HamiltonPrado/agentstats?color=blue)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black)
![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)

**AI agents and Mac metrics in one panel.** AgentStats lives in the macOS menu bar and shows what is running, what needs your attention, and how your system resources are doing.

**[Download the latest release](https://github.com/HamiltonPrado/agentstats/releases/latest)** · [Website](https://hamiltonprado.github.io/agentstats) · [Report an issue](https://github.com/HamiltonPrado/agentstats/issues)

<p align="center">
  <img src="Resources/screenshots/en/menubar.png" alt="Agents and metrics in the menu bar" width="600">
</p>

<p align="center">
  <img src="Resources/screenshots/en/agents-dark.png" alt="Agents, limits and costs" width="260">
  <img src="Resources/screenshots/en/system-dark.png" alt="System metrics" width="260">
  <img src="Resources/screenshots/en/audio-dark.png" alt="Volume mixer" width="260">
</p>

<p align="center">
  <img src="Resources/screenshots/en/clipboard-dark.png" alt="Clipboard and snippets" width="260">
  <img src="Resources/screenshots/en/capture-dark.png" alt="Capture and recording" width="260">
  <img src="Resources/screenshots/en/tools-dark.png" alt="Tools" width="260">
</p>

<p align="center"><sub>Screenshots use demo data.</sub></p>

## What you can monitor

### AI agents

- Sessions with project, model, subagents, and status: working, waiting, or needing approval. Click one to return to the app where it runs.
- Recognizes Claude Code, Codex, Copilot, Cursor Agent, OpenCode, Antigravity, Aider, Goose, Gemini CLI, and Amp. Detail depends on what each one logs on your Mac.
- **Plan limits** for Claude and Codex, with reset times, alerts at 75% (or the level you choose), at 90%, and on reset, and when they run out at the current pace.
- **One-click Claude Code hook** (Settings → Claude Code): approval requests arrive right away instead of being inferred from processes.
- **Approve or decline Claude Code requests from the panel** (Settings → Claude Code, off by default): you see the whole command and decide without going to the terminal, where you can still answer. Each approval counts only once, your decisions are kept in a log on this Mac only, and Claude Code's deny rules still apply.
- **Tokens and estimated API cost** by session, day, and project for Claude Code, Codex, Copilot, and OpenCode. Cost appears only for models with known prices and is not what you pay on a subscription.
- Notifications when a long task finishes or an agent needs you, with reminders while it keeps waiting.
- **Cost budget** per day or week, with alerts at 80% and 100%, a **weekly summary** notification, and **usage export to CSV**.

### System and processes

- CPU, memory, GPU, temperatures, network, disk, and battery, with up to 7 days of history and alerts.
- The top 5 processes by CPU and memory, which you can quit with a right-click or the “…” menu. On battery: the apps that used the most energy since unplugging, and battery health and cycles over the months.
- Apps using the most energy, heaviest processes, and largest folders.
- Disk by category, with the colors and units macOS uses. It is measured by folder when the card opens, so it is approximate.
- Manual speed test through Cloudflare: about **32 MB per test**; measurements may be collected in aggregate.
- Wi-Fi: signal quality, noise, link speed, and channel. The network name appears only if you grant Location access, which macOS requires for it; the app never asks for your position.
- Public IP (only when you click “Show”, through Cloudflare) and active VPN. Battery of AirPods, mouse, keyboard, and other Bluetooth accessories.
- New version notice in the panel and as a notification, with the Homebrew command if you installed it that way. It checks GitHub once a day and can be turned off in Settings.
- Does not control fans.
- Warns when an app **stops responding** and lets you force quit it without opening Activity Monitor.

### Audio

- Choose output and microphone and adjust their volume.
- **Per-app mixer**, 0 to 150% (macOS 14.2+). It only touches apps you adjust and returns to 100% when AgentStats quits.
- **Mute the microphone** with a global shortcut (⌃⌥M by default), for calls, with a red icon in the menu bar while it's muted.

### Clipboard

- Text history, **off until you turn it on**: 100 items, 7 days, with pins and snippets.
- Skips what password managers mark as secret and known API key formats. History stays on this Mac, **unencrypted**.
- **Quick paste:** 1–9, or ↑↓ and Enter, paste an item into the app you were using (needs Accessibility; without it, it is just copied).
- **Images in the history** (optional, off by default): screenshots and copied images, up to 30, with “Save as PNG…”.
- **Quick notes** in the panel, kept only on this Mac.

### Capture

- Capture an area, a window, or the screen, and record the full screen with optional microphone and clicks. Area recording opens the macOS tool.
- **Read the screen:** copy the text in an area (OCR), read QR codes, and pick the color of any point as HEX or RGB. All on this Mac, with no network.
- **Make a QR code** from a link or text to open on your phone, and **turn the last recording into a light GIF** for PRs and messages.

### Time

- Timer and **Pomodoro** (25 + 5 min, long break every 4), with the time in the menu bar and an alert at the end.
- **World clock** with the cities you choose, the time difference, and whether it is already tomorrow there.
- **Next meeting** from Calendar, with a button to join Zoom, Meet or Teams and a countdown in the menu bar in the last 15 minutes (optional).
- **Time per app today**, counted only while you use the Mac and kept on this Mac.

### Tools

- **Windows:** put the front window in halves, thirds, two thirds, corners, full screen or centered, and move it to the other display, with global shortcuts (⌃⌥ + arrows and letters, as in Rectangle) that can be turned off. Pressing left or right half again cycles through ½, ⅔ and ⅓. Needs Accessibility.
- **Share:** send a file to your phone by QR code over the local network (the link has a secret code, works once and expires in 10 minutes), and make a Wi-Fi QR code for guests, using the password your Mac already has saved (macOS asks for your authorization).
- **Presentation mode** in the quick toggles: hides icons, keeps the display on, pauses the Clipboard and silences the app's notifications.
- **Quick toggles:** dark mode and hide desktop icons (Finder restarts).
- **Network:** see listening ports and quit your own processes, with confirmation, and flush the DNS cache (asks for the administrator password in the macOS dialog).
- **Disks:** eject external disks, disk images and network volumes, and see which app is blocking the eject.
- **Startup:** what starts on its own (LaunchAgents and LaunchDaemons). Your own can be turned off and back on; the others are shown only.
- **Files:** the largest files in your home folder, with the last opened date and a filter for files unused for more than 6 months. Moves to the Trash with confirmation.
- **Homebrew:** upgrade and remove packages.
- **Uninstall:** move apps to the Trash, with the leftovers you select.
- **Cleanup:** moves caches from a closed list to the Trash (Homebrew, pip, and npm; Brave, Playwright, Hugging Face, and npx are optional), with confirmation and without touching anything detected as in use. Space is freed when you empty the Trash.
- **Keyboard and screen:** locks the keyboard and turns the screen black so you can clean them. Exit with a button, both ⌘ keys, or automatically after 1, 2, or 5 minutes. The power button and Touch ID cannot be blocked.
- **Images:** drop photos to convert HEIC, PNG or JPG to JPG or PNG, resize and compress, without the photos' location. Plus video to GIF.

### Make it yours

Configurable menu bar (agents, CPU, memory, GPU, temperature, network, battery, and the most used Claude and Codex plan limit), tabs of your choice (which ones, in what order, and which one opens first), ⌥⌘1 to ⌥⌘8 shortcuts for each, alert limits with any value, global shortcut, profiles, theme, color, width, text size, keep awake (for a set time or while agents are working), launch at login, and support for VoiceOver and Reduce Motion. The interface is in English and Portuguese: it follows your Mac's language, or choose one in Settings → General.

It behaves like other menu bar icons: right-click opens a menu with the tabs, quick toggles, Settings, and Quit, and clicking outside the panel, including on the desktop, closes it.

Inside the panel: ⌘K searches any tool, tab or action (Pomodoro, screenshots, reading the screen, arranging windows…) and, as you type, agent sessions, snippets and clipboard history too, ⌘1–8 switch tabs, ⌘[ and ⌘] go to the previous and next one, ⌘, opens Settings (in its own window, with export and import for another Mac), and ⌘W closes.

**Front app's shortcuts:** hold ⌘ for a second (or ⌃⌥/) to see the keyboard shortcuts of the app you're using.

**“When… then…” rules** (Settings → Rules): when an agent finishes, the battery drops below a level, or you plug in power or a display, play a sound, show a notification, run a command, turn on presentation mode, mute the microphone or arrange the window. They're never included in exported settings.

### iPhone widget

With **Settings → iPhone → Metrics in iCloud** on, the app writes the metrics to iCloud every minute, and the free [Scriptable](https://scriptable.app) app shows them in a Home Screen or Lock Screen widget: the Mac's CPU, memory, temperature and battery, agents working and waiting for you, Claude and Codex limits, and today's tokens. The script ([`Resources/Widget/AgentStats.js`](Resources/Widget/AgentStats.js)) shows up in Scriptable on its own when it uses iCloud. No Xcode or developer account needed. iOS decides when the widget refreshes (usually every 5 to 15 minutes); while the Mac sleeps, it shows the last reading and when it was taken.

### `agentstats://` commands

For the Shortcuts app (“Open URL” action) or Terminal (`open "agentstats://…"`):

| Command | Does |
| --- | --- |
| `agentstats://open/system` | Opens the panel on a tab (`agents`, `system`, `processes`, `audio`, `clipboard`, `capture`, `time`, `tools`) |
| `agentstats://settings` | Opens Settings |
| `agentstats://timer?minutes=25` · `agentstats://pomodoro` · `agentstats://timer/stop` | Timer |
| `agentstats://read/text` · `read/qr` · `read/color` | Read the screen |
| `agentstats://toggle/dark-mode` · `toggle/desktop-icons` | Quick toggles |
| `agentstats://usage/copy` | Copies today's and this week's tokens and cost |
| `agentstats://window/leftHalf` | Arranges the front window (`leftHalf`, `rightHalf`, `maximize`, `center`, `nextDisplay`…) |

## Permissions and privacy

| Feature | Permission macOS may request |
| --- | --- |
| Notifications and alerts | Notifications |
| Per-app mixer | System audio recording |
| Capture and recording | Screen recording |
| Recording with microphone | Microphone |
| Keyboard and screen cleaning, quick paste, arranging windows, app shortcuts and unresponsive apps | Accessibility |
| Clipboard history | Paste from other apps (macOS 15.4+) |
| Disk categories, measured when the card opens | Personal folders (Desktop, Documents, Downloads, Music, Pictures) |
| Wi-Fi network name (optional) | Location |
| Dark mode in quick toggles | Automation (System Events) |
| Next meeting (optional) | Calendars |

There is no account and no telemetry. AgentStats reads agent logs on your Mac and does not send them. The network is used only by the speed test, by Homebrew when you use it, by the periodic limits check made through your Claude Code, by the daily check for new versions on GitHub, which you can turn off, and by the public IP, only when you ask for it. When you send a file to your phone, the app serves it on the local network only until it's downloaded or 10 minutes pass. With the iPhone widget on, only numbers (no titles or folders) go to your iCloud; turning it off deletes the file.

Starting with 1.18.1 the app has a fixed signature, so **permissions persist across updates**. When coming from an earlier version you need to grant them one last time: if one looks enabled but does not work, remove AgentStats from that list with − and add it again.

## Requirements

Apple Silicon Mac with macOS 14 or later. Tested on macOS 27.2.

## Install

With [Homebrew](https://brew.sh):

```bash
brew tap hamiltonprado/agentstats https://github.com/HamiltonPrado/agentstats
brew trust hamiltonprado/agentstats
brew install --cask agentstats
```

Update with `brew upgrade --cask agentstats`. Remove with `brew uninstall --cask agentstats` (add `--zap` to also delete settings and history). The app is not notarized by Apple: the cask removes the quarantine flag on install, so it opens without the macOS warning.

Or by hand:

1. Download **AgentStats.zip** from the [latest release](https://github.com/HamiltonPrado/agentstats/releases/latest).
2. Unzip it and move `AgentStats.app` to your Applications folder.
3. Open the app. If macOS blocks the first launch, go to **System Settings → Privacy & Security → Open Anyway**. The app uses its own certificate, not an Apple Developer signature.

You can also install from the command line with the [GitHub CLI](https://cli.github.com):

```bash
tmp=$(mktemp -d) && gh release download --repo HamiltonPrado/agentstats --pattern AgentStats.zip --dir "$tmp" && ditto -x -k "$tmp/AgentStats.zip" "$tmp" && { pkill -x AgentStats 2>/dev/null || true; ditto "$tmp/AgentStats.app" /Applications/AgentStats.app && open /Applications/AgentStats.app; }
```

## Contribute

Requires macOS 14 or later and the Xcode Command Line Tools.

```bash
./build.sh
open build/AgentStats.app
```

Run the tests with:

```bash
./test.sh
```

Contributions are welcome. Open an [issue](https://github.com/HamiltonPrado/agentstats/issues) to report a problem or suggest an improvement.

## License

AgentStats is distributed under the [MIT License](LICENSE). You may use, modify, and redistribute the code under its terms.

<details>
<summary>Development details</summary>

### Creating a release

The first time only, the repository owner runs `Scripts/setup-signing.sh` to create the signing key. Then update `VERSION` and push a tag with the same version, for example:

```bash
git tag v1.22
git push origin v1.22
```

GitHub Actions checks the version, runs the tests, builds the app, and publishes `AgentStats.zip` to the release.

### Diagnostics

- `AgentStats --dump` — system metrics and detected agents.
- `AgentStats --bench` — reader execution times.
- `AgentStats --snapshot <folder>` — renders panel screenshots as PNG files, using demo data only.
- `AgentStats --smoke` — launch test with the real readers.
- `AGENTSTATS_DISABLE=icon,temps,procs,sessions,usage,energy,limits,gpu,disk` — disables readers for performance measurements.

### Architecture

The `Sampler` actor coordinates data collection and returns an immutable sample. `Monitor` applies the sample on the main actor; SwiftUI views observe only the state they use. The project uses Swift 6 concurrency checking.

</details>
