#!/usr/bin/env bats
# the fzftab module: fzf-tab's group colors (a fixture colors file), the working copy and the picker's values,
# the seen names (a fixture group-log) with their marks, the sources, the actions, transforms and preview

load test_helper

FZFTAB="$(readlink -f "$BATS_TEST_DIRNAME/../modules/fzftab")"

setup() {
  setup_fzx
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  export FZX_FZFTAB_COLORS_FILE="$BATS_TEST_TMPDIR/colors.tsv"
  printf '%s\n' '# the header' '# kept on save' \
    $'map\t*command*\t#00d7af' $'map\t(*option*|*switch*|*flag*)\t#5f87ff bold' $'map\tplaceholder\t244' \
    $'cycle\t#00afff' $'cycle\tred' > "$FZX_FZFTAB_COLORS_FILE"
  export FZX_FZFTAB_GROUP_LOG="$BATS_TEST_TMPDIR/groups.tsv"
  printf '%s\n' $'command\t-command-\td' $'option\tls\td' $'process id\tkill\td' $'option\tgit\td' \
    $'option\tls\td' $'alias\t-command-\td' > "$FZX_FZFTAB_GROUP_LOG"
  export FZX_FZFTAB_SOURCES_FILE="$BATS_TEST_TMPDIR/sources.tsv"
  printf '%s\n' '# comment' $'*\t*process*\tps:user\tyour processes' $'systemctl *\t*unit*\tsystemd:system\tunits' \
    > "$FZX_FZFTAB_SOURCES_FILE"
  # the preview command's own groups
  printf '#!/usr/bin/env bash\n[[ $1 == --groups ]] && printf "(alias|global alias)\\tpreview: its definition\\n"\n' \
    > "$BATS_TEST_TMPDIR/bin/ftb-preview"
  chmod +x "$BATS_TEST_TMPDIR/bin/ftb-preview"
  export FZX_FZFTAB_PREVIEW_CMD=ftb-preview PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

src() { FZX_MODE="$1" "$FZFTAB/source.sh" | sed 's/\x1b\[[0-9;:]*m//g'; }

# lib: the module's functions under an fzftab session (so edits have somewhere to wait)
lib() {
  load_libs log config session components
  fzx::config_load "$FZFTAB" fzftab
  # shellcheck source=../modules/fzftab/actions.sh
  source "$FZFTAB/actions.sh" || :
  fzx::session_create fzftab "$FZFTAB"
  fzx::state_set mode groups
}

@test "styles: SGR to a style and back (hex, 256, names, bright, attributes; a background dropped)" {
  load_libs log config
  source "$FZFTAB/source.sh" || :
  local s
  fzftab::style_of "1;3;38;2;0;215;175" s && [ "$s" = "#00d7af bold italic" ]
  fzftab::style_of "38;5;81;48;5;236" s && [ "$s" = 81 ]
  fzftab::style_of "4;91" s && [ "$s" = "bright-red underline" ]
  fzftab::style_of "39" s && [ "$s" = default ]
  fzftab::sgr_of "#00d7af bold" s && [ "$s" = "38;2;0;215;175;1" ]
  fzftab::sgr_of "244,italic" s && [ "$s" = "38;5;244;3" ]
  fzftab::sgr_of "bright-blue nope 38;5;80" s && [ "$s" = "94;38;5;80" ]
}

@test "groups: each pattern with its style and the names it colors (the first pattern matching); standalone the file" {
  run src groups
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 3 ]
  [[ "${lines[0]}" == "map:*command*"$'\t'*"*command*"*"#00d7af"*"command"$'\t#00d7af\t38;2;0;215;175' ]]
  [[ "${lines[1]}" == "map:(*option*|*switch*|*flag*)"$'\t'*"#5f87ff bold"*" option"$'\t'* ]]
  [[ "${lines[2]}" == "map:placeholder"$'\t'* ]]
}

@test "cycle: the colors in order, by place" {
  run src cycle
  [ "${lines[0]}" = $'cycle:1\t   Abc    1  #00afff\t#00afff\t38;2;0;175;255' ]
  [ "${lines[1]}" = $'cycle:2\t   Abc    2  red\tred\t31' ]
}

@test "seen: each name once with its commands, the pattern coloring it or the cycle, * when something uses it" {
  run src seen
  [ "${#lines[@]}" -eq 4 ]
  [[ "${lines[0]}" == "seen:alias"$'\t'"* "*"alias"*"cycle"*"-command-"$'\t\t' ]]
  [[ "${lines[1]}" == "seen:command"$'\t'"* "*"*command*"*"-command-"$'\t#00d7af\t'* ]]
  [[ "${lines[2]}" == "seen:option"$'\t'"* "*"(*option*|*switch*|*flag*)"*"ls, git"$'\t'* ]]
  [[ "${lines[3]}" == "seen:process id"$'\t'"* "*"cycle"*"kill"$'\t\t' ]]
  # without a log: no rows, and why
  FZX_FZFTAB_GROUP_LOG="$BATS_TEST_TMPDIR/none" FZX_MODE=seen run "$FZFTAB/source.sh"
  [[ "$output" == *"no group names yet"* ]]
}

@test "specials: the preview command's groups, the sources' groups, the group order's first and last" {
  load_libs log config
  fzx::config_load "$FZFTAB" fzftab
  source "$FZFTAB/source.sh" || :
  run fzftab::specials
  [ "${lines[0]}" = $'(alias|global alias)\tpreview: its definition' ]
  [ "${lines[1]}" = $'*process*\tfzx -m ps:user draws its list after `*`' ]
  [[ "$output" == *$'*command*\tgroup-order: listed first'* ]]
  [[ "$output" == *$'(*option*|*switch*|*flag*)\tgroup-order: listed at 2'* ]]
  [[ "$output" == *$'(*file*|*director*|*path*)\tgroup-order: listed last'* ]]
  # the rest ("*") is no special
  run grep -c $'^\\*\t' <<< "$output"
  [ "$output" = 0 ]
}

@test "sources: command, group, module per row; comments skipped" {
  run src sources
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == "src:1"$'\t'*"*process*"*"fzx -m ps:user"*"your processes"$'\t\t' ]]
}

@test "working copy: the picker's values folded in (a pattern set or added first, a seen name, cycle places); reset ignored" {
  lib
  local pending="$FZX_SESSION_DIR/state/theme_pending"
  printf '%s\n' $'map:*command*\t1;38;5;81' $'seen:process id\t38;2;255;0;0' $'map:*unit*\t33' \
    $'cycle:2\t38;5;196' $'cycle:new\t3;32' $'map:placeholder\t-' > "$pending"
  run fzftab::work
  # (SGR 33 is yellow; a 256-color index comes as 38;5;N)
  [ "$output" = $'map\t*unit*\tyellow\nmap\tprocess id\t#ff0000\nmap\t*command*\t81 bold\nmap\t(*option*|*switch*|*flag*)\t#5f87ff bold\nmap\tplaceholder\t244\ncycle\t#00afff\ncycle\t196\ncycle\tgreen italic' ]
  [ ! -s "$pending" ]
  # the file is untouched until saved
  grep -qx $'map\t\\*command\\*\t#00d7af' "$FZX_FZFTAB_COLORS_FILE"
}

@test "marks: a new pattern marks itself only; a style or an order change marks the rows; cycle by place" {
  lib
  printf '%s\n' $'map:*new*\t31' > "$FZX_SESSION_DIR/state/theme_pending"
  run fzftab::rows_groups
  [ "$(printf '%s\n' "$output" | grep -c '●')" -eq 1 ]
  [[ "$(printf '%s\n' "$output" | grep '●')" == "map:*new*"* ]]
  fzftab::move 1 "map:*command*"
  run fzftab::rows_groups
  [ "$(printf '%s\n' "$output" | grep '●' | cut -f1 | tr '\n' ' ')" = "map:*new* map:(*option*|*switch*|*flag*) map:*command* " ]
  [[ "$(printf '%s\n' "$output" | grep 'map:placeholder')" != *●* ]]
  fzftab::remove cycle:1
  run fzftab::rows_cycle
  [[ "${lines[0]}" == "cycle:1"$'\t'*"●"* ]]
}

@test "actions: remove, up and down within their kind, revert; save keeps the file's comments" {
  lib
  fzftab::action remove "map:placeholder" cycle:1
  fzftab::action up "map:(*option*|*switch*|*flag*)"
  fzftab::action up "map:(*option*|*switch*|*flag*)"
  fzftab::action down cycle:1
  [ "$(cat "$FZX_SESSION_DIR/state/fzftab_work")" = $'map\t(*option*|*switch*|*flag*)\t#5f87ff bold\nmap\t*command*\t#00d7af\ncycle\tred' ]
  fzftab::action revert
  [ "$(fzftab::work)" = "$(fzftab::saved)" ]
  run fzftab::action save
  [ "$status" -eq 1 ]
  [[ "$output" == *"nothing to save"* ]]
  fzftab::action remove cycle:2
  run fzftab::action save
  [ "$status" -eq 0 ]
  [ "$(cat "$FZX_FZFTAB_COLORS_FILE")" = $'# the header\n# kept on save\nmap\t*command*\t#00d7af\nmap\t(*option*|*switch*|*flag*)\t#5f87ff bold\nmap\tplaceholder\t244\ncycle\t#00afff' ]
  [ ! -e "$FZX_SESSION_DIR/state/fzftab_work" ]
}

@test "transforms: edit opens the picker with the style's attributes on, its value the style; pick comes back here" {
  lib
  local parent="$FZX_SESSION_DIR" act child
  act="$(fzftab::transform edit "map:(*option*|*switch*|*flag*)" "#5f87ff bold" "38;2;95;135;255;1")"
  [[ "$act" == "become:"*" --resume "*" -m :pick" ]]
  [[ "$act" =~ --resume\ ([^ ]+) ]]
  child="$FZX_SESSIONS_DIR/${BASH_REMATCH[1]}"
  [ "$(< "$child/state/toggles")" = bold ]
  [ "$(< "$child/meta/parent")" = "${parent##*/}" ]
  # colors:pick, there: the value goes to this session's pending values, and the list reads its rows again
  load_libs nav
  source "$FZX_REPO/modules/colors/actions.sh" || :
  export FZX_SESSION="${BASH_REMATCH[1]}" FZX_SESSION_DIR="$child"
  fzx::state_set mode pick
  FZX_TOGGLES="bold" FZF_QUERY="" run colors::transform pick 81
  [ "$(< "$parent/state/theme_pending")" = $'map:(*option*|*switch*|*flag*)\t1;38;5;81' ]
  [ "$(< "$parent/state/fresh")" = 1 ]
  export FZX_SESSION_DIR="$parent"
  [[ "$(fzftab::work)" == *$'map\t(*option*|*switch*|*flag*)\t81 bold'* ]]
}

@test "transforms: new takes the query as a pattern (none: a note), one more cycle color; sources do nothing" {
  lib
  FZX_MODE=groups FZF_QUERY="" run fzftab::transform new
  [[ "$output" == "change-footer"*"type the new pattern"* ]]
  FZX_MODE=groups FZF_QUERY="*unit*" run fzftab::transform new
  [[ "$output" == "become:"*" -m :pick" ]]
  FZX_MODE=cycle FZF_QUERY="" run fzftab::transform new
  [[ "$output" == "become:"*" -m :pick" ]]
  FZX_MODE=sources run fzftab::transform new
  [ "$output" = bell ]
  run fzftab::transform edit src:1 "" ""
  [ "$output" = bell ]
}

@test "preview: a pattern's value, saved value and names, the sample list, the roles line for a role" {
  lib
  printf '%s\n' $'map:*command*\t38;5;81' > "$FZX_SESSION_DIR/state/theme_pending"
  source "$FZFTAB/preview.sh" || :
  run fzftab::preview "map:*command*" 81 "38;5;81"
  [[ "$output" == *"pattern"*"*command*"*"value"*"81"*"saved"*"#00d7af"*"colors"*"command"* ]]
  # its names' lists, the name in focus in the color being edited, the other groups in theirs
  [[ "$output" == *"in lists"*"a command word"*$'\e[38;5;81;1m[command]'*" alias "* ]]
  [[ "$output" == *"help previews"*"musicman shuffle"* ]]
  run fzftab::preview "map:placeholder" 244 "38;5;244"
  [[ "$output" == *"help previews"* ]]
}

@test "preview: a cycle color's lists: the group at its place that no pattern colors" {
  lib
  source "$FZFTAB/preview.sh" || :
  # -command-: command (by *command*), then alias at place 2; kill: process id at place 1
  run fzftab::preview "cycle:2" red 31
  [[ "$output" == *"taken in"*"a command word"*$'\e[31;1m[alias]'* ]]
  [[ "$output" != *"kill"* ]]
  run fzftab::preview "cycle:1" "#00afff" "38;2;0;175;255"
  [[ "$output" == *"kill <Tab>"*$'\e[38;2;0;175;255;1m[process id]'* ]]
}

@test "preview: a seen name's lists, the name in focus" {
  lib
  source "$FZFTAB/preview.sh" || :
  run fzftab::preview "seen:option" "" ""
  [[ "$output" == *"first"*"d"*"in lists"*"ls <Tab>"*"[option]"*"git <Tab>"*"[option]"* ]]
}

@test "preview: a seen name's commands and why it is marked; a source's module and mode" {
  lib
  source "$FZFTAB/preview.sh" || :
  run fzftab::preview "seen:process id" "" ""
  [[ "$output" == *"from"*"kill"*"the cycle"*"used elsewhere"*"fzx -m ps:user draws its list"* ]]
  run fzftab::preview "src:2" "" ""
  [[ "$output" == *"systemctl *"*"*unit*"*"fzx -m systemd:system"*"system services"*"units"* ]]
  # the module's own rows (none on a host without systemd)
  [[ "$output" == *"the rows fzf-tab shows (fzx rows systemd:system)"* || "$output" == *"prints nothing here"* ||
    "$output" == *"takes over 2s"* ]]
}

@test "under fzx: enter and alt-n in every mode (modes switch in place); the actions' keys" {
  stub_fzf
  run "$FZX" -m fzftab:seen
  [ "$status" -eq 0 ]
  [ "$(fzf_bind enter)" = "enter:transform:$FZX _cb transform edit {1} {3} {4}" ]
  [ "$(fzf_bind alt-n)" = "alt-n:transform:$FZX _cb transform new" ]
  [[ "$(fzf_bind alt-k)" == *'_cb notify save'* ]]
  [[ "$(fzf_bind alt-x)" == *'remove'* ]]
  [[ "$(fzf_bind alt-up)" == *'up'* ]]
}

@test "menu: entries, applicability by file, summaries" {
  load_libs log config
  source "$FZFTAB/manifest.sh" || :
  fzftab::applicable fzftab
  fzftab::applicable fzftab:seen
  FZX_FZFTAB_GROUP_LOG="$BATS_TEST_TMPDIR/none" run fzftab::applicable fzftab:seen
  [ "$status" -ne 0 ]
  [ "$(fzftab::summary fzftab)" = "3 patterns" ]
  [ "$(fzftab::summary fzftab:cycle)" = "2 colors" ]
  [ "$(fzftab::summary fzftab:seen)" = "4 names" ]
  [ "$(fzftab::summary fzftab:sources)" = "2 command lines" ]
}
