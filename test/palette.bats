#!/usr/bin/env bats
# the palette: FZX_COLORS' @NAMEs, FZX_PALETTE, FZX_THEME (lib/config.sh, config/defaults.sh)

load test_helper

setup() {
  setup_fzx
  mkdir -p "$FZX_CONFIG_DIR"
  source "$FZX_REPO/lib/core.sh"
  fzx::require log config
}

# conf <line>...: the user's config, then the docker module's colors under it
conf() {
  printf '%s\n' "$@" > "$FZX_CONFIG_DIR/config.sh"
  fzx::config_load "$FZX_REPO/modules/docker" docker
}

@test "defaults: every name resolves, roles to the hue they name; nothing keeps an @" {
  conf ""
  [ "${FZX_COLORS[ok]}" = "38;5;114" ]
  [ "${FZX_COLORS[docker_name]}" = "1;38;5;111" ]
  [ "${FZX_COLORS[mode_active]}" = "38;5;45;1" ]
  [ "${FZX_COLORS[help_key]}" = "1;38;5;255;48;5;236" ]
  [[ "${FZX_COLORS[header_sorted]}" == *";38;5;45" ]]
  [[ "${FZX_COLORS[*]}" != *@* ]]
}

@test "every module's colors name the palette's, and none is missing" {
  local dir
  for dir in "$FZX_ROOT"/modules/*/; do
    (untraced; fzx::config_load "${dir%/}" "$(basename "$dir")"; [[ "${FZX_COLORS[*]}" != *@* ]]) || { echo "$dir"; return 1; }
  done
  run ! grep -q "palette:" "$FZX_STATE_DIR/fzx.log"
}

@test "modules: a 256 color outside the palette is a choice listed here" {
  # todos' own states, tuned apart from the rest
  run grep -hoE "^FZX_COLORS\\[[^]]+\\]=[\"'][0-9;]*[34]8;5;[0-9;]+" -r "$FZX_REPO/modules" --include=config.sh
  [ "$(sed -E 's/.*\[([^]]+)\].*/\1/' <<< "$output" | sort | paste -sd' ')" = "todos_completed todos_fresh todos_unpushed" ]
}

@test "FZX_PALETTE: a hue changes its roles and every module; #rrggbb, 0-255, @NAME and SGR; the user's own names" {
  conf 'FZX_PALETTE[green]=#010203' 'FZX_PALETTE[indigo]=9' 'FZX_PALETTE[bad]=@pink' 'FZX_PALETTE[accent]="1;@mine"' \
    'FZX_PALETTE[mine]="4;38;5;7"' 'FZX_PALETTE[okay]=8' 'FZX_COLORS[a]=@okay' 'FZX_COLORS[b]="3;@ok"' 'FZX_COLORS[c]="38;5;1"'
  [ "${FZX_COLORS[docker_running]}" = "38;2;1;2;3" ]
  [ "${FZX_COLORS[docker_name]}" = "1;38;5;9" ]
  [ "${FZX_COLORS[docker_stopped]}" = "38;5;176" ]
  [ "${FZX_COLORS[sort]}" = "1;4;38;5;7" ]
  [ "${FZX_COLORS[a]}" = "38;5;8" ]
  [ "${FZX_COLORS[b]}" = "3;38;2;1;2;3" ]
  [ "${FZX_COLORS[c]}" = "38;5;1" ]
}

@test "a name the palette lacks, a loop and a value that is no color: the default color, and a line in the log" {
  conf 'FZX_COLORS[a]=@nosuch' 'FZX_COLORS[b]="1;@x"' 'FZX_PALETTE[x]=@y' 'FZX_PALETTE[y]=@x' 'FZX_PALETTE[green]=lime'
  [ "${FZX_COLORS[a]}" = 39 ]
  [ "${FZX_COLORS[b]}" = "1;39" ]
  [ "${FZX_COLORS[ok]}" = 39 ]
  grep -q "palette: nosuch: no such color" "$FZX_STATE_DIR/fzx.log"
  grep -q "palette: a color leads back to itself: @x" "$FZX_STATE_DIR/fzx.log"
  grep -q "palette: green: not #rrggbb" "$FZX_STATE_DIR/fzx.log"
}

@test "FZX_THEME: a base16 scheme or the terminal's colors; FZX_PALETTE wins; an unknown one is ignored" {
  conf 'FZX_THEME=nord' 'FZX_PALETTE[steel]=4'
  [ "${FZX_COLORS[ok]}" = "38;2;163;190;140" ]
  [ "${FZX_COLORS[label]}" = "38;5;4" ]
  [[ "${FZX_COLORS[help_key]}" == "1;38;2;"*";48;2;"* ]]
  FZX_PALETTE=()
  conf 'FZX_THEME=terminal'
  [ "${FZX_COLORS[ok]}" = "38;5;2" ]
  conf 'FZX_THEME=nosuch'
  [ "${FZX_COLORS[ok]}" = "38;5;114" ]
  grep -q "FZX_THEME: not terminal or a base16 scheme: nosuch" "$FZX_STATE_DIR/fzx.log"
}

@test "fzx config lists the palette; colors:fzx names the palette color of each key" {
  echo 'FZX_PALETTE[mine]=12' > "$FZX_CONFIG_DIR/config.sh"
  run bash -c "'$FZX' config -m docker | sed 's/\x1b\[[0-9;]*m//g'"
  [[ "$output" == *"# palette"* ]]
  [[ "$output" =~ mine\ +38\;5\;12 ]]
  # no time limit: the table is built from every module's config, seconds on a busy machine
  FZX_ROWS_TIMEOUT=0 run bash -c "'$FZX' rows colors:fzx | sed 's/\x1b\[[0-9;]*m//g'"
  [[ "$output" =~ docker_name\ +docker\ +@name\ +1\;38\;5\;111 ]]
}

@test "f1 and f2 take the config's colors; a config that fails leaves them their own" {
  echo 'FZX_COLORS[help_fzx]="1;38;5;9"' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" keys k:$'fzx\talt-left\tback' l:grid
  [[ "$output" == *$'\e[1;38;5;9mleft\e[0m'* ]]
  echo 'return 1' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" keys k:$'fzx\talt-left\tback' l:grid
  [[ "$output" == *mleft$'\e[0m'* ]]
}

@test "modules: the column that names a row is the palette's name color, in the menu too" {
  local k
  for k in actions audio aws claude docker github kdeconnect man network nvim packages pass repos shell snippets tasks tmux; do
    [[ "$k" == audio ]] && k=audio_app || k+=_name
    run grep -hE "^FZX_COLORS\[$k\]=" -r "$FZX_REPO/modules" --include=config.sh
    [[ "$output" =~ ^FZX_COLORS.*=[\"\']@name[\"\'] ]] || { echo "$k: $output"; false; }
  done
  grep -q '^FZX_COLORS\[ssh_host\]="@name"' "$FZX_REPO/modules/ssh/config.sh"
  grep -q '^FZX_COLORS\[tests_project\]="@name"' "$FZX_REPO/modules/tests/config.sh"
  grep -q '\[menu_target\]="@name"' "$FZX_REPO/config/defaults.sh"
}
