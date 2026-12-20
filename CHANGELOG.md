# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed

- ADR-0004 and ADR-0005 (remediation logs from two AI-assisted audits) are marked Superseded by the new ADR-0007, which states just the lasting architecture decisions: public entry point, `TelnetAuditor` facade, headless library, errors as results, one connection per probe, RFC 1143 negotiation, bounded input handling.
- ADR-0001 amended: its paths now point at `build_docs/`, and it no longer lists a working-notes folder.
- Rewrote the README. Its links pointed at `docs/` paths that do not exist, its library example imported paths that no longer exist, and its install instructions were not usable. Every command and code sample in it has now been run.
- **Behaviour change:** a server that explicitly refuses the optional MCCP2 or GMCP extensions (`WONT`) now gets a `warning` instead of a `fail`, so it no longer fails the audit or sets exit code 1. Timeouts and broken negotiation still fail. See ADR-0006.
- The CLI now accepts the port positionally (`telnet_sentinel <host> [port]`), as the README documents. Previously a positional port was silently ignored and port 23 was audited.
- CLI logic moved from `bin/` into `lib/src/cli/cli.dart` (`runCli()`), so it can be tested in-process; `bin/telnet_sentinel.dart` is now a thin entry point.
- The package version now lives only in `lib/src/version.dart`, and a test fails if it differs from `pubspec.yaml`.
- JSON mode is detected from the parsed arguments, so grouped short flags such as `-vj` also produce JSON errors.
- `NegotiationStateManager` rate-limit windows now use a monotonic `Stopwatch` instead of wall-clock time.

### Added

- Continuous integration (`.github/workflows/ci.yml`): format check, `dart analyze --fatal-infos`, a docs build, and tests on Linux, macOS and Windows for every pull request and push to `main`.
- Release automation (`.github/workflows/release.yml`): pushing a `vX.Y.Z` tag verifies the version across `pubspec.yaml`, `version.dart` and the CHANGELOG, then publishes a GitHub Release with smoke-tested binaries for linux-x64, linux-arm64, macos-arm64 and windows-x64, plus `SHA256SUMS`. See ADR-0008 and the handbook's Releasing page.
- API docs are built and deployed to GitHub Pages by `.github/workflows/docs.yml`.
- `executables:` entry in `pubspec.yaml`, so `dart pub global activate` installs a `telnet_sentinel` command.
- A runnable library example in `example/telnet_sentinel_example.dart`.
- Documented exit codes: `0` passed, `1` audit failed or target unreachable, `64` invalid command line, `70` internal error.
- With `--json`, errors are reported as JSON (`{"error": {"type", "message"}}`) instead of printing nothing.
- `--[no-]color` flag. Colour is now off by default when output is not a terminal or when `NO_COLOR` is set.
- A text-report summary line (for example, `7 probes: 6 passed, 1 warning, 0 failed.`).
- A global cap of 100 option-negotiation replies per second, alongside the existing per-option limit of 20. This stops a peer from bypassing the limit by cycling through option codes. AYT replies, which were previously unlimited, now have their own limit of 20 per second and do not count against the global cap, so an AYT flood cannot block real negotiation.
- ADR-0006 recording these decisions.

### Fixed

- The CLI no longer crashes with a stack trace when its output is piped into a command that exits early, such as `head`. It now exits quietly with code 141.
- An invalid port (`--port abc`, `0`, `70000`) is now rejected with an error instead of silently falling back to port 23.
- Conflicting positional and `--port` values, and extra positional arguments, are rejected instead of ignored.
- Error messages now go to stderr instead of stdout.
- `TelnetTransport.write` no longer drops bytes when the socket accepts only part of a write. Unsent bytes are now queued and sent in order once the socket can take more. Large or rapid writes could previously lose data, especially on Windows.
- The 64 KB input ceiling now applies only to input that is still unparsed, such as a subnegotiation that never ends, as ADR-0007 describes. Previously it measured each socket read, so a server sending more than 64 KB of ordinary text in one burst caused a false "Buffer size ceiling exceeded" error on Linux. The test for the ceiling also only worked where reads were that large, so it failed on Windows.

### Removed

- The committed `docs/api/` generated reference (161 files). It is now built by CI and ignored by git.
- Deleted `TODO.md` (a checklist with every phase complete) and the unused `build_docs/working-notes/` folder.
- Removed AI-generated audit and planning files (`audit_report.md`, `telnet-sentinel-audit-prompt.md`, `build_docs/superpowers/`, `docs/superpowers/`) from all of git history, not just the current tree.
- Stopped tracking ~13,800 machine-local files that were committed by accident (`.pub-cache/`, `.local/`, `.dartServer/`, `.dart-tool/`): duplicated package caches, analyzer state and a Dart telemetry client ID. These are now ignored.
- Removed AI working files that were not project documentation: `audit_report.md`, `telnet-sentinel-audit-prompt.md` and `build_docs/superpowers/` (old implementation plans and specs).

### Fixed

- Regenerated the stale `docs/api/` reference so it matches the current `lib/src/` layout and single `telnet_sentinel` library.
- Applied `dart format` to the files that did not conform.
- `.gitignore` no longer ignores `pubspec.lock`, which is already committed and should be for an executable package.

### Added

- Added pre-flight reachability checks at the start of `TelnetAuditor` to fail fast and prevent infinite connect retry hangs.
- Added option negotiation rate-limiting (maximum 20 transitions/second per option) in `NegotiationStateManager` to protect against peer-initiated loop DoS attacks.
- Added timing (latency) and raw bytes historical tracking inside `AuditResult` and `TelnetTransport`.
- Added welcome-banner immunity tests, pre-flight failure check, raw bytes serialization, and FSM rate-limit tests in `test/self_tests/audit_remediation_test.dart`.
- Added ADR-0005 to record pre-publication adversarial audit remediations.
- Added programmatic package entry point `lib/telnet_sentinel.dart` to export the public API facade cleanly.

### Changed

- Added a high-level `TelnetAuditor` facade class to encapsulate socket connection lifecycle, sequential probe execution, connection teardown, and Sniffer hooks under a clean client API.
- Added new automated verification tests for all audit remediations, including memory ceiling limits (throwing `TelnetProtocolException`), true Q-method intermediate queue state transitions, and safe GMCP malformed UTF-8 parsing.
- Added ADR-0004 to record the findings remediation and the design of the `TelnetAuditor` facade.
- Added a GitHub Pages root landing page under `docs/` and a `.nojekyll` marker so the generated `docs/api/` documentation can be published cleanly.
- Added committed manual Telnet verification tooling for running the current full probe suite against a controlled local `127.0.0.1:2323` target.
- Added probe scenario self-tests with dedicated loopback `RawSocket` targets for AYT, handshake, GMCP, negotiation-loop, and malformed-IAC probe behavior.
- Added ADR-0003 to record that probe scenario tests complement, but do not replace, fixture-based transcript conformance tests.

### Changed

- Remediated low-level transport (`TelnetTransport`) buffer exhaustion (DoS) with a strict `64KB` size limit safeguard.
- Remediated socket event hangs by wrapping reading in a robust loop that fully drains all available data buffers.
- Remediated GMCP parser crash vulnerabilities by wrapping UTF-8 payload decoding in try-catch blocks and enabling `allowMalformed: true`.
- Remediated MCCP2 decompressor resource leak by retaining and explicitly closing the chunked conversion sink during transport shutdown.
- Remediated incomplete RFC 1143 Q-method implementation in the state manager by adding all six FSM states and the official state transition table.
- Remediated probe event listener crash risk (`StateError`) by adding safe completion checks to `HandshakeProbe` and `BinaryModeProbe`.
- Remediated GMCP subnegotiation byte corruption by unescaping raw double `255` IAC sequences inside subnegotiation payloads.
- Relocated the scratch diagnostic script `check_zlib.dart` to the manual verification tooling folder (`tool/manual_telnet_verification/`).
- Shifted `yaml` dependency in `pubspec.yaml` from standard `dependencies` to `dev_dependencies` to decrease transitive library footprint.
- Refactored CLI utility entry point (`bin/telnet_sentinel.dart`) to consume the high-level `TelnetAuditor` facade.
- Restored `origin/main` as the canonical baseline while preserving the divergent local self-test redesign on `backup/local-self-test-redesign`.
- Updated the testing handbook to distinguish fixture-based transcript tests from full probe scenario tests.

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
