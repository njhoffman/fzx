#!/usr/bin/env bash
# tasks source: "id<TAB>project:task<TAB>display" per task, or per repository in projects mode. Modes from
# $FZX_MODE: selected (default: the tasks of the repository here, read now, then the ones picked with
# ctrl-t), repos (every task of the chosen projects), all (every task found), projects (the repositories
# with tasks; chosen ones marked). Every repository is scanned into $FZX_CACHE_DIR/tasks/index, kept for
# FZX_TASKS_TTL; picks and chosen projects live in $FZX_STATE_DIR/tasks/{selected,projects}.
# A task row's id is DIR|KIND|NAME.

tasks::index_file() { printf '%s/tasks/index' "$FZX_CACHE_DIR"; }
tasks::state_dir() { printf '%s/tasks' "$FZX_STATE_DIR"; }

# tasks::here: the repository the shell is in (its top level, resolved); fails outside one
tasks::here() {
  local top
  top="$(command git rev-parse --show-toplevel 2> /dev/null)" || return 1
  realpath -e -- "$top"
}

# tasks::repos: repository paths (ghq's and any under FZX_TASKS_ROOTS), resolved and deduplicated
tasks::repos() {
  local root
  {
    command -v ghq > /dev/null && command ghq list -p 2> /dev/null
    for root in "${FZX_TASKS_ROOTS[@]}"; do
      [[ -d "$root" ]] || continue
      find -L "$root" -mindepth 2 -maxdepth "$((${FZX_TASKS_DEPTH:-3} + 1))" -name .git -prune -printf '%h\n' 2> /dev/null
    done
  } | xargs -r -d '\n' realpath -e -- 2> /dev/null | awk '!seen[$0]++'
}

# tasks::makefile <dir>: the makefile make would read there
tasks::makefile() {
  local f
  for f in GNUmakefile makefile Makefile; do
    [[ -f "$1/$f" ]] && { printf '%s\n' "$1/$f"; return 0; }
  done
  return 1
}

# tasks::makefiles <dir>: that makefile and the ones it includes, each once. A name with a variable in it is make's to
# expand, and left out; so are the compiler's dependency files (*.d, .depend), which name no tasks
tasks::makefiles() {
  local dir="$1" f word inc
  local -A seen=()
  local -a queue=()
  f="$(tasks::makefile "$dir")" || return 1
  queue=("$f")
  while ((${#queue[@]})); do
    f="${queue[0]}" queue=("${queue[@]:1}")
    [[ -z "${seen[$f]:-}" && -f "$f" ]] || continue
    seen[$f]=1
    printf '%s\n' "$f"
    while IFS= read -r word; do
      [[ "$word" == *'$'* || "$word" == *.d || "$word" == *.depend ]] && continue
      # relative to where make runs, whichever file includes it
      while IFS= read -r inc; do
        [[ "$inc" == /* ]] || inc="$dir/$inc"
        queue+=("$inc")
      done < <(cd -- "$dir" && compgen -G "$word" 2> /dev/null)
    done < <(awk '/^ *(-include|sinclude|include)[ \t]/ { sub(/#.*/, ""); for (i = 2; i <= NF; i++) print $i }' "$f")
  done
}

# tasks::justfile <dir>
tasks::justfile() {
  local f
  for f in justfile Justfile .justfile; do
    [[ -f "$1/$f" ]] && { printf '%s\n' "$1/$f"; return 0; }
  done
  return 1
}

# tasks::taskfile <dir>
tasks::taskfile() {
  local f
  for f in Taskfile.yml Taskfile.yaml taskfile.yml taskfile.yaml; do
    [[ -f "$1/$f" ]] && { printf '%s\n' "$1/$f"; return 0; }
  done
  return 1
}

# tasks::gotask: the go-task binary (go-task, or a task that is go-task: taskwarrior is also called task);
# fails when there is none
tasks::gotask() {
  if command -v go-task > /dev/null; then
    printf 'go-task\n'
  elif command -v task > /dev/null && grep -q '^Task version' <<< "$(command task --version 2> /dev/null)"; then
    printf 'task\n'
  else
    return 1
  fi
}

# tasks::_unparsed <file> <command...>: on stderr, that the file does not parse and the first line the command (the
# one that failed on it, run again for this) says about it; nothing when it says nothing
tasks::_unparsed() {
  local file="$1" err
  shift
  err="$("$@" 2>&1 > /dev/null < /dev/null)"
  [[ -z "$err" ]] || printf 'tasks: %s does not parse: %s\n' "${file##*/}" "${err%%$'\n'*}" >&2
}

# tasks::scan <dir>: "dir<TAB>kind<TAB>name<TAB>description" per task the repository defines, in file order; on
# stderr a line per file that does not parse
tasks::scan() {
  local dir="${1%/}" f gotask docs json
  local -a files
  # jq: a row of text, its backslashes as they are (@tsv doubles them)
  local row='def row: map(tostring | gsub("[\t\r\n]"; " ")) | join("\t"); '
  {
    # make: explicit targets (not pattern rules, special .TARGETS, variable assignments or the text of a define); a
    # "## text" after the target, else a "## text" comment line right above it, is its description
    mapfile -t files < <(tasks::makefiles "$dir")
    if ((${#files[@]})); then
      awk '
        FNR == 1 { doc = ""; def = 0 }
        /^ *((override|export|unexport|private) +)*define[ \t]/ { def++; doc = ""; next }
        def { if (/^ *endef([ \t#]|$)/) def--; next }
        /^##/ { doc = $0; sub(/^##+ */, "", doc); next }
        # a colon that belongs to the name is written \:
        { gsub(/\\:/, "\001") }
        /^[A-Za-z0-9_][^:=#%$ \t]*( [^:=#%$ \t]+)*[ \t]*::?([^:=]|$)/ {
          line = $0; d = ""
          if (match(line, /##+ */)) d = substr(line, RSTART + RLENGTH)
          if (d == "") d = doc
          split(line, parts, ":")
          # a b &: makes both at once
          sub(/&[ \t]*$/, "", parts[1]); gsub(/\001/, "\\:", d)
          n = split(parts[1], names, " ")
          for (i = 1; i <= n; i++) gsub(/\001/, ":", names[i])
          for (i = 1; i <= n; i++) if (!(names[i] in seen)) { seen[names[i]] = 1; print "make\t" names[i] "\t" d }
        }
        !/^##/ { doc = "" }' "${files[@]}"
    fi
    # just: public recipes with their doc comments. just keeps only a comment's last line, so the whole block
    # of comment lines above a recipe (attribute lines may sit between) is read from the justfile, joined;
    # a [doc] attribute, or a recipe the file does not define (import, mod), keeps just's own
    if f="$(tasks::justfile "$dir")" && command -v just > /dev/null; then
      docs="$(awk '
        /^#/ && !/^#!/ { line = $0; sub(/^#+[ \t]*/, "", line); doc = doc == "" ? line : doc " " line; next }
        /^\[/ { next }
        /^@?[A-Za-z_][A-Za-z0-9_-]*([ \t]|:)/ && doc != "" { name = $1; sub(/^@/, "", name); sub(/:.*/, "", name); print name "\t" doc }
        { doc = "" }' "$f" | command jq -Rn '[inputs | split("\t") | {(.[0]): .[1]}] | add // {}')" || docs='{}'
      json="$(command just --justfile "$f" --working-directory "$dir" --dump --dump-format json 2> /dev/null)" ||
        tasks::_unparsed "$f" just --justfile "$f" --working-directory "$dir" --dump --dump-format json
      # a module's recipes after the file's own, as MODULE::RECIPE, modules in modules too
      [[ -z "$json" ]] || command jq -r --argjson docs "${docs:-"{}"}" "$row"'
          def recipes($in; $docs):
            (.recipes | to_entries | sort_by(.value.name) | .[].value | select(.private | not) |
              (if (.attributes | map(objects | has("doc")) | any) then .doc else ($docs[.name] // .doc) end) as $doc |
              ["just", $in + .name, ($doc // "")]),
            (.modules // {} | to_entries | sort_by(.key) | .[] | .key as $name | .value | recipes($in + $name + "::"; {}));
          recipes(""; $docs) | row' <<< "$json"
    fi
    # package.json scripts: the command is the description
    if [[ -f "$dir/package.json" ]]; then
      command jq -r "$row"'(.scripts // {}) | to_entries[] | ["npm", .key, .value] | row' "$dir/package.json" 2> /dev/null ||
        tasks::_unparsed package.json jq empty "$dir/package.json"
    fi
    if f="$(tasks::taskfile "$dir")" && gotask="$(tasks::gotask)"; then
      json="$(command "$gotask" --dir "$dir" --list-all --json 2> /dev/null)" ||
        tasks::_unparsed "$f" "$gotask" --dir "$dir" --list-all --json
      [[ -z "$json" ]] || command jq -r "$row"'.tasks[] | ["task", .name, (.desc // "")] | row' <<< "$json"
    fi
    # cargo aliases and pdm, poe and hatch scripts, read with python's TOML parser
    if [[ -f "$dir/.cargo/config.toml" || -f "$dir/.cargo/config" || -f "$dir/pyproject.toml" ]] && command -v python3 > /dev/null; then
      python3 - "$dir" << 'PY'
import sys
# a python without tomllib, or a table of another shape: no tasks from here, and no traceback
sys.excepthook = lambda *e: None
import tomllib, os
d = sys.argv[1]
def load(p):
    try:
        with open(p, "rb") as f:
            return tomllib.load(f)
    except Exception as e:
        print("tasks: %s does not parse: %s" % (os.path.basename(p), " ".join(str(e).split())), file=sys.stderr)
        return {}
def text(v):
    if isinstance(v, str):
        return v
    if isinstance(v, list):
        return " ".join(map(str, v))
    if isinstance(v, dict):
        return str(v.get("help") or v.get("cmd") or v.get("shell") or v.get("call") or " ".join(map(str, v.get("sequence", []))) or "")
    return ""
def out(kind, items):
    for k, v in items.items():
        if k.startswith("_"):
            continue
        print(kind, k, " ".join(text(v).split()), sep="\t")
for c in (".cargo/config.toml", ".cargo/config"):
    p = os.path.join(d, c)
    if os.path.isfile(p):
        out("cargo", load(p).get("alias", {}))
        break
p = os.path.join(d, "pyproject.toml")
if os.path.isfile(p):
    tool = load(p).get("tool", {})
    out("pdm", tool.get("pdm", {}).get("scripts", {}))
    out("poe", tool.get("poe", {}).get("tasks", {}))
    out("hatch", tool.get("hatch", {}).get("envs", {}).get("default", {}).get("scripts", {}))
PY
    fi
  } | awk -F'\t' -v dir="$dir" 'BEGIN { OFS = "\t" } $2 != "" { gsub(/[\r\n]/, " ", $3); print dir, $1, $2, $3 }'
}

# tasks::index: path of the index of every repository's tasks. The first time it is scanned while you wait;
# once older than FZX_TASKS_TTL, the old index is served and scanned again in the background (one scan at
# a time), so the next open has it.
tasks::index() {
  local file ttl mtime
  file="$(tasks::index_file)"
  fzx::parse_duration "${FZX_TASKS_TTL:-1h}" ttl || ttl=3600
  if [[ -f "$file" ]]; then
    mtime="$(stat -c %Y -- "$file")"
    # detached: it must not hold the source's stdout, which fzf reads until every writer closes it
    ((EPOCHSECONDS - mtime < ttl)) || (tasks::scan_all "$file" < /dev/null > /dev/null 2>&1 &)
  else
    tasks::scan_all "$file"
  fi
  printf '%s\n' "$file"
}

# tasks::scan_all <file>: scan every repository into the file, FZX_TASKS_JOBS at a time; skipped while
# another scan holds the lock (fzx::lock: a scan fzf kills leaves none, and its partial files go here)
tasks::scan_all() {
  local file="$1" self lock
  fzx::lock "$file.lock" lock || return 0
  rm -rf -- "$file".[0-9]*
  self="$(readlink -f "${BASH_SOURCE[0]}")"
  # each scan into its own file (scans sharing one stdout would interleave mid-line), then merged by
  # repository, each keeping its file order
  local parts tmp
  fzx::mktemp parts -d || { fzx::unlock "$lock"; return 1; }
  fzx::mktemp tmp || { rm -rf -- "$parts"; fzx::unlock "$lock"; return 1; }
  { tasks::repos | xargs -r -d '\n' -P "${FZX_TASKS_JOBS:-8}" -I{} "$self" --scan {} "$parts"; } {lock}>&-
  find "$parts" -type f -exec cat -- {} + | sort -s -t $'\t' -k1,1 > "$tmp" && mv -f -- "$tmp" "$file"
  rm -rf -- "$parts"
  fzx::unlock "$lock"
}

# tasks::rows <mode> [file]: the rows of a task mode, "dir<TAB>kind<TAB>name<TAB>description<TAB>mark", mark
# "here" or "picked" (or empty); into the file, what does not parse in the repository here
tasks::rows() {
  local mode="$1" errors="${2:-/dev/null}" here="" index state dir
  state="$(tasks::state_dir)"
  here="$(tasks::here)" || here=""
  index="$(tasks::index)"
  {
    # the repository here, read now (the index may be an hour old); the index's rows of it are skipped
    [[ -n "$here" ]] && tasks::scan "$here" 2> "$errors" | sed 's/^/H\t/'
    awk -F'\t' -v here="$here" '$1 != here { print "I\t" $0 }' "$index"
    # picks of repositories the index does not have (outside ghq and FZX_TASKS_ROOTS): read now
    if [[ "$mode" != repos && -s "$state/selected" ]]; then
      while IFS= read -r dir; do
        [[ "$dir" != "$here" && -d "$dir" ]] && tasks::scan "$dir" 2> /dev/null | sed 's/^/P\t/'
      done < <(awk -F'\t' 'NR == FNR { has[$1] = 1; next } $1 != "" && !($1 in has) && !seen[$1]++ { print $1 }' "$index" "$state/selected")
    fi
  } | awk -F'\t' -v mode="$mode" -v here="$here" -v picked="$state/selected" -v chosen="$state/projects" '
      BEGIN {
        OFS = "\t"
        while ((getline line < picked) > 0) pick[line] = 1
        while ((getline line < chosen) > 0) proj[line] = 1
      }
      {
        key = $2 "\t" $3 "\t" $4
        mark = (key in pick) ? "picked" : $2 == here ? "here" : ""
        # (a pick\047s repository the scan does not know: its other tasks are not the list\047s)
        if ($1 == "P" && !(key in pick)) next
        if (mode == "selected" && $1 != "H" && !(key in pick)) next
        if (mode == "repos" && !($2 in proj)) next
        print $2, $3, $4, $5, mark
      }'
}

# tasks::kinds: "kind<US>icon<US>SGR" per runner, newline-separated, for the awk in display and projects;
# the icon is empty without Nerd Font icons: the Unicode forms are no help beside the runner's name
tasks::kinds() {
  local kind name glyph color
  fzx::require icons
  for kind in make just npm task cargo pdm poe hatch; do
    case "$kind" in
      make) name=make color='38;5;108' ;;
      just) name=just color='38;5;180' ;;
      npm) name=npm color='38;5;167' ;;
      task) name=task color='38;5;80' ;;
      cargo) name=cargo color='38;5;208' ;;
      *) name=python color='38;5;159' ;;
    esac
    glyph=""
    [[ "${FZX_ICONS:-nerd}" == nerd ]] && fzx::icon "task_$name" glyph
    printf '%s\037%s\037%s\n' "$kind" "$glyph" "${FZX_COLORS[tasks_kind_$kind]:-$color}"
  done
}

# tasks::display: rows from tasks::rows -> "id<TAB>project:task<TAB>display"
tasks::display() {
  awk -F'\t' -v nocolor="${NO_COLOR:+x}" -v proj="${FZX_COLORS[tasks_project]:-38;5;111}" -v name="${FZX_COLORS[tasks_name]:-1;38;5;255}" \
    -v markc="${FZX_COLORS[tasks_mark]:-38;5;114}" -v dim="${FZX_COLORS[dim]:-38;5;244}" -v kindspec="$(tasks::kinds)" '
    function c(code, text) { return nocolor != "" || text == "" || code == "" ? text : "\033[" code "m" text "\033[0m" }
    BEGIN { nk = split(kindspec, ks, "\n"); for (i = 1; i <= nk; i++) { split(ks[i], f, "\037"); icon[f[1]] = f[2]; kc[f[1]] = f[3] } }
    {
      p = $1; sub(/.*\//, "", p)
      r++; id[r] = $1 "|" $2 "|" $3; label[r] = p ":" $3; kind[r] = $2; desc[r] = $4; mark[r] = $5; pl[r] = p
      if (length(label[r]) > w) w = length(label[r])
    }
    END {
      if (w > 48) w = 48
      for (i = 1; i <= r; i++) {
        m = mark[i] == "here" ? c(markc, "⌂") : mark[i] == "picked" ? c(markc, "●") : " "
        d = desc[i]; if (length(d) > 100) d = substr(d, 1, 99) "…"
        pad = w - length(label[i]); if (pad < 0) pad = 0
        printf "%s\t%s\t%s %s%s%s %s %s\n", id[i], label[i], m, c(proj, pl[i] ":"), c(name, substr(label[i], length(pl[i]) + 2)),
          sprintf("%" pad "s", ""), (icon[kind[i]] != "" ? c(kc[kind[i]], icon[kind[i]]) " " : "") c(dim, sprintf("%-5s", kind[i])), c(dim, d)
      }
    }'
}

# tasks::projects: one row per repository with tasks: chosen mark, name, task counts by kind, path
tasks::projects() {
  local index chosen here
  index="$(tasks::index)"
  chosen="$(tasks::state_dir)/projects"
  here="$(tasks::here)" || here=""
  awk -F'\t' -v chosen="$chosen" -v here="$here" -v home="$HOME" -v nocolor="${NO_COLOR:+x}" \
    -v proj="${FZX_COLORS[tasks_project]:-38;5;111}" -v markc="${FZX_COLORS[tasks_mark]:-38;5;114}" -v dim="${FZX_COLORS[dim]:-38;5;244}" \
    -v kindspec="$(tasks::kinds)" '
    function c(code, text) { return nocolor != "" || text == "" || code == "" ? text : "\033[" code "m" text "\033[0m" }
    BEGIN {
      while ((getline line < chosen) > 0) on[line] = 1
      nk = split(kindspec, ks, "\n"); for (i = 1; i <= nk; i++) { split(ks[i], f, "\037"); icon[f[1]] = f[2]; kc[f[1]] = f[3] }
    }
    !($1 in n) { order[++r] = $1 }
    { n[$1]++; k[$1, $2]++; if (!(($1, $2) in seen)) { seen[$1, $2] = 1; kinds[$1] = kinds[$1] " " $2 } }
    END {
      for (i = 1; i <= r; i++) {
        d = order[i]; p = d; sub(/.*\//, "", p)
        # "<icon> 4  <icon> 2" with icons, else "4 make, 2 npm"; w is the width on screen (an icon is one cell)
        counts = ""; w = 0; delete ks; split(substr(kinds[d], 2), ks, " ")
        for (j = 1; j in ks; j++) {
          kk = ks[j]; sep = counts == "" ? "" : (icon[kk] != "" ? "  " : ", ")
          item = icon[kk] != "" ? c(kc[kk], icon[kk]) " " k[d, kk] : k[d, kk] " " kk
          counts = counts sep item; w += length(sep) + (icon[kk] != "" ? 2 + length(k[d, kk]) : length(k[d, kk] " " kk))
        }
        short = d; if (index(short, home "/") == 1) short = "~" substr(short, length(home) + 1)
        m = (d in on) ? c(markc, "●") : d == here ? c(markc, "⌂") : " "
        printf "%s\t%s\t%s %s %s %s\n", d, d, m, c(proj, sprintf("%-28s", p)), counts sprintf("%" (w < 28 ? 28 - w : 0) "s", ""), c(dim, short)
      }
    }' "$index"
}

# tasks::_none_scanned: the note row of a scan that found no tasks, naming the key that scans again
tasks::_none_scanned() {
  local key
  fzx::require keys
  fzx::key_hint reload_hard key ctrl-r
  fzx::note_row 2 "no repository has tasks ($key scans again)"
}

tasks::source() {
  local mode="${FZX_MODE:-selected}" out errors line
  case "$mode" in
    selected | repos | all)
      fzx::mktemp errors || return 1
      out="$(tasks::rows "$mode" "$errors" | tasks::display)"
      [[ -z "$out" ]] || printf '%s\n' "$out"
      # a broken file of this repository is why tasks are missing, and not "no tasks here"
      if [[ "$mode" != repos && -s "$errors" ]]; then
        while IFS= read -r line; do fzx::note_row 2 "${line#tasks: }"; done < "$errors"
        out=broken
      fi
      rm -f -- "$errors"
      if [[ -n "$out" ]]; then
        :
      elif [[ "$mode" == repos ]]; then
        local pk
        fzx::require keys
        fzx::action_hint action pick pk ctrl-t
        fzx::note_row 2 "no projects chosen: choose them in the projects mode (enter or $pk)"
      elif [[ "$mode" == all ]]; then
        tasks::_none_scanned
      else
        local pk
        fzx::require keys
        fzx::action_hint action pick pk ctrl-t
        fzx::note_row 2 "no tasks here and none picked: pick them with $pk in the repos or all mode"
      fi
      ;;
    projects)
      out="$(tasks::projects)"
      if [[ -n "$out" ]]; then
        printf '%s\n' "$out"
      else
        tasks::_none_scanned
      fi
      ;;
    *)
      printf 'tasks: unknown mode: %s\n' "$mode" >&2
      return 2
      ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  [[ -n "${_FZX_CORE_LOADED:-}" ]] || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  if [[ "${1:-}" == --scan ]]; then
    # --scan DIR [OUTDIR]: into a file of its own in OUTDIR
    if [[ -n "${3:-}" ]]; then tasks::scan "$2" > "$(mktemp "$3/scan.XXXXXX")" 2> /dev/null; else tasks::scan "$2"; fi
  else
    tasks::source "$@"
  fi
fi
