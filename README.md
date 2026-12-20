# telnet_sentinel

A command-line tool and Dart library that audits how a Telnet server handles protocol negotiation. It connects to a server, runs a set of probes (option negotiation, AYT, binary mode, the MUD extensions GMCP and MCCP2, and two adversarial checks), and reports pass, warning or fail for each, as text or JSON.

It is aimed at people who run or build Telnet servers: MUDs, network equipment and industrial devices.

> **Only audit servers you own or have permission to test.** Two probes deliberately send malformed and rapidly repeating commands. Do not point the tool at public third-party services.

It is **not** an interactive Telnet client, does no terminal emulation, and does not fix server bugs.

## Install

### Download a binary

No Dart SDK needed. From the [latest release](https://github.com/ajayita/telnet-sentinel/releases/latest), download the archive for your platform: `linux-x64`, `linux-arm64`, `macos-arm64` (Apple silicon) or `windows-x64`. Check it against `SHA256SUMS`, extract it, and put `telnet_sentinel` (`telnet_sentinel.exe` on Windows) on your `PATH`:

```bash
tar -xzf telnet_sentinel-0.1.0-linux-x64.tar.gz
./telnet_sentinel --version
```

The macOS binary is not signed. If macOS blocks it, run `xattr -d com.apple.quarantine telnet_sentinel` once.

### Install with Dart

Requires the [Dart SDK](https://dart.dev/get-dart) 3.11.5 or later. This also works on Intel Macs, which have no prebuilt binary.

```bash
dart pub global activate --source git https://github.com/ajayita/telnet-sentinel
```

Make sure `~/.pub-cache/bin` is on your `PATH`; `dart pub global activate` prints the line to add if it is not.

Or run it from a clone without installing:

```bash
git clone https://github.com/ajayita/telnet-sentinel
cd telnet-sentinel
dart pub get
dart run bin/telnet_sentinel.dart --help
```

## Usage

```text
telnet_sentinel [flags] <host> [port]
```

The port defaults to 23.

```bash
telnet_sentinel mud.example.com 4000           # text report
telnet_sentinel mud.example.com 4000 --json    # one JSON object, for CI
telnet_sentinel mud.example.com 4000 --sniffer # also show every byte exchanged
```

Example output:

```text
Starting audit for 127.0.0.1:4000...

--- Audit Report ---
Target:    127.0.0.1:4000
Timestamp: 2026-12-20 03:05:19.787486
--------------------

[PASS] [Handshake Audit] (0ms) Server supports TTYPE negotiation (WILL).
[PASS] [AYT Probe] (201ms) Server responded to AYT with a Telnet command: [255, 241]
[PASS] [Binary Mode Audit] (0ms) Server responded to Binary Mode request (WONT BINARY).
[PASS] [GMCP Probe] (0ms) GMCP negotiation successful and valid GMCP message received: Core.Hello
[WARN] [MCCP2 Probe] (0ms) Server refused MCCP2 (sent WONT MCCP2).
[PASS] [Malformed IAC Probe] (403ms) Server remained responsive after malformed IAC sequences. Received: TelnetEventType.iac
[PASS] [Negotiation Loop Probe] (1ms) Successfully toggled negotiation 5 times without issues.

7 probes: 6 passed, 1 warning, 0 failed.
Audit COMPLETED successfully.
```

### Flags

| Flag | Description |
| :--- | :--- |
| `-p`, `--port` | Port to connect to (1–65535). Alternative to the positional port. |
| `-j`, `--json` | Print the report, or any error, as a single JSON object. |
| `-s`, `--sniffer` | Print every Telnet command and data chunk as it arrives. |
| `-v`, `--verbose` | Print progress messages. |
| `--[no-]color` | Force colour on or off. By default colour is used only on a terminal, and never when `NO_COLOR` is set. |
| `--version` | Print the version. |
| `-h`, `--help` | Print usage. |

### Exit codes

| Code | Meaning |
| :--- | :--- |
| `0` | No probe failed. Warnings do not fail the audit. |
| `1` | At least one probe failed, or the server could not be reached. |
| `64` | Invalid command line (missing host, bad port, unknown flag). |
| `70` | Unexpected internal error. |
| `141` | stdout was closed early, for example by `\| head`. The tool stops quietly. |

With `--json`, errors are printed as `{"error": {"type": "usage", "message": "..."}}` (type `usage` or `internal`); otherwise they go to stderr.

## What it checks

Each probe opens its own connection.

| Probe | What it sends | Passes when |
| :--- | :--- | :--- |
| Handshake Audit | `DO TERMINAL-TYPE` | The server answers `WILL` or `WONT`. |
| AYT Probe | `AYT` (Are You There), after letting any welcome banner pass | The server replies to the AYT. |
| Binary Mode Audit | `DO TRANSMIT-BINARY` (RFC 856) | The server answers `WILL` or `WONT`. |
| GMCP Probe | `DO GMCP` | The server agrees and sends a valid GMCP message. |
| MCCP2 Probe | `DO MCCP2` | The server agrees and starts zlib compression. |
| Malformed IAC Probe | Truncated and invalid `IAC` sequences | The server is still responsive afterwards. |
| Negotiation Loop Probe | `DO ECHO` / `DONT ECHO` repeatedly | The server keeps negotiating without stalling. |

GMCP and MCCP2 are optional MUD extensions. A server that refuses them (`WONT`) gets a **warning**, not a failure. A timeout, a dropped connection or broken negotiation is a **failure**.

## Use it as a library

`TelnetAuditor` runs the same suite and returns an `AuditReport`:

```dart
import 'package:telnet_sentinel/telnet_sentinel.dart';

Future<void> main() async {
  final auditor = TelnetAuditor(host: '127.0.0.1', port: 4000);
  final report = await auditor.runSuite();

  for (final result in report.results) {
    print('${result.status.name} ${result.probeName}: ${result.message}');
  }
  print(report.hasFailures ? 'FAILED' : 'OK');
}
```

`runSuite` never throws for network problems. An unreachable server produces a report with a single failed `Pre-Flight Connection Check` result. Pass `customProbes:` to run your own `Probe` implementations, and `onSnifferEvent:` to watch the raw traffic. See [`example/telnet_sentinel_example.dart`](example/telnet_sentinel_example.dart) for a runnable version.

## Security

Sniffer output and the JSON report's `rawBytesExchanged` field contain the raw bytes exchanged with the server. Telnet is unencrypted, so these can include credentials or other sensitive data. Handle them accordingly. See [SECURITY.md](SECURITY.md) to report a vulnerability.

## Development

```bash
dart pub get
dart analyze
dart format .
dart test
dart compile exe bin/telnet_sentinel.dart -o telnet_sentinel
```

- [Developer handbook](build_docs/handbook/index.md): how the system works, including [CI and releasing](build_docs/handbook/releasing.md).
- [Architecture decision records](build_docs/adr/README.md): why it works that way.
- [Contributing](CONTRIBUTING.md) and [Changelog](CHANGELOG.md).
- [AGENTS.md](AGENTS.md): instructions for AI coding assistants.

## License

[MIT](LICENSE)
