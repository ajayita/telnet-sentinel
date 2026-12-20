# ADR-0006: CLI Exit Codes, Optional-Extension Warnings, and a Global Reply Rate Limit

## Status

Accepted

## Context

Running the CLI end to end exposed behaviour that made it unreliable for scripts and CI:

1. **Refusing an optional extension failed the audit.** `MccpProbe` and `GmcpProbe` returned `fail` when a server answered `WONT MCCP2` or `WONT GMCP`. MCCP2 and GMCP are optional MUD extensions, and an explicit refusal is correct Telnet behaviour (RFC 854 option negotiation). In practice almost every non-MUD Telnet server "failed" the audit, so the exit code carried no information.
2. **Port handling was silently wrong.** The documented form `telnet_sentinel <host> <port>` ignored the positional port and audited port 23. `--port abc` also fell back to 23 without a word.
3. **Errors were not machine-readable.** With `--json`, a usage error printed nothing and exited 1, which was the same code as a failed audit. Errors went to stdout.
4. **Colour codes were always emitted**, even when output was piped to a file or another program.
5. **The version was duplicated** between `pubspec.yaml` and a constant in `bin/`.
6. **The negotiation rate limit was per option only** (20 replies/second per option). A peer could cycle through all 256 option codes and draw roughly 5,000 replies a second, and AYT replies bypassed the limiter entirely.

   Separately, and **not** addressed here: when a reply is rate-limited, the RFC 1143 option state still advances, so the local state can disagree with what the peer was told. This predates this ADR and is left for follow-up work.

## Decision

1. **Explicit refusal of an optional extension is a `warning`.** `WONT MCCP2` and `WONT GMCP` now yield `AuditStatus.warning`. Warnings do not count as failures (`AuditReport.hasFailures` is unchanged). Timeouts, `WILL` without the expected subnegotiation, malformed payloads and dropped connections stay `fail`, because those are protocol defects.
2. **Target syntax is `<host> [port]`**, with `--port` as an alternative. Ports must be whole numbers from 1 to 65535. Giving both forms with different values, or extra positional arguments, is a usage error.
3. **Documented exit codes:**

   | Code | Meaning |
   | :--- | :--- |
   | `0` | Audit ran; no probe failed (warnings allowed). |
   | `1` | Audit ran and at least one probe failed, or the target was unreachable. |
   | `64` | Invalid command line (BSD `EX_USAGE`). |
   | `70` | Unexpected internal error (BSD `EX_SOFTWARE`). |
   | `141` | stdout's reader went away (128 + SIGPIPE), e.g. `\| head`. Added after this ADR was accepted, to replace a crash with a stack trace. |

   Errors go to stderr. With `--json`, every outcome, including errors, is a single JSON object on stdout; errors use `{"error": {"type": "usage" | "internal", "message": "..."}}`.
4. **Colour follows the environment:** on for a terminal, off when piped or when `NO_COLOR` is set, and overridable with `--color` / `--no-color`.
5. **Single version source:** `lib/src/version.dart`, guarded by `test/version_test.dart`, which fails if it differs from `pubspec.yaml`.
6. **CLI logic lives in `lib/src/cli/cli.dart`** as `runCli()`, which takes its output sinks, terminal status and environment as parameters so it can be tested in-process. `bin/telnet_sentinel.dart` only wires in the real `stdout`, `stderr` and `Platform.environment`. This follows `bin/AGENTS.md`.
7. **Global reply cap:** `NegotiationStateManager` keeps the per-option limit (`maxRepliesPerOptionPerSecond = 20`) and adds a cap on all option replies (`maxRepliesPerSecond = 100`). AYT replies, previously unlimited, get their own budget of 20 per second and are kept out of the global cap, so a peer flooding AYT cannot starve real option negotiation. Windows are timed with a monotonic `Stopwatch` instead of `DateTime.now()`. Rate-limited replies are still dropped silently, as before.

## Alternatives Considered

- **A separate `skip` status for refusals.** More precise, but it adds a new value to the public `AuditStatus` enum and to the JSON report. `warning` already means "not a defect, but worth knowing", so the narrower change was chosen.
- **Throwing `TelnetProtocolException` when the rate limit trips** (as proposed in closed PR #2). Rejected for now: it would turn a defensive measure into a probe failure path, and the existing limiter drops silently.
- **Reading the version from `pubspec.yaml` at runtime.** Not possible in a compiled executable, where `pubspec.yaml` is not available.

## Consequences

- Scripts can distinguish "audit found problems" (1) from "you called it wrong" (64) and "the tool broke" (70).
- **Behaviour change:** servers that refuse MCCP2/GMCP now pass with warnings (exit 0) where they previously exited 1. Consumers that relied on those failures must inspect the `warning` results instead.
- The superseded ADR-0005 stated the per-option limit as "5 or more transitions"; the implemented value was, and remains, 20. This ADR records the actual values.
- Bumping the version requires editing both `pubspec.yaml` and `lib/src/version.dart`; the test catches a mismatch.
