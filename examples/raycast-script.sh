#!/bin/bash
# @raycast.schemaVersion 1
# @raycast.title Word Count of Selection
# @raycast.mode silent
# @raycast.packageName Text Utilities
# @raycast.icon 📝
#
# Use `@raycast.mode silent` so Raycast immediately dismisses its window
# and returns focus to the active app before slpaste runs.

TEXT="$(slpaste --fail-on-empty 2>/dev/null || pbpaste)"
WORDS="$(printf "%s" "$TEXT" | wc -w | tr -d ' ')"
echo "Words: $WORDS"
