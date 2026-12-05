# Launch Posts for `slpaste`

Copy-paste-ready drafts once you run `./scripts/publish-release.sh`.

---

## 1. Hacker News (`Show HN`)

**Title:**
> Show HN: slpaste – pbpaste for your current macOS text selection

**Body:**
> macOS has `pbpaste` for the clipboard, but no built-in CLI for reading the currently highlighted text without clobbering your clipboard or fighting launcher focus.
>
> I built `slpaste` (zero-dependency Swift CLI, MIT) after trying to capture selected text from Raycast Script Commands and shell scripts without losing images/RTF on my clipboard or accidentally hiding the target window.
>
> How it works:
> 1. **Launcher & window-stack aware (`--target=auto`)**: Recognizes transient overlays (Raycast, Alfred, Spotlight, LaunchBar, Keyboard Maestro, BetterTouchTool, Shortcuts, or custom `--exclude-app`), waits briefly (`--wait-dismiss`) for them to dismiss, and switches to the top normal window underneath without re-activating the launcher. In an interactive terminal (TTY), it switches to the previous app, captures, and restores the terminal.
> 2. **Accessibility API first (`kAXSelectedTextAttribute`)**: Instant (~75ms), zero clipboard mutation, zero synthetic keystrokes.
> 3. **Non-destructive `Cmd+C` fallback**: For apps that don't expose `AXSelectedText` (WebKit/Chrome/Electron/PDF), it snapshots *all* pasteboard items and types (images, RTF, files), sends `Cmd+C`, polls `changeCount`, prints UTF-8 to stdout, and restores the original clipboard.
>
> One-liner with fallback to clipboard:
> ```bash
> TEXT="$(slpaste --fail-on-empty 2>/dev/null || pbpaste)"
> ```
>
> Install via Homebrew (`brew install marqueymarc/tap/slpaste`) or `swift build -c release`.
> Repo: https://github.com/marqueymarc/slpaste
>
> Happy to hear edge cases across different macOS apps and launchers!

---

## 2. Reddit — `r/raycastapp`

**Title:**
> Built a tiny open-source CLI (`slpaste`) to capture selected text inside Raycast Script Commands without clobbering your clipboard

**Body:**
> Full Raycast extensions have `getSelectedText()` in `@raycast/api`, but plain bash/python **Script Commands** don't — and the usual `osascript` `Cmd+C` tricks either fight Raycast's window focus or wipe images/RTF off your clipboard.
>
> I open-sourced **`slpaste`** (MIT, Swift, zero dependencies) to solve this cleanly:
> - **Raycast-aware**: Handles Raycast's window stack cleanly (pair with `# @raycast.mode silent` for best speed), waits briefly if Raycast is still dismissing, and never re-opens Raycast afterward.
> - **Accessibility API first**: Reads the selection directly in ~75ms without touching your clipboard.
> - **Non-destructive `Cmd+C` fallback**: For Mail/Chrome/Electron where AX doesn't return the selection, it backs up *all* clipboard types (images, RTF, etc.), copies, and restores your clipboard.
> - **Clean fallback one-liner**:
>   ```bash
>   TEXT="$(slpaste --fail-on-empty 2>/dev/null || pbpaste)"
>   ```
>
> Install: `brew install marqueymarc/tap/slpaste`
> GitHub: https://github.com/marqueymarc/slpaste

---

## 3. Reddit — `r/macapps` (Flair: Free / Open Source)

**Title:**
> [Open Source] slpaste — `pbpaste` for your current macOS text selection (Accessibility-first, non-destructive, Raycast/Alfred/terminal aware)

**Body:**
> macOS ships with `pbpaste` for the clipboard, but if you write shell scripts, Raycast Script Commands, Keyboard Maestro macros, or Shortcuts, there's no built-in CLI to read whatever text is currently highlighted.
>
> I built **`slpaste`** (MIT, Swift, universal binary):
> - Tries macOS Accessibility (`AXSelectedText`) first — ~75ms, zero clipboard mutation
> - Falls back to `Cmd+C` while preserving **all** pasteboard types (images, RTF, files)
> - Handles transient launchers (Raycast, Alfred, Spotlight, Keyboard Maestro, BetterTouchTool) and interactive terminals without focus races
> - Supports `slpaste --fail-on-empty || pbpaste` for effortless selection-or-clipboard scripts
>
> Install: `brew install marqueymarc/tap/slpaste`
> GitHub: https://github.com/marqueymarc/slpaste

---

## 4. Reddit — `r/commandline` & `r/applescript`

**Title:**
> slpaste: `pbpaste` for macOS text selection (without clobbering your clipboard)

**Body:**
> On Linux you have X11/Wayland primary selection (`xclip -o` / `wl-paste -p`). On macOS, `pbpaste` only reads the clipboard, and typical AppleScript `Cmd+C` hacks overwrite non-text clipboard items and break when run from a terminal or launcher.
>
> **`slpaste`** is a small, zero-dependency Swift CLI that gives macOS a proper selection-paste command:
> ```bash
> # Grab current selection, or fall back to clipboard
> slpaste --fail-on-empty 2>/dev/null || pbpaste
> ```
> - Queries `AXSelectedText` first (no clipboard touch), falls back to a full multi-type `NSPasteboard` snapshot + `Cmd+C` + restore.
> - Auto-detects interactive TTYs (switches to previous window, captures, restores terminal) and transient launchers like Raycast/Alfred/Spotlight.
> - MIT licensed: https://github.com/marqueymarc/slpaste (`brew install marqueymarc/tap/slpaste`)

---

## 5. X (Twitter)

> Built `slpaste` — `pbpaste` for your current macOS text selection.
>
> ✅ Accessibility API first (~75ms, zero clipboard touch)
> ✅ Non-destructive Cmd+C fallback (preserves images/RTF)
> ✅ @raycastapp / @alfredapp / Terminal window-stack aware
> ✅ `slpaste --fail-on-empty || pbpaste`
>
> `brew install marqueymarc/tap/slpaste`
> https://github.com/marqueymarc/slpaste

*(Tip: Attach a 10-second screen recording showing highlighting text in Mail/Chrome → invoking a Raycast Script Command → capturing it without overwriting an image on the clipboard.)*
