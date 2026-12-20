# ADR-0001: Adopt Repository Documentation Architecture

## Status

Accepted (amended 2026-12-20: paths updated to `build_docs/`, and the working-notes folder removed).

## Context

The repository lacked a structured way to maintain long-term architecture, design decisions, and developer guidance. This often leads to "context drift" where agents and humans must infer intent from source code alone, which is error-prone and inefficient.

## Decision

We are adopting a functionally lossless, lightweight documentation architecture:

1.  **README.md**: Entry point and orientation.
2.  **CHANGELOG.md**: Record of completed changes.
3.  **AGENTS.md**: Instructions and conventions for AI assistants.
4.  **build_docs/handbook/**: Authoritative current system explanation.
5.  **build_docs/adr/**: Durable record of significant design decisions.

The `docs/` folder is reserved for the published GitHub Pages site.

**Amendment (2026-12-20):** The original decision also included a `docs/working-notes/` scratch folder. It was never used for anything but AI-generated plans, which were deleted, so the folder was removed. Work in progress belongs in issues or pull requests; finished thinking goes into the handbook or an ADR.

## Alternatives Considered

- **Flat documentation in README**: Becomes too large and difficult to navigate.
- **Wiki**: Separate from source control, making it hard to keep in sync with code changes.
- **No structured documentation**: Relies on source code inspection, which lacks rationale and high-level context.

## Consequences

- **Maintenance**: Documentation must be updated alongside code changes.
- **Clarity**: Significant decisions and current architecture are explicitly recorded.
- **Onboarding**: New developers and AI agents can quickly understand the system through progressive context loading.
- **Consistency**: Future work must align with accepted ADRs and Handbook guidance.
