#!/usr/bin/env bats
# lib/components.sh: components.tsv tables, user overrides, executable tables, modes from rows

load test_helper

setup() {
  setup_fzx
  load_libs log session config components
  MOD="$BATS_TEST_TMPDIR/mods/m"
  mkdir -p "$MOD" "$FZX_CONFIG_DIR/modules/m"
  FZX_MODULE=m FZX_MODULE_DIR="$MOD"
}

table() { printf '%s\n' "$@" > "$MOD/components.tsv"; }

# comp_load without the built-in rows (config/components.tsv), which every module gets
load_own() {
  local r rows=()
  fzx::comp_load "$MOD" m
  for r in "${FZX_COMP[@]}"; do [[ ",${r##*$'\t'}," == *,builtin,* ]] || rows+=("$r"); done
  FZX_COMP=("${rows[@]}")
}

@test "rows split on tabs or on runs of two or more spaces; comments and blanks skipped" {
  table '# kind name key description flags' '' $'mode\tone\tf3\tthe first mode\tdefault' 'mode  two  -  the second one, with spaces  restart' 'toggle  t  alt-t  a toggle'
  load_own
  [ "${#FZX_COMP[@]}" -eq 3 ]
  [ "${FZX_COMP[0]}" = $'mode\tone\tf3\tthe first mode\tdefault' ]
  [ "${FZX_COMP[1]}" = $'mode\ttwo\t-\tthe second one, with spaces\trestart' ]
  [ "${FZX_COMP[2]}" = $'toggle\tt\talt-t\ta toggle\t-' ]
  [ "${FZX_MODES[*]}" = "one two" ]
}

@test "a description with a run of spaces in it: the last field stays the flags" {
  table 'action  copy-line  alt-y  the lines (FILE:LINE ☐  (Pn) [cat]  Title)  silent,reload'
  load_own
  [ "${FZX_COMP[0]}" = $'action\tcopy-line\talt-y\tthe lines (FILE:LINE ☐  (Pn) [cat]  Title)\tsilent,reload' ]
}

@test "bad rows are reported and skipped" {
  table 'mode  ok' 'bogus  x' 'mode  bad name!'
  run fzx::comp_load "$MOD" m
  [[ "$output" == *"bad component row: bogus  x"* && "$output" == *"bad name!"* ]]
  load_own 2> /dev/null
  [ "${#FZX_COMP[@]}" -eq 1 ]
}

@test "the default flag picks the starting mode; no mode rows means the single mode main" {
  table 'mode  a' 'mode  b  -  -  default'
  fzx::comp_load "$MOD" m
  [ "$FZX_MODE_DEFAULT" = b ]
  table 'toggle  t'
  fzx::comp_load "$MOD" m
  [ "${FZX_MODES[*]}" = main ] && [ "$FZX_MODE_DEFAULT" = main ] || false
  rm "$MOD/components.tsv"
  fzx::comp_load "$MOD" m
  [ "${FZX_MODES[*]}" = main ]
}

@test "hidden modes are left out of the cycle and the default, but still exist" {
  table 'mode  drill  -  a drill-down  hidden' 'mode  one' 'mode  two  -  -  default'
  load_own
  [ "${FZX_MODES[*]}" = "one two" ]
  [ "${FZX_MODES_HIDDEN[*]}" = drill ]
  [ "$FZX_MODE_DEFAULT" = two ]
}

@test "mode_desc: a scoped description's part for the mode; unknown names or no mode return it whole" {
  load_libs components
  local d='status: stage the files; log, reflog: cherry-pick (oldest: first)' out
  fzx::mode_desc "$d" reflog out status log reflog
  [ "$out" = "cherry-pick (oldest: first)" ]
  fzx::mode_desc "$d" status out status log reflog
  [ "$out" = "stage the files" ]
  ! fzx::mode_desc "$d" stash out status log reflog stash || false
  fzx::mode_desc "$d" "" out status log reflog
  [ "$out" = "$d" ]
  fzx::mode_desc "note: plain text" log out status log
  [ "$out" = "note: plain text" ]
  fzx::mode_desc "your crontab: crontab -e; another user's: sudo" log out status log
  [ "$out" = "your crontab: crontab -e; another user's: sudo" ]
  # a scope naming a mode the table lacks: whole, in every mode
  fzx::mode_desc "status: x; gone: y" log out status log
  [ "$out" = "status: x; gone: y" ]
}

@test "mode_desc: a \"; \" not followed by a scope stays in the part's text" {
  load_libs components
  local d='log, reflog: reset (asks soft or mixed; hard with X=1); status: unstage; the index only' out
  fzx::mode_desc "$d" reflog out status log reflog
  [ "$out" = "reset (asks soft or mixed; hard with X=1)" ]
  fzx::mode_desc "$d" status out status log reflog
  [ "$out" = "unstage; the index only" ]
  fzx::mode_desc "status: x; and some prose" status out status log
  [ "$out" = "x; and some prose" ]
  ! fzx::mode_desc "status: x; and some prose" log out status log || false
}

@test "every module's scoped descriptions name only modes its table has" {
  local m bad=""
  for m in "$FZX_REPO"/modules/*/; do
    m="$(basename "$m")"
    bad+="$(bash -c 'source "$1/lib/core.sh"; fzx::require log config components; FZX_MODULE="$2" FZX_MODULE_DIR="$1/modules/$2"
      fzx::comp_load "$FZX_MODULE_DIR" "$2" 2> /dev/null
      modes=(); while IFS=$'"'"'\t'"'"' read -r _ n _; do modes+=("$n"); done < <(fzx::comp_rows mode)
      ((${#modes[@]})) || exit 0
      re="^[A-Za-z0-9_-]+(, ?[A-Za-z0-9_-]+)*: "
      while IFS=$'"'"'\t'"'"' read -r k n _ d _; do
        [[ "$d" =~ $re ]] || continue
        hit=0; for mode in "${modes[@]}"; do fzx::mode_desc "$d" "$mode" out "${modes[@]}" && [[ "$out" != "$d" ]] && hit=1; done
        ((hit)) || echo "$2 $k $n: $d"
      done < <(fzx::comp_rows action; fzx::comp_rows toggle; fzx::comp_rows sort)' _ "$FZX_REPO" "$m")"
  done
  [ -z "$bad" ]
}

@test "user rows replace by kind+name; '=' keeps a field, 'off' removes, new names are added" {
  table 'mode  a  f3  first  default' 'mode  b  -  second' 'action  x  ctrl-x  do x  silent'
  printf '%s\n' 'mode  a  f5  =  =' 'mode  b  =  =  off' 'action  y  alt-y  do y  foreground' > "$FZX_CONFIG_DIR/modules/m/components.tsv"
  load_own
  [ "${FZX_COMP[*]}" = $'mode\ta\tf5\tfirst\tdefault action\tx\tctrl-x\tdo x\tsilent action\ty\talt-y\tdo y\tforeground' ]
  [ "${FZX_MODES[*]}" = a ]
}

@test "an executable table is run, with the module's dir and name in its environment" {
  printf '#!/usr/bin/env bash\nprintf "mode\\t%%s\\t-\\t%%s\\t-\\n" "$FZX_MODULE" "$FZX_MODULE_DIR"\n' > "$MOD/components.tsv"
  chmod +x "$MOD/components.tsv"
  fzx::comp_load "$MOD" m
  [ "${FZX_COMP[0]}" = "mode	m	-	$MOD	-" ]
}

@test "comp_field and comp_flag" {
  table 'mode  a  f3  first  default,restart'
  fzx::comp_load "$MOD" m
  local key
  fzx::comp_field mode a key key
  [ "$key" = f3 ]
  fzx::comp_flag mode a restart
  run fzx::comp_flag mode a nope
  [ "$status" -eq 1 ]
  run fzx::comp_field mode zz key key
  [ "$status" -eq 1 ]
}

@test "the resolved table is stored in the session and read back by callbacks" {
  stub_fzf
  "$FZX" --keep -m ps
  local dir
  dir="$(session_dirs)"
  run cat "$dir/meta/components"
  [[ "${lines[0]}" == $'mode\tuser\t-\t'* ]]
  [[ "${lines[2]}" == *$'\trestart' ]]
}

@test "a mode row with a key gets a binding straight to that mode" {
  stub_fzf
  mkdir -p "$FZX_CONFIG_DIR/modules/ps"
  echo 'mode  all  f5  =  =' > "$FZX_CONFIG_DIR/modules/ps/components.tsv"
  run "$FZX" -m ps
  [ "$(fzf_bind f5)" = "f5:transform:$FZX _cb mode all" ]
}

@test "no module's component takes a key fzx binds on every screen (FZX_KEYS)" {
  run bash -c '
    source "$1/lib/core.sh"; source "$1/lib/keys.sh"; source "$1/config/defaults.sh"
    declare -A global=()
    for name in "${!FZX_KEYS[@]}"; do
      IFS=, read -ra ks <<< "${FZX_KEYS[$name]}"
      for k in "${ks[@]}"; do fzx::key_name "$k" k; global[$k]="$name"; done
    done
    bad=()
    for t in "$1"/modules/*/components.tsv; do
      if [[ -x "$t" ]]; then rows="$(FZX_MODULE_DIR="${t%/*}" bash "$t" 2> /dev/null)"; else rows="$(< "$t")"; fi
      while read -r kind name key _; do
        [[ "$kind" == \#* || -z "$key" || "$key" == - ]] && continue
        IFS=, read -ra ks <<< "$key"
        for k in "${ks[@]}"; do
          fzx::key_name "$k" k
          [[ -n "${global[$k]:-}" ]] && bad+=("${t#"$1"/modules/} $kind $name: $k is FZX_KEYS[${global[$k]}]")
        done
      done <<< "$rows"
    done
    ((${#bad[@]} == 0)) || { printf "%s\n" "${bad[@]}"; exit 1; }' _ "$FZX_REPO"
  [ "$status" -eq 0 ] || { printf '%s\n' "$output"; return 1; }
}

@test "the same verb takes the same key in every module (docs/design.md, Keys)" {
  run bash -c '
    declare -A want=([rename]=alt-R [edit]=ctrl-e [run]=alt-enter [rerun]=alt-enter [new]=alt-N [add]=alt-N
      [follow]=ctrl-l [save]=alt-s [reset]=alt-X)
    # the exceptions: colors'"'"' reset drops one pending value (alt-x, as a removal); music'"'"'s add puts songs in
    # the queue (alt-a), it makes nothing new
    declare -A skip=([colors:reset]=1 [music:add]=1)
    bad=()
    for t in "$1"/modules/*/components.tsv; do
      m="${t%/components.tsv}"; m="${m##*/}"
      if [[ -x "$t" ]]; then rows="$(FZX_MODULE_DIR="${t%/*}" bash "$t" 2> /dev/null)"; else rows="$(< "$t")"; fi
      while read -r kind name key _; do
        [[ "$kind" == action && -n "${want[$name]:-}" && -z "${skip[$m:$name]:-}" ]] || continue
        [[ "$key" == - || ",$key," == *",${want[$name]},"* ]] || bad+=("$m $name: $key, not ${want[$name]}")
      done <<< "$rows"
    done
    ((${#bad[@]} == 0)) || { printf "%s\n" "${bad[@]}"; exit 1; }' _ "$FZX_REPO"
  [ "$status" -eq 0 ] || { printf '%s\n' "$output"; return 1; }
}

@test "a rescan takes the reload key (its row's key is reload)" {
  local m name key
  for m in repos:rescan tasks:rescan claude:rescan shell:rescan kdeconnect:refresh; do
    key="$(awk -v n="${m#*:}" '$1 == "action" && $2 == n { print $3 }' "$FZX_REPO/modules/${m%%:*}/components.tsv")"
    [ "$key" = reload ] || { echo "$m: $key"; return 1; }
  done
}

@test "a screen opened from another has its own toggles and sort, not the environment's" {
  stub_fzf
  FZX_TOGGLES="" FZX_SORT=name "$FZX" --keep -m files "$BATS_TEST_TMPDIR"
  [[ " $(cat "$FZX_RUNTIME_DIR"/sessions/*/state/toggles) " == *" hidden "* ]]
}

@test "hints name keys through FZX_KEYS or the rows (key_hint, action_hint), never a key written into the text" {
  # user-facing strings (printf, note rows, footer notes, headers) in the modules with a literal alt-/ctrl- key;
  # ${...} expansions (a FZX_KEYS default) and the binding lines themselves are fine. Allowed: the terminal's
  # ctrl-c, nvim's ctrl-z state, and music's edit picker (an fzf of its own, its binds beside its header)
  local f bad
  bad="$(for f in "$FZX_REPO"/modules/*/*.sh; do
    awk -v f="${f#"$FZX_REPO"/}" '
      /^[[:space:]]*#/ { next }
      /fzx::bind|key_hint|action_hint|--bind|bind[(]|FZX_KEYS\[[^]]*\]=/ { next }
      /printf|note_row|footer_note|note_ok|note_fail|--header|_keys|echo/ {
        l = $0; gsub(/\$\{[^}]*\}/, "", l)
        if (l !~ /["\047][^"\047]*(alt|ctrl)-[A-Za-z0-9]/) next
        if (l ~ /ctrl-c returns|suspended \(ctrl-z\)/ || f == "modules/music/edit.sh") next
        print f ":" FNR ": " $0
      }' "$f"
  done)"
  [ -z "$bad" ] || { printf 'a key written into hint text:\n%s\n' "$bad"; return 1; }
}

@test "action_hint: a row's first key as shown (a user's rebind too); the default without such a row" {
  load_libs log keys components
  FZX_COMP=($'action\tedit\talt-q,ctrl-e\tedit it\t-' $'action\tgo\t-\tgo\tdefault')
  local k
  fzx::action_hint action edit k ctrl-e
  [ "$k" = alt-q ]
  FZX_KEY_STYLE=short fzx::action_hint action edit k ctrl-e
  [ "$k" = M-q ]
  fzx::action_hint action go k enter
  [ "$k" = enter ]
  fzx::action_hint action nosuch k alt-z
  [ "$k" = alt-z ]
}

@test "a module script run on its own loads the config (its guard calls fzx::config_load), as the callbacks do" {
  local f g bad=""
  for f in "$FZX_REPO"/modules/*/{source,preview,actions}.sh; do
    g="$(awk '/^\[\[ "\$\{BASH_SOURCE\[0\]\}" == "\$0" \]\]/ { f = 1 } f' "$f")"
    [[ -z "$g" || "$g" == *fzx::config_load* ]] || bad+="${f#"$FZX_REPO"/}"$'\n'
  done
  [ -z "$bad" ] || { printf 'guards without fzx::config_load:\n%s' "$bad"; return 1; }
}

@test "a silent action that can fail says so: notify or background on each, but where the reloaded list shows the result" {
  local f bad=()
  # audio's volume and tracks and fzftab's order: the row changes, or it does not
  local shown=' audio:up audio:down audio:mute audio:next audio:previous fzftab:remove fzftab:clear2 fzftab:up fzftab:down '
  while IFS= read -r f; do [[ "$shown" == *" $f "* ]] || bad+=("$f"); done < <(
    awk '$1 == "action" && $NF ~ /(^|,)silent(,|$)/ && $NF !~ /notify|background|builtin/ {
      n = split(FILENAME, p, "/"); print p[n - 1] ":" $2 }' "$FZX_REPO"/modules/*/components.tsv)
  [ "${#bad[@]}" -eq 0 ] || { printf 'silent without notify: %s\n' "${bad[@]}"; return 1; }
}
