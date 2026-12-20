# Project Structure

This page describes the repository layout and the responsibilities of major folders.

## Repository Layout

```text
/
├── AGENTS.md             # Root instructions for AI assistants.
├── README.md             # Public entry point and project overview.
├── CHANGELOG.md          # Record of changes and milestones.
├── TODO.md               # Tracking of implementation progress (Phase 1-7 COMPLETE).
├── pubspec.yaml          # Project metadata and dependencies.
├── bin/                  # Application entry points.
│   ├── telnet_sentinel.dart # Main CLI wrapper.
│   └── AGENTS.md         # CLI-specific agent instructions.
├── build_docs/           # Project documentation source hub.
│   ├── handbook/         # Authoritative developer handbook.
│   ├── adr/              # Architecture Decision Records.
│   └── working-notes/    # Exploratory and planning notes.
├── lib/                  # Core framework library.
│   ├── telnet_sentinel.dart # Public library entry point.
│   └── src/              # Internal implementation files.
│       ├── cli/          # Command-line interface logic (runCli).
│       ├── models/       # Data models for events, results, and reports.
│       ├── probes/       # Active auditing probes and interfaces.
│       ├── state/        # Negotiation state machine logic.
│       └── transport/    # Low-level socket and protocol parsing.
└── test/                 # Comprehensive test suite (Unit and Integration).
```

## Folder Responsibilities

### `lib/`
The core framework, designed with a library-first approach.
- `lib/telnet_sentinel.dart`: The clean exported public API facade of the library.
- `lib/src/transport/`: Manages `RawSocket` events and parses the byte stream into `TelnetEvent` objects. Includes specialized parsers for GMCP.
- `lib/src/state/`: Implements the Telnet negotiation state machine (RFC 1143).
- `lib/src/probes/`: Contains the `Probe` interface and implementations for various audits (Handshake, MCCP, GMCP, etc.).
- `lib/src/models/`: Defines the data structures used throughout the application.
- `lib/src/cli/`: Argument parsing, output formatting and exit codes for the CLI, exposed as `runCli()`. Not part of the public library API.
- `lib/src/version.dart`: The single source of the package version, kept in step with `pubspec.yaml` by `test/version_test.dart`.

### `bin/`
Contains the CLI entry point. It only connects `runCli()` to the real stdout, stderr and environment, then exits with the code `runCli()` returns.

### `build_docs/`
The central source hub for all project documentation. Follows the structure defined in [ADR-0001](../adr/0001-adopt-repository-documentation-architecture.md).

### `test/`
Contains unit and integration tests. Mirrors the structure of `lib/src/` (and `bin/` where appropriate).
