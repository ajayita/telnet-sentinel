# ADR-0007: Core Library Architecture

## Status

Accepted. Supersedes [ADR-0004](0004-remediate-audit-findings-and-introduce-telnet-auditor.md) and [ADR-0005](0005-remediate-adversarial-audit-findings.md).

## Context

ADR-0004 and ADR-0005 were written as remediation logs for two adversarial code audits. Each listed ten findings and the fix for each one. Most of those fixes are ordinary bug fixes that the code and tests now enforce, and they are recorded in `CHANGELOG.md`. The few lasting design decisions were buried among them.

This ADR keeps only those lasting decisions, stated as they hold in the code today, so readers do not have to dig through the audit logs.

## Decision

1. **One public entry point, private internals.** `lib/telnet_sentinel.dart` is the only import library clients need. Everything else lives under `lib/src/` and may change without notice.
2. **`TelnetAuditor` facade.** Library clients run audits through `TelnetAuditor.runSuite()`. It owns connecting, timeouts, running each probe and teardown, and returns an `AuditReport`. Custom probes plug in through `customProbes:` and implement the `Probe` interface.
3. **Headless library.** Nothing under `lib/src/` except `lib/src/cli/` writes to the console or emits ANSI colour. Progress and traffic are exposed through the `onLog` and `onSnifferEvent` callbacks. Rendering is the caller's job (the CLI is one such caller; see ADR-0006).
4. **Errors become results, not exceptions.** `runSuite()` does not throw for network problems. A pre-flight connection check runs first, and if the target is unreachable the report contains a single failed `Pre-Flight Connection Check` result and no probes run. Within a probe, a dropped connection or a timeout produces a `fail` result instead of hanging or throwing.
5. **One fresh connection per probe.** Each probe gets its own `RawSocket` and `TelnetTransport`. Several probes deliberately send invalid commands or negotiation loops, which would contaminate later probes in a shared session.
6. **RFC 1143 Q-method negotiation.** `NegotiationStateManager` implements all six Q-method option states, so the tool itself never starts a negotiation loop. Replies to a misbehaving peer are additionally rate-limited (values in ADR-0006).
7. **Bounded, tolerant input handling.** `TelnetTransport` caps buffered unparsed input at 64 KB and throws `TelnetProtocolException` beyond that. It unescapes doubled `IAC` bytes inside subnegotiations. GMCP payloads are decoded tolerantly (malformed UTF-8 is replaced rather than rejected, and null bytes are stripped) because MUD servers commonly send such data.

## Alternatives Considered

- **A shared session for all probes.** Faster, but adversarial probes would corrupt the session for the probes after them. It could be revisited for non-adversarial probes only.
- **Rejecting malformed GMCP payloads.** Stricter, but it would drop real data from common MUD servers. It was proposed in closed PR #2 and not adopted.
- **Exposing transport and probes without a facade.** It forces every client to manage sockets and teardown, which was the source of several leaks found in the audits.

## Consequences

- Library clients depend on `TelnetAuditor`, `AuditReport`, `AuditResult` and the `Probe` interface. Changing those is a breaking change.
- Audits take longer than a shared session would: one TCP connection per probe plus the pre-flight check.
- ADR-0004 and ADR-0005 stay in the repository as historical records, marked Superseded.
