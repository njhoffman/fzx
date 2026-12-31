#!/usr/bin/env bats
# colors:term: the terminal's color settings, read from it and from its config files, and changed there

load test_helper

COLORS="$(readlink -f "$BATS_TEST_DIRNAME/../modules/colors")"

setup() {
  setup_fzx
  A="$BATS_TEST_TMPDIR/term"
  mkdir -p "$A/themes"
  cat > "$A/alacritty.toml" << 'T'
[general]
import = [ # "commented.toml"
  "themes/a.toml",
  'themes/b.toml',
]
[font]
size = 9.0
[colors.primary]
background = "#010203" # mine
T
  cat > "$A/themes/a.toml" << 'T'
[colors.primary]
background = "#ffffff"
foreground = '0xAABBCC'
[colors.normal]
red = "#110000"
[colors.bright]
white = "#eeeeee"
[[colors.indexed_colors]]
index = 17
color = "#171717"
[[colors.indexed_colors]]
color = "#161616"
index = 16
[colors.cursor]
cursor = "CellForeground"
T
  printf '[colors.normal]\nred = "#220000"\n[colors.selection]\ntext = "#333333"\n' > "$A/themes/b.toml"
  cat > "$A/kitty.conf" << 'T'
# foreground #999999
foreground #abc
color1 #010101
include sub/more.conf
  color9   #f2201f
cursor_text_color background
T
  mkdir -p "$A/sub"
  printf 'color1 #020202\nselection_foreground #030303' > "$A/sub/more.conf"
  export FZX_COLORS_TERM_CONFIG="alacritty:$A/alacritty.toml"
  export FZX_SESSIONS_DIR="$BATS_TEST_TMPDIR/s" FZX_SESSION_DIR="$BATS_TEST_TMPDIR/s/one"
  mkdir -p "$FZX_SESSION_DIR/state" "$FZX_SESSION_DIR/meta"
  printf term > "$FZX_SESSION_DIR/state/mode"
}

src() { FZX_MODE="${1:-term}" "$COLORS/source.sh" "${@:2}" | sed 's/\x1b\[[0-9;:]*m//g'; }
conf() { load_libs log config session; source "$COLORS/source.sh" || :; colors::term_config "$@" | sed "s#$A/##"; }

@test "term: alacritty's colors: imports first, the file's own win, comments and named values skipped" {
  run conf alacritty "$A/alacritty.toml"
  [ "$(sort <<< "$output")" = "$(printf '%s\n' $'16\t#161616\tthemes/a.toml\t12' $'17\t#171717\tthemes/a.toml\t10' \
    $'1\t#220000\tthemes/b.toml\t2' $'15\t#eeeeee\tthemes/a.toml\t7' $'background\t#010203\talacritty.toml\t9' \
    $'foreground\t#aabbcc\tthemes/a.toml\t3' $'selection_text\t#333333\tthemes/b.toml\t4' | sort)" ]
}

@test "term: kitty's colors: short hex, an include where it stands, a last line without a newline" {
  run conf kitty "$A/kitty.conf"
  [ "$(sort <<< "$output")" = "$(printf '%s\n' $'1\t#020202\tsub/more.conf\t1' $'9\t#f2201f\tkitty.conf\t5' \
    $'foreground\t#aabbcc\tkitty.conf\t2' $'selection_text\t#030303\tsub/more.conf\t2' | sort)" ]
}

@test "term: the list: names, values and where they are set; the terminal's answer wins, the config's beside it" {
  FZX_SORT_HEADER=1 FZX_SORT=order run src
  [[ "${lines[0]}" == $'\t'*NAME*VALUE*FROM ]]
  [ "${#lines[@]}" -eq 8 ]
  [[ "${lines[1]}" == "term:foreground"$'\t'*" foreground "*"#aabbcc  "*"themes/a.toml:3"$'\t#aabbcc\t38;2;170;187;204\t'"$A/themes/a.toml"$'\t3\t#aabbcc' ]]
  [[ "${lines[4]}" == "term:1"$'\t'*" 1 red "*"#220000"* ]]
  [[ "${lines[5]}" == "term:15"$'\t'*"15 bright white "* ]]
  printf '1\t#abcdef\n2\t#00ff00\n' > "$FZX_SESSION_DIR/state/term_live"
  run src
  [[ "$output" == *" 1 red "*"#abcdef  "*"themes/b.toml:2  (#220000 there)"* ]]
  # one the config does not set
  [[ "$output" == *"term:2"$'\t'*" 2 green "*"#00ff00"* ]]
  FZX_COLORS_TERM_CONFIG=none: run src
  [ "${#lines[@]}" -eq 2 ]
  rm "$FZX_SESSION_DIR/state/term_live"
  FZX_COLORS_TERM_CONFIG=none: run src
  [[ "$output" == *"no colors to show"* ]]
}

@test "term: sorted by name a color's bright twin is beside it, extra palette entries last; from: by file and line; hue" {
  FZX_SORT=name run src
  [ "$(cut -f1 <<< "$output" | paste -sd' ')" = "term:background term:foreground term:1 term:selection_text term:15 term:16 term:17" ]
  FZX_SORT=from run src
  [ "$(cut -f1 <<< "$output" | paste -sd' ')" = "term:background term:foreground term:15 term:17 term:16 term:1 term:selection_text" ]
  FZX_SORT_HEADER=1 FZX_SORT=hue run src
  [[ "${lines[0]}" == *VALUE* ]]
  [[ "${lines[1]}" == term:1$'\t'* ]]
  [[ "${lines[7]}" == term:15$'\t'* ]]
}

@test "term: a new value goes over the old one in its file, and nothing else changes; alt-x puts it back" {
  load_libs log config session
  source "$COLORS/actions.sh" || :
  local err before
  ln -s "$A/themes/b.toml" "$BATS_TEST_TMPDIR/link"
  before="$(cat "$A/themes/a.toml" "$A/themes/b.toml" "$A/alacritty.toml")"
  colors::term_set 1 '#445566' err
  [ "$(cat "$A/themes/b.toml")" = $'[colors.normal]\nred = "#445566"\n[colors.selection]\ntext = "#333333"' ]
  colors::term_set 1 '#778899' err
  # its comment stays, and the way it was written
  colors::term_set background '#0a0b0c' err
  grep -qx 'background = "#0a0b0c" # mine' "$A/alacritty.toml"
  colors::term_set foreground '#0a0b0c' err
  grep -qx "foreground = '0x0a0b0c'" "$A/themes/a.toml"
  [ "$(cat "$FZX_SESSION_DIR/state/term_wait")" = $'foreground\t#0a0b0c' ]
  run src
  [[ "$output" == *"term:1"$'\t●'*"#778899"* ]]
  # the value before the first of the edits
  FZX_MODE=term colors::action reset term:1 term:background term:foreground
  [ "$(cat "$A/themes/a.toml" "$A/themes/b.toml" "$A/alacritty.toml")" = "${before/0xAABBCC/0xaabbcc}" ]
  run src
  [[ "$output" != *●* ]]
  FZX_MODE=term run colors::action reset term:1
  [ "$status" -eq 1 ]
}

@test "term: a color set nowhere is added beside its like, and alt-x takes it out" {
  load_libs log config session
  source "$COLORS/actions.sh" || :
  local err
  colors::term_set 4 '#000044' err
  [ "$(sed -n 1,3p "$A/themes/b.toml")" = $'[colors.normal]\nblue = "#000044"\nred = "#220000"' ]
  colors::term_set dim_red '#440000' err
  [ "$(tail -n 2 "$A/alacritty.toml")" = $'[colors.dim]\nred = "#440000"' ] || [ "$(tail -n 2 "$A/themes/b.toml")" = $'[colors.dim]\nred = "#440000"' ]
  colors::term_reset term:4
  [ "$(sed -n 1,2p "$A/themes/b.toml")" = $'[colors.normal]\nred = "#220000"' ]
  FZX_COLORS_TERM_CONFIG="kitty:$A/kitty.conf"
  colors::term_set cursor_text '#123456' err
  [ "$(tail -n 1 "$A/sub/more.conf")" = 'cursor_text_color #123456' ] || [ "$(tail -n 1 "$A/kitty.conf")" = 'cursor_text_color #123456' ]
  colors::term_set 1 '#121212' err
  grep -qx 'color1 #121212' "$A/sub/more.conf"
}

@test "term: a tmux with a palette of its own gets the new color, any other tmux is left alone" {
  load_libs log config session
  source "$COLORS/actions.sh" || :
  local err
  printf '#!/bin/sh\ncase "$1 $3" in "show-options pane-colours[1]") echo "#220000" ;; set-option*) echo "$*" >> "%s/tmux" ;; esac\n' \
    "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/norender/tmux"
  chmod +x "$BATS_TEST_TMPDIR/norender/tmux"
  export TMUX=/nowhere,1,0
  colors::term_set 1 '#445566' err
  colors::term_set 15 '#445566' err
  colors::term_set background '#445566' err
  colors::term_set 1 - err
  [ "$(cat "$BATS_TEST_TMPDIR/tmux")" = $'set-option -gw pane-colours[1] #445566\nset-option -gwu pane-colours[1]' ]
}

@test "term: what cannot be written says why, and the file stays" {
  load_libs log config session
  source "$COLORS/actions.sh" || :
  local err
  printf '[colors.normal]\nred = "#220000"\n[colors]\ncursor.text = "#000000"\n' > "$A/inline.toml"
  FZX_COLORS_TERM_CONFIG="alacritty:$A/inline.toml"
  ! colors::term_set cursor '#111111' err
  [[ "$err" == *"inline or dotted"* ]]
  [ "$(wc -l < "$A/inline.toml")" -eq 4 ]
  FZX_COLORS_TERM_CONFIG=none:
  ! colors::term_set 1 '#111111' err
  [[ "$err" == *"no config file"* ]]
}

@test "term: the picker: a palette color, your own or a typed one as #rrggbb; no reset row" {
  load_libs log config session
  source "$COLORS/actions.sh" || :
  local v
  colors::pick_value term:1 '' 81 '' v && [ "$v" = '#5fd7ff' ] || false
  colors::pick_value term:1 '' '#AbCdEf' '' v && [ "$v" = '#abcdef' ] || false
  colors::pick_value term:1 '' '' '1,2,3' v && [ "$v" = '#010203' ] || false
  ! colors::pick_value term:1 '' '' 'nonsense' v
  run src pick --key term:1
  [[ "${lines[0]}" != "-"$'\t'* ]]
  run src pick --key fzf:fg
  [[ "${lines[0]}" == "-"$'\t'* ]]
}

@test "term: the terminal's answers, as xterm writes them, short ones and the last question's included" {
  # a terminal that answers three of the questions
  cat > "$BATS_TEST_TMPDIR/ask_pty.py" << 'P'
import os, pty, select, sys, time
pid, fd = pty.fork()
if pid == 0:
    os.execvp("bash", ["bash", "-c", sys.argv[1]])
out, answered, end = b"", False, time.time() + 30
while time.time() < end:
    if select.select([fd], [], [], 0.2)[0]:
        try:
            data = os.read(fd, 4096)
        except OSError:
            break
        out += data
        if b"\x1b[c" in out and not answered:
            answered = True
            os.write(fd, b"\x1b]10;rgb:1111/2222/3333\x1b\\\x1b]4;1;rgb:ab/CD/ef\x07\x1b]4;12;rgb:1/2/f\x07\x1b[?62;4c")
os.waitpid(pid, 0)
P
  python3 "$BATS_TEST_TMPDIR/ask_pty.py" "cd '$FZX_REPO'; source lib/core.sh; fzx::require log config; source modules/colors/source.sh; colors::term_ask > '$BATS_TEST_TMPDIR/ask'; stty -a > '$BATS_TEST_TMPDIR/stty'"
  [ "$(cat "$BATS_TEST_TMPDIR/ask")" = $'foreground\t#112233\n1\t#abcdef\n12\t#1122ff' ]
  # the terminal is as it was
  grep -q ' icanon' "$BATS_TEST_TMPDIR/stty" && grep -q ' echo ' "$BATS_TEST_TMPDIR/stty" || false
}

@test "term: preview: the name, the hex, the file and line, and the config's value when the terminal has another" {
  FZX_MODE=term run "$COLORS/preview.sh" term:12 '#abcdef' '38;2;171;205;239' "$HOME/x/a.toml" 24 '#111111'
  output="$(sed 's/\x1b\[[0-9;:]*m//g' <<< "$output")"
  [[ "$output" == *"name    12 bright blue"*"hex     #abcdef"*"set in  ~/x/a.toml, line 24"*"#111111 (the terminal now has another value)"* ]]
}

@test "term: edit opens the file at the line" {
  printf '#!/bin/sh\nprintf "%%s\\n" "$@" > "%s/ed"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/norender/myed"
  chmod +x "$BATS_TEST_TMPDIR/norender/myed"
  EDITOR=myed FZX_MODE=term "$COLORS/actions.sh" edit term:15
  [ "$(paste -sd' ' "$BATS_TEST_TMPDIR/ed")" = "+7 -- $A/themes/a.toml" ]
}
