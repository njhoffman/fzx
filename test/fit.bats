#!/usr/bin/env bats
# fit: popups sized to their rows (lib/fit.sh): the measurement, the geometry, the placement and its cycle

load test_helper

COUNTER_DIR="$(readlink -f "$BATS_TEST_DIRNAME/fixtures/modules/counter")"

setup() {
  setup_fzx
  stub_fzf
  mkdir -p "$FZX_CONFIG_DIR" "$BATS_TEST_TMPDIR/bin"
  # tmux: the window is 200x50 ($STUB_TMUX_SIZE "W H" for another); calls go to tmux.calls
  cat > "$BATS_TEST_TMPDIR/bin/tmux" << 'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$BATS_TEST_TMPDIR/tmux.calls"
case "$1" in
  display-message) echo "${STUB_TMUX_SIZE:-200 50}" ;;
  list-commands) echo "new-pane (newp) [-AbCDdEfhIkKLMOPvWZ]" ;;
esac
exit 0
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/tmux"
  export TMUX=fake
}

# in_session: this test's shell attached to a new counter session, fit's libraries loaded
in_session() {
  load_libs log session fit
  fzx::session_create counter "$COUNTER_DIR"
}

kept() {
  "$FZX" --keep -m counter "$@"
  SID="$(basename "$(session_dirs)")"
  DIR="$FZX_RUNTIME_DIR/sessions/$SID"
}

# wait_for_file FILE: until it exists, 5s at most
wait_for_file() {
  local i
  for ((i = 0; i < 500; i++)); do
    [[ -s "$1" ]] && return 0
    sleep 0.05
  done
  return 1
}

# fit_tee: fzx::_cb_fit_tee outside bats' errexit (its lookups fail on purpose where a file is missing)
fit_tee() {
  (
    set +eE
    trap - ERR
    fzx::_cb_fit_tee
  )
}

popup_arg() {
  local a
  read_fzf_args
  for a in "${FZF_ARGS[@]}"; do
    [[ "$a" == --popup=* ]] && printf '%s' "${a#--popup=}"
  done
}

@test "measure: rows and the widest, colors left out; the --with-nth fields of tab-separated rows; --read0 items" {
  in_session
  run fzx::fit_measure <<< $'abc\n\e[1;31mhello world\e[0m\nxy'
  [ "$output" = "3 11" ]
  # only the shown fields count: ids before them do not widen the popup
  fzx::meta_set fit_fields 3
  run fzx::fit_measure <<< $'/a/very/long/path/that/is/hidden\tx\tshort\n/b\ty\tlonger one'
  [ "$output" = "2 10" ]
  fzx::meta_set fit_fields 2..
  run fzx::fit_measure <<< $'id\tab\tcd'
  [ "$output" = "1 5" ]
  # a row without tabs is shown whole
  run fzx::fit_measure <<< 'no tabs here'
  [ "$output" = "1 12" ]
  # wide characters count once
  fzx::meta_set fit_fields ""
  run fzx::fit_measure <<< 'héllo ☐ x'
  [ "$output" = "1 9" ]
  fzx::meta_set read0 1
  run fzx::fit_measure < <(printf 'one\nlonger line\0two\0')
  [ "$output" = "2 11" ]
  # only the first FZX_POPUP_FIT_SAMPLE rows: a stream is measured without waiting for its end
  fzx::meta_set read0 0
  run fzx::fit_measure < <(seq 1000)
  [ "$output" = "100 3" ]
  FZX_POPUP_FIT_SAMPLE=5 run fzx::fit_measure < <(seq 1000)
  [ "$output" = "5 1" ]
  run timeout 5 bash -c "source '$FZX_REPO/lib/core.sh'; fzx::require log session fit; FZX_SESSION_DIR='$FZX_SESSION_DIR'; { seq 100; sleep 30; } | fzx::fit_measure"
  [ "$output" = "100 3" ]
}

@test "geometry: the list's rows and width plus chrome, the minimum, the window" {
  in_session
  fzx::fit_geometry 10 40 200 50 g
  # 40 + 6 columns is under the minimum width; 10 + 8 rows over the minimum height
  [ "$g" = center,60,18 ]
  fzx::fit_geometry 3 100 200 50 g
  [ "$g" = center,106,12 ]
  # never larger than the window, even under the minimum
  fzx::fit_geometry 300 300 200 50 g
  [ "$g" = center,200,50 ]
  fzx::fit_geometry 3 10 50 10 g
  [ "$g" = center,50,10 ]
  FZX_POPUP_FIT_COLS=2 FZX_PREVIEW_FIT_ROWS=4 fzx::fit_geometry 30 100 200 50 g
  [ "$g" = center,102,34 ]
  FZX_POPUP_MIN=(80 20)
  fzx::fit_geometry 3 10 200 50 g
  [ "$g" = center,80,20 ]
}

@test "geometry: a preview beside the list widens the popup by its share, one under it adds its rows" {
  in_session
  fzx::meta_set fit_preview right,40%
  fzx::fit_geometry 10 70 200 50 g
  # 76 columns of list are 60% of the popup
  [ "$g" = center,127,18 ]
  fzx::meta_set fit_preview left,30
  fzx::fit_geometry 10 70 200 50 g
  [ "$g" = center,108,18 ]
  fzx::meta_set fit_preview down,50%
  fzx::fit_geometry 10 70 200 50 g
  [ "$g" = center,76,36 ]
  fzx::meta_set fit_preview right,50%,hidden
  fzx::fit_geometry 10 70 200 50 g
  [ "$g" = center,76,18 ]
  # no --preview-window: fzf's right,50%
  fzx::meta_set fit_preview ""
  fzx::fit_geometry 10 70 200 50 g
  [ "$g" = center,152,18 ]
  # the layouts for the popup's width win: under 120 columns of fzf the preview goes below
  fzx::meta_set fit_preview right,40%
  fzx::meta_set preview_layouts $'0:down,50%,border-top\t120:'
  fzx::fit_geometry 10 40 200 50 g
  [ "$g" = center,60,36 ]
  # a list wide enough for the module's own (right,40%) at its width: widened for it
  fzx::fit_geometry 10 130 250 50 g
  [ "$g" = center,227,18 ]
}

@test "fit: no measurement yet opens at the plain popup's size, pending; the measured view after that" {
  TMUX_PANE=%3 kept --fit
  [ "$(< "$DIR/state/placement")" = fit ]
  [ "$(popup_arg)" = center,90%,85% ]
  [ "$(< "$DIR/meta/fit")" = 1 ]
  [ "$(< "$DIR/meta/fit_pending")" = 1 ]
  # the source runs: its rows are measured into the cache for the view, as they come (beside the load)
  FZX_SESSION="$SID" run "$FZX" _cb load
  [ "$status" -eq 0 ]
  wait_for_file "$FZX_CACHE_DIR/fit/counter/one"
  [ "$(< "$FZX_CACHE_DIR/fit/counter/one")" = "2 12" ]
  [ "$(< "$DIR/meta/fit_pending")" = 0 ]
  # the next launch has it: the session's data, measured (the counter's preview goes under its list at this width)
  FZX_SESSION="$SID" run "$FZX" --resume "$SID"
  [ "$(popup_arg)" = center,60,20 ]
  [ "$(< "$DIR/meta/fit_pending")" = 0 ]
  # a new tree of the same view starts from the cache
  rm -rf "$FZX_RUNTIME_DIR/sessions"
  printf '30 150\n' > "$FZX_CACHE_DIR/fit/counter/one"
  run "$FZX" -m counter --fit
  [ "$(popup_arg)" = center,200,38 ]
}

@test "fit: the source's rows are measured when they pause, at FZX_POPUP_FIT_SAMPLE, or at the end, not the stream's end" {
  in_session
  load_libs callback
  export FZX_MODULE=counter FZX_MODE=one
  local f="$FZX_CACHE_DIR/fit/counter/one" t0 most
  # three rows, then nothing for a while: measured once they pause
  t0="$EPOCHSECONDS"
  # (the stream ends only when told to: a measurement at its end would never come)
  { printf 'a\nbbbb\ncc\n'; for _ in {1..300}; do [[ -e "$BATS_TEST_TMPDIR/end" ]] && break; sleep 0.1; done; } | fit_tee &
  wait_for_file "$f"
  time_limit most 3 25
  (( EPOCHSECONDS - t0 < most ))
  : > "$BATS_TEST_TMPDIR/end"
  [ "$(< "$f")" = "3 4" ]
  rm "$f"
  # a long list: its first rows
  seq 5000 | FZX_POPUP_FIT_SAMPLE=10 fit_tee
  [ "$(< "$f")" = "10 2" ]
  rm "$f"
  # a list that ends
  printf 'x\nyy\n' | fit_tee
  [ "$(< "$f")" = "2 2" ]
  wait
}

@test "fit: a measurement without a pending launch is cached but does not relayout" {
  in_session
  export FZX_MODULE=counter FZX_MODE=one
  fzx::meta_set fit 1
  fzx::meta_set fit_pending 0
  : > "$FZX_SESSION_DIR/fzf.sock"
  run fzx::fit_measured "4 20"
  [ "$(< "$FZX_CACHE_DIR/fit/counter/one")" = "4 20" ]
  ! grep -q 'fit: measured' "$LOG"
  # garbage is ignored
  run fzx::fit_measured "x"
  [ "$(< "$FZX_CACHE_DIR/fit/counter/one")" = "4 20" ]
}

@test "relayout: a fit popup restarts at the size its rows call for" {
  TMUX_PANE=%3 kept --fit
  FZX_SESSION="$SID" "$FZX" _cb load > /dev/null
  wait_for_file "$FZX_CACHE_DIR/fit/counter/one"
  FZX_SESSION="$SID" run "$FZX" _cb nav relayout
  [ "$output" = "become:$FZX --resume $SID" ]
  grep -q 'nav relayout: popup center,90%,85% 200x50 -> center,60,20 200x50' "$LOG"
  # once there, nothing
  FZX_SESSION="$SID" "$FZX" --resume "$SID"
  FZX_SESSION="$SID" run "$FZX" _cb nav relayout
  [ -z "$output" ]
}

@test "FZX_POPUP_FIT=1: a plain popup fits; fit leaves the cycle; other placements are not measured" {
  mkdir -p "$FZX_CONFIG_DIR/modules/counter"
  echo 'FZX_POPUP_FIT=1' > "$FZX_CONFIG_DIR/modules/counter/config.sh"
  printf '2 12\n' > "$BATS_TEST_TMPDIR/fit"
  mkdir -p "$FZX_CACHE_DIR/fit/counter" && cp "$BATS_TEST_TMPDIR/fit" "$FZX_CACHE_DIR/fit/counter/one"
  run "$FZX" -m counter --popup
  [ "$(popup_arg)" = center,60,20 ]
  run "$FZX" -m counter --popup=top,30%
  [ "$(popup_arg)" = top,30% ]
  kept --popup
  echo 'FZX_PLACEMENTS=(inline popup fit)' >> "$FZX_CONFIG_DIR/config.sh"
  FZX_SESSION="$SID" run "$FZX" _cb nav placement next
  [ ! -f "$DIR/state/placement" ]
  # inline: nothing measured
  [ "$(< "$DIR/meta/fit")" = 1 ]
  FZX_SESSION="$SID" "$FZX" --resume "$SID"
  [ "$(< "$DIR/meta/fit")" = 0 ]
}

@test "the cycle and popup-toggle: fit is a popup; outside tmux and Zellij it cannot run" {
  echo 'FZX_PLACEMENTS=(inline popup fit)' > "$FZX_CONFIG_DIR/config.sh"
  kept
  FZX_SESSION="$SID" run "$FZX" _cb nav placement next
  [ "$(< "$DIR/state/placement")" = popup ]
  FZX_SESSION="$SID" run "$FZX" _cb nav placement next
  [ "$output" = "become:$FZX --resume $SID" ]
  [ "$(< "$DIR/state/placement")" = fit ]
  # from fit, popup-toggle goes inline
  FZX_SESSION="$SID" run "$FZX" _cb nav placement popup-toggle
  [ ! -f "$DIR/state/placement" ]
  # fit the first popup entry: the toggle goes there
  echo 'FZX_PLACEMENTS=(inline fit popup)' > "$FZX_CONFIG_DIR/config.sh"
  FZX_SESSION="$SID" run "$FZX" _cb nav placement popup-toggle
  [ "$(< "$DIR/state/placement")" = fit ]
  rm "$DIR/state/placement"
  TMUX="" FZX_SESSION="$SID" run "$FZX" _cb nav placement fit
  [ "$output" = bell ]
}

@test "--fit: the flag, its completion and the help" {
  run "$FZX" --help
  [[ "$output" == *"--fit"* ]]
  run "$FZX" completion zsh
  [[ "$output" == *"--fit[Start in a popup sized to its rows"* ]]
  run "$FZX" -m counter --fit --dry-run
  [[ "$output" == *"--popup=center,90%,85%"* ]]
}
