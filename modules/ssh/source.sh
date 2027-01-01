#!/usr/bin/env bash
# ssh source. files mode (--host HOST [--dir DIR]): "host<TAB>path<TAB>display" of the files there (ssh::files).
# hosts: "target<TAB>host<TAB>display" a row, target [user@]host (ssh://[user@]host:port on another port) as ssh takes it, from ~/.ssh/config's
# Host entries (Include files too; patterns left out), known_hosts' unhashed entries, and the ssh, scp,
# rsync, mosh and sftp commands zsh-histdb recorded. A target is one row; its sources, last use and count
# are merged. Sort from $FZX_SORT: recent (last use first; never used last, by name) or name.

# for awk: words(line, w): an ssh_config line's keyword (lower case) in w[1] and its arguments after it, as ssh reads them:
# separated by blanks (or one = after the keyword), "quoted" ones whole, a # that starts a word begins a comment; their number
# shellcheck disable=SC2016  # awk
SSH_AWK_WORDS='
  function words(line, w,  n, c, cur, have, q, i) {
    delete w
    sub(/^[ \t]+/, "", line); sub(/\r$/, "", line)
    if (line ~ /^#/ || !match(line, /^[^ \t="]+/)) return 0
    w[1] = tolower(substr(line, 1, RLENGTH)); n = 1
    line = substr(line, RLENGTH + 1); sub(/^[ \t]*=?[ \t]*/, "", line)
    for (i = 1; i <= length(line); i++) {
      c = substr(line, i, 1)
      if (c == "\"") { q = !q; have = 1; continue }
      if (!q && c ~ /[ \t]/) { if (have) w[++n] = cur; cur = ""; have = 0; continue }
      if (!q && !have && c == "#") break
      cur = cur c; have = 1
    }
    if (have) w[++n] = cur
    return n
  }
'

# ssh::_config_files [file] [depth]: ~/.ssh/config (FZX_SSH_CONFIG) and the files its Include lines name, theirs too (16
# deep, as ssh), one per line
ssh::_config_files() {
  local top="${FZX_SSH_CONFIG:-$HOME/.ssh/config}" inc f
  local conf="${1:-$top}" depth="${2:-0}"
  [[ -f "$conf" ]] && ((depth <= 16)) || return 0
  printf '%s\n' "$conf"
  while IFS= read -r inc; do
    # a relative one is in ~/.ssh, whatever file names it
    [[ "$inc" == /* || "$inc" == "~"* ]] || inc="${top%/*}/$inc"
    inc="${inc/#\~/$HOME}"
    while IFS= read -r f; do [[ -f "$f" ]] && ssh::_config_files "$f" "$((depth + 1))"; done < <(compgen -G "$inc")
  done < <(awk "$SSH_AWK_WORDS"'{ n = words($0, w); if (w[1] == "include") for (i = 2; i <= n; i++) print w[i] }' "$conf")
}

# ssh::from_config: "host<TAB>config<TAB><TAB>" a Host name (no * ? or !)
ssh::from_config() {
  local files=()
  mapfile -t files < <(ssh::_config_files | awk '!seen[$0]++')
  ((${#files[@]})) || return 0
  awk "$SSH_AWK_WORDS"'{ n = words($0, w); if (w[1] == "host") for (i = 2; i <= n; i++) if (w[i] != "" && w[i] !~ /[*?!]/) print w[i] "\tconfig\t\t" }' "${files[@]}"
}

# ssh::from_known_hosts: "host<TAB>known<TAB><TAB>" an unhashed known_hosts name ([host]:port as ssh://host:port);
# addresses, IPv4 and IPv6 (a colon left once the port is off), are none
ssh::from_known_hosts() {
  local f="${FZX_SSH_KNOWN_HOSTS:-$HOME/.ssh/known_hosts}"
  [[ -f "$f" ]] || return 0
  awk '$1 !~ /^(\||#|@)/ && NF >= 3 {
      n = split($1, names, ",")
      for (i = 1; i <= n; i++) { h = names[i]; port = ""; if (match(h, /\]:[0-9]+$/)) port = substr(h, RSTART + 1); sub(/^\[/, "", h); sub(/\]:[0-9]+$/, "", h); if (port == ":22") port = ""; if (h !~ /^[0-9.]+$/ && h !~ /:/) print (port == "" ? h : "ssh://" h port) "\tknown\t\t" }
    }' "$f"
}

# ssh::from_history: "target<TAB>history<TAB>last<TAB>count" from histdb (FZX_SSH_HISTDB): the host of each ssh,
# mosh and sftp command (its first word that is not an option or an option's value) and of scp and rsync's
# HOST:PATH words, with the user given (user@host, -l user); a command's newlines and tabs read as blanks
ssh::from_history() {
  local db="${FZX_SSH_HISTDB:-${HISTDB_FILE:-$HOME/.histdb/zsh-history.db}}"
  [[ -f "$db" ]] && command -v sqlite3 > /dev/null || return 0
  command sqlite3 -readonly -separator $'\t' "$db" "
    select replace(replace(c.argv, char(10), ' '), char(9), ' '), max(h.start_time), count(*)
    from history h join commands c on c.id = h.command_id
    where c.argv glob 'ssh *' or c.argv glob 'scp *' or c.argv glob 'rsync *' or c.argv glob 'mosh *'
      or c.argv glob 'sftp *'
    group by c.argv" 2> /dev/null | awk -F'\t' '
    function add(t, last, n) { if (t == "" || t ~ /^[-.\/~]/ || t ~ /[$`'"'"'"*]/) return; if (last > when[t]) when[t] = last; count[t] += n }
    {
      cmd = $1; last = $2; n = $3
      sub(/[;&|].*/, "", cmd)
      w = split(cmd, a, /[ \t]+/)
      if (a[1] == "scp" || a[1] == "rsync") {
        for (i = 2; i <= w; i++) if (a[i] !~ /^-/ && a[i] ~ /^[^\/:]+:/) { t = a[i]; sub(/:.*/, "", t); add(t, last, n) }
        next
      }
      user = port = ""
      # the letters that take a value, which ends their word or is the next one (-fNL 8080:localhost:80, -vp 2222, -p2222)
      valued = a[1] == "sftp" ? "BbcDFiJloPRSX" : a[1] == "mosh" ? "p" : "BbcDEeFIiJLlmOoPpQRSWw"
      for (i = 2; i <= w; i++) {
        if (a[i] ~ /^-[^-]/) {
          word = a[i]
          for (j = 2; j <= length(word); j++) {
            o = substr(word, j, 1)
            if (!index(valued, o)) continue
            val = j < length(word) ? substr(word, j + 1) : a[++i]
            if (a[1] == "ssh" && o == "l") user = val
            if (a[1] == "ssh" && o == "p" || a[1] == "sftp" && o == "P") port = val
            break
          }
          continue
        }
        if (a[i] ~ /^-/) continue
        t = a[i]; if (user != "" && t !~ /@/) t = user "@" t
        if (port ~ /^[0-9]+$/ && port != 22 && t !~ /:/) t = "ssh://" t ":" port
        add(t, last, n); break
      }
    }
    END { for (t in when) print t "\thistory\t" when[t] "\t" count[t] }'
}

# ssh::hosts: every source's rows merged by target: "target<TAB>host<TAB>sources<TAB>last<TAB>count"
ssh::hosts() {
  { ssh::from_config; ssh::from_known_hosts; ssh::from_history; } | awk -F'\t' '
    {
      t = $1
      if (!(t in src)) order[++n] = t
      if (index("," src[t] ",", "," $2 ",") == 0) src[t] = src[t] (src[t] != "" ? "," : "") $2
      if ($3 > last[t]) last[t] = $3
      count[t] += $4
    }
    END {
      for (i = 1; i <= n; i++) {
        t = order[i]; h = t; sub(/^ssh:\/\//, "", h); sub(/^[^@]*@/, "", h)
        print t "\t" h "\t" src[t] "\t" last[t] + 0 "\t" count[t] + 0
      }
    }'
}

# ssh::_split <target>: SSH_DEST ([user@]host) and SSH_PORT ("" for ssh's own) of a target, [user@]host or
# ssh://[user@]host:port, which ssh takes as it is and scp, rsync, ssh-copy-id and ssh-keygen do not
ssh::_split() {
  declare -g SSH_DEST="${1#ssh://}" SSH_PORT=""
  [[ "$1" == ssh://* && "$SSH_DEST" =~ ^(.*):([0-9]+)$ ]] || return 0
  # shellcheck disable=SC2034  # read by the actions and the preview
  SSH_DEST="${BASH_REMATCH[1]}" SSH_PORT="${BASH_REMATCH[2]}"
}

# ssh::_age <epoch> <now> <var>: "3m", "5h", "2d", "7w", "4mo", "2y" ago, "-" for never
ssh::_age() {
  local _d=$(($2 - $1))
  if (($1 == 0)); then printf -v "$3" '%s' "-"
  elif ((_d < 3600)); then printf -v "$3" '%sm' $((_d / 60))
  elif ((_d < 86400)); then printf -v "$3" '%sh' $((_d / 3600))
  elif ((_d < 86400 * 14)); then printf -v "$3" '%sd' $((_d / 86400))
  elif ((_d < 86400 * 60)); then printf -v "$3" '%sw' $((_d / 604800))
  elif ((_d < 86400 * 365)); then printf -v "$3" '%smo' $((_d / 2592000))
  else printf -v "$3" '%sy' $((_d / 31536000)); fi
}

# ssh::args [--host HOST] [--dir DIR]: SSH_HOST and SSH_DIR (files mode)
ssh::args() {
  declare -g SSH_HOST="" SSH_DIR=""
  while (($#)); do
    case "$1" in
      --host) SSH_HOST="${2:-}" ;;
      --dir) SSH_DIR="${2:-}" ;;
      *) shift; continue ;;
    esac
    shift
    (($#)) && shift
  done
  # it goes to ssh as a word of its own: not an option
  [[ "$SSH_HOST" != -* ]] || { printf 'ssh: not a host: %s\n' "$SSH_HOST" >&2; return 2; }
}

# ssh::quote <text> <var>: the text as one word of the remote sh
ssh::quote() { printf -v "$2" "'%s'" "${1//\'/\'\\\'\'}"; }

# ssh::run <host>: the sh script on stdin, run there without asking anything (a host that wants a password
# fails), over a shared connection (FZX_SSH_CONTROL_PERSIST)
ssh::run() {
  local opts=(-T -o BatchMode=yes -o "ConnectTimeout=${FZX_SSH_TIMEOUT:-8}") sock="$FZX_RUNTIME_DIR/ssh-%C" err rc
  # a socket's path has 108 bytes: %C is 40 of them, and ssh adds 17 while it makes it
  if [[ -n "${FZX_SSH_CONTROL_PERSIST-60}" ]] && ((${#sock} + 38 + 17 < 108)); then
    mkdir -p -- "$FZX_RUNTIME_DIR"
    opts+=(-o ControlMaster=auto -o "ControlPath=$sock" -o "ControlPersist=${FZX_SSH_CONTROL_PERSIST:-60}")
  fi
  # stderr through a file: the connection left open would hold a pipe of fzx's open with it
  fzx::mktemp err || return
  command ssh "${opts[@]}" "$1" sh -s 2> "$err"
  rc=$?
  command cat -- "$err" >&2
  rm -f -- "$err"
  return "$rc"
}

# ssh::files: "host<TAB>path<TAB>display" of every file under SSH_DIR (~) on SSH_HOST, by fd, else find
ssh::files() {
  local cd="" q script dim=$'\e['"${FZX_COLORS[ssh_dim]:-38;5;244}m" r=$'\e[0m' rc
  [[ -n "${NO_COLOR:+x}" ]] && dim="" r=""
  [[ -n "$SSH_HOST" ]] || { printf 'ssh: files needs --host HOST\n' >&2; return 2; }
  if [[ -n "$SSH_DIR" && "$SSH_DIR" != "~" ]]; then
    # the first ~/ is the home there, which ssh starts in
    ssh::quote "${SSH_DIR#\~/}" q
    cd="cd -- $q || exit 2"
  fi
  # the directory first, then the files in it; a name with a tab would not be a row
  # shellcheck disable=SC2016  # none of it is for this shell
  script="$cd"'
pwd -P
if command -v fd > /dev/null 2>&1; then fd --type f --hidden --exclude .git --color=never .
elif command -v fdfind > /dev/null 2>&1; then fdfind --type f --hidden --exclude .git --color=never .
else find . -name .git -prune -o -type f -print 2> /dev/null; fi
exit 0'
  ssh::run "$SSH_HOST" <<< "$script" | head -n "$((${FZX_SSH_FILES_LIMIT:-50000} + 1))" |
    awk -v h="$SSH_HOST" -v dim="$dim" -v r="$r" '
      NR == 1 { base = $0; if (base != "/") base = base "/"; next }
      /\t/ { next }
      { sub(/^\.\//, ""); n = split($0, p, "/"); name = p[n]
        printf "%s\t%s%s\t%s%s%s%s\n", h, base, $0, dim, substr($0, 1, length($0) - length(name)), r, name }' |
    fzx::glyphs_plain 3
  rc="${PIPESTATUS[0]}"
  # 141: head had all it wanted
  ((rc == 141)) && rc=0
  return "$rc"
}

# ssh::source (FZX_SSH_NOW: the time the ages count from, for tests)
ssh::source() {
  local t h src last n uses age shown now="${FZX_SSH_NOW:-${EPOCHSECONDS:-$(date +%s)}}" c dim=$'\e['"${FZX_COLORS[ssh_dim]:-38;5;244}m" r=$'\e[0m'
  if [[ "${FZX_MODE:-hosts}" == files ]]; then
    ssh::args "$@" && ssh::files
    return
  fi
  local hc=$'\e['"${FZX_COLORS[ssh_host]:-1;38;5;111}m"
  [[ -n "${NO_COLOR:+x}" ]] && dim="" r="" hc=""
  # the header row, when the view has one (lib/header.sh): the columns named, the sorted one marked
  fzx::require header
  fzx::header_print 2 "$([[ "${FZX_SORT:-recent}" == name ]] && echo HOST || echo LAST)" HOST 40 0 LAST 5 1 USES 4 1 "" 0 0 FROM 0 0
  ssh::hosts | if [[ "${FZX_SORT:-recent}" == name ]]; then
    LC_ALL=C sort -t$'\t' -k2,2 -k1,1
  else
    LC_ALL=C sort -t$'\t' -k4,4nr -k2,2 -k1,1
  fi | while IFS=$'\t' read -r t h src last n; do
    ssh::_age "$last" "$now" age
    c=""
    ((last)) || c="$dim"
    uses=""
    ((n)) && uses="${n}x"
    fzx::cell_pad -k "${t#ssh://}" 40 shown
    printf '%s\t%s\t%s%s%s %s%5s %4s  %s%s\n' "$t" "$h" "$c$hc" "$shown" "$r" "$dim" "$age" "$uses" "$src" "$r"
  done | fzx::or_note 2 "no hosts: none in ~/.ssh/config, known_hosts or the shell history"
}

# ssh::stdin_rows: piped user@host lines into "TARGET<TAB>HOST<TAB>line" as the hosts' rows are (ssh://user@host:port
# for a port), a line without a destination with an empty id
ssh::stdin_rows() {
  LC_ALL=C.UTF-8 awk '
    {
      whole = $0; raw = $0; gsub(/\t/, "    ", raw)
      s = $0; gsub(/\033\[[0-9;:]*m/, "", s)
      id = ""; host = ""
      if (match(s, /^[ \t]*(ssh:\/\/)?[A-Za-z0-9._-]+@[A-Za-z0-9.-]+(:[0-9]+)?([ \t]|$)/)) {
        t = substr(s, 1, RLENGTH); gsub(/[ \t]/, "", t); sub(/^ssh:\/\//, "", t)
        port = ""
        if (match(t, /:[0-9]+$/)) { port = substr(t, RSTART); t = substr(t, 1, RSTART - 1) }
        host = t; sub(/^[^@]*@/, "", host)
        id = (port == "" || port == ":22") ? t : "ssh://" t port
      }
      print id "\t" host "\t" whole "\t" raw; fflush()
    }'
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" ssh
  ssh::source "$@"
}
