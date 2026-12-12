#!/usr/bin/env bats
# the colors module: palette, X11 names (a fixture rgb.txt), fzx's colors, preview and copy actions

load test_helper

COLORS="$(readlink -f "$BATS_TEST_DIRNAME/../modules/colors")"

setup() {
  setup_fzx
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '! comment\n255 255 255\t\twhite\n 70 130 180\t\tsteel blue\n 70 130 180\t\tSteelBlue\n250 240 230\t\tlinen\n' \
    > "$BATS_TEST_TMPDIR/rgb.txt"
  export FZX_COLORS_RGB_TXT="$BATS_TEST_TMPDIR/rgb.txt"
  # a fake clipboard: wl-copy writes what it gets to $BATS_TEST_TMPDIR/clip
  printf '#!/usr/bin/env bash\ncat > "%s/clip"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/wl-copy"
  chmod +x "$BATS_TEST_TMPDIR/bin/wl-copy"
  export WAYLAND_DISPLAY=test PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

src() { FZX_MODE="$1" "$COLORS/source.sh" | sed 's/\x1b\[[0-9;:]*m//g'; }

@test "256: every color with its xterm name, hex and SGR in hidden fields" {
  run src 256
  [ "${#lines[@]}" -eq 256 ]
  [[ "${lines[81]}" == 81$'\t'*" 81 SteelBlue1"*"#5fd7ff (95,215,255)"$'\t#5fd7ff\t38;5;81' ]]
}

@test "names: one spelling per name, comments skipped, the nearest 256 color" {
  run src names
  [ "$(printf '%s\n' "${lines[@]}" | cut -f1 | tr '\n' ' ')" = "white SteelBlue linen " ]
  [[ "${lines[0]}" == white$'\t'*"#ffffff ≈ 231"$'\t#ffffff\t38;2;255;255;255' ]]
  [[ "${lines[1]}" == *"≈  67"$'\t'* ]]
  FZX_COLORS_RGB_TXT=/nonexistent FZX_MODE=names run "$COLORS/source.sh"
  [ "$status" -eq 2 ]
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
  FZF_PREVIEW_COLUMNS=20 FZX_MODE=names run "$COLORS/preview.sh" SteelBlue '#4682b4' '38;2;70;130;180'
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
  grep -E '^action +(sgr|escape) ' "$COLORS/components.tsv" | grep -q '256, 16, names, fzx, theme, pick:'
}

@test "previews name no keys (they can be rebound; f1 lists them)" {
  run grep -nE "alt-[a-z]|ctrl-[a-z]" "$COLORS/preview.sh"
  [ -z "$output" ]
}

@test "under fzx: the preview gets the hidden fields, the copy actions theirs" {
  stub_fzf
  run "$FZX" -m colors
  [ "$status" -eq 0 ]
  [ "$(fzf_flag --preview)" = "$FZX _cb preview {1} {3} {4}" ]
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

@test "preview: a 16 color's background swatch, index and attributes; true color under names" {
  FZF_PREVIEW_COLUMNS=20 FZX_MODE=16 run "$COLORS/preview.sh" 91 '' 91
  [[ "${lines[0]}" == $'\e[101m'"$(printf '%20s' '')"* ]]
  [[ "$output" == *"91 (bright, 256-color index 9)"* ]]
  [[ "$output" == *$'\e[1;91mbold'*'\e[1;91m'* && "$output" == *'\e[101m'* ]]
  FZX_MODE=16 run "$COLORS/preview.sh" 32 '' 32
  [[ "$output" == *"32 (normal, 256-color index 2)"* ]]
  FZF_PREVIEW_COLUMNS=40 FZX_MODE=names run "$COLORS/preview.sh" SteelBlue '#4682b4' '38;2;70;130;180'
  [[ "$output" == *"true color"*$'\e[48;2;255;0;0m \e[0m'* ]]
  # too narrow for a gradient: none
  FZF_PREVIEW_COLUMNS=12 FZX_MODE=names run "$COLORS/preview.sh" SteelBlue '#4682b4' '38;2;70;130;180'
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
  [ "$(colors::summary colors)" = "256 colors" ]
  [ "$(colors::summary colors:16)" = "16 colors, 8 and bright" ]
  [[ "$(colors::summary colors:fzx)" =~ ^[0-9]+\ colors$ ]]
  [ "$(colors::summary colors:theme)" = "47 fzf keys and fzx colors, 0 saved" ]
}
