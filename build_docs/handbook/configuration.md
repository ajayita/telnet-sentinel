# Configuration

This page explains configuration, environment variables, and local setup assumptions.

## Runtime Configuration

The application is configured primarily through command-line arguments.

### Command Line

```text
telnet_sentinel [flags] <host> [port]
```

The port defaults to `23`. It can be given positionally or with `--port`; giving both with different values is an error.

### CLI Flags

| Flag | Abbr | Description |
| :--- | :--- | :--- |
| `--help` | `-h` | Prints usage information. |
| `--port` | `-p` | Port to connect to (1–65535). Alternative to the positional port. |
| `--verbose` | `-v` | Show additional command output during the audit. |
| `--version` | | Print the tool version. |
| `--json` | `-j` | Output the report, or any error, as a single JSON object on stdout. |
| `--sniffer` | `-s` | Enable real-time traffic visualization during the audit. |
| `--[no-]color` | | Force colour on or off. By default colour is used only when stdout is a terminal. |

### Exit Codes

| Code | Meaning |
| :--- | :--- |
| `0` | Audit ran; no probe failed. Warnings (for example, a server refusing the optional MCCP2 or GMCP extensions) do not fail the audit. |
| `1` | Audit ran and at least one probe failed, or the target was unreachable. |
| `64` | Invalid command line: missing host, bad or conflicting port, unknown flag. |
| `70` | Unexpected internal error. |
| `141` | stdout was closed early, for example by `\| head`. The tool stops quietly. |

Errors are written to stderr. With `--json`, errors are written to stdout as `{"error": {"type": "usage" | "internal", "message": "..."}}`. See [ADR-0006](../adr/0006-cli-exit-codes-optional-extension-warnings-and-global-rate-limit.md).

## Environment Variables

| Variable | Effect |
| :--- | :--- |
| `NO_COLOR` | When set to any non-empty value, disables colour output (unless `--color` is passed). See https://no-color.org. |

## Development Environment

- **Dart SDK**: ^3.11.5 is required.
- **Dependencies**: Uses `args` for CLI parsing and `test` for the test suite. No other external dependencies are required.
- **Zlib Support**: Uses `dart:io`'s native Zlib implementation for MCCP2 decompression.
