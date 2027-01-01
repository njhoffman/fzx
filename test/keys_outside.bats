#!/usr/bin/env bats
# keys taken before fzf sees them (lib/keys_outside.sh): tmux's root table, i3's config, alacritty's bindings,
# and how the keys page (fzx keys) shows them

load test_helper

FIX="$BATS_TEST_DIRNAME/fixtures/keys_outside"

setup() {
  setup_fzx
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  # tmux list-keys -T root prints the fixture's table
  printf '#!/bin/sh\n[ "$1" = list-keys ] && cat %q\n' "$FIX/tmux-root.txt" > "$BATS_TEST_TMPDIR/bin/tmux"
  chmod +x "$BATS_TEST_TMPDIR/bin/tmux"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  export FZX_REPO FZX_KEYS_I3_CONFIG="$FIX/i3/config" FZX_KEYS_ALACRITTY_CONFIG="$FIX/alacritty/alacritty.toml"
}

# outside SOURCES: fzx::outside_keys's rows for those sources, "key|source|state|what"
outside() {
  FZX_KEYS_OUTSIDE="$1" FZX_ROOT="$FZX_REPO" bash -c 'source "$FZX_ROOT/lib/core.sh"; fzx::require log keys keys_outside; fzx::outside_keys' |
    tr '\t' '|'
}

# the keys page without colors, wide enough that no row is cut
page() {
  FZF_PREVIEW_COLUMNS=160 "$FZX" keys "$@" | sed 's/\x1b\[[0-9;:]*m//g'
}

@test "tmux: taken, passed on in some cases (send-keys of the key itself in a branch), remapped; mouse keys and copy-mode commands left out" {
  run env TMUX=x bash -c "$(declare -f outside); outside tmux"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "alt-C|tmux|taken|new-window" ]
  # the fzf branch passes M-o on; what it does otherwise: the command and its script
  [ "${lines[1]}" = "alt-o|tmux|passes|display-popup fzx-popup.sh" ]
  # if-shell's branches given as strings are walked too
  [ "${lines[2]}" = "alt-H|tmux|passes|resize-pane 5" ]
  # sending another key in one branch only: taken (fzf never gets ctrl-1)
  [ "${lines[3]}" = "ctrl-1|tmux|taken|select-window 1" ]
  [[ "$output" == *"ctrl-tab|tmux|taken|next-window"* && "$output" == *"ctrl-;|tmux|taken|next-window"* ]]
  [[ "$output" == *"alt-f12|tmux|taken|run-shell history-pager.sh"* && "$output" == *"ctrl-left|tmux|taken|previous-window"* ]]
  [[ "$output" == *"ctrl-shift-enter|tmux|taken|run-shell split.sh"* ]]
  # a bind that only sends another key is a remap; send-keys -X (a copy-mode command) is no key
  [[ "$output" == *"alt-x|tmux|remap|f5"* && "$output" == *"alt-z|tmux|taken|copy-mode"* ]]
  [[ "$output" != *Mouse* && "$output" != *mouse* ]]
}

@test "tmux: nothing outside tmux" {
  run bash -c "unset TMUX; $(declare -f outside); outside tmux"
  [ "$status" -eq 0 ] && [ -z "$output" ] || false
}

@test "i3: default-mode bindsym without super, \$vars, --release, continuations, includes; modes, bar, bindcode and media keys left out" {
  run bash -c "$(declare -f outside); outside i3"
  [ "$status" -eq 0 ]
  [ "$output" = "alt-f4|i3|taken|kill
ctrl-alt-left|i3|taken|exec i3_music.sh
ctrl-shift-up|i3|taken|exec i3_volume.sh
alt-Q|i3|taken|kill
ctrl-alt-[|i3|taken|exec music" ]
}

@test "alacritty: chars decoded into the key fzf gets; the same key, super's tmux sequences and ReceiveChar left out; actions taken, with a mode passed on" {
  run bash -c "$(declare -f outside); outside alacritty"
  [ "$status" -eq 0 ]
  # ESC + key, ESC + DEL, an uppercase CSI u code point, CSI u mods (8: ctrl, alt, shift), ESC + a control
  # character, ESC + an escaped quote, CSI ~, a super key typing f12, SS3 from an import
  [[ "$output" == *"ctrl-/|alacritty|remap|alt-/"* && "$output" == *"ctrl-bspace|alacritty|remap|alt-bs"* ]]
  [[ "$output" == *"ctrl-m|alacritty|remap|alt-M"* && "$output" == *"ctrl-shift-p|alacritty|remap|alt-P"* ]]
  [[ "$output" == *"ctrl-shift-j|alacritty|remap|ctrl-alt-shift-j"* && "$output" == *"ctrl-shift-h|alacritty|remap|ctrl-alt-h"* ]]
  [[ "$output" == *'ctrl-"|alacritty|remap|alt-"'* && "$output" == *"shift-bspace|alacritty|remap|del"* ]]
  [[ "$output" == *"super-p|alacritty|remap|f12"* && "$output" == *"alt-f2|alacritty|remap|f2"* ]]
  [[ "$output" == *"ctrl-0|alacritty|taken|ResetFontSize"* && "$output" == *"ctrl-=|alacritty|taken|IncreaseFontSize"* ]]
  [[ "$output" == *"ctrl-b|alacritty|passes|ScrollPageUp (mode ~Alt)"* ]]
  # a tmux prefix sequence from a key fzf could get: taken
  [[ "$output" == *"ctrl-alt-q|alacritty|taken|types a key sequence"* ]]
  # sent as itself (CSI u ctrl-i, ctrl-1; ctrl-[ as esc), super's prefix sequences: no row
  [[ "$output" != *"ctrl-i|"* && "$output" != *"ctrl-1|"* && "$output" != *"ctrl-[|"* && "$output" != *"super-x"* ]]
}

@test "sources: in FZX_KEYS_OUTSIDE's order, the first row of a key wins; unknown ones logged" {
  run env TMUX=x bash -c "$(declare -f outside); outside 'alacritty bogus tmux'"
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "ctrl-/|alacritty|"* ]]
  [[ "$output" == *"alt-C|tmux|"* ]]
  grep -q 'FZX_KEYS_OUTSIDE: unknown source bogus' "$LOG"
}

@test "page: a section of its own; always-taken keys leave the free keys, passed-on ones stay; a fzx key they take is marked" {
  export TMUX=x FZX_KEYS_OUTSIDE="tmux i3 alacritty"
  run page $'k:fzx\tctrl-tab\tnext screen' $'k:fzx\tctrl-0\treset'
  [ "$status" -eq 0 ]
  local out
  out="$(printf '%s\n' "$output" | awk '/^▌ tmux, i3, alacritty  keys taken before fzf sees them/ { on = 1; next } /^▌ / { on = 0 } on')"
  [[ "$out" == *"alt-C"*"tmux"*"new-window"* ]]
  [[ "$out" == *"alt-o"*"tmux"*"display-popup fzx-popup.sh  passed on in some cases"* ]]
  [[ "$out" == *"alt-f4"*"i3"*"kill"* && "$out" == *"ctrl-/"*"term"*"sends alt-/"* ]]
  # fzx's own: what keeps them from fzf
  [[ "$output" == *"ctrl-tab"*"next screen  taken by tmux: next-window"* ]]
  [[ "$output" == *"ctrl-0"*"reset  taken by alacritty: ResetFontSize"* ]]
  # fzf's default on a key the terminal types as another
  [[ "$output" == *"ctrl-/"*"fzf"*"toggle-wrap-word  alacritty sends alt-/"* ]]
  local free
  free="$(printf '%s\n' "$output" | awk '/^▌ free/ { on = 1; next } on')"
  [[ " $free " != *" alt-C "* && " $free " != *" alt-Q "* && " $free " != *" ctrl-alt-q "* && " $free " != *" ctrl-left "* ]]
  # passed on in some cases: still free
  [[ " $free " == *" alt-o "* ]]
}

@test "page: FZX_KEYS_REMAP_SHOW=target lists a remap by the key fzf gets; FZX_KEYS_OUTSIDE empty leaves the section out" {
  export FZX_KEYS_OUTSIDE=alacritty
  run page
  [[ "$output" == *"ctrl-/"*"term"*"sends alt-/"* ]]
  FZX_KEYS_REMAP_SHOW=target run page
  [[ "$output" == *"alt-/"*"term"*"typed with ctrl-/"* ]]
  FZX_KEYS_OUTSIDE="" run page
  [[ "$output" != *"keys taken before fzf"* && "$output" != *" term "* ]]
}

@test "grid: taken keys in their own color, named in the legend" {
  export TMUX=x FZX_KEYS_OUTSIDE=tmux
  run "$FZX" keys l:grid
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\e[1;38;5;214mtaken before fzf'* ]]
  [[ "$output" == *$'\e[1;38;5;214mC\e[0m'* ]]
  FZX_KEYS_OUTSIDE="" run "$FZX" keys l:grid
  [[ "$output" != *"taken before fzf"* ]]
}

@test "conflicts: the keys of fzx and its modules something takes first, fzx's own once; none: 0" {
  export TMUX=x FZX_KEYS_OUTSIDE="tmux"
  run "$FZX" keys --conflicts
  [ "$status" -eq 1 ]
  [[ "$output" == *"alt-o "*"fzx "*"(tmux: "*", not always)"* ]]
  [[ "$output" == *"alt-C "*"files "*"copy  (tmux: new-window)"* ]]
  [ "$(grep -c 'copy-line' <<< "$output")" -le 1 ]
  FZX_KEYS_OUTSIDE="" run "$FZX" keys --conflicts
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "i3: a variable whose name starts another's does not cut into it; one made of another" {
  export FZX_KEYS_I3_CONFIG="$BATS_TEST_TMPDIR/i3"
  # many short ones, so that any order of awk's array has one of them before $mod
  printf '%s\n' 'set $m kill' 'set $mo Mod4' 'set $mod Mod1' 'set $mods $mod+Control' 'set $modsx F9' \
    'bindsym $mod+a exec $m' 'bindsym $mods+b $m' 'bindsym $modsx exec costs$5' > "$FZX_KEYS_I3_CONFIG"
  run bash -c "$(declare -f outside); outside i3"
  [ "$output" = 'alt-a|i3|taken|exec kill
ctrl-alt-b|i3|taken|kill
f9|i3|taken|exec costs$5' ]
}

@test "alacritty: literal strings, in single quotes, in both forms and in the imports" {
  mkdir -p "$BATS_TEST_TMPDIR/al"
  export FZX_KEYS_ALACRITTY_CONFIG="$BATS_TEST_TMPDIR/al/a.toml"
  cat > "$FZX_KEYS_ALACRITTY_CONFIG" << 'EOF'
[general]
import = ['b.toml']
[keyboard]
bindings = [
  { key = 'N', mods = 'Control', action = 'SpawnNewInstance' }, # a window
  { key = '#', mods = 'Alt', action = "Paste" },
  { key = 'X', mods = "Control", chars = '\' },
  { key = "Y", mods = 'Control', chars = "\u001by" },
]
EOF
  printf "[[keyboard.bindings]]\nkey = 'F3'\nmods = 'Shift'\naction = 'Copy'\n" > "$BATS_TEST_TMPDIR/al/b.toml"
  run bash -c "$(declare -f outside); outside alacritty"
  [ "$output" = 'ctrl-n|alacritty|taken|SpawnNewInstance
alt-#|alacritty|taken|Paste
ctrl-x|alacritty|remap|\
ctrl-y|alacritty|remap|alt-y
shift-f3|alacritty|taken|Copy' ]
}
