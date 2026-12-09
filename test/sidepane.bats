#!/usr/bin/env bats
# lib/sidepane.sh: the pane a module opens beside fzx (sandbox, tests, colors): a split, or with
# FZX_SIDE_PANE=float a floating pane over the same side where tmux has new-pane

load test_helper

setup() {
  setup_fzx
  CALLS="$BATS_TEST_TMPDIR/calls"
  export CALLS
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  # tmux: new-pane is listed unless STUB_NO_NEW_PANE; the window is 200 cells wide
  cat > "$BATS_TEST_TMPDIR/bin/tmux" << 'STUB'
#!/usr/bin/env bash
case "$1" in
  # as tmux 3.4 answers for a command it does not know: nothing, successfully
  list-commands) [[ -n "${STUB_NO_NEW_PANE:-}" ]] || echo "new-pane (newp) [-AbCDdEfhIkKLMOPvWZ]" ;;
  display-message) echo 200 ;;
  *) echo "tmux $*" >> "$CALLS" ;;
esac
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/tmux"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  unset FZX_SIDE_PANE
  load_libs log sidepane
}

@test "split by default; the options and the command pass through" {
  fzx::side_pane %3 45% -d -c /tmp -- cmd arg
  [ "$(< "$CALLS")" = "tmux split-window -h -l 45% -t %3 -d -c /tmp -- cmd arg" ]
  : > "$CALLS"
  # no target: tmux's current pane
  fzx::side_pane "" 30 -- cmd
  [ "$(< "$CALLS")" = "tmux split-window -h -l 30 -- cmd" ]
}

@test "float: the same width at the window's right edge, full height, above a zoomed pane; cells too" {
  FZX_SIDE_PANE=float fzx::side_pane %3 45% -d -- cmd
  [ "$(< "$CALLS")" = "tmux new-pane -A -x 45% -y 100% -X 55% -Y 0 -t %3 -d -- cmd" ]
  : > "$CALLS"
  # in cells: from the window's width
  FZX_SIDE_PANE=float fzx::side_pane %3 80 -- cmd
  [ "$(< "$CALLS")" = "tmux new-pane -A -x 80 -y 100% -X 120 -Y 0 -t %3 -- cmd" ]
}

@test "float on a tmux without new-pane, or an unknown value: a split" {
  FZX_SIDE_PANE=float STUB_NO_NEW_PANE=1 fzx::side_pane %3 45% -- cmd
  [ "$(< "$CALLS")" = "tmux split-window -h -l 45% -t %3 -- cmd" ]
  : > "$CALLS"
  FZX_SIDE_PANE=floating fzx::side_pane %3 45% -- cmd
  [ "$(< "$CALLS")" = "tmux split-window -h -l 45% -t %3 -- cmd" ]
}
