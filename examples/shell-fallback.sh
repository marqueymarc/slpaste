#!/bin/bash
# Capture current selection, falling back to clipboard if nothing is selected.
set -euo pipefail

TEXT="$(slpaste --fail-on-empty 2>/dev/null || pbpaste)"
printf "%s\n" "$TEXT"
