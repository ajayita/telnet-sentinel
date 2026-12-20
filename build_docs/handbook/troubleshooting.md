# Troubleshooting

This page provides guidance for known issues and debugging steps.

## Known Issues

- **Inconsistent Imports**: Mixing relative imports (`import '../models/...'`) and package imports (`import 'package:telnet_sentinel/...'`) can cause the Dart VM to treat types from the same file as distinct, leading to `type 'X' is not a subtype of 'X'` errors. Always use package imports.

## Debugging

- **Sniffer Mode**: Run with `--sniffer` to see raw IAC sequences and data flow in real-time. This is the most effective way to diagnose negotiation failures.
- **Verbose Output**: Use `--verbose` for higher-level diagnostic messages from the state manager and probes.
- **Packet Traces**: For low-level network issues, use system tools like `tcpdump` or `wireshark` alongside Telnet Sentinel.

## Common Failures

### 1. "Timeout waiting for response"
- **Cause**: The server did not respond to a negotiation request (e.g., `DO TTYPE`) within the probe's timeout (default 5s).
- **Resolution**: Verify the server supports the requested option or increase the timeout in the probe implementation if the network is highly latent.

### 2. "Server refused MCCP2" / "Server refused GMCP" (WARN)
- **Cause**: The server answered `WONT` to an optional MUD extension.
- **Resolution**: None needed unless you expect the server to support it. This is valid Telnet behaviour, so it is reported as a warning and does not fail the audit or change the exit code.

### 3. "MCCP2 Decompression Error"
- **Cause**: The server signaled the start of MCCP2 but sent malformed Zlib data or closed the stream prematurely.
- **Resolution**: Check the server's MCCP implementation. Telnet Sentinel expects a standard Zlib stream immediately following the `IAC SB MCCP2 IAC SE` sequence.

### 4. "Negotiation Loop Detected"
- **Cause**: The server and Telnet Sentinel are repeatedly toggling the same option.
- **Resolution**: The `NegotiationStateManager` uses the RFC 1143 Q-method to prevent this. If a loop still occurs, it may indicate a non-compliant server that ignores rejection signals (`WONT`/`DONT`). As a safeguard, Telnet Sentinel stops replying once it has sent 20 replies for one option, or 100 option replies in total, within a second. Replies to AYT have their own separate limit of 20 per second.

### 5. Exit code 64
- **Cause**: The command line was invalid: missing host, a port that is not a whole number from 1 to 65535, two different ports given, or an unknown flag.
- **Resolution**: Read the error on stderr (or the `error` object with `--json`) and fix the arguments.
