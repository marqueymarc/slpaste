#!/bin/bash
# Live macOS compatibility matrix runner for slpaste.
# Tests AX-only, Cmd+C fallback, and transient-launcher window-stack scenarios
# and prints a Markdown compatibility report.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

swift build -c release >/dev/null
SLPASTE="$ROOT/.build/release/slpaste"

MACOS_VER="$(sw_vers -productVersion)"
MACOS_BUILD="$(sw_vers -buildVersion)"
ARCH="$(uname -m)"

echo "# slpaste Live Compatibility Matrix"
echo ""
echo "- **macOS**: ${MACOS_VER} (${MACOS_BUILD})"
echo "- **Arch**: ${ARCH}"
echo "- **slpaste**: $("$SLPASTE" --version)"
echo ""

# Verify Accessibility permissions first
if ! "$SLPASTE" --ax-only --target=current -d >/dev/null 2>/tmp/slpaste_matrix_ax.err; then
    if grep -q "Accessibility permissions missing" /tmp/slpaste_matrix_ax.err; then
        echo "⚠️  Skipped live GUI tests: current shell lacks Accessibility permission."
        rm -f /tmp/slpaste_matrix_ax.err
        exit 0
    fi
fi
rm -f /tmp/slpaste_matrix_ax.err

ORIG_CLIP="$(pbpaste 2>/dev/null || true)"
TOKEN="SLPASTE_MATRIX_TOKEN_$(date +%s)"
SENTINEL="SLPASTE_CLIPBOARD_SENTINEL_$(date +%s)"

cleanup() {
    osascript -e '
    tell application "TextEdit"
        if (count of documents) > 0 then
            try
                if text of front document contains "SLPASTE_MATRIX_TOKEN_" then
                    close front document saving no
                end if
            end try
        end if
    end tell
    ' >/dev/null 2>&1 || true
    printf "%s" "$ORIG_CLIP" | pbcopy
}
trap cleanup EXIT

osascript -e "
tell application \"TextEdit\" to activate
delay 0.5
tell application \"TextEdit\" to make new document with properties {text:\"$TOKEN\"}
delay 0.5
tell application \"System Events\" to tell process \"TextEdit\" to keystroke \"a\" using command down
delay 0.3
"

printf "%s" "$SENTINEL" | pbcopy

echo "| Scenario | Result | Clipboard Preserved | Latency (ms) |"
echo "|---|---|---|---|"

run_case() {
    local label="$1"
    shift
    local start_ms end_ms elapsed out clip_after res clip_ok
    start_ms=$(python3 -c 'import time; print(int(time.time()*1000))')
    out="$("$SLPASTE" "$@" 2>/dev/null || true)"
    end_ms=$(python3 -c 'import time; print(int(time.time()*1000))')
    elapsed=$((end_ms - start_ms))
    clip_after="$(pbpaste)"
    if [[ "$out" == "$TOKEN" ]]; then res="✅ PASS"; else res="❌ FAIL"; fi
    if [[ "$clip_after" == "$SENTINEL" ]]; then clip_ok="✅ Yes"; else clip_ok="❌ No"; fi
    echo "| ${label} | ${res} | ${clip_ok} | ${elapsed} ms |"
    [[ "$out" == "$TOKEN" && "$clip_after" == "$SENTINEL" ]]
}

FAILURES=0
run_case "TextEdit (AX-only, direct)" --target=current --ax-only || FAILURES=$((FAILURES+1))
run_case "TextEdit (Cmd+C fallback, --no-ax)" --target=current --no-ax || FAILURES=$((FAILURES+1))
run_case "TextEdit (auto, non-TTY)" || FAILURES=$((FAILURES+1))

if pgrep -x "Raycast" >/dev/null 2>&1; then
    osascript -e 'tell application "TextEdit" to activate' -e 'delay 0.2' -e 'tell application "Raycast" to activate' -e 'delay 0.4' >/dev/null 2>&1 || true
    run_case "Raycast overlay -> TextEdit (AX)" || FAILURES=$((FAILURES+1))

    osascript -e 'tell application "TextEdit" to activate' -e 'delay 0.2' -e 'tell application "Raycast" to activate' -e 'delay 0.4' >/dev/null 2>&1 || true
    run_case "Raycast overlay -> TextEdit (Cmd+C fallback)" --no-ax || FAILURES=$((FAILURES+1))
fi

echo ""
if [[ "$FAILURES" -eq 0 ]]; then
    echo "All live matrix scenarios passed."
else
    echo "❌ ${FAILURES} scenario(s) failed."
    exit 1
fi
