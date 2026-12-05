# Security Policy

## Supported Versions

| Version | Supported |
| ------- | --------- |
| 0.1.x   | ✅ Yes    |

## Privacy & Permissions Model

`slpaste` runs 100% locally on your Mac with **zero network access** and **zero telemetry**:

- **Accessibility Permission**: Used solely to read `kAXSelectedTextAttribute` from the active application and (when falling back) to post a single `Cmd+C` `CGEvent`. macOS checks this permission against the parent application that launches `slpaste` (e.g., Raycast, Alfred, or your Terminal).
- **Clipboard Handling**: When the Accessibility fast path succeeds, the system pasteboard is never read or modified. When falling back to `Cmd+C`, `slpaste` snapshots all pasteboard items in memory and restores them immediately via `defer` before exiting. Nothing is written to disk.

## Reporting a Vulnerability

If you discover a security issue (for example, clipboard data leakage or unexpected privilege/input behavior), please report it privately via [GitHub Security Advisories](https://github.com/marqueymarc/slpaste/security/advisories/new) rather than opening a public issue. We will respond within 72 hours.
