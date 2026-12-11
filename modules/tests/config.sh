#!/usr/bin/env bash
# tests defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/tests/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_COLORS

# prompt icon (Nerd Font: flask); FZX_ICON="" keeps fzf's own prompt
FZX_ICON=$'\U000f0093'
FZX_COLORS[tests_icon]="38;5;150"

# each state's mark color, and the project column's
FZX_COLORS[tests_running]="38;5;221"
FZX_COLORS[tests_passed]="38;5;114"
FZX_COLORS[tests_failed]="38;5;203"
FZX_COLORS[tests_aborted]="38;5;244"
FZX_COLORS[tests_project]="38;5;110"

# the test-progress command (~/.shell/scripts/test-progress)
FZX_TESTS_CMD="${FZX_TESTS_CMD:-test-progress}"
# how many runs are read (test-progress keeps 20 per project)
FZX_TESTS_RUNS="${FZX_TESTS_RUNS:-400}"
# while a run is going, the list reloads every this many seconds
FZX_TESTS_INTERVAL="${FZX_TESTS_INTERVAL:-2}"

# runs start and end under you: read them on every load
FZX_PERSIST=none

# show's summary is short lines, a failure's messages can be long: below on narrow terminals
FZX_PREVIEW_LAYOUTS=("0:down,50%,border-top" "150:right,50%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=development

# a run is its directory (a failure: with its number), kept under the cursor across the timed reload
FZX_ID_NTH=1

# the flaky mode: how many of a project's latest runs it compares
FZX_TESTS_FLAKY_RUNS=20
