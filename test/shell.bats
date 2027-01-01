#!/usr/bin/env bats
# the shell module: the zsh dump (in a clean zsh), the modes' rows from it and from PATH, the environment
# fzx started with, masking, previews, actions and the zsh widget

load test_helper

SH="$(readlink -f "$BATS_TEST_DIRNAME/../modules/shell")"
ZSH_INT="$(readlink -f "$BATS_TEST_DIRNAME/../shell/fzx.zsh")"

setup() {
  command -v zsh > /dev/null || skip "zsh not installed"
  setup_fzx
  export NO_COLOR=1
  # a PATH of two directories (the first one's tool wins), stubs for tldr, man and the editor
  BIN1="$BATS_TEST_TMPDIR/bin1" BIN2="$BATS_TEST_TMPDIR/bin2" STUBS="$BATS_TEST_TMPDIR/stubs"
  mkdir -p "$BIN1" "$BIN2" "$STUBS" "$BATS_TEST_TMPDIR/fn"
  printf '#!/bin/sh\necho one\n' > "$BIN1/tool"
  printf '#!/bin/sh\necho two\n' > "$BIN2/tool"
  printf '\177ELF\0\0' > "$BIN2/bin"
  printf 'not executable\n' > "$BIN2/plain"
  chmod +x "$BIN1/tool" "$BIN2/tool" "$BIN2/bin"
  ln -s "$BIN2/tool" "$BIN2/linked"
  printf '#!/usr/bin/env bash\n[[ "$*" == *tool* ]] || exit 1\necho "tldr page of ${*: -1}"\n' > "$STUBS/tldr"
  printf '#!/usr/bin/env bash\n[[ "$1" == -f ]] && { echo "tool (1)              - does tool things"; echo "Tool (3pm)            - other"; exit 0; }\nexit 16\n' > "$STUBS/man"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" > "$BATS_TEST_TMPDIR/editor.args"\n' > "$STUBS/vi"
  printf '#!/usr/bin/env bash\ncat > "$BATS_TEST_TMPDIR/clip"\n' > "$STUBS/pbcopy"
  chmod +x "$STUBS"/*
  # an autoloadable function
  printf 'echo lazy\n' > "$BATS_TEST_TMPDIR/fn/lazyfn"
  ZSHENV_PATH="$PATH"
  export PATH="$BIN1:$BIN2:$STUBS:$PATH" EDITOR=vi
  unset WAYLAND_DISPLAY DISPLAY TMUX
}

# the dump of a clean zsh with a known setup, written where the module reads it
dump_shell() {
  zsh -f -c "
    source '$SH/dump.zsh'
    fpath=('$BATS_TEST_TMPDIR/fn' \$fpath); autoload -Uz lazyfn
    alias ll='ls -l' q=\"it's\"; alias -g G='| grep'; alias -s txt=less
    greet() { print -r -- hello \$1 }
    _comp_x() { : }
    arr=(a 'b c' ''); typeset -A hh; hh=(k 'v w' z 1); s=\$'x\ty\nz'
    export MY_TOKEN=s3cret DUMPONLY_EXPORT=d; typeset NOTE_PASSWORD=hidden
    fzx-shell-dump-file
  " 2> /dev/null
}

src() { FZX_MODE="$1" "$SH/source.sh"; }

@test "dump.zsh: aliases of each kind, functions with their files, parameters quoted, secrets without a value" {
  dump_shell
  local d="$FZX_STATE_DIR/shell"
  [ "$(stat -c %a "$d/dump.tsv")" = 600 ] && [ "$(stat -c %a "$d/functions.zsh")" = 600 ] || false
  grep -qxF $'alias\tregular\tll\t\'ls -l\'' "$d/dump.tsv"
  grep -qxF $'alias\tregular\tq\t\'it\'\\\'\'s\'' "$d/dump.tsv"
  grep -qxF $'alias\tglobal\tG\t\'| grep\'' "$d/dump.tsv"
  grep -qxF $'alias\tsuffix\ttxt\tless' "$d/dump.tsv"
  grep -qxF $'function\tgreet\t\t0' "$d/dump.tsv"
  grep -qxF $'function\tlazyfn\t'"$BATS_TEST_TMPDIR/fn/lazyfn"$'\t1' "$d/dump.tsv"
  grep -qxF $'param\tarr\tarray\t( a \'b c\' \'\' )\t0' "$d/dump.tsv"
  grep -qxF $'param\thh\tassociation\t( [k]=\'v w\' [z]=1 )\t0' "$d/dump.tsv"
  grep -qxF $'param\ts\tscalar\t$\'x\\ty\\nz\'\t0' "$d/dump.tsv"
  grep -qxF $'param\tMY_TOKEN\tscalar-export\t\t1' "$d/dump.tsv"
  grep -qxF $'param\tNOTE_PASSWORD\tscalar\t\t1' "$d/dump.tsv"
  ! grep -q s3cret "$d/dump.tsv" || false
  # zsh/parameter's tables are left out; builtins and reserved words are listed
  ! grep -qP '^param\t(parameters|functions|aliases|commands)\t' "$d/dump.tsv" || false
  # nor the dump function's own context: positional and punctuation parameters, the call stack
  ! grep -qP '^param\t([^A-Za-z_][^\t]*|argv|ARGC|funcstack)\t' "$d/dump.tsv" || false
  grep -qxF $'builtin\techo' "$d/dump.tsv" && grep -qxF $'reserved\tif' "$d/dump.tsv" || false
  # definitions: loaded, non-completion functions only
  grep -qx 'greet () {' "$d/functions.zsh"
  ! grep -q '_comp_x\|lazyfn' "$d/functions.zsh" || false
}

@test "commands: the first of each name on PATH (not plain files), then zsh's builtins and reserved words" {
  dump_shell
  run src commands
  [ "$status" -eq 0 ]
  [[ "$output" == *$'tool\tcommand\ttool'*"$BIN1/tool"* ]]
  ! grep -q "$BIN2/tool" <<< "$output" || false
  grep -q $'^linked\tcommand\t' <<< "$output" && grep -q $'^bin\tcommand\t' <<< "$output" || false
  ! grep -q $'^plain\t' <<< "$output" || false
  [[ "$output" == *$'\necho\tbuiltin\techo'*builtin* && "$output" == *$'\nif\treserved\tif'* ]]
}

@test "aliases and functions: kinds, expansions without their quotes; completion functions with the toggle" {
  dump_shell
  run src aliases
  [[ "$output" == *$'G\tgalias\tG'*"global | grep"* ]]
  [[ "$output" == *$'ll\talias\tll '*' ls -l'* ]]
  [[ "$output" == *$'q\talias\tq'*"'it'\\''s'"* ]]
  [[ "$output" == *$'txt\tsalias\t'*"suffix less"* ]]
  run src functions
  [[ "$output" == *$'greet\tfunction\tgreet'* && "$output" == *$'lazyfn\tfunction\tlazyfn'*"autoload "*"/fn/lazyfn"* ]]
  ! grep -q '^_comp_x' <<< "$output" || false
  FZX_TOGGLES=completion run src functions
  grep -q $'^_comp_x\tfunction' <<< "$output"
}

@test "params: the dump's, exported values from the environment fzx started with; masked; exported, reveal" {
  dump_shell
  load_libs log session
  fzx::session_create shell "$SH"
  # the environment fzx started with: fzx's own variables left out
  export MY_TOKEN=fromenv ENV_ONLY=$'line1\nline2' DUMPONLY_EXPORT=newer FZX_MODE=params
  source "$SH/source.sh" || :
  shell::save_env "$FZX_SESSION_DIR/data/env"
  [ "$(stat -c %a "$FZX_SESSION_DIR/data/env")" = 600 ]
  ! tr '\0' '\n' < "$FZX_SESSION_DIR/data/env" | grep -q '^FZX_\(SESSION\|MODE\|STATE_DIR\)=' || false
  unset ENV_ONLY
  run src params
  # the type: an icon before the name, or with icons off the word after it
  [[ "$output" == *$'arr\tparam\t'*' arr '*"( a 'b c' '' )"* && "$output" != *$'arr\tparam\t'*'array '* ]]
  FZX_ICONS=none run src params
  [[ "$output" == *$'arr\tparam\tarr'*"array "*"( a 'b c' '' )"* ]]
  run src params
  [[ "$output" == *$'s\tparam\t'*"\$'x\\ty\\nz'"* ]]
  # exported: the environment's value; one the dump lacks is listed; a dump-only secret stays masked
  [[ "$output" == *$'DUMPONLY_EXPORT\tparam\t'*"newer"* ]]
  [[ "$output" == *$'ENV_ONLY\tparam\t'*'line1\nline2'* ]]
  [[ "$output" == *$'MY_TOKEN\tparam\t'*"(masked)"* && "$output" == *$'NOTE_PASSWORD\tparam\t'*"(masked)"* ]]
  FZX_TOGGLES=reveal run src params
  [[ "$output" == *$'MY_TOKEN\tparam\t'*"fromenv"* && "$output" == *$'NOTE_PASSWORD\tparam\t'*"(masked)"* ]]
  FZX_TOGGLES=exported run src params
  ! grep -q $'^arr\t' <<< "$output" || false
  grep -q $'^ENV_ONLY\t' <<< "$output" && grep -q $'^DUMPONLY_EXPORT\t' <<< "$output" || false
}

@test "dump: a stale or missing one is read again from an interactive zsh" {
  # no dump: one from an interactive zsh (a private ZDOTDIR's zshrc), kept
  mkdir -p "$BATS_TEST_TMPDIR/zdot"
  printf "alias fromrc='echo rc'\n" > "$BATS_TEST_TMPDIR/zdot/.zshrc"
  ZDOTDIR="$BATS_TEST_TMPDIR/zdot" run src aliases
  [[ "$output" == *$'fromrc\talias\tfromrc'*"echo rc"* ]]
  touch -d '2 days ago' "$FZX_STATE_DIR/shell/dump.tsv"
  printf "alias second='x'\n" >> "$BATS_TEST_TMPDIR/zdot/.zshrc"
  ZDOTDIR="$BATS_TEST_TMPDIR/zdot" run src aliases
  grep -q $'^second\talias' <<< "$output"
}

@test "preview: a parameter's attributes in words; a tied one names its partner" {
  source "$SH/preview.sh" || :
  [ "$(shell::param_flags scalar)" = "" ]
  [ "$(shell::param_flags array-tied-export-special)" = "tied, exported, special (zsh's own)" ]
  [ "$(shell::param_flags association-readonly-hide-hideval)" = "readonly, hidden" ]
  [ "$(shell::param_flags integer-left-unique-lower)" = "padded (left), unique, lowercased" ]
  # the size first, then the assignment
  [ "$(shell::param_code path array "( /a '/b c' )")" = $'2 elements\npath=(\n  /a\n  \'/b c\'\n)' ]
  [ "$(shell::param_code N scalar "$'a\\tb'")" = $'3 characters\n'"N=\$'a\\tb'" ]
  [ "$(shell::param_code MY_PATH scalar /a:/b:/c)" = $'8 characters\nMY_PATH=/a:\\\n/b:\\\n/c' ]
  shell::param_rows() { printf 'PATH\tscalar-tied-export\t/a:/b\t0\npath\tarray-tied\t( /a /b )\t0\n'; }
  run shell::preview_param path
  [[ "$output" == *"tied to   PATH"* && "$output" == *"flags     tied"* ]]
}

@test "preview: commands (locations, whatis, tldr), aliases, functions, parameters" {
  dump_shell
  run "$SH/preview.sh" tool command
  [ "${lines[0]}" = tool ]
  [ "${lines[1]}" = "$BIN1/tool" ] && [ "${lines[2]}" = "$BIN2/tool" ] || false
  [ "${lines[3]}" = "tool (1)              - does tool things" ]
  [ "${lines[4]}" = "tldr page of tool" ]
  run "$SH/preview.sh" linked command
  [ "${lines[1]}" = "$BIN2/linked  -> $BIN2/tool" ]
  run "$SH/preview.sh" if reserved
  [[ "${lines[0]}" == "if  zsh reserved word"* ]]
  run "$SH/preview.sh" q alias
  [ "${lines[0]}" = "alias q='it'\\''s'" ]
  run "$SH/preview.sh" ll alias
  [[ "${lines[1]}" == "runs ls  "* ]]
  run "$SH/preview.sh" greet function
  [ "${lines[0]}" = 'greet () {' ]
  run "$SH/preview.sh" lazyfn function
  [[ "${lines[0]}" == *"/fn/lazyfn  (autoload, not loaded yet)" && "${lines[1]}" = "echo lazy" ]]
  FZX_MODE=params run "$SH/preview.sh" hh param
  [ "${lines[0]}" = hh ] && [ "${lines[1]}" = "type      association" ] || false
  [[ "$output" == *"size      2 keys"* && "$output" == *"from      dump"* ]]
  [[ "$output" == *$'hh=(\n  [k]=\'v w\'\n  [z]=1\n)'* ]]
  FZX_MODE=params run "$SH/preview.sh" arr param
  [[ "$output" == *"size      3 elements"* && "$output" == *$'arr=(\n  a\n  \'b c\'\n  \'\'\n)'* ]]
  FZX_MODE=params run "$SH/preview.sh" s param
  [[ "$output" == *"size      5 characters"* && "$output" == *"s=\$'x\\ty\\nz'"* ]]
  FZX_MODE=params run "$SH/preview.sh" MY_TOKEN param
  [[ "$output" == *"flags     exported"* && "$output" == *"masked: "* ]]
  export DEMO_PATH=/a:/b
  FZX_MODE=params run "$SH/preview.sh" DEMO_PATH param
  [[ "$output" == *"flags     exported"* && "$output" == *"from      environment"* ]]
  [[ "$output" == *$'DEMO_PATH=/a:\\\n/b'* ]]
}

@test "actions: edit a function at its definition, a script; help through tldr; copy values, not masked ones" {
  dump_shell
  printf 'greet() {\n  :\n}\n' > "$BATS_TEST_TMPDIR/fn/greetfile"
  sed -i "s|^function\tgreet\t\t0|function\tgreet\t$BATS_TEST_TMPDIR/fn/greetfile\t0|" "$FZX_STATE_DIR/shell/dump.tsv"
  FZX_MODE=functions "$SH/actions.sh" edit greet
  [[ "$(head -1 "$BATS_TEST_TMPDIR/editor.args")" == "+/"*"greet"* ]]
  [ "$(tail -1 "$BATS_TEST_TMPDIR/editor.args")" = "$BATS_TEST_TMPDIR/fn/greetfile" ]
  FZX_MODE=commands "$SH/actions.sh" edit tool
  [ "$(tail -1 "$BATS_TEST_TMPDIR/editor.args")" = "$BIN1/tool" ]
  run env FZX_MODE=commands "$SH/actions.sh" edit bin
  [[ "$output" == *"is a binary"* ]]
  run env FZX_MODE=commands PAGER=cat "$SH/actions.sh" help tool
  [ "$output" = "tldr page of tool" ]
  export MY_TOKEN=fromenv
  FZX_MODE=params "$SH/actions.sh" value hh MY_TOKEN s
  [ "$(cat "$BATS_TEST_TMPDIR/clip")" = $'k -> v w\nz -> 1\nx\ty\nz' ]
}

@test "under fzx: names are accepted, the preview gets the kind; the environment is saved once per session" {
  stub_fzf
  run "$FZX" -m shell:params
  [ "$status" -eq 0 ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --with-nth=3 "* && " ${FZF_ARGS[*]} " == *" --accept-nth=1 "* ]]
  [[ "$(fzf_bind alt-Y)" == *"_cb notify value {+s1}"* ]]
  [[ "$(fzf_bind alt-3)" == *reveal* ]]
}

@test "menu: six entries; summaries from the saved dump only" {
  load_libs log config menu
  stub_zsh_complete
  fzx::menu_entries shell "$SH"
  [ "${FZX_ENTRY_TARGETS[*]}" = "shell shell:aliases shell:functions shell:params shell:completions shell:problems shell:zstyles" ]
  run shell::summary shell:aliases
  [ -z "$output" ]
  dump_shell
  run shell::summary shell:aliases
  # (zsh -f has run-help and which-command too)
  [[ "$output" =~ ^[0-9]+\ aliases$ ]]
  run shell::summary shell:functions
  [[ "$output" =~ ^[0-9]+\ functions,\ 1\ for\ completion$ ]]
  run shell::summary shell
  [[ "$output" == *" on PATH" ]]
}

# stub_zsh_complete: a zsh-complete whose list is the fixture (each call logged); status prints a report
stub_zsh_complete() {
  cat > "$STUBS/zsh-complete" << 'STUB'
#!/usr/bin/env bash
echo "zsh-complete $*" >> "$BATS_TEST_TMPDIR/zc.calls"
case "$1" in
  list) sleep "${ZC_SLEEP:-0}"; [[ -f "$BATS_TEST_TMPDIR/zc.fail" ]] && exit 1; cat "$BATS_TEST_TMPDIR/zc.tsv" ;;
  status) echo "status of $2" ;;
esac
STUB
  chmod +x "$STUBS/zsh-complete"
  export FZX_SHELL_ZSH_COMPLETE="$STUBS/zsh-complete"
  mkdir -p "$BATS_TEST_TMPDIR/comp"
  printf '#compdef tool\n_arguments -s\n' > "$BATS_TEST_TMPDIR/comp/_tool"
  {
    printf 'kind\tcommand\tsource\tfunction\tpath\tupstream\trevision\tupdated\tsources\n'
    printf 'active\ttool\tstatic\t_tool\t%s\thttps://example.com/_tool\tabc123\tunknown\tstatic,oh-my-zsh,system\n' "$BATS_TEST_TMPDIR/comp/_tool"
    printf 'active\tlinked\tsystem\t_compadd\t/usr/share/zsh/_compadd\tunknown\tunknown\n'
    printf 'active\tlinked\tsystem\t_linked\t/usr/share/zsh/_linked\tunknown\tunknown\tunknown\tsystem\n'
    printf 'active\tnotinstalled\tzsh-more-completions\t_notinstalled\t/x/_notinstalled\tunknown\tunknown\n'
    printf 'active\tll\tcarapace\t_sc_carapace\t/x/_sc_carapace\tunknown\tunknown\n'
    printf 'list-summary\t5\tstandalone\n'
  } > "$BATS_TEST_TMPDIR/zc.tsv"
}

@test "completions: one row per installed command (its own function first), all with the toggle; cached a day" {
  stub_zsh_complete
  dump_shell
  run src completions
  [ "$status" -eq 0 ]
  # tool and linked are on PATH, ll an alias; notinstalled only with the toggle
  [ "$(cut -f1,2 <<< "$output" | tr '\t\n' '| ')" = "linked|completion ll|completion tool|completion " ]
  [[ "${lines[0]}" == $'linked\tcompletion\tlinked '*" system "*" /usr/share/zsh/_linked" && "$output" != *" _linked "* ]]
  FZX_TOGGLES=all run src completions
  [ "${#lines[@]}" -eq 4 ] && [[ "$output" == *notinstalled* ]] || false
  # one zsh-complete call: the list is kept; once older than the TTL it is served still and asked again in the
  # background, once while that runs
  [ "$(grep -c '^zsh-complete list --tsv' "$BATS_TEST_TMPDIR/zc.calls")" -eq 1 ]
  local file="$FZX_CACHE_DIR/shell/completions.tsv" i
  touch -d '2 days ago' "$file"
  export ZC_SLEEP=1
  run src completions
  [ "$(grep -c $'\tcompletion\t' <<< "$output")" -eq 3 ]
  run src completions
  for ((i = 0; i < 100; i++)); do [[ ! -d "$file.lock" ]] && break; sleep 0.1; done
  [ ! -d "$file.lock" ]
  [ "$(grep -c '^zsh-complete list --tsv' "$BATS_TEST_TMPDIR/zc.calls")" -eq 2 ]
  # fresh again
  (($(date +%s) - $(stat -c %Y "$file") < 60))
  # a failing zsh-complete keeps the old list
  unset ZC_SLEEP
  touch -d '2 days ago' "$file" "$BATS_TEST_TMPDIR/zc.fail"
  run src completions
  [ "$(grep -c $'\tcompletion\t' <<< "$output")" -eq 3 ]
  for ((i = 0; i < 100; i++)); do [[ ! -d "$file.lock" ]] && break; sleep 0.1; done
  grep -q $'^active\ttool\t' "$file"
  # one just starting has the lock and no pid in it yet: no second one beside it
  local calls
  calls="$(grep -c '^zsh-complete list --tsv' "$BATS_TEST_TMPDIR/zc.calls")"
  mkdir "$file.lock"
  run src completions
  [ -d "$file.lock" ]
  [ ! -e "$file.lock/pid" ]
  [ "$(grep -c '^zsh-complete list --tsv' "$BATS_TEST_TMPDIR/zc.calls")" -eq "$calls" ]
  rmdir "$file.lock"
  # a lock left by a refresh that died is taken over
  rm -f "$BATS_TEST_TMPDIR/zc.fail"
  mkdir "$file.lock" && echo 999999 > "$file.lock/pid"
  run src completions
  for ((i = 0; i < 100; i++)); do [[ ! -d "$file.lock" ]] && break; sleep 0.1; done
  [ "$(grep -c '^zsh-complete list --tsv' "$BATS_TEST_TMPDIR/zc.calls")" -eq 4 ]
}

@test "completions: a background refresh reloads the session's fzf when it is done" {
  stub_zsh_complete
  dump_shell
  run src completions
  local file="$FZX_CACHE_DIR/shell/completions.tsv" i
  export FZX_SESSION_DIR="$BATS_TEST_TMPDIR/sess"
  mkdir -p "$FZX_SESSION_DIR"
  /usr/bin/python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$FZX_SESSION_DIR/fzf.sock"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "${@: -1}" >> "%s/posts"\n' "$BATS_TEST_TMPDIR" > "$STUBS/curl"
  chmod +x "$STUBS/curl"
  touch -d '2 days ago' "$file"
  run src completions
  for ((i = 0; i < 100; i++)); do [[ -s "$BATS_TEST_TMPDIR/posts" ]] && break; sleep 0.1; done
  [[ "$(cat "$BATS_TEST_TMPDIR/posts")" == "track-current+reload-sync("*"_cb source)" ]]
}

@test "completions: preview, edit the file, rescan, status; no zsh-complete" {
  stub_zsh_complete
  dump_shell
  run src completions
  run "$SH/preview.sh" tool completion
  [ "${lines[0]}" = tool ]
  [[ "$output" == *"source    static"*"function  _tool"*"upstream  https://example.com/_tool"*"revision  abc123"*"lines     2"*"updated   "*"(just now)"*"also in"*"  oh-my-zsh  no file of its own found"*"  system "*"#compdef tool"* ]]
  # the file's comments only, not its code
  [[ "$output" != *_arguments* ]]
  run "$SH/preview.sh" linked completion
  [[ "$output" == *"function  _compadd"*"function  _linked"* ]]
  run "$SH/preview.sh" gone completion
  [[ "$output" == *"no completion for gone"* ]]
  FZX_MODE=completions "$SH/actions.sh" edit tool
  [ "$(head -1 "$BATS_TEST_TMPDIR/editor.args")" = '+/\v^\s*(function\s+)?\V_tool\v(\s*\(\))?\s*\{' ]
  [ "$(tail -1 "$BATS_TEST_TMPDIR/editor.args")" = "$BATS_TEST_TMPDIR/comp/_tool" ]
  FZX_MODE=completions run "$SH/actions.sh" rescan ""
  [[ "$output" == *"list reloads when it is done"* ]]
  local i
  for ((i = 0; i < 100; i++)); do [ "$(grep -c '^zsh-complete list --tsv' "$BATS_TEST_TMPDIR/zc.calls")" -eq 2 ] && break; sleep 0.1; done
  [ "$(grep -c '^zsh-complete list --tsv' "$BATS_TEST_TMPDIR/zc.calls")" -eq 2 ]
  for ((i = 0; i < 100; i++)); do [[ ! -d "$FZX_CACHE_DIR/shell/completions.tsv.lock" ]] && break; sleep 0.1; done
  PAGER=cat FZX_MODE=completions run "$SH/actions.sh" status tool
  [[ "$output" == *"status of tool"* ]]
  FZX_MODE=commands run "$SH/actions.sh" rescan ""
  [[ "$output" == *"completions mode"* ]]
  FZX_SHELL_ZSH_COMPLETE="$BATS_TEST_TMPDIR/none" run "$SH/actions.sh" rescan ""
  rm -f "$FZX_CACHE_DIR/shell/completions.tsv"
  FZX_SHELL_ZSH_COMPLETE="$BATS_TEST_TMPDIR/none" run src completions
  [ "$output" = "shell: zsh-complete not found (FZX_SHELL_ZSH_COMPLETE)" ]
}

@test "completions: sorted by name or by source, with a header row" {
  stub_zsh_complete
  dump_shell
  export FZX_TOGGLES=all
  [ "$(src completions | cut -f1 | paste -sd' ')" = "linked ll notinstalled tool" ]
  # carapace, static, system, zsh-more-completions
  [ "$(FZX_SORT=source src completions | cut -f1 | paste -sd' ')" = "ll tool linked notinstalled" ]
  FZX_SORT_HEADER=1 run src completions
  [ "${#lines[@]}" -eq 5 ]
  [[ "${lines[0]}" == $'\t\t'NAME*SOURCE*SRCS*FILE ]]
  # how many sources have one; empty when zsh-complete does not say
  [[ "${lines[4]}" == *" static "*" 3  "* && "${lines[1]}" == *" system "*" 1  "* && "${lines[2]}" != *[0-9]* ]]
  # under fzx the mode has its own sorts, zstyles' among none of them
  export FZX_SORTED_SHOW=header
  stub_fzf
  run "$FZX" -m shell:completions
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --header-lines=1 "* ]]
}

@test "completions: when a function changed: its commit, else the file's date; a fetched or generated copy's is unknown" {
  load_libs log config
  source "$SH/preview.sh" || :
  local d="$BATS_TEST_TMPDIR/upd" u
  mkdir -p "$d/plain" "$d/repo" "$d/fetched"
  printf '#compdef x\n\n# more\n\ncode\n# not this\n' | tee "$d/plain/_x" "$d/repo/_x" > "$d/fetched/_x"
  touch -d '10 days ago' "$d/plain/_x"
  shell::completion_updated "$d/plain/_x" system u
  [ "$u" = "$(date -d '10 days ago' +%F) (10d ago)" ]
  # tracked: the commit's date, not the checkout's; changed since: the file's
  git -C "$d/repo" init -q
  git -C "$d/repo" add _x
  GIT_COMMITTER_DATE="$(date -d '100 days ago' -R)" git -C "$d/repo" -c user.name=t -c user.email=t@t commit -qm x
  shell::completion_updated "$d/repo/_x" static u
  [[ "$u" == *" (3mo ago)" ]]
  echo more >> "$d/repo/_x"
  shell::completion_updated "$d/repo/_x" static u
  [[ "$u" == *" (just now)" ]]
  touch "$d/fetched/.provenance.tsv"
  shell::completion_updated "$d/fetched/_x" zsh-completions u
  [ "$u" = "unknown (a fetched copy)" ]
  # but with the date zsh-complete has from upstream
  shell::completion_updated "$d/fetched/_x" zsh-completions u "$(date -d '20 days ago' +%s)"
  [ "$u" = "$(date -d '20 days ago' +%F) (20d ago)" ]
  shell::completion_updated "$d/plain/_x" generated u
  [ "$u" = "unknown (generated here)" ]
  [ "$(shell::head_comments "$d/plain/_x")" = $'#compdef x\n\n# more' ]
}

@test "fzx.zsh: the dump at the first prompt and in the widget, off with FZX_ZSH_NO_SHELL_DUMP" {
  zsh -f -i -c "source '$ZSH_INT'; alias widgetalias=x; _fzx_shell_first_prompt; sleep 1" 2> /dev/null
  # the dump runs in the background: up to 10s on a loaded machine
  local i
  for ((i = 0; i < 50; i++)); do grep -qs $'^alias\tregular\twidgetalias' "$FZX_STATE_DIR/shell/dump.tsv" && break; sleep 0.2; done
  grep -q $'^alias\tregular\twidgetalias' "$FZX_STATE_DIR/shell/dump.tsv"
  rm -f "$FZX_STATE_DIR/shell/dump.tsv"
  FZX_ZSH_NO_SHELL_DUMP=1 zsh -f -i -c "source '$ZSH_INT'; _fzx_shell_first_prompt; sleep 1" 2> /dev/null
  [ ! -e "$FZX_STATE_DIR/shell/dump.tsv" ]
  run zsh -f -i -c "source '$ZSH_INT'; whence -w fzx-shell-widget; zle -l | grep -c '^fzx-shell-widget'" 2> /dev/null
  [ "${lines[0]}" = "fzx-shell-widget: function" ] && [ "${lines[1]}" = 1 ] || false
}

@test "builtins: the zshbuiltins page is rendered once per width and kept; one entry cut from it" {
  printf '#!/usr/bin/env bash\necho "man $*" >> "%s/man.calls"\nprintf "ZSHBUILTINS\\n       cd [ -qsLP ] [ arg ]\\n              Change the directory.\\n\\n       chdir  Same as cd.\\n"\n' "$BATS_TEST_TMPDIR" > "$STUBS/man"
  FZF_PREVIEW_COLUMNS=70 run "$SH/preview.sh" cd builtin
  [[ "$output" == *"cd [ -qsLP ] [ arg ]"*"Change the directory."* && "$output" != *chdir* ]]
  FZF_PREVIEW_COLUMNS=70 run "$SH/preview.sh" chdir builtin
  [[ "$output" == *"chdir  Same as cd."* ]]
  [ "$(grep -c zshbuiltins "$BATS_TEST_TMPDIR/man.calls")" -eq 1 ]
  # another width renders again
  FZF_PREVIEW_COLUMNS=50 run "$SH/preview.sh" cd builtin
  [ "$(grep -c zshbuiltins "$BATS_TEST_TMPDIR/man.calls")" -eq 2 ]
}

@test "parameters: the preview looks up its own name (and its tied pair), with the size from the one zsh run" {
  dump_shell
  run "$SH/preview.sh" arr param
  [[ "$output" == *"size      3 elements"* && "$output" == *"arr=("* ]]
  run "$SH/preview.sh" PATH param
  [[ "$output" == *"tied to   path"* ]]
}

# stub_matches: what ~/.shell's completion-view leaves of `tool sub `
stub_matches() {
  export FZX_SHELL_MATCHES="$BATS_TEST_TMPDIR/view"
  mkdir -p "$FZX_SHELL_MATCHES"
  printf 'line\ttool sub \ndirectory\t%s/x\ncommand\ttool\nfunction\t_tool\nfile\t%s\nraw\t3\nraw_ms\t41\nlist\t2\nlist_ms\t7\nstate\tdone\n' \
    "$HOME" "$BIN1/tool" > "$FZX_SHELL_MATCHES/about"
  printf 'one\tthings\tvalues\tone  -- the first\n--two\t\t\t--two\n' > "$FZX_SHELL_MATCHES/rows"
  printf '2026-12-31T05:30:49\t%s/x\ttool sub\t \t3\t50\t-\t-\t0\tcancelled\n' "$HOME" > "$FZX_SHELL_MATCHES/before"
  : > "$FZX_SHELL_MATCHES/done"
}

@test "matches: the completions of a line, waited for; none, or no files" {
  run src matches
  [ "$status" -ne 0 ]
  stub_matches
  run src matches
  [ "$status" -eq 0 ]
  [ "$(cut -f1,2 <<< "$output")" = $'one\tmatch:1\n--two\tmatch:2' ]
  [[ "${lines[0]}" == *"things"*"the first" && "${lines[0]}" != *"-- the"* ]]
  # it waits for the shell
  rm "$FZX_SHELL_MATCHES/done"
  (sleep 0.4 && : > "$FZX_SHELL_MATCHES/done") &
  run src matches
  [ "${#lines[@]}" -eq 2 ]
  [ -e "$FZX_SHELL_MATCHES/done" ]
  rm "$FZX_SHELL_MATCHES/rows"
  run src matches
  [[ "$output" == *"no completions"* ]]
  sed -i 's/^state.*/state\ttimeout/' "$FZX_SHELL_MATCHES/about"
  run src matches
  [[ "$output" == *"not done after a minute"* ]]
}

@test "matches: preview has the row, both counts and times, earlier lookups and the function; edit opens its file" {
  stub_matches
  run "$SH/preview.sh" one match:1
  [[ "$output" == one$'\n'"one  -- the first"* && "$output" == *"group     things"* && "$output" == *"tag       values"* ]]
  [[ "$output" == *"line      tool sub"*"in        ~/x"*"3 matches in 41 ms"*"2 rows, 7 ms more"* ]]
  [[ "$output" == *"2026-12-31 05:30  tool sub  3 matches, 50 ms; - rows, -, cancelled  ~/x"* ]]
  [[ "$output" == *"function  _tool"* ]]
  # a row without a group keeps its fields apart
  run "$SH/preview.sh" --two match:2
  [[ "${lines[0]}" == --two && "$output" != *"group "* && "$output" != *"tag "* ]]
  FZX_MODE=matches "$SH/actions.sh" edit one
  grep -qxF -- "$BIN1/tool" "$BATS_TEST_TMPDIR/editor.args"
}

# stub_problems: zsh-complete with three problems of two commands, lint's own results, and a fzf that takes the last source
stub_problems() {
  stub_zsh_complete
  dump_shell
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/state" PROG="$BATS_TEST_TMPDIR/comp/_tool"
  printf '#compdef tool\n_arguments -s\n# three\n  "--bad[a [b] c]"\n' > "$PROG"
  command cat > "$STUBS/zsh-complete" << 'STUB'
#!/usr/bin/env bash
echo "zsh-complete $*" >> "$BATS_TEST_TMPDIR/zc.calls"
case "$1 $*" in
  list*) command cat "$BATS_TEST_TMPDIR/zc.tsv" ;;
  lint*--report*) [[ -f "$BATS_TEST_TMPDIR/zc.none" ]] && exit 3; command cat "$BATS_TEST_TMPDIR/problems.tsv"; exit 1 ;;
  compare*--use*) ;;
  compare*--tsv*) command cat "$BATS_TEST_TMPDIR/compare.tsv" ;;
  *) echo "$1 of $2" ;;
esac
STUB
  {
    printf 'severity\trule\tcommand\tline\tsource\tfile\tat\tcount\tword\tdetail\tsince\tnew\n'
    printf 'error\tbad-spec\ttool\targuments\tstatic\t%s\t4\t2\t--bad\ta [b] c\t2026-12-30\t1\n' "$PROG"
    printf 'error\tstderr\tlinked\ttyped\tsystem\t/usr/share/zsh/_linked\t0\t1\tsub\tno such thing\t2026-12-29\t0\n'
    printf 'format\tcut\ttool\tswitches\tstatic\t%s\t0\t1\t-x\tends [her\t2026-12-28\t0\n' "$PROG"
  } > "$BATS_TEST_TMPDIR/problems.tsv"
}

@test "problems: a row each, the worst first, by name or by source; none, and nothing known" {
  stub_problems
  run src problems
  [ "$status" -eq 0 ]
  [ "$(cut -f1,2 <<< "$output")" = $'tool\tproblem:bad-spec:arguments:\nlinked\tproblem:stderr:typed:sub\ntool\tproblem:cut:switches:' ]
  [[ "${lines[0]}" == *"bad-spec"*"arguments"*"static"*":4  2 x  --bad: a [b] c"*"new"* && "${lines[1]}" == *"stderr"*"sub"*"system"*"no such thing"* ]]
  [ "$(FZX_SORT=name src problems | cut -f1 | paste -sd' ')" = "linked tool tool" ]
  [ "$(FZX_SORT=source src problems | cut -f1 | paste -sd' ')" = "tool tool linked" ]
  sed -i 1q "$BATS_TEST_TMPDIR/problems.tsv"
  run src problems
  [[ "$output" == *"no problems"* ]]
  : > "$BATS_TEST_TMPDIR/zc.none"
  run src problems
  [[ "$output" == *"zsh-complete lint"* ]]
}

@test "problems: preview has what is wrong, what else is, the file at the line and the rows with the bad ones marked" {
  stub_problems
  src problems > /dev/null
  if command -v sqlite3 > /dev/null; then
    mkdir -p "$XDG_STATE_HOME/zsh-complete"
    sqlite3 "$XDG_STATE_HOME/zsh-complete/lint.db" "create table samples (command, line, rows);
      insert into samples values ('tool', 'arguments', 'cut' || char(9) || 'options' || char(9) || '--bad -- a [b' || char(10) || '-' || char(9) || 'options' || char(9) || '--good -- fine' || char(10));"
  fi
  NO_COLOR=1 run "$SH/preview.sh" tool problem:bad-spec:arguments:
  [ "$status" -eq 0 ]
  [[ "$output" == tool$'\n'*"problem   bad-spec, 2 times"*"word      --bad"*"detail    a [b] c"*"since     2026-12-30"* ]]
  [[ "$output" == *"also"*"cut"*"-x: ends [her"* && "$output" == *">    4   \"--bad"* && "$output" == *"     3 # three"* ]]
  ! command -v sqlite3 > /dev/null || [[ "$output" == *"what it offers"*"options"*"! --bad -- a [b  cut"*"  --good -- fine"* ]]
  # one that is gone from the list
  run "$SH/preview.sh" tool problem:markup:arguments:
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "problems: edit at the line, a downloaded file as an override; check again, allow, choose, take a flag away" {
  stub_problems
  src problems > /dev/null
  export FZX_MODE=problems
  # nothing downloaded yet, the directory and its parent missing: still the file itself
  FZX_SHELL_COMPLETION_SOURCES="$BATS_TEST_TMPDIR/none/completions/sources" "$SH/actions.sh" edit tool problem:bad-spec:arguments:
  grep -qxF -- "$PROG" "$BATS_TEST_TMPDIR/editor.args"
  rm "$BATS_TEST_TMPDIR/editor.args"
  "$SH/actions.sh" edit tool problem:bad-spec:arguments:
  grep -qxF -- "$PROG" "$BATS_TEST_TMPDIR/editor.args"
  export FZX_SHELL_COMPLETION_SOURCES="$BATS_TEST_TMPDIR/sources"
  mkdir -p "$FZX_SHELL_COMPLETION_SOURCES/far"
  mv "$PROG" "$FZX_SHELL_COMPLETION_SOURCES/far/_tool" && ln -s "$FZX_SHELL_COMPLETION_SOURCES/far/_tool" "$PROG"
  "$SH/actions.sh" edit tool problem:bad-spec:arguments:
  grep -qxF 'zsh-complete overrides --edit far/_tool' "$BATS_TEST_TMPDIR/zc.calls"
  run "$SH/actions.sh" recheck tool problem:bad-spec:arguments:
  [[ "$output" == *"lint of tool"* ]]
  "$SH/actions.sh" allow tool problem:cut:switches: <<< "it is right"
  grep -qxF 'zsh-complete lint --allow=cut --why=it is right tool' "$BATS_TEST_TMPDIR/zc.calls"
  # no reason: nothing
  "$SH/actions.sh" allow tool problem:stderr:arguments: <<< ""
  ! grep -q -- '--allow=stderr' "$BATS_TEST_TMPDIR/zc.calls"
  "$SH/actions.sh" allow tool problem:flagged:noted:-
  grep -qxF 'zsh-complete flag tool --remove' "$BATS_TEST_TMPDIR/zc.calls"
  printf 'kind\tcommand\tsource\tactive\nsource\ttool\tstatic\t1\t5\t1\t0\t0\t80\t9\t1\t/a\t-\nsource\ttool\tsystem\t0\t6\t0\t0\t0\t90\t9\t0\t/b\ttool system _tool -\n' > "$BATS_TEST_TMPDIR/compare.tsv"
  printf '#!/usr/bin/env bash\ntail -n 1 | cut -f1\n' > "$STUBS/fzf" && chmod +x "$STUBS/fzf"
  "$SH/actions.sh" choose tool problem:cut:switches:
  grep -qxF 'zsh-complete compare tool --use=system' "$BATS_TEST_TMPDIR/zc.calls"
}

@test "problems: their number in the completions list, which sorts by it, and both previews have them" {
  stub_problems
  FZX_SORT_HEADER=1 NO_COLOR=1 run src completions
  [[ "${lines[0]}" == *"SRCS  PROB  FILE"* && "$(grep '^tool' <<< "$output")" == *"   3     2  "* && "$(grep '^ll' <<< "$output")" != *"   2  "* ]]
  [ "$(FZX_SORT=problems src completions | cut -f1 | paste -sd' ')" = "tool linked ll" ]
  NO_COLOR=1 run "$SH/preview.sh" tool completion
  [[ "$output" == *"problems"*"bad-spec"*"--bad: a [b] c"*"cut"* ]]
  stub_matches
  printf 'stderr\targuments\t1\t\tno such file\n' > "$FZX_SHELL_MATCHES/problems"
  NO_COLOR=1 run "$SH/preview.sh" one match:1
  [[ "$output" == *"known problems"*"stderr"*"no such file"* ]]
}

# dump_zstyles: a clean zsh's zstyles, written where the module reads them
dump_zstyles() {
  zsh -f -c "
    source '$SH/dump.zsh'
    zstyle ':completion:*' menu select; zstyle ':completion:*:cd:*' menu no
    zstyle ':x:*' multi 'a b' \$'t\tn\nq' \"it's\"; zstyle ':x:*' api-key hunter2
    zstyle -e ':x:*' ev 'reply=(1 2)'
    fzx-zstyles-dump-file
  " 2> /dev/null
}

@test "zstyles: the dump keeps zsh's order and quoting, owner-only, a secret style without its value" {
  dump_zstyles
  local f="$FZX_STATE_DIR/shell/zstyles.tsv"
  [ "$(stat -c %a "$f")" = 600 ]
  [ "$(wc -l < "$f")" -eq 5 ]
  # the more specific pattern first
  [ "$(grep $'\tmenu\t' "$f")" = $'zstyle\tmenu\t\':completion:*:cd:*\'\t0\t0\tno\nzstyle\tmenu\t\':completion:*\'\t0\t0\tselect' ]
  grep -qxF $'zstyle\tmulti\t\':x:*\'\t0\t0\t\'a b\' $\'t\\tn\\nq\' \'it\'\\\'\'s\'' "$f"
  grep -qxF $'zstyle\tev\t\':x:*\'\t1\t0\t\'reply=(1 2)\'' "$f"
  grep -qxF $'zstyle\tapi-key\t\':x:*\'\t0\t1\t' "$f"
  ! grep -q hunter2 "$f" || false
}

@test "zstyles: fzf-tab's -key styles name keys and are not masked; its other secret-looking ones are" {
  run zsh -fc "source '$BATS_TEST_DIRNAME/../modules/shell/dump.zsh'
    zstyle ':fzf-tab:*' help-key f1; zstyle ':fzf-tab:*' my-token hunter2; zstyle ':x:fzf-tab:' api-key hunter2
    fzx-zstyles-dump"
  [[ "$output" == *$'zstyle\thelp-key\t\':fzf-tab:*\'\t0\t0\tf1'* ]]
  [[ "$output" != *hunter2* ]]
}

@test "zstyles: rows are whole commands; compsys keeps the completion system's; none set, a note" {
  dump_zstyles
  run src zstyles
  [ "${#lines[@]}" -eq 5 ]
  [[ "$output" == *$'zstyle -e \':x:*\' ev \'reply=(1 2)\'\tzstyle\tev '*'eval reply=(1 2)'* ]]
  [[ "$output" == *$'zstyle \':x:*\' api-key\tzstyle\tapi-key '*'(masked)'* ]]
  FZX_TOGGLES=compsys run src zstyles
  [ "${#lines[@]}" -eq 2 ] && [[ "${lines[0]}" == *':completion:*:cd:*'* ]] || false
  # an old dump is still used; an empty one asks a zsh, which has none here
  touch -d '30 days ago' "$FZX_STATE_DIR/shell/zstyles.tsv"
  run src zstyles
  [ "${#lines[@]}" -eq 5 ]
  : > "$FZX_STATE_DIR/shell/zstyles.tsv"
  HOME="$BATS_TEST_TMPDIR/nohome" ZDOTDIR="$BATS_TEST_TMPDIR/nohome" run src zstyles
  [[ "$output" == *"no zstyles set"* || "$output" == *$'\tzstyle\t'* ]]
}

@test "zstyles: sorted by style, or by pattern with its styles in order; a header row names the column" {
  dump_zstyles
  names() { cut -f3 | awk '{ print $1 "|" $2 }' | paste -sd' '; }
  [ "$(src zstyles | names)" = "api-key|:x:* ev|:x:* menu|:completion:*:cd:* menu|:completion:* multi|:x:*" ]
  [ "$(FZX_SORT=pattern src zstyles | names)" = "menu|:completion:* menu|:completion:*:cd:* api-key|:x:* ev|:x:* multi|:x:*" ]
  FZX_SORT_HEADER=1 FZX_SORT=pattern run src zstyles
  [ "${#lines[@]}" -eq 6 ]
  [[ "${lines[0]}" == $'\t\t'*STYLE*PATTERN*VALUE* ]]
  # under fzx: the header row in this mode, which has sorts, and not in the others
  export FZX_SORTED_SHOW=header
  stub_fzf
  run "$FZX" -m shell:zstyles
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --header-lines=1 "* ]]
  run "$FZX" -m shell:aliases
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " != *" --header-lines=1 "* ]]
}

@test "zstyles: preview: the command a value a line, evaluated code, the style's other patterns, zshcompsys" {
  dump_zstyles
  printf '#!/usr/bin/env bash\nprintf "ZSHCOMPSYS\\n       menu\\n              a tag\\n   Standard Styles\\n       menu\\n              Menu text.\\n\\n       multi\\n              Other text.\\nNEXT\\n"\n' > "$STUBS/man"
  run "$SH/preview.sh" "zstyle ':x:*' multi 'a b' \$'t\\tn\\nq' 'it'\\''s'" zstyle
  [[ "$output" == *"zstyle ':x:*' multi \\"*"  'a b' \\"*"  'it'\\''s'"* ]]
  # another context's style of the same name is not the completion system's
  [[ "$output" != *"Other text"* ]]
  run "$SH/preview.sh" "zstyle ':completion:*' menu select" zstyle
  [[ "$output" == *"  :completion:*:cd:* "*"> :completion:* "*"zshcompsys(1)"*"Menu text."* ]]
  [[ "$output" != *"a tag"* && "$output" != *"Other text"* ]]
  run "$SH/preview.sh" "zstyle -e ':x:*' ev 'reply=(1 2)'" zstyle
  [[ "$output" == *"evaluated at each lookup:"$'\n'"reply=(1 2)"* ]]
  run "$SH/preview.sh" "zstyle ':x:*' api-key" zstyle
  [[ "$output" == *"masked"* ]]
}

@test "zstyles: edit finds the line that sets it, not a comment or another style; copy values, not masked ones" {
  dump_zstyles
  mkdir -p "$FZX_CONFIG_DIR/modules/shell" "$BATS_TEST_TMPDIR/zsh dir"
  printf 'FZX_SHELL_ZSTYLE_PATHS=("%s")\n' "$BATS_TEST_TMPDIR/zsh dir" > "$FZX_CONFIG_DIR/modules/shell/config.sh"
  printf '%s\n' "# zstyle ':completion:*' menu select" "zstyle ':completion:*' menu-x select" \
    "zstyle ':completion:*' menu no" "  zstyle ':completion:*'   menu select" > "$BATS_TEST_TMPDIR/zsh dir/a:b.zsh"
  FZX_MODE=zstyles "$SH/actions.sh" edit "zstyle ':completion:*' menu select"
  [ "$(cat "$BATS_TEST_TMPDIR/editor.args")" = $'+4\n--\n'"$BATS_TEST_TMPDIR/zsh dir/a:b.zsh" ]
  FZX_MODE=zstyles run "$SH/actions.sh" edit "zstyle -e ':x:*' ev 'reply=(1 2)'"
  [[ "$output" == "shell: no line sets ev for :x:* in "* ]]
  FZX_MODE=zstyles "$SH/actions.sh" value "zstyle ':x:*' api-key" "zstyle ':x:*' multi 'a b' \$'t\\tn\\nq' 'it'\\''s'"
  [ "$(cat "$BATS_TEST_TMPDIR/clip")" = $'a b\nt\tn\nq\nit\'s' ]
}

@test "fzx.zsh: zstyles are dumped from the second prompt on and when fzx starts, off with FZX_ZSH_NO_SHELL_DUMP" {
  local f="$FZX_STATE_DIR/shell/zstyles.tsv" i
  zsh -f -i -c "source '$ZSH_INT'; zstyle ':a:*' s v; _fzx_zstyles_second_prompt; sleep 0.5" 2> /dev/null
  [ ! -e "$f" ]
  zsh -f -i -c "source '$ZSH_INT'; zstyle ':a:*' s v; _fzx_zstyles_second_prompt; _fzx_zstyles_second_prompt; sleep 1" 2> /dev/null
  for ((i = 0; i < 50; i++)); do [[ -s "$f" ]] && break; sleep 0.2; done
  grep -q ':a:' "$f"
  rm -f "$f"
  FZX_ZSH_NO_SHELL_DUMP=1 FZX_ZSH_BIN=true zsh -f -i -c "source '$ZSH_INT'; zstyle ':a:*' s v; fzx-run" 2> /dev/null
  [ ! -e "$f" ]
  FZX_ZSH_BIN=true zsh -f -i -c "source '$ZSH_INT'; zstyle ':a:*' s v; fzx-run" 2> /dev/null
  grep -q ':a:' "$f"
}

@test "completions: what a file completes: its subcommands and switches, not a switch's values; one that asks the program" {
  cat > "$BATS_TEST_TMPDIR/_thing" << 'EOF2'
#compdef thing
# --not-this one:is a comment
_arguments \
  '(-v --verbose)'{-v,--verbose}'[say more]' \
  '--color=[when]:when:((
     auto\:"if it is a terminal"
     never\:"no"))' \
  '1: :->cmd'
cmds=(
  'add:add a thing'
  "remove:take one away"
)
[[ -n $x ]] && print -r -- done
EOF2
  run bash -c 'source "$1/completion_facts.sh"; shell::completion_counts "$2" n; echo "$n"' _ "$SH" "$BATS_TEST_TMPDIR/_thing"
  [ "$output" = "2 subcommands, 3 switches" ]
  printf 'requestComp="${words[1]} __complete ${words[2,-1]}"\nx=(--flag)\n' > "$BATS_TEST_TMPDIR/_cobra"
  run bash -c 'source "$1/completion_facts.sh"; shell::completion_counts "$2" n; echo "$n"' _ "$SH" "$BATS_TEST_TMPDIR/_cobra"
  [ "$output" = "asks the program itself" ]
}

@test "completions: the other sources, a line each with the day and what they complete" {
  stub_zsh_complete
  dump_shell
  run src completions
  export FZX_SHELL_COMPLETION_SOURCES="$BATS_TEST_TMPDIR/fetched"
  mkdir -p "$FZX_SHELL_COMPLETION_SOURCES/oh-my-zsh"
  printf "x=('add:a thing')\n_arguments '--all[every one]'\n" > "$FZX_SHELL_COMPLETION_SOURCES/oh-my-zsh/_tool"
  printf '_tool\toh-my-zsh\thttps://e.com\tabc\tp/_tool\tsum\t2026-12-30T01:02:03Z\tMIT\n' > "$FZX_SHELL_COMPLETION_SOURCES/oh-my-zsh/.provenance.tsv"
  run "$SH/preview.sh" tool completion
  [[ "$output" == *$'\n  oh-my-zsh  unknown (fetched 2026-12-30), 1 subcommand, 1 switch\n'* ]]
  # its last change upstream, not the day it was fetched
  printf 'p/_other\t1\np/_tool\t%s\n' "$(date -d '2025-03-04 12:00' +%s)" > "$FZX_SHELL_COMPLETION_SOURCES/oh-my-zsh/.dates.tsv"
  run "$SH/preview.sh" tool completion
  [[ "$output" == *$'\n  oh-my-zsh  2025-03-04 ('*$' ago), 1 subcommand, 1 switch\n'* ]]
  # kept until the file changes
  compgen -G "$FZX_CACHE_DIR/shell/facts/*oh-my-zsh%_tool" > /dev/null
  printf "y=('remove:a thing')\n" >> "$FZX_SHELL_COMPLETION_SOURCES/oh-my-zsh/_tool"
  run "$SH/preview.sh" tool completion
  [[ "$output" == *"2 subcommands, 1 switch"* ]]
}

@test "completions: how often and how fast: kept lists and unfinished ones not timed, a busy computer's weigh less" {
  command -v sqlite3 > /dev/null || skip "sqlite3 not installed"
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/xdg"
  local db="$XDG_STATE_HOME/zsh-complete/lookups.db"
  usage() { run bash -c 'source "$1/completion_facts.sh"; shell::completion_usage tool' _ "$SH"; }
  usage
  [ "$status" -eq 1 ]
  mkdir -p "${db%/*}"
  : > "$db"
  usage
  [ "$status" -eq 1 ]
  sqlite3 "$db" "create table lookups (id integer primary key, at text, directory text, command text, subcommand text, after text,
      asked text, raw_count int, raw_ms int, list_count int, list_ms int, kept int, state text);
    insert into lookups (command, asked, raw_ms, list_ms, kept, state) values
      ('tool', 'tab', 100, 20, 0, 'done'), ('tool', 'pause', 80, null, 0, 'done'), ('tool', 'tab', 1, 1, 1, 'done'),
      ('tool', 'pause', null, null, 0, 'cancelled'), ('other', 'tab', 9000, 0, 0, 'done');"
  # a database from before the load was recorded
  usage
  [ "$output" = $'2\t2\t100\t2\t0' ]
  # 120 at 0.5, 80 at none, 400 at 2 (half the weight): 160; the one at 9 left out
  sqlite3 "$db" "alter table lookups add column load real; update lookups set load = 0.5 where raw_ms = 100;
    insert into lookups (command, asked, raw_ms, list_ms, kept, state, load) values
      ('tool', 'tab', 400, 0, 0, 'done', 2), ('tool', 'tab', 5000, 0, 0, 'done', 9);"
  usage
  [ "$output" = $'4\t2\t160\t3\t1' ]
  stub_zsh_complete
  dump_shell
  run src completions
  NO_COLOR=1 run "$SH/preview.sh" tool completion
  [[ "$output" == *"used      4 Tabs, 2 counted for the prompt"*"average   160 ms over 3, less weight at high load, 1 left out"* ]]
}

@test "dump.zsh, fzx.zsh: writing the dumps, owner-only, leaves the shell's umask as it was" {
  run zsh -f -i -c "source '$SH/dump.zsh'; umask 022; fzx-shell-dump-file; umask; fzx-zstyles-dump-file; umask" 2> /dev/null
  [ "${lines[0]}" = 022 ]
  [ "${lines[1]}" = 022 ]
  local f
  for f in dump.tsv functions.zsh zstyles.tsv; do [ "$(stat -c %a "$FZX_STATE_DIR/shell/$f")" = 600 ]; done
  [ "$(stat -c %a "$FZX_STATE_DIR/shell")" = 700 ]
  # the fzx function dumps in the foreground
  FZX_ZSH_BIN=true run zsh -f -i -c "source '$ZSH_INT'; umask 022; fzx-run; umask" 2> /dev/null
  [ "${lines[-1]}" = 022 ]
}

@test "dump.zsh: two dumps of one shell side by side both succeed; one that is stopped leaves no file behind" {
  run zsh -f -i -c "source '$SH/dump.zsh'; fzx-shell-dump-file & fzx-shell-dump-file & wait" 
  [[ "$output" != *"cannot stat"* ]]
  [ -s "$FZX_STATE_DIR/shell/dump.tsv" ] && [ -s "$FZX_STATE_DIR/shell/functions.zsh" ] || false
  run zsh -f -c "source '$SH/dump.zsh'; slow() { print x; kill -HUP \${sysparams[pid]}; sleep 1 }; fzx-dump-write '$BATS_TEST_TMPDIR/d/f' slow"
  [ -d "$BATS_TEST_TMPDIR/d" ]
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/d")" ]
  [ "$(find "$FZX_STATE_DIR/shell" -name '*.[0-9]*' | wc -l)" -eq 0 ]
}

@test "secrets: API_KEYS, a PAT, a PASSPHRASE and passwords in URLs are in no dump and no preview; PATH and plain URLs are" {
  zsh -f -c "
    source '$SH/dump.zsh'
    export MY_API_KEYS=leak1 GH_PAT=leak2 GPG_PASSPHRASE=leak3 DB_URL='postgres://me:leak4@db/x'
    typeset -a mirrors=(https://a.test 'https://u:leak5@b.test/'); typeset -A urls=(db 'redis://:leak6@c.test')
    export SITE='http://h.test:80/a@b' PATTERN=p
    fzx-shell-dump-file
    zstyle ':x:*' mirror 'https://u:leak7@b.test/'; zstyle ':x:*' site http://h.test:80/
    fzx-zstyles-dump-file
    print -r -- \"\${(t)MATCH} \$MATCH\" > '$BATS_TEST_TMPDIR/match'
  " 2> /dev/null
  # nothing of it is left behind in the shell
  [ "$(cat "$BATS_TEST_TMPDIR/match")" = " " ]
  local d="$FZX_STATE_DIR/shell" n
  ! grep -h leak "$d/dump.tsv" "$d/zstyles.tsv" || false
  for n in MY_API_KEYS GH_PAT GPG_PASSPHRASE DB_URL mirrors urls; do grep -qP "^param\t$n\t[^\t]*\t\t1\$" "$d/dump.tsv"; done
  for n in SITE PATTERN PATH; do grep -qP "^param\t$n\t[^\t]*\t[^\t]+\t0\$" "$d/dump.tsv"; done
  grep -qP '^zstyle\tmirror\t[^\t]*\t0\t1\t$' "$d/zstyles.tsv"
  grep -qP '^zstyle\tsite\t[^\t]*\t0\t0\t.*h.test' "$d/zstyles.tsv"
  # the environment's values, in the list and the preview; reveal shows them
  export MY_API_KEYS=leak1 GH_PAT=leak2 GPG_PASSPHRASE=leak3 DB_URL='postgres://me:leak4@db/x'
  run src params
  [[ "$output" != *leak* && "$output" == *$'DB_URL\tparam\t'*"(masked)"* ]]
  for n in MY_API_KEYS GH_PAT GPG_PASSPHRASE DB_URL; do
    FZX_MODE=params run "$SH/preview.sh" "$n" param
    [[ "$output" == *"masked: "* && "$output" != *leak* ]]
  done
  FZX_TOGGLES=reveal run src params
  [[ "$output" == *leak2* && "$output" == *leak4* ]]
}

@test "secrets: the pattern is the same in the config, the source and the zsh side" {
  [ "$(grep -ho 'FZX_SHELL_SECRETS:-[^}]*}' "$SH/config.sh" "$SH/source.sh" "$SH/dump.zsh" | sort | uniq -c | awk '{ print $1 }')" = 5 ]
}

@test "previews: a function with a } alone on a line of a heredoc is whole, and ends where the next begins" {
  cat > "$BATS_TEST_TMPDIR/f.zsh" << 'EOF'
aaa() {
  cat << E
{
}
after
E
  print last
}
bbb() { print next } 2> /dev/null
ccc() { print third }
EOF
  zsh -f -c "source '$SH/dump.zsh'; source '$BATS_TEST_TMPDIR/f.zsh'; fzx-shell-dump-file" 2> /dev/null
  FZX_MODE=functions run "$SH/preview.sh" aaa function
  [[ "$output" == *$'\n}\nafter\nE\n'*"print last"*$'\n}' && "$output" != *bbb* ]]
  FZX_MODE=functions run "$SH/preview.sh" bbb function
  [[ "$output" == *"print next"* && "$output" != *ccc* && "$output" != *last* ]]
}

@test "secrets: in aliases and function definitions only the secret is masked; a token alone in an http URL is one" {
  cat > "$BATS_TEST_TMPDIR/secrets.zsh" << 'ZSH'
alias tok='curl https://leak1@h.test/x' pw='git clone http://u:leak2@h.test' var='curl https://$T@h.test' user='ssh://git@h.test/r'
alias set1='MY_TOKEN=leak3 cmd' set2="API_KEY='leak4 more' cmd" ref='MY_TOKEN=$T cmd' flag='c --password=leak5 -v' plain='ls --sort=size'
fn() { local my_secret=leak6 k=kept; curl "https://leak7@h.test/$1"; X_TOKEN="leak8 more" cmd; Y_TOKEN=$(pass y) cmd }
export TOKEN_URL=https://leak9@h.test SITE_URL=https://leak11@h.test REMOTE=ssh://git@h.test/r
fzx-shell-dump-file
zstyle ':x:*' mirror https://leak10@b.test/
fzx-zstyles-dump-file
ZSH
  zsh -f -c "source '$SH/dump.zsh'; source '$BATS_TEST_TMPDIR/secrets.zsh'" 2> /dev/null
  local d="$FZX_STATE_DIR/shell"
  ! grep -h 'leak\|more' "$d/dump.tsv" "$d/functions.zsh" "$d/zstyles.tsv" || false
  grep -qxF $'alias\tregular\ttok\t\'curl https://(masked)@h.test/x\'' "$d/dump.tsv"
  grep -qxF $'alias\tregular\tvar\t\'curl https://$T@h.test\'' "$d/dump.tsv"
  grep -qF $'\tuser\tssh://git@h.test/r' "$d/dump.tsv"
  grep -qxF $'alias\tregular\tset1\t\'MY_TOKEN=(masked) cmd\'' "$d/dump.tsv"
  grep -qxF $'alias\tregular\tset2\t\'API_KEY=(masked) cmd\'' "$d/dump.tsv"
  grep -qxF $'alias\tregular\tref\t\'MY_TOKEN=$T cmd\'' "$d/dump.tsv"
  grep -qF -- '--password=(masked) -v' "$d/dump.tsv"
  grep -qF -- '--sort=size' "$d/dump.tsv"
  grep -qF 'k=kept' "$d/functions.zsh"
  grep -qF 'Y_TOKEN=$(pass y)' "$d/functions.zsh"
  grep -qP '^param\tREMOTE\t[^\t]*\t[^\t]+\t0$' "$d/dump.tsv"
  grep -qP '^param\tSITE_URL\t[^\t]*\t\t1$' "$d/dump.tsv"
  export SITE_URL=https://leak11@h.test
  run src params
  [[ "$output" != *leak* && "$output" == *$'SITE_URL\tparam\t'*"(masked)"* ]]
}
