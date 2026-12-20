# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0] - 2026-12-20

The first release with downloadable binaries. It also fixes several bugs in the CLI and the Telnet transport.

### Added

- Prebuilt, smoke-tested binaries for linux-x64, linux-arm64, macos-arm64 and windows-x64 are attached to each GitHub Release, with `SHA256SUMS`. Pushing a `vX.Y.Z` tag builds and publishes them after checking that the version matches across `pubspec.yaml`, `lib/src/version.dart` and this file. See ADR-0008 and the handbook's Releasing page.
- An `executables:` entry in `pubspec.yaml`, so `dart pub global activate` installs a `telnet_sentinel` command.
- A library API: the `TelnetAuditor` facade, exported from `package:telnet_sentinel/telnet_sentinel.dart`, runs the probes and manages the connection. A runnable example is in `example/telnet_sentinel_example.dart`.
- A reachability check before the probes run, so an unreachable target fails fast instead of hanging.
- Audit results record each probe's timing and the raw bytes exchanged.
- Documented exit codes: `0` passed, `1` audit failed or target unreachable, `64` invalid command line, `70` internal error, `141` output pipe closed.
- With `--json`, errors are reported as JSON (`{"error": {"type", "message"}}`) instead of printing nothing.
- A `--[no-]color` flag. Colour is off by default when output is not a terminal or when `NO_COLOR` is set.
- A summary line at the end of the text report, for example `7 probes: 6 passed, 1 warning, 0 failed.`
- Limits on how many option-negotiation replies are sent: 20 per second for each option and 100 per second in total, so a peer cannot get around the limit by cycling through option codes. Replies to Are You There (AYT) have their own limit of 20 per second, so an AYT flood cannot crowd out real negotiation.
- A 64 KB cap on input waiting to be parsed, such as a subnegotiation that never ends. Exceeding it raises `TelnetProtocolException`.
- Continuous integration on Linux, macOS and Windows, and API docs published to GitHub Pages.

### Changed

- **Behaviour change:** a server that explicitly refuses the optional MCCP2 or GMCP extensions (`WONT`) now gets a `warning` instead of a `fail`, so it no longer fails the audit or sets exit code 1. Timeouts and broken negotiation still fail. See ADR-0006.
- The CLI accepts the port positionally (`telnet_sentinel <host> [port]`), as the README documents. Previously a positional port was silently ignored and port 23 was audited.
- Option negotiation implements the full RFC 1143 Q method, with all six states.
- GMCP payloads are decoded tolerantly: malformed UTF-8 is replaced rather than causing a crash.
- `yaml` is now a dev-only dependency.
- The README was rewritten; every command and code sample in it has been run. The design records were consolidated: ADR-0007 supersedes ADR-0004 and ADR-0005, ADR-0006 covers the CLI and ADR-0008 covers CI and releases.

### Fixed

- `TelnetTransport.write` no longer drops bytes when the socket accepts only part of a write. Large or rapid writes could lose data, especially on Windows.
- A server sending more than 64 KB of ordinary text in one burst no longer causes a false "Buffer size ceiling exceeded" error.
- Socket reads drain all available data, fixing a hang.
- The MCCP2 decompressor is closed when the connection closes, fixing a resource leak.
- Doubled `IAC` bytes inside subnegotiations are unescaped, fixing corrupted GMCP payloads.
- `HandshakeProbe` and `BinaryModeProbe` no longer crash with a `StateError` when events arrive after they finish.
- The CLI no longer crashes with a stack trace when its output is piped into a command that exits early, such as `head`. It exits quietly with code 141.
- An invalid port (`--port abc`, `0`, `70000`) is rejected instead of silently falling back to port 23. Conflicting positional and `--port` values, and extra arguments, are rejected instead of ignored.
- Grouped short flags such as `-vj` now produce JSON errors.
- Error messages go to stderr instead of stdout.
- Negotiation rate limits use a monotonic clock, so they are not affected by changes to the system clock.

### Removed

- About 13,800 machine-local files committed by accident (package caches, analyzer state and a Dart telemetry client ID), and the generated `docs/api/` folder, which CI now builds. These are now ignored by git.
- AI-generated audit and planning files, from the current tree and from all of git history.
- `TODO.md` and the unused `build_docs/working-notes/` folder.

## [0.0.1]

### Added

- **Testing Infrastructure**:
    - Built a YAML fixture-based conformance suite for robust library self-tests.
    - Added `TranscriptRunner` for executing byte-level fixtures over real loopback sockets against mock targets.
    - Added `FixtureParser` to deserialize protocol fixtures and expected events.
    - Created deliberately broken mock servers (`BrokenIacServer`) for test framework mutation testing.
- **MUD Extensions**:
    - Added support for **MCCP2** (Zlib compression) decompression and auditing.
    - Added support for **GMCP** (Generic MUD Communication Protocol) parsing and auditing.
- **Exhaustive Core Telnet**:
    - Implemented full RFC 854 command handling (AYT, AO, IP, BRK, EL, EC).
    - Added **Binary Mode** support (RFC 856).
    - Added **Adversarial Probes** for malformed IAC sequences and negotiation loops.
- **UI & Reporting**:
    - Added **Sniffer Mode** (`--sniffer`) for real-time traffic visualization.
    - Added **JSON Output** (`--json`) for machine-readable reports.
- **Core Framework**:
    - Implemented `TelnetTransport` using `RawSocket` for byte-level control.
    - Implemented `NegotiationStateManager` with RFC 1143 Q-method loop prevention.
    - Established a plugin-based `Probe` architecture.
- **Engineering Design Integration**: Formalized the core architecture based on the Engineering Design Document.

    - Added **ADR-0002**: Standardized on `RawSocket` for byte-level protocol control.
    - Defined the **State-Machine Framework** for negotiation management.
    - Implemented a **Plugin-Based Probing Architecture** for RFC-specific modules.
    - Adopted a **Library-First** project structure to support CLI and future GUI consumers.
- **Core Project Documentation**: Integrated high-level project vision, "Active Prober" architectural model, and target audience definitions into the README and Handbook.
- **Documentation Architecture**: Implemented a progressive context loading architecture.
    - Added `AGENTS.md` for AI assistant instructions.
    - Added `docs/handbook/` for authoritative developer guidance.
    - Added `docs/adr/` for recording architectural decisions.
    - Added `docs/working-notes/` for exploratory notes.
    - Added folder-level `AGENTS.md` in `bin/`.
- **Initial ADR**: Created `ADR-0001` to record the adoption of the documentation architecture.

### Changed

- Updated `README.md` to reflect the new documentation structure and project status.
- Updated `CHANGELOG.md` to follow the "Keep a Changelog" format.
