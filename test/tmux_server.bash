#!/usr/bin/env bash
# the tmux modules' tests (tmux.bats, tmux-env.bats): a private server with an empty config, never the user's. TMUX_MOD, the
# module under test, is set by the file that loads this

setup() {
  setup_fzx
  load_libs # manifests run under the menu, with core (fzx::plural) loaded
  export FZF_DEFAULT_OPTS='' FZF_DEFAULT_OPTS_FILE=/dev/null
  export LSAN_OPTIONS=detect_leaks=0
  unset TMUX_PANE FZX_TMUX_PANE FZX_TOGGLES TMUX_PREFIX FZX_TMUX_SESSION_PREFIX
  export TMUX_MOD="$FZX_REPO/modules/$TMUX_MOD_NAME"
  TEST_TMUX_BIN="$(command -v tmux)"
  export TEST_TMUX_BIN
  export TEST_TMUX_SOCKET="$BATS_TEST_TMPDIR/tmux.sock"
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/tmux" <<'STUB'
#!/usr/bin/env bash
# run's replay: a fake attached client, and the key table switch and replayed key logged instead of sent
if [[ -n "${TEST_TMUX_CLIENT:-}" && "$1" == list-clients ]]; then
  printf '1 %s\n' "$TEST_TMUX_CLIENT"
  exit 0
fi
if [[ -n "${TEST_TMUX_KEYS_LOG:-}" && ( "$1" == switch-client || ( "$1" == send-keys && " $* " == *" -K "* ) ) ]]; then
  printf '%s\n' "$*" >> "$TEST_TMUX_KEYS_LOG"
  exit 0
fi
if [[ -n "${TEST_TMUX_SWITCH_LOG:-}" && ( "$1" == switch-client || "$1" == attach-session ) ]]; then
  printf '%s\n' "$@" > "$TEST_TMUX_SWITCH_LOG"
  exit 0
fi
exec "$TEST_TMUX_BIN" -S "$TEST_TMUX_SOCKET" "$@"
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/tmux"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  tmux -f /dev/null new-session -d -s first -x 150 -y 35 'bash --noprofile --norc'
  TMUX_PANE="$(tmux display-message -p -t first '#{pane_id}')"
  export TMUX_PANE
  export PANE="$TMUX_PANE"
  export SECOND
  SECOND="$(tmux new-session -d -s second -P -F '#{session_id}' 'sleep 600')"
  # the server's pid, for teardown (kill-server once left two running, 2026-11-12)
  TEST_TMUX_PIDS="$(tmux display-message -p '#{pid}')"
}

teardown() {
  local pid
  # a test may have started a server of its own on the socket since
  TEST_TMUX_PIDS+=" $(tmux display-message -p '#{pid}' 2> /dev/null)"
  tmux kill-server 2> /dev/null || :
  for pid in $TEST_TMUX_PIDS; do
    # only a tmux on this test's socket: a pid used again since is left alone
    [[ "$(tr '\0' ' ' < "/proc/$pid/cmdline" 2> /dev/null)" == *"$TEST_TMUX_SOCKET"* ]] && kill "$pid" 2> /dev/null
  done
  return 0
}

# servers an interrupted run left behind (teardown never ran): tmux on a bats test socket that is gone
setup_file() {
  local pid sock
  for pid in $(pgrep -u "$(id -u)" -f 'tmux -S /tmp/bats-run-[^ ]*/test/[0-9]+/tmux.sock' 2> /dev/null); do
    sock="$(tr '\0' '\n' < "/proc/$pid/cmdline" 2> /dev/null | sed -n '/^-S$/{n;p;q}')"
    [[ -n "$sock" && "$sock" == /tmp/bats-run-*/test/*/tmux.sock && ! -e "$sock" ]] && kill "$pid" 2> /dev/null
  done
  return 0
}

# src <mode> [args...]: its rows without colors; act <mode> <verb> [args...]: one of its actions
src() {
  FZX_MODE="$1" "$TMUX_MOD/source.sh" "${@:2}" > "$BATS_TEST_TMPDIR/src.out"
  local rc=$?
  sed 's/\x1b\[[0-9;:]*m//g' "$BATS_TEST_TMPDIR/src.out"
  return "$rc"
}
act() { FZX_MODE="$1" "$TMUX_MOD/actions.sh" "${@:2}"; }
