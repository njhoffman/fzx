#!/usr/bin/env bash
# applications source: desktop entries (Type=Application) as rows "file  id  display  name  icon", by name.
# An entry's ID is its path under the applications directory with / as -; the first directory holding an ID
# wins (yours over the system's). $FZX_TOGGLES: hidden also lists what the spec hides, dim: NoDisplay and Hidden
# entries, a TryExec that is not installed, and OnlyShowIn or NotShowIn against $XDG_CURRENT_DESKTOP (no
# desktop set: those two are not applied).
# Mode actions (hidden; --file FILE): the entry's [Desktop Action] groups, the id "FILE#action:KEY".

# The one reader of a desktop file's lines, for every awk here. desktop(line): 1 for a "key = value" line, with G its
# group ("Desktop Entry"), K and V; a CR, and blanks around the = and after a group, are not part of them. Of a key
# given twice the last counts, as GLib has it. Key[xx] is the key in the first of the languages in APPLICATIONS_LANGS that
# the file has (applications::langs), and nothing in another: desktop() is 1 only for a value at least as good as the one
# before it, so the last one counts. Start a file with desktop_start()
# shellcheck disable=SC2016  # awk's, not the shell's
APPLICATIONS_AWK='
  function desktop_start() { G = ""; split("", RANK) }
  function desktop(line,   l, i, n, langs, rank) {
    sub(/\r$/, "", line)
    if (line ~ /^\[/) { G = line; sub(/^\[/, "", G); sub(/\][ \t]*$/, "", G); return 0 }
    if (!match(line, /^[A-Za-z0-9-]+(\[[^]]*\])?[ \t]*=/)) return 0
    K = substr(line, 1, RLENGTH); sub(/[ \t]*=$/, "", K); V = substr(line, RLENGTH + 1); sub(/^[ \t]+/, "", V)
    rank = 0
    if (i = index(K, "[")) {
      l = substr(K, i + 1, length(K) - i - 1); K = substr(K, 1, i - 1)
      n = split(ENVIRON["APPLICATIONS_LANGS"], langs, ":")
      for (i = 1; i <= n; i++) if (langs[i] == l) { rank = n - i + 1; break }
      if (!rank) return 0
    }
    if (rank < RANK[G, K] + 0) return 0
    RANK[G, K] = rank
    return 1
  }
'

# applications::langs: APPLICATIONS_LANGS, the languages names are wanted in, best first, as desktop files write them
# (pt_BR, then pt): LANGUAGE's, then the locale's own; none for C and POSIX
applications::langs() {
  local locale="${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" l want base mod all=() out=""
  export APPLICATIONS_LANGS=""
  case "${locale%%.*}" in "" | C | POSIX) return 0 ;; esac
  IFS=: read -ra all <<< "${LANGUAGE:-}"
  for l in "${all[@]}" "$locale"; do
    mod=""
    [[ "$l" == *@* ]] && mod="@${l#*@}"
    l="${l%%@*}" l="${l%%.*}" base="${l%%_*}"
    [[ -n "$l" ]] || continue
    # English is what the plain keys are in: nothing after it is better than those
    for want in "$l$mod" "$l" "$base$mod" "$base"; do [[ ":$out:" == *":$want:"* ]] || out+="${out:+:}$want"; done
    [[ "$base" != en ]] || break
  done
  APPLICATIONS_LANGS="$out"
}
applications::langs

# applications::dirs: the applications directories, highest precedence first
applications::dirs() {
  local d dirs=()
  if ((${#FZX_APPLICATIONS_DIRS[@]})); then
    dirs=("${FZX_APPLICATIONS_DIRS[@]}")
  else
    dirs=("${XDG_DATA_HOME:-$HOME/.local/share}/applications")
    local IFS=:
    for d in ${XDG_DATA_DIRS:-/usr/local/share:/usr/share}; do dirs+=("$d/applications"); done
  fi
  for d in "${dirs[@]}"; do [[ -d "$d" ]] && printf '%s\n' "$d"; done
  return 0
}

# applications::_files: "path<TAB>id" per desktop file, directories in precedence order
applications::_files() {
  local d
  while IFS= read -r d; do
    command find -L "$d" -name '*.desktop' -type f -printf '%p\t%P\n' 2> /dev/null | sort |
      awk -F'\t' -v OFS='\t' '{ id = $2; gsub("/", "-", id); print $1, id }'
  done < <(applications::dirs)
}

# applications::entries: "file id name generic comment categories icon exec terminal hidden keywords" per entry,
# the [Desktop Entry] group only, the first file of each ID
applications::entries() {
  applications::_files | awk -F'\t' -v OFS='\t' -v desktops="${XDG_CURRENT_DESKTOP:-}" -v path="$PATH" "$APPLICATIONS_AWK"'
    function clean(s) { gsub(/\t/, " ", s); return s }
    # the file can be read: awk has no stat, and an executable a user can run is readable all but always
    function readable(f,  x, ok) { ok = (getline x < f) >= 0; close(f); return ok }
    function installed(c,  i, n, d) {
      if (c in known) return known[c]
      if (c ~ /\//) return known[c] = readable(c)
      n = split(path, d, ":")
      for (i = 1; i <= n; i++) if (d[i] != "" && readable(d[i] "/" c)) return known[c] = 1
      return known[c] = 0
    }
    # a ";" list names one of the desktops in $XDG_CURRENT_DESKTOP
    function names(list,  i, n, d, m, j, l) {
      n = split(desktops, d, ":"); m = split(list, l, ";")
      for (i = 1; i <= n; i++) for (j = 1; j <= m; j++) if (d[i] != "" && d[i] == l[j]) return 1
      return 0
    }
    {
      file = $1; id = $2
      if (id in seen) next
      seen[id] = 1
      desktop_start(); kw = ""; type = ""; name = ""; gen = ""; com = ""; cat = ""; icon = ""; ex = ""; term = ""; hid = 0; try = ""; only = ""; not = ""
      while ((getline line < file) > 0) {
        if (!desktop(line) || G != "Desktop Entry") continue
        k = K; v = V
        if (k == "Type") type = v
        else if (k == "Name") name = v
        else if (k == "GenericName") gen = v
        else if (k == "Comment") com = v
        else if (k == "Keywords") kw = v
        else if (k == "Categories") cat = v
        else if (k == "Icon") icon = v
        else if (k == "Exec") ex = v
        else if (k == "Terminal") term = v
        else if (k == "TryExec") try = v
        else if (k == "OnlyShowIn") only = v
        else if (k == "NotShowIn") not = v
        else if ((k == "NoDisplay" || k == "Hidden") && v == "true") hid = 1
      }
      close(file)
      if (type != "Application" || name == "") next
      if (try != "" && !installed(try)) hid = 1
      if (desktops != "" && ((only != "" && !names(only)) || (not != "" && names(not)))) hid = 1
      print file, id, clean(name), clean(gen), clean(com), clean(cat), clean(icon), clean(ex), term, hid, clean(kw)
    }'
}

# applications::actions <file>: the rows of an entry's [Desktop Action] groups, in the order Actions= has them
applications::actions() {
  local n=$'\e['"${FZX_COLORS[name]:-1;38;5;111}m"
  local d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && n="" d="" r=""
  LC_ALL=C.UTF-8 awk -v OFS='\t' -v file="$1" -v nc="$n" -v d="$d" -v r="$r" "$FZX_AWK_CELLS$APPLICATIONS_AWK"'
    function pad(t, w) { return cell_pad(t, w) }
    !desktop($0) { next }
    { gsub(/\t/, " ", V) }
    G == "Desktop Entry" && K == "Actions" { order = V }
    G !~ /^Desktop Action / { next }
    { act = substr(G, 16) }
    K == "Name" { nm[act] = V }
    K == "Exec" { ex[act] = V }
    END {
      n = split(order, o, ";")
      for (i = 1; i <= n; i++) {
        k = o[i]
        if (k == "" || nm[k] == "") continue
        print file "#action:" k, k, nc pad(nm[k], 32) r "  " d ex[k] r, nm[k], ""
        shown++
      }
      if (!shown) print "-", "-", d "this entry has no actions" r, "", ""
    }' "$1" 2> /dev/null | fzx::glyphs_plain 3,4
}

applications::source() {
  if [[ "${FZX_MODE:-apps}" == actions ]]; then
    local file=""
    while (($#)); do
      case "$1" in
        --file) file="${2:-}"; shift ;;
      esac
      shift
    done
    [[ -f "$file" ]] || { printf 'applications: --file needs a desktop file: %s\n' "$file" >&2; return 2; }
    applications::actions "$file"
    return
  fi
  local n=$'\e['"${FZX_COLORS[name]:-1;38;5;111}m"
  local show=0 c=$'\e['"${FZX_COLORS[applications_category]:-38;5;110}m" d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m'
  [[ " ${FZX_TOGGLES:-} " == *" hidden "* ]] && show=1
  [[ -n "${NO_COLOR:+x}" ]] && n="" c="" d="" r=""
  # name, generic name, comment and keywords as drawn, before they are padded to their width. The keywords are there to be
  # searched (fzf searches what it shows), so those the row has already are left out
  applications::entries | fzx::glyphs_plain 3,4,5,11 | LC_ALL=C.UTF-8 awk -F'\t' -v OFS='\t' -v show="$show" -v nc="$n" -v c="$c" -v d="$d" -v r="$r" "$FZX_AWK_CELLS"'
    # the first registered main category in Categories
    function main_cat(c,   n, p, i) {
      n = split(c, p, ";")
      for (i = 1; i <= n; i++) if (p[i] ~ /^(AudioVideo|Audio|Video|Development|Education|Game|Graphics|Network|Office|Science|Settings|System|Utility)$/) return p[i]
      return n ? p[1] : ""
    }
    function pad(t, w) { return cell_pad(t, w) }
    function more(list, has,   n, k, i, out) {
      has = tolower(has); n = split(list, k, ";")
      for (i = 1; i <= n; i++) if (k[i] != "" && !index(has, tolower(k[i]))) { out = out (out == "" ? "" : ", ") k[i]; has = has " " tolower(k[i]) }
      return out
    }
    $10 == 1 && !show { next }
    {
      text = $5 != "" ? $5 : $4
      # the generic name ("Web Browser") is a word to find it by, where the comment is what shows
      kw = more(($5 != "" ? $4 ";" : "") $11, $3 " " text); if (kw != "") text = text (text == "" ? "" : "  ") "(" kw ")"
      nm = $10 == 1 ? d pad($3, 32) r : nc pad($3, 32) r
      print $1, $2, nm "  " c pad(main_cat($6), 12) r "  " d text r, $3, $7
    }' | sort -t$'\t' -k4,4f
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" applications
  applications::source "$@"
}
