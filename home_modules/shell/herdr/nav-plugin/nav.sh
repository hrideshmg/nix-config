#!/usr/bin/env bash
# usage: nav.sh <left|down|up|right> <h|j|k|l>
# If the focused pane's foreground process is nvim, forward the ctrl key to it
# (nvim then moves between windows, and falls back to `herdr pane focus` at its
# edge). Otherwise focus the neighbouring herdr pane directly.
herdr="${HERDR_BIN_PATH:-herdr}"
if "$herdr" pane process-info --pane "$HERDR_PANE_ID" |
  @jq@ -e '[.result.process_info.foreground_processes[].argv[0] | split("/") | last | test("^\\.?nvim")] | any' >/dev/null; then
  exec "$herdr" pane send-keys "$HERDR_PANE_ID" "ctrl+$2"
fi
exec "$herdr" pane focus --pane "$HERDR_PANE_ID" --direction "$1"
