# slpaste

**`pbpaste` for your current macOS text selection** — Accessibility-first, non-destructive `Cmd+C` fallback, and launcher-aware (Raycast, Alfred, Spotlight, Keyboard Maestro, BetterTouchTool, Shortcuts, and terminals).

macOS has `pbpaste` for the clipboard, but no built-in CLI for reading *currently highlighted text* without clobbering your clipboard or fighting launcher window focus. `slpaste` fills that gap.

## How It Works

1. **Launcher & Window-Stack Aware (`--target=auto`)**
   - **Transient invokers** (Raycast, Alfred, Spotlight, LaunchBar, Keyboard Maestro, BetterTouchTool, Shortcuts — plus any custom `--exclude-app`): waits up to `--wait-dismiss` (default `0.6s`) for the launcher to dismiss on its own; if still frontmost, activates the top normal window underneath and **never** re-activates the launcher.
   - **Interactive Terminals (TTY)**: switches to the previous normal window, captures the selection, and restores focus to your terminal.
   - **Direct / background callers** (non-TTY, non-transient frontmost app): targets the current frontmost app directly with zero focus switching.
2. **Accessibility API First (`kAXSelectedTextAttribute`)**
   - Reads the selection directly in milliseconds with zero clipboard mutation and zero synthetic keystrokes.
3. **Non-Destructive `Cmd+C` Fallback**
   - If an app doesn't expose `AXSelectedText` (e.g., certain WebKit, Chromium, Electron, or PDF views), `slpaste` snapshots **all** pasteboard items and types (including images, RTF, and files), sends `Cmd+C`, polls `changeCount`, prints the text to `stdout`, and restores your original clipboard.

## Installation

### Homebrew (Recommended)

```bash
brew install marqueymarc/tap/slpaste
```

### Build from Source (macOS 13+)

```bash
git clone https://github.com/marqueymarc/slpaste.git
cd slpaste
swift build -c release
cp .build/release/slpaste /usr/local/bin/slpaste
```

Or build a universal (`arm64` + `x86_64`) binary:

```bash
./scripts/build-universal.sh
```

## Permissions (Important!)

macOS checks Accessibility permission against the **responsible parent app** that invokes `slpaste` — not `slpaste` itself:

- Running from **Raycast** → grant Accessibility to **Raycast**
- Running from **Alfred** → grant Accessibility to **Alfred**
- Running from **Terminal / iTerm2** → grant Accessibility to **Terminal / iTerm2**

Enable in: **System Settings → Privacy & Security → Accessibility**.

## Usage

```bash
# Basic: print current selection to stdout
slpaste

# Selection with seamless fallback to clipboard
TEXT="$(slpaste --fail-on-empty 2>/dev/null || pbpaste)"

# Custom transient launcher & shorter dismiss wait
slpaste --exclude-app=com.example.launcher --wait-dismiss=0.3

# Debug logging (to stderr, never pollutes stdout)
slpaste -d
```

### Flags

| Flag | Default | Description |
|---|---|---|
| `--target=auto\|current\|previous` | `auto` | Targeting mode |
| `--exclude-app=<pattern>` | built-in launchers | Treat matching bundle ID or app name as transient invoker (repeatable) |
| `--no-default-excludes` | off | Disable built-in transient launcher list |
| `--restore=auto\|always\|never` | `auto` | Whether to restore focus to runner app after capture |
| `--wait-dismiss=<sec>` | `0.6` | How long to wait for a transient invoker to auto-dismiss (`0` = switch immediately) |
| `--post-switch-delay=<sec>` | `0.15` | Settle pause after switching focus |
| `--capture-timeout=<sec>` | `1.2` | Max time to wait for `Cmd+C` clipboard update (alias: `--timeout`) |
| `--delay=<sec>` | `0` | Optional initial delay before running |
| `--ax-only` | off | Only query Accessibility API (never send `Cmd+C`) |
| `--no-ax` | off | Skip Accessibility API (`Cmd+C` fallback only) |
| `--fail-on-empty` | off | Exit with code `2` when no selection is found |
| `-d`, `--debug` | off | Verbose debug logs to `stderr` |

### Exit Codes

- `0`: Selection captured (or empty selection when `--fail-on-empty` is not set)
- `1`: Fatal error (e.g., missing Accessibility permission or focus-switch failure)
- `2`: No selection found (when `--fail-on-empty` is set)

## Launcher Recipes

- **Raycast Script Commands**: Use `# @raycast.mode silent` so Raycast immediately dismisses its window and returns focus to your active app. See [examples/raycast-script.sh](examples/raycast-script.sh).
- **Shell / Alfred / Keyboard Maestro / BetterTouchTool**: See [examples/shell-fallback.sh](examples/shell-fallback.sh).

## Testing

```bash
# Deterministic unit test suite (runs on CI without GUI)
swift test

# Live macOS app-framework compatibility matrix (requires Accessibility permission)
./scripts/test-matrix.sh
```

### Verified Live Matrix (macOS 27.2.1, arm64)

| Scenario | Result | Clipboard Preserved | Latency |
|---|---|---|---|
| TextEdit (AX-only, direct) | ✅ PASS | ✅ Yes | 76 ms |
| TextEdit (Cmd+C fallback, `--no-ax`) | ✅ PASS | ✅ Yes | 297 ms |
| TextEdit (`auto`, non-TTY) | ✅ PASS | ✅ Yes | 82 ms |
| Raycast overlay → TextEdit (AX) | ✅ PASS | ✅ Yes | 1010 ms |
| Raycast overlay → TextEdit (Cmd+C fallback) | ✅ PASS | ✅ Yes | 1207 ms |

## License

MIT
