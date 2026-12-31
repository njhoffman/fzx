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
  export FZX_FZFTAB_SPEC="$BATS_TEST_DIRNAME/fixtures/fzftab/zstyles.tsv"
  export FZX_FZFTAB_SOURCES_FILE="$BATS_TEST_TMPDIR/sources.tsv"
  printf '%s\n' '# comment' $'*\t*process*\tps:user\tyour processes' $'systemctl *\t*unit*\tsystemd:system\tunits' \
    > "$FZX_FZFTAB_SOURCES_FILE"
  # the preview command's own groups
  printf '#!/usr/bin/env bash\n[[ $1 == --groups ]] && printf "(alias|global alias)\\tpreview: its definition\\n"\n%s\n' \
    '[[ $1 == --roles ]] && printf "program_name\\thelp previews: the name\\ndescription\\trows: the description\\n"; exit 0' \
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
  fzx::state_set mode colors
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

@test "colors: the group patterns (group:PATTERN, the names each colors), the cycle (group:N), then the roles" {
  run src colors
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 7 ]
  [[ "${lines[0]}" == "map:*command*"$'\t'*" group:*command* "*"#00d7af"*"command"$'\t#00d7af\t38;2;0;215;175\t\t' ]]
  [[ "${lines[1]}" == "map:(*option*|*switch*|*flag*)"$'\t'*" group:(*option*|*switch*|*flag*) "*"#5f87ff bold"*" option"$'\t'* ]]
  [[ "${lines[2]}" == "map:placeholder"$'\t'*" group:placeholder "* ]]
  [[ "${lines[3]}" == $'cycle:1\t'*" group:1 "*" #00afff "*$'\t#00afff\t38;2;0;175;255\t\t' ]]
  [[ "${lines[4]}" == $'cycle:2\t'*" group:2 "*" red "*$'\tred\t31\t\t' ]]
  [[ "${lines[5]}" == $'color:program_name\t'* && "${lines[6]}" == $'color:description\t'* ]]
  # the styles start in one column, whatever the row's kind
  local l d cols=()
  for l in "${lines[0]}" "${lines[3]}" "${lines[5]}"; do
    d="${l#*$'\t'}"
    cols+=("$(awk '{ match($0, /#|\(fzf-tab/); print RSTART }' <<< "$d")")
  done
  [ "${cols[0]}" = "${cols[1]}" ] && [ "${cols[1]}" = "${cols[2]}" ] || false
  # the former modes are gone
  run "$FZX" -m fzftab:cycle --dry-run
  [ "$status" -eq 2 ]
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
  [[ "$output" == *$'(*file*|*director*|*path*)\tgroup-order: listed at 4'* ]]
  [[ "$output" == *$'*example*\tgroup-order: listed last'* ]]
  # the rest ("*") is no special
  run grep -c $'^\\*\t' <<< "$output"
  [ "$output" = 0 ]
}

@test "sources: command, group, module per row; comments skipped" {
  run src sources
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == "src:1"$'\t'*"*process*"*"fzx -m ps:user"*"your processes"$'\t\t' ]]
}

@test "seen and sources: a header row over the columns, none in the other modes" {
  local l
  FZX_SORT_HEADER=1 run src seen
  [ "${#lines[@]}" -eq 5 ]
  [[ "${lines[0]}" == $'\t'*GROUP*"COLORED BY"*COMMANDS ]]
  # each name starts where its column does
  l="${lines[2]#*$'\t'}" lines[0]="${lines[0]#$'\t'}"
  [ "$(awk '{ print index($0, "GROUP") }' <<< "${lines[0]}")" = "$(awk '{ print index($0, "command") }' <<< "$l")" ]
  [ "$(awk '{ print index($0, "COLORED") }' <<< "${lines[0]}")" = "$(awk '{ print index($0, "*command*") }' <<< "$l")" ]
  [ "$(awk '{ print index($0, "COMMANDS") }' <<< "${lines[0]}")" = "$(awk '{ print index($0, "-command-") }' <<< "$l")" ]
  FZX_SORT_HEADER=1 run src sources
  [ "${#lines[@]}" -eq 3 ]
  [[ "${lines[0]}" == $'\t'*COMMAND*GROUP*MODULE*DESCRIPTION ]]
  # the descriptions line up, whatever the module's length
  for l in "${lines[1]#*$'\t'}|your processes" "${lines[2]#*$'\t'}|units"; do
    [ "$(awk -v t="${l##*|}" '{ print index($0, t) }' <<< "${l%|*}")" = "$(awk '{ print index($0, "DESCRIPTION") }' <<< "${lines[0]#$'\t'}")" ]
  done
  export FZX_SORTED_SHOW=header
  stub_fzf
  for l in seen sources; do
    run "$FZX" -m "fzftab:$l"
    read_fzf_args
    [[ " ${FZF_ARGS[*]} " == *" --header-lines=1 "* ]]
  done
  run "$FZX" -m fzftab:colors
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " != *" --header-lines=1 "* ]]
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

@test "transforms: new takes the query as a pattern, without one adds a cycle color; sources do nothing" {
  lib
  FZX_MODE=colors FZF_QUERY="*unit*" run fzftab::transform new
  [[ "$output" =~ --resume\ ([^ ]+)\  ]]
  [[ "$(tr '\0' ' ' < "$FZX_SESSIONS_DIR/${BASH_REMATCH[1]}/meta/args")" == *"--key map:*unit* "* ]]
  FZX_MODE=colors FZF_QUERY="" run fzftab::transform new
  [[ "$output" =~ --resume\ ([^ ]+)\  ]]
  [[ "$(tr '\0' ' ' < "$FZX_SESSIONS_DIR/${BASH_REMATCH[1]}/meta/args")" == *"--key cycle:new "* ]]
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

@test "preview names the keys as bound: new alt-N, save alt-s, and keys set otherwise" {
  lib
  source "$FZFTAB/preview.sh" || :
  run fzftab::preview "map:*command*" 81 "38;5;81"
  local keys
  keys="$(sed 's/\x1b\[[0-9;]*m//g' <<< "$output" | tail -1)"
  [[ "$keys" == *"alt-N new pattern (the query)"* && "$keys" == *"alt-s save"* && "$keys" == *"alt-e second color"* ]]
  [[ "$keys" == *"alt-up/alt-down order"* && "$keys" == *"alt-x remove"* ]]
  [[ "$keys" != *alt-n* && "$keys" != *alt-k* ]]
  # a key set in the config, and an action's key from the session's table
  FZX_KEYS[fzftab.new]=ctrl-n
  printf 'action\tsave\tctrl-s\tsave\tnotify,reload\n' > "$FZX_SESSION_DIR/meta/components"
  FZX_COMP=()
  run fzftab::preview "color:header" 81 "38;5;81"
  [[ "$(sed 's/\x1b\[[0-9;]*m//g' <<< "$output" | tail -1)" == *"ctrl-s save"* ]]
  run fzftab::preview "map:*command*" 81 "38;5;81"
  [[ "$(sed 's/\x1b\[[0-9;]*m//g' <<< "$output" | tail -1)" == *"ctrl-n new pattern"* ]]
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

@test "preview: a source's mode described from its resolved table: an executable one, a module of the user's own" {
  lib
  source "$FZFTAB/preview.sh" || :
  mkdir -p "$FZX_CONFIG_DIR/modules/mine"
  printf '#!/usr/bin/env bash\n# mine: a module of my own.\n' > "$FZX_CONFIG_DIR/modules/mine/module.sh"
  printf 'mode  here  -  the rows of my own  default\n' > "$FZX_CONFIG_DIR/modules/mine/components.tsv"
  export FZX_MODULE_PATH="$FZX_CONFIG_DIR/modules:$FZX_MODULE_PATH"
  printf '%s\n' $'cd *\t*dir*\tdirs:bookmarks\tbookmarks' $'mine *\t*mine*\tmine:here\tmine' > "$FZX_FZFTAB_SOURCES_FILE"
  FZF_TAB_ROWS_TIMEOUT=0.1 run fzftab::preview "src:1" "" ""
  [[ "$output" == *"fzx -m dirs:bookmarks"*"named directories"* ]]
  FZF_TAB_ROWS_TIMEOUT=0.1 run fzftab::preview "src:2" "" ""
  [[ "$output" == *"fzx -m mine:here"*"the rows of my own"* ]]
  [[ "$output" == *"kind"*"list: fzx draws the list"* ]]
  # a 5th column KIND: preview is a preview only, and no rows are drawn for it
  printf '%s\n' $'man *\t*manual page*\tman:commands\tpages\tpreview' > "$FZX_FZFTAB_SOURCES_FILE"
  FZF_TAB_ROWS_TIMEOUT=0.1 run fzftab::preview "src:1" "" ""
  [[ "$output" == *"kind"*"preview: fzx previews the items (fzx preview-item man:commands WORD)"* ]]
  [[ "$output" != *"the rows fzf-tab shows"* && "$output" != *"prints nothing here"* ]]
  run src sources
  [[ "${lines[0]}" == *"pages (preview only)"* ]]
}

@test "a seen name becomes a pattern matching only itself; the preview writes nothing; tmp names are this process's" {
  lib
  printf '%s\n' $'seen:files [git]\t31' $'seen:a (b)\t32' > "$FZX_SESSION_DIR/state/theme_pending"
  # the preview: the pending values shown, nothing written
  source "$FZFTAB/preview.sh" || :
  run fzftab::preview "map:placeholder" "244" "38;5;244"
  [ ! -e "$FZX_SESSION_DIR/state/fzftab_work" ]
  [ -s "$FZX_SESSION_DIR/state/theme_pending" ]
  [ "$(FZFTAB_READONLY=1 fzftab::work | head -2)" = $'map\ta \\(b\\)\tgreen\nmap\tfiles \\[git\\]\tred' ]
  # the list folds them in
  run fzftab::work
  [[ "$output" == *$'map\tfiles \\[git\\]\tred'* ]]
  [ ! -s "$FZX_SESSION_DIR/state/theme_pending" ]
  run zsh -f -c 'setopt extended_glob; [[ "files [git]" == ${~1} && "files g" != ${~1} ]]' _ 'files \[git\]'
  [ "$status" -eq 0 ]
  grep -q 'fzx::mktemp' "$FZFTAB/source.sh"
  ! grep -q '\.tmp"' "$FZFTAB/source.sh" "$FZFTAB/actions.sh"
}

# more_rows: the colors file with rows of every kind: a second color on a pattern and a cycle color, a role, two
# settings (one quoted for its edge spaces) and a kind fzx does not know
more_rows() {
  printf '%s\n' '# the header' $'map\t*command*\t#00d7af\t#005f5f' $'map\tplaceholder\t244' $'cycle\t#00afff\tred' \
    $'color\tdescription\t#5f87af italic' $'set\tshow-group\tbrief' $'set\tdescription-prefix\t\'-- \'' \
    $'future\tkept\tas written' > "$FZX_FZFTAB_COLORS_FILE"
}

@test "file: every kind read and kept in its place; second colors; saved with no empty column in the middle" {
  more_rows
  lib
  [ "$(fzftab::saved)" = "$(grep -v '^#' "$FZX_FZFTAB_COLORS_FILE")" ]
  fzftab::action clear2 "map:*command*" cycle:1
  fzftab::action remove "map:placeholder"
  run fzftab::action save
  [ "$status" -eq 0 ]
  [ "$(cat "$FZX_FZFTAB_COLORS_FILE")" = $'# the header\nmap\t*command*\t#00d7af\ncycle\t#00afff\ncolor\tdescription\t#5f87af italic\nset\tshow-group\tbrief\nset\tdescription-prefix\t\'-- \'\nfuture\tkept\tas written' ]
  ! grep -q $'\t\t' "$FZX_FZFTAB_COLORS_FILE"
  ! grep -q $'\t$' "$FZX_FZFTAB_COLORS_FILE"
}

@test "working copy: second colors, roles and settings from the pending values; a value with edge spaces quoted" {
  more_rows
  lib
  printf '%s\n' $'map2:placeholder\t38;5;81' $'cycle2:1\t32' $'color:program_name\t1;37' $'color:description\t3;38;5;110' \
    $'set:show-group\tnone' $'set:prefix\t-> ' $'set:single-group\tcolor header' > "$FZX_SESSION_DIR/state/theme_pending"
  run fzftab::work
  [ "$output" = $'map\t*command*\t#00d7af\t#005f5f\nmap\tplaceholder\t244\t81\ncycle\t#00afff\tgreen\ncolor\tdescription\t110 italic\ncolor\tprogram_name\twhite bold\nset\tshow-group\tnone\nset\tdescription-prefix\t\'-- \'\nset\tprefix\t\'-> \'\nset\tsingle-group\tcolor header\nfuture\tkept\tas written' ]
}

@test "colors and settings: each role and setting with its value or fzf-tab's default, marked when changed; values" {
  more_rows
  lib
  printf '%s\n' $'set:show-group\tnone' > "$FZX_SESSION_DIR/state/theme_pending"
  run bash -c "FZX_MODE=colors FZX_SESSION_DIR='$FZX_SESSION_DIR' '$FZFTAB/source.sh' | sed 's/\x1b\[[0-9;:]*m//g'"
  # the roles (after two patterns and a cycle color) from the preview command's --roles, in its order
  [ "${#lines[@]}" -eq 5 ]
  [[ "${lines[3]}" == "color:program_name"$'\t'*"program_name"*"(fzf-tab's default)"*"help previews: the name"$'\t\t\t\t' ]]
  [[ "${lines[4]}" == "color:description"$'\t'*"description"*"#5f87af italic"*$'\t#5f87af italic\t38;2;95;135;175;3\t\t' ]]
  # without --roles: the six it started with
  FZX_FZFTAB_PREVIEW_CMD="" run bash -c "FZX_MODE=colors '$FZFTAB/source.sh' | grep -c '^color:'"
  [ "$output" = 6 ]
  run bash -c "FZX_MODE=settings FZX_SESSION_DIR='$FZX_SESSION_DIR' '$FZFTAB/source.sh' | sed 's/\x1b\[[0-9;:]*m//g'"
  # the spec's editable settings: a path is not one, nor fzf-flags, whose words hold spaces
  [ "${#lines[@]}" -eq "$(awk -F'\t' '!/^#/ && $2 != "path" && $1 != "fzf-flags"' "$FZX_FZFTAB_SPEC" | wc -l)" ]
  [[ "$output" != *"group-log"* && "$output" != *"fzf-flags"* ]]
  [[ "$(grep '^set:accept-line' <<< "$output")" == *"(none)"*$'\t\tkey\t\t' ]]
  [[ "$(grep '^set:show-group' <<< "$output")" == *"● show-group"*"none"* ]]
  [[ "$(grep '^set:description-prefix' <<< "$output")" == *"'-- '"* && "$(grep '^set:description-prefix' <<< "$output")" != *●* ]]
  [[ "$(grep '^set:group-header-align' <<< "$output")" == *"group-header-align"*"left"*$'\t\tone\t\t' ]]
  # the values list: one, any (several marked), free text, numbers
  run bash -c "FZX_MODE=values '$FZFTAB/source.sh' --key set:show-group --value brief | cut -f1,2"
  [ "$output" = $'value:full\t  full\nvalue:brief\t● brief\nvalue:none\t  none\nvalue:quiet\t  quiet' ]
  run bash -c "FZX_MODE=values '$FZFTAB/source.sh' --key set:single-group --value 'color header' | cut -f2 | grep -c ●"
  [ "$output" = 2 ]
  run bash -c "FZX_MODE=values '$FZFTAB/source.sh' --key set:description-prefix --value \"'-> '\" | cut -f1 | head -1"
  [ "$output" = "value:-> " ]
  run bash -c "FZX_MODE=values '$FZFTAB/source.sh' --key set:popup-pad --value '' | sed 's/\x1b\[[0-9;:]*m//g' | cut -f2"
  [[ "$output" == *"0 0 (as it is: type 2 numbers and enter)" ]]
  # a key, keys and a list: the value as it is, how to type another; none set and no default sends nothing
  run bash -c "FZX_MODE=values '$FZFTAB/source.sh' --key set:accept-line --value '' | sed 's/\x1b\[[0-9;:]*m//g' | cut -f1,2"
  [ "$output" = $'value:\t  (none) (as it is: type a key, as fzf names it (alt-x, f1) and enter)' ]
  run bash -c "FZX_MODE=values '$FZFTAB/source.sh' --key set:switch-group --value '' | sed 's/\x1b\[[0-9;:]*m//g' | cut -f1,2"
  [ "$output" = $'value:F1 F2\t  F1 F2 (as it is: type keys, as fzf names them, a space between two and enter)' ]
  run bash -c "FZX_MODE=values '$FZFTAB/source.sh' --key set:preview-disabled-tags --value 'options files' | cut -f1"
  [ "$output" = "value:options files" ]
  FZX_MODE=values run "$FZFTAB/source.sh" --key set:nope
  [ "$status" -eq 1 ]
}

@test "transforms: enter on a setting opens its values list, whose enter sends the query or the marked values back" {
  more_rows
  lib
  local parent="$FZX_SESSION_DIR" act child
  act="$(fzftab::transform edit set:single-group "color" any)"
  [[ "$act" == "become:"*" --resume "*" -m :values" ]]
  [[ "$act" =~ --resume\ ([^ ]+) ]]
  child="${BASH_REMATCH[1]}"
  [ "$(< "$FZX_SESSIONS_DIR/$child/meta/parent")" = "${parent##*/}" ]
  load_libs nav
  export FZX_SESSION="$child" FZX_SESSION_DIR="$FZX_SESSIONS_DIR/$child"
  FZF_QUERY="" run fzftab::transform value value:color value:prefix
  [ "$(< "$parent/state/theme_pending")" = $'set:single-group\tcolor prefix' ]
  [ "$(< "$parent/state/fresh")" = 1 ]
  FZF_QUERY="header" run fzftab::transform value value:color
  [ "$(tail -1 "$parent/state/theme_pending")" = $'set:single-group\theader' ]
  FZF_QUERY="" run fzftab::transform value
  [ "$output" = bell ]
  export FZX_SESSION_DIR="$parent"
  [[ "$(fzftab::work)" == *$'set\tsingle-group\theader'* ]]
}

@test "transforms: alt-e opens the picker for the second color; a role's enter the picker; seen and sources none" {
  more_rows
  lib
  local act
  act="$(fzftab::transform edit2 "map:*command*" "#005f5f" "38;2;0;95;95")"
  [[ "$act" == "become:"*" -m :pick" ]]
  [[ "$act" =~ --resume\ ([^ ]+) ]]
  [[ "$(tr '\0' ' ' < "$FZX_SESSIONS_DIR/${BASH_REMATCH[1]}/meta/args")" == *"--key map2:*command* --value #005f5f"* ]]
  run fzftab::transform edit2 cycle:1 "" ""
  [[ "$output" == "become:"*" -m :pick" ]]
  run fzftab::transform edit2 "seen:option" "" ""
  [ "$output" = bell ]
  run fzftab::transform edit color:description "#5f87af italic" "38;2;95;135;175;3"
  [[ "$output" == "become:"*" -m :pick" ]]
}

@test "preview: a role, a setting with what it takes and its default, a pattern's second color" {
  more_rows
  run bash -c "'$FZFTAB/preview.sh' color:description '#5f87af italic' '38;2;95;135;175;3' | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "$output" == *"role    description"*"rows: the description"*"value   #5f87af italic"* ]]
  run bash -c "'$FZFTAB/preview.sh' set:show-group brief one | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "$output" == *"takes   one of: full brief none quiet"*"default full"*"value   brief"* ]]
  run bash -c "'$FZFTAB/preview.sh' set:fzf-pad '' number | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "$output" == *"value   (fzf-tab's default)"* ]]
  run bash -c "'$FZFTAB/preview.sh' 'map:*command*' '#00d7af' '38;2;0;215;175' '#005f5f' '38;2;0;95;95' | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "$output" == *"second  #005f5f"*"recommend add -- a name of several words"* ]]
  [[ "$output" == *"alt-e second color"* ]]
}

@test "under fzx: enter and alt-n in every mode (modes switch in place); the actions' keys" {
  stub_fzf
  run "$FZX" -m fzftab:seen
  [ "$status" -eq 0 ]
  [ "$(fzf_bind enter)" = "enter:transform:$FZX _cb transform edit {1} {3} {4}" ]
  [ "$(fzf_bind alt-N)" = "alt-N:transform:$FZX _cb transform new" ]
  [[ "$(fzf_bind alt-s)" == *'_cb notify save'* ]]
  [[ "$(fzf_bind alt-x)" == *'remove'* ]]
  [[ "$(fzf_bind alt-up)" == *'up'* ]]
  [ "$(fzf_bind alt-e)" = "alt-e:transform:$FZX _cb transform edit2 {1} {5} {6}" ]
  [[ "$(fzf_bind alt-E)" == *'clear2'* ]]
}

@test "under fzx: the values list takes several values; its enter sends them" {
  stub_fzf
  run "$FZX" -m fzftab:values --key set:single-group --value color
  [ "$status" -eq 0 ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --multi "* ]]
  [ "$(fzf_bind enter)" = "enter:transform:$FZX _cb transform value {+1}" ]
  [[ " ${FZF_ARGS[*]} " == *" --header=single-group: color  tab marks several, enter sets it "* ]]
}

@test "menu: entries, applicability by file, summaries" {
  load_libs log config
  source "$FZFTAB/manifest.sh" || :
  fzftab::applicable fzftab
  fzftab::applicable fzftab:seen
  FZX_FZFTAB_GROUP_LOG="$BATS_TEST_TMPDIR/none" run fzftab::applicable fzftab:seen
  [ "$status" -ne 0 ]
  [ "$(fzftab::summary fzftab)" = "3 patterns, 2 cycle colors, 0 roles" ]
  [ "$(fzftab::summary fzftab:seen)" = "4 names" ]
  [ "$(fzftab::summary fzftab:sources)" = "2 command lines" ]
  more_rows
  [ "$(fzftab::summary fzftab:colors)" = "2 patterns, 1 cycle color, 1 role" ]
  [ "$(fzftab::summary fzftab:settings)" = "2 settings set" ]
}

@test "settings: the catalog is fzf-tab's zstyle spec: a bool is one of yes and no, a fork's own setting tagged; no spec, a note" {
  lib
  run bash -c "FZX_MODE=settings FZX_SESSION_DIR='$FZX_SESSION_DIR' '$FZFTAB/source.sh' | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "$(grep '^set:description-prefix' <<< "$output")" == *"the separator before a row's description fork"$'\t'* ]]
  [[ "$(grep '^set:show-group' <<< "$output")" != *" fork"$'\t'* ]]
  [[ "$(grep '^set:use-fzf-default-opts' <<< "$output")" == *$'\tone\t\t' ]]
  run bash -c "FZX_MODE=values '$FZFTAB/source.sh' --key set:use-fzf-default-opts --value yes | cut -f1,2"
  [ "$output" = $'value:yes\t● yes\nvalue:no\t  no' ]
  source "$FZFTAB/preview.sh" || :
  run fzftab::_setting description-prefix ""
  [[ "$output" == *"origin"*"the fork (njhoffman/fzf-tab)"* ]]
  # found where fzf-tab is installed when FZX_FZFTAB_SPEC is unset; none anywhere: a note row
  mkdir -p "$BATS_TEST_TMPDIR/ftab/lib"
  cp "$FZX_FZFTAB_SPEC" "$BATS_TEST_TMPDIR/ftab/lib/zstyles.tsv"
  run bash -c "HOME='$BATS_TEST_TMPDIR' FZX_FZFTAB_SPEC= FZF_TAB_HOME='$BATS_TEST_TMPDIR/ftab' FZX_MODE=settings '$FZFTAB/source.sh' | grep -c '^set:'"
  [ "$output" -gt 10 ]
  # data/ goes before lib/ (fzf-tab's older place for it)
  mkdir -p "$BATS_TEST_TMPDIR/ftab/data"
  printf 'only-here\ttext\t-\t-\tfrom data\tfork\n' > "$BATS_TEST_TMPDIR/ftab/data/zstyles.tsv"
  run bash -c "HOME='$BATS_TEST_TMPDIR' FZX_FZFTAB_SPEC= FZF_TAB_HOME='$BATS_TEST_TMPDIR/ftab' FZX_MODE=settings '$FZFTAB/source.sh' | cut -f1"
  [ "$output" = set:only-here ]
  run bash -c "HOME='$BATS_TEST_TMPDIR' FZX_FZFTAB_SPEC= FZF_TAB_HOME= NO_COLOR=1 FZX_MODE=settings '$FZFTAB/source.sh'"
  [[ "$output" == $'\tno fzf-tab zstyle spec'* ]]
}

@test "a list's colors: only the patterns that color a group in it take their color out of the cycle; the name all first" {
  local tab=$'\t'
  local -a pal=(3 '*command*' '*nothere*' all '38;5;1;1' '38;5;2' '38;5;4' 4 '38;5;1' '38;5;2' '38;5;3' '38;5;4')
  # bold or not, command's color leaves the cycle, and all's; the color of a pattern no group matches stays
  run zsh -f "$FZFTAB/header.zsh" '*command*|*' "${pal[@]}" files command misc
  [ "${lines[0]}" = "all${tab}38;5;4${tab}all" ]
  [ "${lines[1]}" = "command${tab}38;5;1;1${tab}*command*" ]
  [ "${lines[2]}" = "files${tab}38;5;3${tab}cycle 3" ]
  [ "${lines[3]}" = "misc${tab}38;5;2${tab}cycle 2" ]
  # group-all no, or one group: no name all, and its color stays
  FZFTAB_ALL=0 run zsh -f "$FZFTAB/header.zsh" '*command*|*' "${pal[@]}" files command misc
  [ "${#lines[@]}" -eq 3 ]
  [ "${lines[2]}" = "misc${tab}38;5;4${tab}cycle 4" ]
  run zsh -f "$FZFTAB/header.zsh" '*' "${pal[@]}" files
  [ "$output" = "files${tab}38;5;1${tab}cycle 1" ]
}

@test "the picker's header names a group row as the list does: group:PATTERN, group:N, its second color" {
  stub_fzf
  local k
  for k in "map:*unit*|group:*unit*: red " "cycle:2|group:2: red " "cycle2:1|group:1, second color: red " "color:description|description: red "; do
    run "$FZX" -m colors:pick --key "${k%%|*}" --value red
    read_fzf_args
    [[ " ${FZF_ARGS[*]} " == *" --header=${k#*|}"* ]]
  done
}

@test "settings: a setting the shell sets and the file does not shows the shell's value; removed rows' old values do not" {
  lib
  mkdir -p "$FZX_STATE_DIR/shell"
  local dump="$FZX_STATE_DIR/shell/zstyles.tsv"
  printf 'set\tfzf-pad\t4\n' >> "$FZX_FZFTAB_COLORS_FILE"
  printf 'zstyle\t%s\t%s\t%s\t%s\t%s\n' accept-line "':fzf-tab:*'" 0 0 "'alt-^'" switch-group "':fzf-tab:*'" 0 0 'alt-9 alt-0' \
    fzf-pad "':fzf-tab:*'" 0 0 4 prefix "':fzf-tab:*'" 0 0 "''" popup-pad "':fzf-tab:complete:cd:*'" 0 0 '9 9' \
    group-header-layout "':fzf-tab:*'" 1 0 "'reply=(x)'" > "$dump"
  row() { FZX_MODE=settings "$FZFTAB/source.sh" | sed 's/\x1b\[[0-9;:]*m//g' | grep "^set:$1"$'\t'; }
  [[ "$(row accept-line)" == *" alt-^ "*"set in zsh: the key"*$'\t\tkey\t\t' ]]
  [[ "$(row switch-group)" == *" alt-9 alt-0 "*"set in zsh: "* ]]
  [[ "$(row prefix)" == *" '' "*"set in zsh: "* ]]
  [[ "$(row group-header-layout)" == *"(evaluated)"*"set in zsh: "* ]]
  # a set row is the file's; another context's style is not this setting
  [[ "$(row fzf-pad)" == *" 4 "* && "$(row fzf-pad)" != *"set in zsh"* ]]
  [[ "$(row popup-pad)" == *" 0 0 "* && "$(row popup-pad)" != *"set in zsh"* ]]
  run bash -c "'$FZFTAB/preview.sh' set:switch-group '' keys | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "$output" == *"default F1 F2"*"value   alt-9 alt-0  (set in zsh, not in colors.tsv)"* ]]
  run bash -c "FZX_MODE=values '$FZFTAB/source.sh' --key set:switch-group --value '' | cut -f1"
  [ "$output" = "value:alt-9 alt-0" ]
  run bash -c "FZX_MODE=values '$FZFTAB/source.sh' --key set:group-header-layout --value '' | grep -c ●"
  [ "$output" = 0 ]
  # its row removed and saved: the dump's old value does not pass for the shell's, until the dump is written again
  touch -d '1 minute ago' "$dump"
  fzftab::action remove set:fzf-pad
  [[ "$(row fzf-pad)" != *"set in zsh"* ]]
  fzftab::action save
  ! grep -q fzf-pad "$FZX_FZFTAB_COLORS_FILE" || false
  [[ "$(row fzf-pad)" == *" 2 "* && "$(row fzf-pad)" != *"set in zsh"* ]]
  touch -d '1 minute' "$dump"
  [[ "$(row fzf-pad)" == *" 4 "*"set in zsh: "* ]]
}
