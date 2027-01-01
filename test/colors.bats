#!/usr/bin/env bats
# the colors module: palette with your own colors, fzx's colors, Claude Code's, preview and copy actions

load test_helper

COLORS="$(readlink -f "$BATS_TEST_DIRNAME/../modules/colors")"

setup() {
  setup_fzx
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  export FZX_COLORS_CUSTOM_FILE="$BATS_TEST_TMPDIR/colors.tsv"
  # a fake clipboard: wl-copy writes what it gets to $BATS_TEST_TMPDIR/clip
  printf '#!/usr/bin/env bash\ncat > "%s/clip"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/wl-copy"
  chmod +x "$BATS_TEST_TMPDIR/bin/wl-copy"
  export WAYLAND_DISPLAY=test PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

src() { FZX_MODE="$1" "$COLORS/source.sh" | sed 's/\x1b\[[0-9;:]*m//g'; }

@test "256: every color with its xterm name, hex and SGR in hidden fields" {
  run src 256
  # (the first row adds a color)
  [ "${#lines[@]}" -eq 257 ]
  [[ "${lines[82]}" == 81$'\t'*" 81 SteelBlue1"*"#5fd7ff (95,215,255)"$'\t#5fd7ff\t38;5;81' ]]
}

@test "fzx: fzx's colors, then each module's own keys; the user's values win" {
  run src fzx
  [[ "$(printf '%s\n' "${lines[@]}" | grep $'^dim\t')" == "dim"$'\t'"dim "*" fzx "*"38;5;244"$'\t\t38;5;244' ]]
  [[ "$output" == *"capture_visible"$'\t'*" capture "*"38;5;81"* ]]
  [ "$(printf '%s\n' "${lines[@]}" | grep -c $'^dim\t')" -eq 1 ]
  mkdir -p "$FZX_CONFIG_DIR"
  echo 'FZX_COLORS[dim]="38;5;240"' > "$FZX_CONFIG_DIR/config.sh"
  run src fzx
  [[ "$(printf '%s\n' "${lines[@]}" | grep $'^dim\t')" == *$'\t\t38;5;240' ]]
}

@test "preview: swatch from the foreground color, values per mode, no swatch without a foreground" {
  FZF_PREVIEW_COLUMNS=20 FZX_MODE=256 run "$COLORS/preview.sh" SteelBlue '#4682b4' '38;2;70;130;180'
  [[ "${lines[0]}" == $'\e[48;2;70;130;180m'"$(printf '%20s' '')"* ]]
  [[ "$output" == *"nearest"*" 67 (95,135,175)"* ]]
  FZX_MODE=256 run "$COLORS/preview.sh" 81 '#5fd7ff' '38;5;81'
  [[ "$output" == *"SteelBlue1"* && "$output" == *"hsl"*"(195,100,68)"* && "$output" == *'\e[48;5;81m'* ]]
  FZX_MODE=fzx run "$COLORS/preview.sh" bold '' '1'
  [[ "${lines[0]}" != *$'\e[48;'* && "$output" == *"FZX_COLORS[bold]"* ]]
}

@test "actions: hex, SGR and escape sequences to the clipboard, empty fields skipped" {
  "$COLORS/actions.sh" hex '#5fd7ff' '' '#ffffff'
  [ "$(cat "$BATS_TEST_TMPDIR/clip")" = $'#5fd7ff\n#ffffff' ]
  "$COLORS/actions.sh" sgr '38;5;81'
  [ "$(cat "$BATS_TEST_TMPDIR/clip")" = '38;5;81' ]
  "$COLORS/actions.sh" escape '38;5;81' '1;38;2;1;2;3'
  [ "$(cat "$BATS_TEST_TMPDIR/clip")" = $'\\e[38;5;81m\n\\e[1;38;2;1;2;3m' ]
  run "$COLORS/actions.sh" bogus x
  [ "$status" -eq 2 ]
  # rows without the field (presets): a failure that says so, the clipboard left alone
  run "$COLORS/actions.sh" sgr '' ''
  [ "$status" -eq 1 ]
  [[ "$output" == *"nothing to copy"* ]]
  [ "$(cat "$BATS_TEST_TMPDIR/clip")" = $'\\e[38;5;81m\n\\e[1;38;2;1;2;3m' ]
  # sgr and escape are offered where rows have SGR, not in presets
  ! grep -E '^action +(sgr|escape) ' "$COLORS/components.tsv" | grep -q presets
  grep -E '^action +(sgr|escape) ' "$COLORS/components.tsv" | grep -q '256, 16, term, fzx, fzf, claude, pick:'
}

@test "previews name no keys (they can be rebound; f1 lists them)" {
  run grep -nE "alt-[a-z]|ctrl-[a-z]" "$COLORS/preview.sh"
  [ -z "$output" ]
}

@test "under fzx: the preview gets the hidden fields, the copy actions theirs" {
  stub_fzf
  run "$FZX" -m colors
  [ "$status" -eq 0 ]
  [ "$(fzf_flag --preview)" = "$FZX _cb preview {s1} {3} {4} {5} {6} {7}" ]
  [[ "$(fzf_bind alt-h)" == *'_cb notify hex {+3}'* ]]
  [[ "$(fzf_bind alt-e)" == *'_cb notify escape {+4}'* ]]
}

@test "16: 30-37 and 90-97 with their names and attribute samples; no hex, the code as SGR" {
  run src 16
  [ "${#lines[@]}" -eq 16 ]
  [ "$(printf '%s\n' "${lines[@]}" | cut -f1 | tr '\n' ' ')" = "30 31 32 33 34 35 36 37 90 91 92 93 94 95 96 97 " ]
  [[ "${lines[1]}" == 31$'\t'"     31 red             normal bold   faint   invert"$'\t\t31' ]]
  [[ "${lines[9]}" == 91$'\t'*" 91 bright red "* ]]
  # the swatch is the background twin
  FZX_MODE=16 "$COLORS/source.sh" | grep -qF $'91\t\e[101m    \e[0m'
}

@test "preview: a 16 color's background swatch, index and attributes; true color under your own" {
  FZF_PREVIEW_COLUMNS=20 FZX_MODE=16 run "$COLORS/preview.sh" 91 '' 91
  [[ "${lines[0]}" == $'\e[101m'"$(printf '%20s' '')"* ]]
  [[ "$output" == *"91 (bright, 256-color index 9)"* ]]
  [[ "$output" == *$'\e[1;91mbold'*'\e[1;91m'* && "$output" == *'\e[101m'* ]]
  FZX_MODE=16 run "$COLORS/preview.sh" 32 '' 32
  [[ "$output" == *"32 (normal, 256-color index 2)"* ]]
  FZF_PREVIEW_COLUMNS=40 FZX_MODE=256 run "$COLORS/preview.sh" SteelBlue '#4682b4' '38;2;70;130;180'
  [[ "$output" == *"true color"*$'\e[48;2;255;0;0m \e[0m'* ]]
  # too narrow for a gradient: none
  FZF_PREVIEW_COLUMNS=12 FZX_MODE=256 run "$COLORS/preview.sh" SteelBlue '#4682b4' '38;2;70;130;180'
  [[ "$output" != *"true color"* ]]
}

@test "fzx: the table is cached, and built again when a layer is edited or added" {
  run src fzx
  [ "$status" -eq 0 ]
  local cache="$FZX_CACHE_DIR/colors/fzx_table.0" n="${#lines[@]}"
  [ -f "$cache" ]
  # unchanged layers: served from the cache, whatever it holds
  { head -1 "$cache"; printf 'cached_marker\t1\tfzx\n'; } > "$cache.new" && mv "$cache.new" "$cache"
  run src fzx
  [[ "$output" == *cached_marker* ]]
  # the user's config edited: built again
  mkdir -p "$FZX_CONFIG_DIR"
  printf 'FZX_COLORS[user_only_key]="1;31"\n' > "$FZX_CONFIG_DIR/config.sh"
  run src fzx
  [[ "$output" != *cached_marker* && "$output" == *user_only_key* ]]
  [ "${#lines[@]}" -eq $((n + 1)) ]
  # a module layer added
  mkdir -p "$FZX_CONFIG_DIR/modules/git"
  printf 'FZX_COLORS[git_user_key]="2"\n' > "$FZX_CONFIG_DIR/modules/git/config.sh"
  run src fzx
  [[ "$output" == *git_user_key*git* ]]
}

@test "menu: each entry's count" {
  load_libs log config
  fzx::config_load "$BATS_TEST_DIRNAME/../modules/colors" colors
  source "$BATS_TEST_DIRNAME/../modules/colors/manifest.sh"
  [ "$(untraced; colors::summary colors)" = "256 colors" ]
  [ "$(untraced; colors::summary colors:16)" = "16 colors, 8 and bright" ]
  [[ "$(untraced; colors::summary colors:fzx)" =~ ^[0-9]+\ colors$ ]]
  [ "$(untraced; colors::summary colors:fzf)" = "55 fzf keys and fzx colors, 0 saved" ]
}

@test "custom: the five typed forms, an optional name (else the next CustomColorN), out of range refused" {
  load_libs log config callback
  source "$COLORS/source.sh" || :
  export FZX_COLORS_CUSTOM_FILE="$BATS_TEST_TMPDIR/colors.tsv"
  printf '# mine\n#5FAF87\tsage\n00ffff\tCustomColor4\n' > "$FZX_COLORS_CUSTOM_FILE"
  local h n t
  for t in ':#00ffff|00ffff|CustomColor5' '00ffff aqua|00ffff|aqua' '(95,175,175)|5fafaf|CustomColor5' \
    '95,175,175 sea mist|5fafaf|sea mist' '95 175 175|5fafaf|CustomColor5' '( 95, 175, 175 ) x|5fafaf|x'; do
    colors::custom_parse "${t%%|*}" h n
    [ "$h|$n" = "${t#*|}" ] || { echo "${t%%|*}: [$h|$n]"; return 1; }
  done
  ! colors::custom_parse '256 1 1' h n || false
  ! colors::custom_parse 'sage' h n || false
  ! colors::custom_parse '#00fff' h n || false
}

@test "256: the add row first, then your own colors laid out as the palette; a typed color shows in the add row, which repeats the query" {
  export NO_COLOR=1
  run src 256
  [[ "${lines[0]}" == +$'\t'"         + add a color "*"#rrggbb, r,g,b or r g b, then a name  "$'\t\t' ]]
  printf '# mine\n#5FAF87\tsage\n' > "$FZX_COLORS_CUSTOM_FILE"
  run src 256
  [[ "${lines[0]}" == +$'\t'* && "${lines[1]}" == sage$'\t'"         - sage                 #5faf87 (95,175,135)"$'\t#5faf87\t38;2;95;175;135' ]]
  # the same columns as the palette's
  [[ "${lines[2]}" == 0$'\t'"         0 "* ]]
  [ "${#lines[@]}" -eq 258 ]
  FZF_QUERY='95 175 175 sage' run src 256
  [[ "${lines[0]}" == +$'\t'"         + sage "*"#5fafaf replace  95 175 175 sage"$'\t#5fafaf\t38;2;95;175;175' ]]
  FZF_QUERY='0,255,255' run src 256
  [[ "${lines[0]}" == +$'\t'"         + CustomColor1 "*"#00ffff add  0,255,255"* ]]
  # a filter is no color: the row stays, with it at its end
  FZF_QUERY='steel' run src 256
  [[ "${lines[0]}" == +$'\t'*"add a color"*" steel"$'\t\t' ]]
}

@test "256 under fzf: the add row stays first whatever is typed" {
  command -v fzf > /dev/null || skip "fzf not installed"
  local q
  for q in blue '95,175,175 x' 42 'dark sea'; do
    [ "$(FZF_QUERY="$q" FZX_MODE=256 "$COLORS/source.sh" | FZF_DEFAULT_OPTS="" FZF_DEFAULT_OPTS_FILE="" fzf --ansi --delimiter=$'\t' --with-nth=2 --tiebreak=index --filter="$q" | head -1 | cut -f1)" = + ] ||
      { echo "not first: $q"; return 1; }
  done
}

@test "custom: offered in pick by hex, the toggles' attributes on" {
  printf '#5faf87\tsage\n' > "$FZX_COLORS_CUSTOM_FILE"
  FZX_TOGGLES=bold run src pick
  [[ "${lines[1]}" == "#5faf87"$'\t'*$'\t#5faf87\t1;38;2;95;175;135' ]]
  load_libs log config callback
  source "$COLORS/actions.sh" || :
  local v
  colors::pick_value fzx:dim "38;5;244" "#5faf87" "" v
  [ "$v" = "38;2;95;175;135" ]
  colors::pick_value fzf:fg "" "#5faf87" "" v
  [ "$v" = "#5faf87" ]
}

@test "custom: save adds or replaces by name (the file made, with a comment), delete removes by name" {
  load_libs log config callback
  source "$COLORS/actions.sh" || :
  export FZX_COLORS_CUSTOM_FILE="$BATS_TEST_TMPDIR/sub/colors.tsv"
  colors::custom_save 00ffff aqua
  colors::custom_save 5faf87 sage
  colors::custom_save 112233 aqua
  [ "$(cat "$FZX_COLORS_CUSTOM_FILE")" = $'# fzx colors:256: your own colors, "#rrggbb<TAB>name" per line\n#5faf87\tsage\n#112233\taqua' ]
  FZX_MODE=256 colors::action reset aqua +
  [ "$(grep -v '^# ' "$FZX_COLORS_CUSTOM_FILE")" = $'#5faf87\tsage' ]
  run colors::custom_delete +
  [ "$status" -eq 1 ]
  # the palette is not yours to delete
  run colors::custom_delete 42
  [ "$status" -eq 1 ]
}

@test "custom: enter on the + row saves the query and clears it; on a saved color it accepts" {
  load_libs log config callback
  source "$COLORS/actions.sh" || :
  export FZX_COLORS_CUSTOM_FILE="$BATS_TEST_TMPDIR/colors.tsv"
  run colors::transform custom sage
  [ "$output" = accept ]
  FZF_QUERY=':#00ffff teal' run colors::transform custom +
  [[ "$output" == clear-query+*"saved #00ffff as teal"*reload*+first ]]
  [ "$(grep -v '^# ' "$FZX_COLORS_CUSTOM_FILE")" = $'#00ffff\tteal' ]
  FZF_QUERY='nope' run colors::transform custom +
  [[ "$output" == *"not a color: nope"* && "$output" != *clear-query* ]]
}

@test "preview: black and white text on the color, icons, and the opacity table over pure black and white" {
  run env NO_COLOR=1 FZF_PREVIEW_COLUMNS=80 FZX_MODE=256 "$COLORS/preview.sh" 81 '#5fd7ff' '38;5;81'
  [[ "$output" == *$'\e[48;5;81;38;2;0;0;0m The quick'* && "$output" == *$'\e[48;5;81;38;2;255;255;255m The quick'* ]]
  [[ "$output" == *$'\e[38;5;81m\U000F024B '* ]]
  local plain
  plain="$(sed 's/\x1b\[[0-9;]*m//g' <<< "$output")"
  [[ "$plain" == *"opacity  on black                  on white"* ]]
  [[ "$plain" == *"0.5       Sample  #306c80        Sample  #afebff"* ]]
  [[ "$plain" == *"0.1       Sample  #0a161a        Sample  #effbff"* ]]
  # narrow: the white half on its own line
  run env FZF_PREVIEW_COLUMNS=40 FZX_MODE=256 "$COLORS/preview.sh" 81 '#5fd7ff' '38;5;81'
  [[ "$(sed 's/\x1b\[[0-9;]*m//g' <<< "$output")" == *"0.5       Sample  #306c80   "$'\n'"            Sample  #afebff"* ]]
  # the 16: text on the color in the terminal's black and white, no opacity table (no RGB of their own)
  run env FZX_MODE=16 "$COLORS/preview.sh" 31 '' 31
  [[ "$output" == *$'\e[41;30m The quick'* && "$output" == *$'\e[41;97m The quick'* && "$output" != *opacity* ]]
  # fzx values: 38;5 from the palette
  run env FZX_MODE=fzx "$COLORS/preview.sh" dim '' '38;5;244'
  [[ "$(sed 's/\x1b\[[0-9;]*m//g' <<< "$output")" == *"0.5       Sample  #404040        Sample  #c0c0c0"* ]]
}

# a Claude Code settings directory with a custom theme
claude_dir() {
  export CLAUDE_CONFIG_DIR="$BATS_TEST_TMPDIR/claude"
  mkdir -p "$CLAUDE_CONFIG_DIR/themes"
  printf '{"name":"Mine","base":"light","overrides":{"promptBorder":"#c88ad0","success":"rgb(1, 2, 3)","error":"ansi:redBright","nope":"#fff"}}\n' \
    > "$CLAUDE_CONFIG_DIR/themes/mine.json"
  printf 'not json\n' > "$CLAUDE_CONFIG_DIR/themes/broken.json"
  # no Claude running
  printf '#!/bin/sh\ncat "%s/ps" 2> /dev/null\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/ps"
  chmod +x "$BATS_TEST_TMPDIR/bin/ps"
  unset TMUX TMUX_PANE
}

@test "claude: the tokens of the theme in use: the built-in one's, and what a custom one overrides" {
  claude_dir
  # nothing set: dark
  run src claude
  [ "$status" -eq 0 ]
  [[ "$output" == claude$'\t'*" claude "*"#d77757 "*" dark"$'\t#d77757\t38;2;215;119;87'* ]]
  # a value the installed release no longer has; one that is not known
  [[ "$output" == *$'\n'inactive$'\t'*"#999999 "*"dark  may have changed"* && "$output" == *$'\n'effortUltra$'\t'*"(not known)"* ]]
  printf '{"theme":"custom:mine"}\n' > "$CLAUDE_CONFIG_DIR/settings.json"
  run src claude
  [[ "$output" == *$'\n'promptBorder$'\t'*"#c88ad0 "*"mine  over light #999999"$'\t#c88ad0\t38;2;200;138;208'* ]]
  [[ "$output" == *$'\n'success$'\t'*"#010203 "*"mine  over light"* && "$output" == *$'\n'error$'\t'*"ansi:redBright "*"mine  over"*$'\t\t91\n'* ]]
  [[ "$output" == *$'\n'text$'\t'*"#000000 "*" light"$'\t'* ]]
  [[ "${lines[-1]}" == nope$'\t'*"#ffffff "*"mine  no color of Claude Code's"* ]]
}

@test "claude: a running Claude's theme before the settings'; the setting before both; a theme with no file is dark" {
  claude_dir
  load_libs log config
  source "$COLORS/source.sh" || :
  local h
  printf '{"theme":"light"}\n' > "$CLAUDE_CONFIG_DIR/settings.json"
  colors::claude_header h
  [[ "$h" == "theme: light  ("*"settings.json)" ]]
  printf 'pts/1 claude /color pink\npts/2 claude --settings {"theme":"custom:mine"}\n' > "$BATS_TEST_TMPDIR/ps"
  colors::claude_header h
  [ "$h" = "theme: mine on light  (a running Claude)" ]
  FZX_COLORS_CLAUDE_THEME=custom:gone colors::claude_header h
  [[ "$h" == "theme: gone (no such theme file: dark)"* ]]
}

@test "claude: the preview: what the token colors, where it is from, its value in every theme" {
  claude_dir
  export FZX_COLORS_CLAUDE_THEME=custom:mine NO_COLOR=1
  FZX_MODE=claude run "$COLORS/preview.sh" promptBorder '#c88ad0' '38;2;200;138;208'
  local plain
  plain="$(sed 's/\x1b\[[0-9;:]*m//g' <<< "$output")"
  [[ "$plain" == *"the border of the input box"*"from    mine, over light's #999999"* ]]
  [[ "$plain" == *"dark "*"#888888"*"light-ansi"*"mine "*"#c88ad0  in use"* ]]
  FZX_MODE=claude run "$COLORS/preview.sh" effortUltra '' ''
  [[ "$output" == *"effortUltra"* ]]
}

@test "under fzx: every mode opens; the claude mode's header names the theme; names, custom and theme are gone" {
  claude_dir
  stub_fzf
  local m
  for m in 256 16 term fzx fzf claude; do
    run "$FZX" -m "colors:$m"
    [ "$status" -eq 0 ] || { echo "$m: $output"; return 1; }
    [[ "$output" != *"bad component row"* ]]
  done
  read_fzf_args
  printf '%s\n' "${FZF_ARGS[@]}" | grep -xF -- "--header=theme: dark  (no theme set)"
  for m in names custom theme; do
    run "$FZX" -m "colors:$m"
    [ "$status" -eq 2 ]
  done
}

ids() { FZX_MODE="$1" FZX_SORT="$2" "$COLORS/source.sh" | cut -f1 | head -n "$3" | paste -sd' '; }

@test "sorts: 256 by number, name and hue: the add row stays first, your own colors take their place" {
  printf '#5f0001\tmy red\n#101010\tAa\n' > "$FZX_COLORS_CUSTOM_FILE"
  [ "$(ids 256 number 4)" = "+ my red Aa 0" ]
  [ "$(ids 256 name 4)" = "+ Aa 14 86" ]
  # red from dark to light, the grays last
  [ "$(ids 256 hue 4)" = "+ 52 my red 1" ]
  [ "$(FZX_MODE=256 FZX_SORT=hue "$COLORS/source.sh" | tail -n 1 | cut -f1)" = 231 ]
  # the picker's reset row stays first too
  [ "$(ids pick hue 3)" = "- 52 #5f0001" ]
  # a query that is a color still shows in the first row
  [[ "$(FZF_QUERY='#112233 zz' FZX_SORT=name src 256 | head -1)" == *"+ zz "*"#112233"* ]]
}

@test "sorts: 16 by name puts bright beside normal; by hue the grays come last" {
  [ "$(ids 16 number 3)" = "30 31 32" ]
  [ "$(ids 16 name 4)" = "30 90 34 94" ]
  [ "$(ids 16 hue 16)" = "31 91 33 93 32 92 36 96 34 94 35 95 30 90 37 97" ]
}

@test "sorts: fzx by layer, name and hue: keys of one color together, those without one last" {
  mkdir -p "$FZX_CONFIG_DIR"
  printf 'FZX_COLORS[zz_a]="1;38;5;52"\nFZX_COLORS[zz_b]="38;2;95;0;0"\nFZX_COLORS[aa_bold]="1"\n' > "$FZX_CONFIG_DIR/config.sh"
  [ "$(ids fzx from 1)" = aa_bold ]
  [ "$(ids fzx name 1)" = aa_bold ]
  [ "$(ids fzx hue 2)" = "zz_a zz_b" ]
  FZX_SORT=hue run src fzx
  [[ "$(tail -n 30 <<< "$output")" == *aa_bold* ]]
}

@test "sorts: fzf by where a color is set: the theme's before fzf's before the defaults" {
  mkdir -p "$FZX_CONFIG_DIR"
  echo 'FZX_FZF_COLORS+="${FZX_FZF_COLORS:+,}border:#112233"' > "$FZX_CONFIG_DIR/theme.sh"
  FZF_DEFAULT_OPTS="--color=hl:#445566" run ids fzf from 400
  [[ "$output" == "fzf:border "* ]]
  [[ "$output" == *"fzf:hl "* ]]
  [[ "${output%%fzf:hl *}" != *"fzf:list-fg "* ]]
}

@test "sorts: presets by name, and by author with those that name none last" {
  FZX_SORT=author run src presets
  [ "${#lines[@]}" -gt 100 ]
  [[ "$output" != *"&lt;"* ]]
  [[ "${lines[-1]}" =~ \ +$'\t\t'$ ]]
}

@test "sorts: a header row names the columns over the rows, the sorted one marked" {
  local m line row
  export FZX_SORT_HEADER=1 FZX_SORTED_ARROWS="^ v"
  FZX_SORT=number run src 256
  [[ "${lines[0]}" == $'\t'*" NUM^ NAME "*" HEX "*RGB ]]
  # the names start under NAME
  line="${lines[0]#*$'\t'}" row="${lines[3]#*$'\t'}"
  line="${line%%NAME*}"
  [[ "${row:${#line}}" == Maroon* ]]
  for m in 256 pick fzx fzf; do
    [[ "$(FZX_SORT=hue src "$m" | head -1)" =~ (HEX|VALUE)\^ ]]
  done
  [[ "$(FZX_SORT=from src fzx | head -1)" == *"FROM^"* ]]
  [[ "$(FZX_SORT=author src presets | head -1)" == *"AUTHOR^" ]]
}

@test "preview: the picker's row of a color of yours has its name, rgb and nearest color, attributes on or not" {
  printf 'ff8800\tMango\n' > "$BATS_TEST_TMPDIR/custom.tsv"
  local s
  for s in '38;2;255;136;0' '1;4;38;2;255;136;0'; do
    FZX_COLORS_CUSTOM_FILE="$BATS_TEST_TMPDIR/custom.tsv" FZX_MODE=pick run "$FZX_REPO/modules/colors/preview.sh" '#ff8800' '#ff8800' "$s"
    output="$(printf '%s\n' "$output" | sed 's/\x1b\[[0-9;:]*m//g')"
    [[ "$output" == *"name    Mango"* && "$output" == *"(255,136,0)"* && "$output" == *"nearest"* ]]
  done
}

@test "custom: a name that is another row's id (+, a dash, a number) is refused" {
  load_libs log config
  source "$FZX_REPO/modules/colors/source.sh" || :
  local h n t
  for t in '#ff0000 +' '#ff0000 214' '1,2,3 -' '1 2 3 4'; do
    ! colors::custom_parse "$t" h n || false
  done
  colors::custom_parse '#ff0000 214b' h n
  [ "$n" = 214b ]
}
