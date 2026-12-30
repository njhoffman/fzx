#!/usr/bin/env bats
# responsive preview layout: FZX_PREVIEW_LAYOUTS applied on start and resize through `fzx _cb layout`

load test_helper

setup() {
  setup_fzx
  stub_fzf
  mkdir -p "$FZX_CONFIG_DIR/modules/counter"
  conf 'FZX_PREVIEW_LAYOUTS=("0:hidden" "80:down,50%" "180:")'
}

conf() { printf '%s\n' "$@" > "$FZX_CONFIG_DIR/modules/counter/config.sh"; }

# start a kept counter session; SID is its id
start_session() {
  "$FZX" --keep -m counter
  SID="$(basename "$(session_dirs)")"
}

# layout callback for the session: lay <event> <columns> [preview columns, empty = hidden]
lay() {
  FZX_SESSION="$SID" FZF_COLUMNS="$2" FZF_PREVIEW_COLUMNS="${3:-}" run "$FZX" _cb layout "$1"
}

state() { cat "$FZX_RUNTIME_DIR/sessions/$SID/state/$1"; }

@test "start and resize callbacks are appended to the events' bindings" {
  run "$FZX" -m counter
  [ "$(fzf_binds start)" = "start:reload:$FZX _cb load
start:+transform:$FZX _cb layout start" ]
  [ "$(fzf_binds resize)" = "resize:+transform:$FZX _cb layout resize" ]
}

@test "no layouts, or standalone: nothing is bound" {
  conf 'FZX_PREVIEW_LAYOUTS=()'
  run "$FZX" -m counter
  [ -z "$(fzf_binds resize)" ]
  conf 'FZX_PREVIEW_LAYOUTS=("0:down")'
  run "$FZX_REPO/test/fixtures/modules/counter/module.sh"
  [ -z "$(fzf_binds resize)" ]
}

@test "bad entries are skipped with a warning" {
  conf 'FZX_PREVIEW_LAYOUTS=("wide:right" "0:down,40%")'
  start_session
  grep -q "FZX_PREVIEW_LAYOUTS: bad entry 'wide:right'" "$LOG"
  [ "$(cat "$FZX_RUNTIME_DIR/sessions/$SID/meta/preview_layouts")" = "0:down,40%" ]
}

@test "start applies the entry the width falls in; the module's own spec needs no action" {
  start_session
  lay start 60 50
  [ "$output" = "change-preview-window(hidden)" ]
  lay start 120 50
  [ "$output" = "change-preview-window(down,50%)" ]
  [ "$(state layout)" = "80:down,50%" ]
  lay start 200 50
  [ -z "$output" ]
  [ "$(state layout)" = "180:" ]
}

@test "entries apply by width regardless of their order" {
  conf 'FZX_PREVIEW_LAYOUTS=("150:right,60%" "0:down")'
  start_session
  lay start 100 50
  [ "$output" = "change-preview-window(down)" ]
  lay resize 160 50
  [ "$output" = "change-preview-window(right,60%)" ]
}

@test "resize within the same entry prints nothing; crossing a breakpoint applies the new one" {
  start_session
  lay start 120 50
  lay resize 150 50
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  lay resize 200 50
  [ "$output" = "change-preview-window()" ]
  lay resize 60 50
  [ "$output" = "change-preview-window(hidden)" ]
}

@test "a preview hidden by hand stays hidden across breakpoints, in the new layout" {
  start_session
  lay start 200 70
  # hidden by hand: no preview columns
  lay resize 120 ""
  [ "$output" = "change-preview-window(down,50%,hidden)" ]
  lay resize 200 ""
  [ "$output" = "change-preview-window(hidden)" ]
  grep -q "layout resize 200 cols: 80:down,50% -> 180: (kept hidden)" "$LOG"
}

@test "a preview shown by hand where the entry hides it stays shown" {
  conf 'FZX_PREVIEW_LAYOUTS=("0:hidden" "70:hidden" "180:")'
  start_session
  lay start 60 ""
  [ "$output" = "change-preview-window(hidden)" ]
  # shown by hand, then a resize into another hiding entry: left alone
  lay resize 75 40
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  # hidden again once an entry that shows it came between
  lay resize 200 40
  [ "$output" = "change-preview-window()" ]
  lay resize 60 90
  [ "$output" = "change-preview-window(hidden)" ]
}

@test "below the smallest breakpoint nothing applies" {
  conf 'FZX_PREVIEW_LAYOUTS=("100:down")'
  start_session
  lay start 80 50
  [ -z "$output" ]
  [ ! -f "$FZX_RUNTIME_DIR/sessions/$SID/state/layout" ]
}

@test "become() keeps a hand-hidden preview: nav saves it, start applies it" {
  start_session
  lay start 120 50
  FZX_SESSION="$SID" FZF_COLUMNS=120 FZF_PREVIEW_COLUMNS="" run "$FZX" _cb nav resume
  [[ "$output" == become:* ]]
  [ "$(state preview_hidden)" = 1 ]
  lay start 120 ""
  [ "$output" = "change-preview-window(down,50%,hidden)" ]
  # shown again before the next become(): the flag goes
  FZX_SESSION="$SID" FZF_COLUMNS=120 FZF_PREVIEW_COLUMNS=60 run "$FZX" _cb nav resume
  [ ! -f "$FZX_RUNTIME_DIR/sessions/$SID/state/preview_hidden" ]
  lay start 120 60
  [ "$output" = "change-preview-window(down,50%)" ]
}

@test "the menu keeps its start reload and refresh with layouts and tracing on" {
  FZX_TRACE=start run "$FZX"
  [ "$(fzf_binds start | head -1)" = "start:reload:$FZX _cb load" ]
  fzf_binds start | grep -qxF "start:+transform:$FZX _cb layout start"
  fzf_binds start | grep -qxF "start:+bg-transform:$FZX _cb trace start"
}

# fit <preview lines> <matches> [preview columns] [event]: a 40-line, 100-column window
fit() {
  FZX_SESSION="$SID" FZF_COLUMNS=100 FZF_LINES=40 FZF_PREVIEW_LINES="$1" FZF_MATCH_COUNT="$2" \
    FZF_PREVIEW_COLUMNS="${3-96}" run "$FZX" _cb layout "${4:-fit}"
}

@test "fit: bound only with a ~ entry" {
  run "$FZX" -m counter
  [ -z "$(fzf_binds result)" ]
  conf 'FZX_PREVIEW_LAYOUTS=("0:down,50%~" "120:")'
  run "$FZX" -m counter
  [ "$(fzf_binds result)" = "result:+bg-transform:$FZX _cb layout fit" ]
}

@test "fit: the preview takes what the list leaves, between its own size and a few rows for the list" {
  conf 'FZX_PREVIEW_LAYOUTS=("0:down,50%,border-top~")' 'FZX_PREVIEW_FIT_ROWS=8'
  start_session
  # the ~ is fzx's own: fzf gets the spec without it
  lay start 100 96
  [ "$output" = "change-preview-window(down,50%,border-top)" ]
  fit 19 5
  [ "$output" = "change-preview-window(down,27,border-top)" ]
  # that height already (its border is one row of it)
  fit 26 5
  [ -z "$output" ]
  # no matches: the list keeps three rows
  fit 19 0
  [ "$output" = "change-preview-window(down,29,border-top)" ]
  # a full list: the spec's own size again, once
  fit 26 500
  [ "$output" = "change-preview-window(down,50%,border-top)" ]
  fit 19 500
  [ -z "$output" ]
  # a resize within the entry fits again
  fit 19 5 96 resize
  [ "$output" = "change-preview-window(down,27,border-top)" ]
}

@test "fit: not hidden, not beside the list, not with items over several lines, not a spec without ~" {
  conf 'FZX_PREVIEW_LAYOUTS=("0:down,50%~" "120:down,50%")'
  start_session
  fit "" 5 ""
  [ -z "$output" ]
  fit 38 5 45
  [ -z "$output" ]
  printf 1 > "$FZX_RUNTIME_DIR/sessions/$SID/meta/read0"
  fit 19 5
  [ -z "$output" ]
  printf 0 > "$FZX_RUNTIME_DIR/sessions/$SID/meta/read0"
  FZX_SESSION="$SID" FZF_COLUMNS=150 FZF_LINES=40 FZF_PREVIEW_LINES=19 FZF_MATCH_COUNT=2 FZF_PREVIEW_COLUMNS=146 run "$FZX" _cb layout fit
  [ -z "$output" ]
}

@test "wrap: how the preview starts reads fzfrc (FZF_DEFAULT_OPTS_FILE, quoted values too), then FZF_DEFAULT_OPTS" {
  conf 'FZX_PREVIEW_LAYOUTS=("80:down,50%")'
  printf '%s\n' '# --preview-window=nowrap' '--preview-window="wrap,hidden,border-left"' > "$BATS_TEST_TMPDIR/fzfrc"
  FZF_DEFAULT_OPTS_FILE="$BATS_TEST_TMPDIR/fzfrc" start_session
  [ "$(< "$FZX_RUNTIME_DIR/sessions/$SID/meta/preview_wrap")" = 1 ]
  rm -rf "$FZX_RUNTIME_DIR/sessions"
  FZF_DEFAULT_OPTS_FILE="$BATS_TEST_TMPDIR/fzfrc" FZF_DEFAULT_OPTS="--preview-window=nowrap" start_session
  [ "$(< "$FZX_RUNTIME_DIR/sessions/$SID/meta/preview_wrap")" = 0 ]
}

@test "wrap: a preview wrapped by its key stays wrapped in a new layout and a new height" {
  conf 'FZX_PREVIEW_LAYOUTS=("80:down,50%~" "150:right,60%")'
  start_session
  touch "$FZX_RUNTIME_DIR/sessions/$SID/state/preview_wrap"
  fit 19 5
  [[ "$output" == "change-preview-window(down,"*",wrap)" ]]
  lay start 100 50
  lay resize 160 50
  [ "$output" = "change-preview-window(right,60%,wrap)" ]
  # a launch starts over
  "$FZX" --resume="$SID"
  [ ! -e "$FZX_RUNTIME_DIR/sessions/$SID/state/preview_wrap" ]
}

@test "fit: a resize into a ~ entry fits at once" {
  conf 'FZX_PREVIEW_LAYOUTS=("80:down,50%~" "150:right,60%")'
  start_session
  lay start 160 50
  FZF_LINES=40 FZF_MATCH_COUNT=5 lay resize 100 96
  [[ "$output" =~ ^change-preview-window\(down,([0-9]+)\)$ ]]
  [ "${BASH_REMATCH[1]}" -gt 20 ]
}
