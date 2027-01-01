#!/usr/bin/env bats
# every mode of every module where there is nothing to list: its tools are there and answer with nothing. One run
# (setup_file) lists each of them by each of its sorts; the tests read what it found

load test_helper

setup_file() {
  export W="$BATS_FILE_TMPDIR/w"
  mkdir -p "$W"/{bin,dir,home/src,home/.password-store,home/.histdb,home/.config/fzx,tmp} "$W/apps"
  local t p
  # the real tools a source works with, and nothing else
  for t in bash sh env awk gawk sed grep rg fd fdfind sort cut head tail tr cat tac wc cp mv rm mkdir mktemp mkfifo ls ln stat date \
    basename dirname readlink realpath sleep timeout find xargs paste comm join uniq seq tee od md5sum sha256sum cksum jq python3 git \
    sqlite3 id uname kill column touch test true false printf expr nproc getconf file getent flock setsid infocmp tput fzf diff \
    cmp nl iconv perl; do
    p="$(type -P "$t")" && ln -s "$p" "$W/bin/$t"
  done
  stub() { local body="$1"; shift; for t; do rm -f "$W/bin/$t"; printf '#!/bin/sh\n%s\n' "$body" > "$W/bin/$t"; chmod +x "$W/bin/$t"; done; }
  stub 'exit 0' systemctl journalctl docker playerctl mpc nmcli ip ss lsof gpg pass i3-msg xrandr displayd kdeconnect-cli clipd \
    avahi-browse gh aws tldr apropos man locate plocate ghq zoxide yt-dlp crontab ssh ssh-keygen atq ufw sudo apt dpkg dpkg-query \
    flatpak snap npm pip pipx cargo go brew yq nvim musicman bluetoothctl loginctl notify-send fc-list zsh aisessions claude-log \
    claude-projects tmux todo-status trash
  stub 'case "$*" in *list*) echo "[]" ;; *) echo ;; esac' pactl
  stub 'echo "{\"type\":\"a\",\"data\":[{}]}"' busctl
  stub 'echo "[]"' notifyd
  stub '[ "$2" = --json ] && echo "{\"items\":[]}"' trash-list
  stub 'printf "{\"result\":\"success\",\"arguments\":{\"torrents\":[]}}\n200 x"' curl
  # the header row alone
  stub 'echo "PID PPID USER %CPU %MEM RSS ELAPSED STAT TT COMMAND"' ps
  sqlite3 "$W/home/.histdb/zsh-history.db" \
    "create table commands (id integer primary key, argv text); create table places (id integer primary key, host text, dir text);
     create table history (id integer primary key, session int, command_id int, place_id int, exit_status int, start_time int, duration int);" \
    2> /dev/null || :
  git init -q "$W/dir"
  : > "$W/input.txt"
  cat > "$W/probe.sh" << 'PROBE'
# probe.sh MODULE[:MODE]: a line per mode and sort: BLANK (no row but the header's) and CLICK (a click on the sorted
# column's name in the header row, which has the arrow, is not this sort)
exec < /dev/null
source "$R/lib/core.sh" && fzx::require log config rows nav || exit
if [[ "$1" != *:* ]]; then
  (fzx::_rows_load "$1" > /dev/null 2>&1; printf '%s\n' "${FZX_MODES[@]}") | while read -r m; do timeout 20 bash "$W/probe.sh" "$1:$m"; done
  exit
fi
fzx::_rows_load "$1" > /dev/null 2>&1
sorts=() hdr=""
fzx::comp_sort_names sorts
fzx::_nav_header_row() { printf -v "$1" '%s' "$hdr"; }
for s in "${sorts[@]:-}"; do
  FZX_SORT="$s"
  fzx::comp_current
  rows="$(fzx::_rows_source 2> /dev/null | tr '\0' '\n'; exit "${PIPESTATUS[0]}")" rc=$?
  n="$(grep -c . <<< "$rows")" h="${_FZX_ROWS[header]:-0}"
  ((rc == 0 && n <= h)) && printf 'BLANK %s %s\n' "$1" "$s"
  ((h)) && [[ -n "$s" ]] || { printf 'SEEN %s %s\n' "$1" "$s"; continue; }
  hdr="$(head -1 <<< "$rows" | sed 's/\x1b\[[0-9;:]*m//g; s/\t/ /g')"
  printf 'SEEN %s %s %s\n' "$1" "$s" "$hdr"
  [[ "$hdr" == *[↑↓]* ]] || continue
  left="${hdr%%[↑↓]*}" got=""
  FZF_CLICK_HEADER_COLUMN="${#left}" FZF_CLICK_HEADER_WORD="$hdr" fzx::_nav_clicked_sort got || :
  [[ "$got" == "$s" ]] || printf 'CLICK %s %s: %s is %s\n' "$1" "$s" "${left##* }" "${got:-nothing}"
done
PROBE
  cd "$W/dir"
  for p in "$FZX_REPO"/modules/*/; do basename "$p"; done |
    env -i HOME="$W/home" PATH="$W/bin" LANG=C.UTF-8 TERM=xterm-256color USER=nobody TMPDIR="$W/tmp" R="$FZX_REPO" W="$W" \
      FZX_RUNTIME_DIR="$W/run" FZX_STATE_DIR="$W/state" FZX_CONFIG_DIR="$W/config" FZX_CACHE_DIR="$W/cache" \
      XDG_RUNTIME_DIR="$W/xrun" DBUS_SESSION_BUS_ADDRESS="unix:path=$W/none" GNUPGHOME="$W/home/.gnupg" \
      FZX_SORTED_SHOW=header FZX_ROWS_TIMEOUT=10 FZX_FIREWALL_APPS_DIR="$W/apps" \
      bash -c 'xargs -P 6 -I{} timeout 120 bash "$W/probe.sh" {}' > "$W/found" 2> /dev/null
  # a source cut off by its timeout can leave a child
  FZX_CACHE_DIR="$W/cache" kill_left_behind
}

@test "nothing to list: every mode says so in a note under its header row, or fails; none is blank" {
  (($(grep -c '^SEEN' "$W/found") > 250))
  # piped lines are shown as they came: none are none
  run grep '^BLANK' "$W/found"
  [ "$output" = "BLANK stdin:main " ] || { printf '%s\n' "$output"; false; }
}

@test "the sorted column's name in the header row is that sort's for a click, in every mode that names it" {
  (($(grep -c '[↑↓]' "$W/found") > 50))
  run grep '^CLICK' "$W/found"
  [ -z "$output" ] || { printf '%s\n' "$output"; false; }
}

@test "newest first is AGE↑ in every list: the smallest age comes first" {
  (($(grep -c 'AGE↑' "$W/found") > 5))
  run grep 'AGE↓' "$W/found"
  [ -z "$output" ] || { printf '%s\n' "$output"; false; }
}
