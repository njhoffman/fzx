#!/usr/bin/env bats
# the ssh module: hosts from a fixture ssh config, known_hosts and histdb, against stub ssh, ssh-keygen,
# tmux, rsync and ssh-copy-id (their calls logged)

load test_helper

SSHM="$(readlink -f "$BATS_TEST_DIRNAME/../modules/ssh")"

setup() {
  command -v sqlite3 > /dev/null || skip "sqlite3 not installed"
  setup_fzx
  export NO_COLOR=1 CALLS="$BATS_TEST_TMPDIR/calls" FZX_TTY="$BATS_TEST_TMPDIR/tty"
  local d="$BATS_TEST_TMPDIR/dot-ssh"
  mkdir -p "$d/conf.d" "$BATS_TEST_TMPDIR/bin"
  : > "$FZX_TTY"
  export FZX_SSH_CONFIG="$d/config" FZX_SSH_KNOWN_HOSTS="$d/known_hosts" FZX_SSH_HISTDB="$BATS_TEST_TMPDIR/histdb.db"
  printf 'Include conf.d/*\n\nHost desk desk-alias\n  HostName 10.0.0.5\n\nHost *.example.com !bad\n  User x\n' > "$FZX_SSH_CONFIG"
  printf 'Host nas\n  User admin\n' > "$d/conf.d/home"
  printf '|1|abc=|def= ssh-ed25519 AAAA\nbox.lan,10.0.0.9 ssh-ed25519 AAAA\n[git.lan]:2222 ssh-rsa AAAA\n10.0.0.7 ssh-rsa AAAA\n' > "$FZX_SSH_KNOWN_HOSTS"
  sqlite3 "$FZX_SSH_HISTDB" "
    create table commands (id integer primary key, argv text);
    create table history (id integer primary key, command_id int, start_time int);
    insert into commands values (1, 'ssh me@desk'), (2, 'ssh -p 2222 -i ~/.ssh/k git.lan'), (3, 'scp file.txt me@nas:/tmp/'),
      (4, 'rsync -a ./ box.lan:backup/'), (5, 'ssh -l root desk'), (6, 'mosh far'), (7, 'ssh desk ls' || char(10) || 'echo hi'),
      (8, 'ls -l'), (9, 'ssh \$HOST'), (10, 'ssh me@desk | tee log');
    insert into history (command_id, start_time) values (1, 1000), (1, 3000), (2, 2000), (3, 500), (4, 4000), (5, 100),
      (6, 50), (7, 20), (8, 9000), (9, 10), (10, 3500);"
  cat > "$BATS_TEST_TMPDIR/bin/ssh" << 'STUB'
#!/usr/bin/env bash
printf 'ssh %s\n' "$*" >> "$CALLS"
if [[ "$1" == -G ]]; then printf 'user me\nhostname 10.0.0.5\nport 22\nidentityfile ~/.ssh/id_ed25519\nidentityfile ~/.ssh/id_rsa\n'; fi
exit 0
STUB
  printf '#!/usr/bin/env bash\nprintf "ssh-keygen %%s\\n" "$*" >> "$CALLS"\n[[ "$2" == desk ]]\n' > "$BATS_TEST_TMPDIR/bin/ssh-keygen"
  local t
  for t in tmux rsync scp ssh-copy-id; do
    printf '#!/usr/bin/env bash\nprintf "%s %%s\\n" "$*" >> "$CALLS"\n' "$t" > "$BATS_TEST_TMPDIR/bin/$t"
  done
  chmod +x "$BATS_TEST_TMPDIR/bin/"*
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  export FZX_SSH_NOW=10000
}

src() { "$SSHM/source.sh"; }

@test "hosts: config (Include too, no patterns), unhashed known_hosts, and histdb's commands, merged" {
  load_libs log
  source "$SSHM/source.sh" || :
  run ssh::hosts
  local got
  got="$(printf '%s\n' "$output" | cut -f1,3 | sort)"
  [ "$got" = "$(printf '%s\n' $'box.lan\tknown,history' $'desk\tconfig,history' $'desk-alias\tconfig' $'far\thistory' \
    $'ssh://git.lan:2222\tknown,history' $'me@desk\thistory' $'me@nas\thistory' $'nas\tconfig' $'root@desk\thistory' | sort)" ]
}

@test "hosts: the last use is the newest, counts add up; a newline or a pipe ends the command" {
  load_libs log
  source "$SSHM/source.sh" || :
  run ssh::hosts
  [[ "$output" == *$'me@desk\tdesk\thistory\t3500\t3'* ]]
  [[ "$output" == *$'ssh://git.lan:2222\tgit.lan:2222\tknown,history\t2000\t1'* ]]
}

@test "source: last used first, never used last; sort name by host" {
  run src
  [ "$(printf '%s\n' "$output" | cut -f1 | head -4 | paste -sd' ')" = "box.lan me@desk ssh://git.lan:2222 me@nas" ]
  [[ "$(printf '%s\n' "$output" | tail -1)" == *"    -  "* ]]
  [[ "$output" == *"me@desk"*"1h"*"3x  history"* ]]
  FZX_SORT=name run src
  [ "$(printf '%s\n' "$output" | cut -f2 | head -3 | paste -sd' ')" = "box.lan desk desk" ]
}

@test "source: with a header row, the columns named first, the sorted one marked" {
  FZX_SORT_HEADER=1 run src
  [[ "${lines[0]}" == $'\t\tHOST '*" LAST"*" USES  FROM" ]]
  [[ "${lines[1]}" == box.lan* ]]
}

@test "connect: a tmux window a host (after the origin pane's from the popup); outside tmux, here" {
  TMUX=x "$SSHM/actions.sh" connect me@desk box.lan
  grep -q '^tmux new-window -n desk bash -c ' "$CALLS"
  grep -qx '  exit "$rc" ssh me@desk' "$CALLS"
  grep -q '^tmux new-window -n box bash -c ' "$CALLS"
  grep -qx '  exit "$rc" ssh box.lan' "$CALLS"
  TMUX=x FZX_ORIGIN_PANE=%4 "$SSHM/actions.sh" connect nas
  grep -q '^tmux new-window -a -t %4 -n nas bash -c ' "$CALLS"
  grep -qx '  exit "$rc" ssh nas' "$CALLS"
  : > "$CALLS"
  TMUX="" "$SSHM/actions.sh" connect desk nas
  [ "$(cat "$CALLS")" = "ssh desk" ]
  "$SSHM/actions.sh" here box.lan
  grep -qx 'ssh box.lan' "$CALLS"
}

@test "send and fetch copy with rsync -a and its progress, else scp -r" {
  load_libs log
  source "$SSHM/actions.sh" || :
  ssh::_copy ./notes desk:srv
  grep -qx 'rsync -a --info=progress2 -- ./notes desk:srv' "$CALLS"
  FZX_SSH_RSYNC="" ssh::_copy desk:log .
  grep -qx 'scp -r -- desk:log .' "$CALLS"
}

@test "copy-id and edit" {
  "$SSHM/actions.sh" copy-id desk
  grep -qx 'ssh-copy-id desk' "$CALLS"
  printf '#!/usr/bin/env bash\nprintf "editor %%s\\n" "$*" >> "$CALLS"\n' > "$BATS_TEST_TMPDIR/bin/fake-editor"
  chmod +x "$BATS_TEST_TMPDIR/bin/fake-editor"
  VISUAL=fake-editor "$SSHM/actions.sh" edit me@desk-alias
  grep -qx "editor +3 -- $FZX_SSH_CONFIG" "$CALLS"
  # a host an Included file defines: that file at its Host line; one none defines: the config at its end
  VISUAL=fake-editor "$SSHM/actions.sh" edit nas
  grep -qx "editor +1 -- ${FZX_SSH_CONFIG%/*}/conf.d/home" "$CALLS"
  VISUAL=fake-editor "$SSHM/actions.sh" edit nowhere
  grep -qx "editor +$(wc -l < "$FZX_SSH_CONFIG") -- $FZX_SSH_CONFIG" "$CALLS"
  VISUAL=fake-editor "$SSHM/actions.sh" edit far
  grep -qx "editor +7 -- $FZX_SSH_CONFIG" "$CALLS"
}

@test "preview: ssh -G's settings once each, known_hosts, the commands that named the host" {
  run "$SSHM/preview.sh" me@desk desk
  [ "${lines[0]}" = "me@desk" ]
  [[ "$output" == *"hostname     10.0.0.5"* && "$output" == *"identityfile ~/.ssh/id_ed25519"* ]]
  [[ "$output" != *id_rsa* ]]
  [[ "$output" == *"known        in known_hosts"* ]]
  [[ "$output" == *"ssh me@desk | tee log"* && "$output" == *"ssh desk ls echo hi"* && "$output" != *"git.lan"* ]]
  # the host as a word: not inside a longer name or a path, and _ is no wildcard; host:path and ssh:// count
  sqlite3 "$FZX_SSH_HISTDB" "insert into commands values (20, 'ssh desk-alias'), (21, 'scp ~/desk/x far:/tmp'),
    (22, 'ssh deskXtop'), (23, 'rsync -a ./ desk:out/'), (24, 'ssh ssh://me@desk:2200');
    insert into history (command_id, start_time) values (20, 5000), (21, 5001), (22, 5002), (23, 5003), (24, 5004);"
  run "$SSHM/preview.sh" me@desk desk
  [[ "$output" != *desk-alias* && "$output" != *"~/desk/x"* && "$output" != *deskXtop* ]]
  [[ "$output" == *"rsync -a ./ desk:out/"* && "$output" == *"ssh ssh://me@desk:2200"* ]]
  run "$SSHM/preview.sh" d_sk d_sk
  [[ "$output" != *"ssh me@desk"* ]]
  run "$SSHM/preview.sh" far far
  [[ "$output" == *"not in known_hosts"* ]]
}

@test "under fzx: enter connects (become), alt-enter here, alt-s and alt-F ask" {
  stub_fzf
  run "$FZX" -m ssh
  [ "$(fzf_bind enter)" = "enter:become($FZX _cb action connect {+s1})" ]
  [ "$(fzf_bind alt-enter)" = "alt-enter:become($FZX _cb action here {+s1})" ]
  [[ "$(fzf_bind alt-s)" == *"execute("*"_cb action send {+s1})"* ]]
  FZX_PRINT=1 run "$FZX" -m ssh
  run fzf_bind enter
  [ "$status" -ne 0 ]
}

@test "menu: applicable with ssh and a host; the summary counts them and names the last used" {
  load_libs log
  source "$SSHM/manifest.sh" || :
  ssh::applicable ssh
  [ "$(ssh::summary ssh)" = "9 hosts, last: box.lan" ]
  FZX_SSH_CONFIG=/nonexistent FZX_SSH_KNOWN_HOSTS=/nonexistent FZX_SSH_HISTDB=/nonexistent run ssh::applicable ssh
  [ "$status" -ne 0 ]
  # applicable asks the history only when the config and known_hosts name no host
  local real
  real="$(command -v sqlite3)"
  printf '#!/usr/bin/env bash\necho x >> "%s/sqlite.calls"\nexec "%s" "$@"\n' "$BATS_TEST_TMPDIR" "$real" > "$BATS_TEST_TMPDIR/bin/sqlite3"
  chmod +x "$BATS_TEST_TMPDIR/bin/sqlite3"
  ssh::applicable ssh
  [ ! -e "$BATS_TEST_TMPDIR/sqlite.calls" ]
  FZX_SSH_CONFIG=/nonexistent FZX_SSH_KNOWN_HOSTS=/nonexistent ssh::applicable ssh
  [ -s "$BATS_TEST_TMPDIR/sqlite.calls" ]
}

@test "components: every row has its five fields" {
  local bad
  bad="$(grep -v '^#' "$SSHM/components.tsv" | awk -F'  +|\t' 'NF != 5')"
  [ -z "$bad" ] || { printf 'rows without five fields:\n%s\n' "$bad"; return 1; }
}

# an ssh that runs the script it is given here, in $THERE
ssh_here() {
  export THERE="$BATS_TEST_TMPDIR/there"
  mkdir -p "$THERE/sub dir/it's" "$THERE/.git"
  printf 'one\n' > "$THERE/a.txt"
  printf 'two\n' > "$THERE/sub dir/it's/b.txt"
  : > "$THERE/.git/x"
  cat > "$BATS_TEST_TMPDIR/bin/ssh" << 'STUB'
#!/usr/bin/env bash
printf 'ssh %s\n' "$*" >> "$CALLS"
[[ "$*" == *" down sh -s" ]] && { echo "ssh: no route" >&2; exit 255; }
cd "$THERE" && exec sh -s
STUB
}

@test "files: what is under the directory there, by fd or find, over a connection that asks nothing" {
  ssh_here
  local t find
  FZX_MODE=files run "$SSHM/source.sh" --host desk
  [ "$(sort <<< "$output")" = "$(printf 'desk\t%s\t%s\n' "$THERE/a.txt" a.txt "$THERE/sub dir/it's/b.txt" "sub dir/it's/b.txt" | sort)" ]
  grep -q -- '-o BatchMode=yes -o ConnectTimeout=8 .*desk sh -s' "$CALLS"
  find="$(PATH="$(path_without fd fdfind)" FZX_MODE=files "$SSHM/source.sh" --host desk | sort)"
  [ "$find" = "$(sort <<< "$output")" ]
  # a directory, with a quote and a space in its name
  FZX_MODE=files run "$SSHM/source.sh" --host desk --dir "~/sub dir/it's"
  [ "$output" = $'desk\t'"$THERE/sub dir/it's/b.txt"$'\tb.txt' ]
  FZX_SSH_FILES_LIMIT=1 FZX_MODE=files run "$SSHM/source.sh" --host desk
  [ "$status" -eq 0 ] && [ "${#lines[@]}" -eq 1 ] || false
  # it fails: so does the source, saying why
  FZX_MODE=files run "$SSHM/source.sh" --host down
  [ "$status" -eq 255 ] && [[ "$output" == *"no route"* ]] || false
  FZX_MODE=files run "$SSHM/source.sh"
  [ "$status" -eq 2 ]
  FZX_MODE=files run "$SSHM/source.sh" --host -oProxyCommand=x
  [ "$status" -eq 2 ]
}

@test "files: the preview reads the file there; FZX_SSH_PREVIEW_REMOTE=0 only names it" {
  ssh_here
  FZX_MODE=files run "$SSHM/preview.sh" desk "$THERE/sub dir/it's/b.txt"
  [[ "$output" == *"desk:$THERE/sub dir/it's/b.txt"* && "$output" == *two* ]]
  FZX_MODE=files run "$SSHM/preview.sh" desk "$THERE/none"
  [[ "$output" == *"could not read it there"* ]]
  : > "$CALLS"
  FZX_SSH_PREVIEW_REMOTE=0 FZX_MODE=files run "$SSHM/preview.sh" desk "$THERE/a.txt"
  [[ "$output" == *"$THERE/a.txt"* && "$output" != *one* ]]
  [ ! -s "$CALLS" ]
  [ -z "$(ls -A "$FZX_CACHE_DIR/tmp")" ]
}

@test "files: fetch takes the selected ones into one directory, their names as they are" {
  load_libs log
  source "$SSHM/actions.sh" || :
  ssh::_fetch_into "$BATS_TEST_TMPDIR/got" desk "/x/a b" /y
  [ -d "$BATS_TEST_TMPDIR/got" ]
  grep -qxF "rsync -a -s --info=progress2 -- desk:/x/a b desk:/y $BATS_TEST_TMPDIR/got/" "$CALLS"
  FZX_SSH_RSYNC="" ssh::_fetch_into "$BATS_TEST_TMPDIR/got" desk /y
  grep -qxF "scp -- desk:/y $BATS_TEST_TMPDIR/got/" "$CALLS"
}

@test "files: under fzx ctrl-o opens a host's; enter prints, alt-F fetches, the rest act on the host" {
  stub_fzf
  run "$FZX" -m ssh
  [ "$(fzf_bind ctrl-o)" = "ctrl-o:transform:$FZX _cb nav goto ssh:files --host {1}" ]
  run "$FZX" -m ssh:files --host desk --dir src
  [ "$(fzf_bind enter)" = "enter:accept" ]
  [[ "$(fzf_bind alt-F)" == "alt-F:execute($FZX _cb action fetch {1} {+s2})"* ]]
  [ "$(fzf_bind alt-enter)" = "alt-enter:become($FZX _cb action here {1})" ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *"--accept-nth={1}:{2} "* && " ${FZF_ARGS[*]} " == *"--header=desk:src"* ]]
}

@test "fetch: two files of one name are refused, replacing one that is there asks; ctrl-d at the question fetches nothing" {
  load_libs log ask builtin
  source "$SSHM/actions.sh" || :
  local got="$BATS_TEST_TMPDIR/got"
  mkdir -p "$got"
  run ssh::_fetch_ok "$got" /x/a /y/a
  [ "$status" -eq 2 ]
  ssh::_fetch_ok "$got" /x/a /y/b
  touch "$got/a"
  printf n > "$FZX_TTY"
  run ssh::_fetch_ok "$got" /x/a
  [ "$status" -eq 1 ]
  grep -qF "$got/a" "$FZX_TTY"
  printf y > "$FZX_TTY"
  ssh::_fetch_ok "$got" /x/a
  : > "$FZX_TTY"
  : > "$CALLS"
  run ssh::fetch desk /x/a
  [ "$status" -eq 0 ]
  ! grep -q rsync "$CALLS"
}

@test "fetch: with files selected it fetches them and returns, without asking for a remote path; a refusal too" {
  load_libs log ask builtin
  source "$SSHM/actions.sh" || :
  local got="$BATS_TEST_TMPDIR/got" asked="$BATS_TEST_TMPDIR/asked"
  mkdir -p "$got"
  # the questions answered: the directory for every one
  fzx::ask() { printf '%s\n' "$2" >> "$asked"; printf -v "$3" '%s' "$got"; }
  fzx::pause() { :; }
  : > "$CALLS"
  run ssh::fetch desk /x/a /y/b
  [ "$status" -eq 0 ]
  [ "$(wc -l < "$asked")" -eq 1 ]
  ! grep -q 'remote path' "$asked"
  [ "$(grep -c rsync "$CALLS")" -eq 1 ]
  grep -qF "desk:/x/a desk:/y/b $got/" "$CALLS"
  # two of one name: refused (2), and no question after it
  : > "$asked"
  : > "$CALLS"
  run ssh::fetch desk /x/a /y/a
  [ "$status" -eq 2 ]
  ! grep -q 'remote path' "$asked"
  ! grep -q rsync "$CALLS"
}

@test "another port: connect takes the target as it is; copies, copy-id and the preview get the port" {
  local t=ssh://me@git.lan:2222
  TMUX=x "$SSHM/actions.sh" connect "$t"
  grep -q '^tmux new-window -n git bash -c ' "$CALLS"
  grep -qx "  exit \"\$rc\" ssh $t" "$CALLS"
  "$SSHM/actions.sh" copy-id "$t"
  grep -qx 'ssh-copy-id -p 2222 me@git.lan' "$CALLS"
  load_libs log
  source "$SSHM/actions.sh" || :
  ssh::_fetch_into "$BATS_TEST_TMPDIR/got" "$t" /y
  grep -qxF -- "rsync -a -s --info=progress2 -e ssh -p 2222 -- me@git.lan:/y $BATS_TEST_TMPDIR/got/" "$CALLS"
  FZX_SSH_RSYNC="" ssh::_fetch_into "$BATS_TEST_TMPDIR/got" "$t" /y
  grep -qxF -- "scp -P 2222 -- me@git.lan:/y $BATS_TEST_TMPDIR/got/" "$CALLS"
  run "$SSHM/preview.sh" "$t" git.lan:2222
  [ "${lines[0]}" = "me@git.lan:2222" ]
  grep -qF 'ssh-keygen -F [git.lan]:2222 ' "$CALLS"
}

@test "config: Host=, quotes, comments after the names, an Include of an Include; patterns left out" {
  printf 'Include "conf.d/home"\nHost=eq\nHost "quoted" two # not-a-host\n\tHOST tabbed *.x !no\n#Host commented\n' > "$FZX_SSH_CONFIG"
  printf 'Host nas\nInclude conf.d/deeper\n' > "$BATS_TEST_TMPDIR/dot-ssh/conf.d/home"
  printf 'Host deep\nInclude conf.d/home\n' > "$BATS_TEST_TMPDIR/dot-ssh/conf.d/deeper"
  load_libs log
  source "$SSHM/source.sh" || :
  run ssh::from_config
  [ "$(printf '%s\n' "$output" | cut -f1 | sort | tr '\n' ' ')" = "deep eq nas quoted tabbed two " ]
}

@test "history: combined options: the letter that takes a value takes the rest of its word, or the next" {
  sqlite3 "$FZX_SSH_HISTDB" "delete from history; delete from commands;
    insert into commands values (1, 'ssh -fNL 8080:localhost:80 tunnel'), (2, 'ssh -vp 2222 me@ported'), (3, 'ssh -Ap2200 glued'),
      (4, 'ssh -lroot rooted'), (5, 'sftp -P 2022 files'), (6, 'sftp -l 500 slow');
    insert into history (command_id, start_time) select id, 1000 from commands;"
  load_libs log
  source "$SSHM/source.sh" || :
  : > "$FZX_SSH_CONFIG"; : > "$FZX_SSH_KNOWN_HOSTS"
  run ssh::hosts
  [ "$(printf '%s\n' "$output" | cut -f1 | sort | tr '\n' ' ')" = "me@ssh://ported:2222 root@rooted slow ssh://files:2022 ssh://glued:2200 tunnel " ] ||
    [ "$(printf '%s\n' "$output" | cut -f1 | sort | tr '\n' ' ')" = "root@rooted slow ssh://files:2022 ssh://glued:2200 ssh://me@ported:2222 tunnel " ]
}

@test "hosts: IPv6 addresses in known_hosts are left out as IPv4 ones are" {
  printf '%s ssh-ed25519 AAAA\n' 2001:db8::1 'fe80::1%eth0' '[2001:db8::2]:2222' '[fe80::a%eth0]:22' 10.0.0.7 six.lan,2001:db8::3 > "$FZX_SSH_KNOWN_HOSTS"
  load_libs log
  source "$SSHM/source.sh" || :
  run ssh::from_known_hosts
  [ "$output" = $'six.lan\tknown\t\t' ]
}

@test "send and fetch: a local name with a colon is not taken for a host" {
  load_libs log
  source "$SSHM/actions.sh" || :
  cd "$BATS_TEST_TMPDIR"
  touch a:b.txt
  # the answers, in order
  fzx::ask() { printf -v "$3" '%s' "${ANSWERS[0]}"; ANSWERS=("${ANSWERS[@]:1}"); }
  fzx::require() { :; }
  ANSWERS=(a:b.txt srv)
  ssh::send desk
  grep -qxF 'rsync -a --info=progress2 -- ./a:b.txt desk:srv' "$CALLS"
  ANSWERS=("$PWD/a:b.txt" srv)
  ssh::send desk
  grep -qxF "rsync -a --info=progress2 -- $PWD/a:b.txt desk:srv" "$CALLS"
  ANSWERS=(log c:d)
  ssh::fetch desk
  grep -qxF 'rsync -a --info=progress2 -- desk:log ./c:d' "$CALLS"
  ssh::_fetch_into c:d desk /y
  grep -qxF 'rsync -a -s --info=progress2 -- desk:/y ./c:d/' "$CALLS"
}

@test "connect: a window whose ssh fails stays until a key, its error readable; any other exit closes it" {
  local real i
  rm "$BATS_TEST_TMPDIR/bin/tmux"
  real="$(command -v tmux)" || skip "tmux not installed"
  printf '#!/usr/bin/env bash\nexec "%s" -S "%s/t.sock" "$@"\n' "$real" "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/tmux"
  # refused: 255; up: runs until told to end
  mkfifo "$BATS_TEST_TMPDIR/end"
  cat > "$BATS_TEST_TMPDIR/bin/ssh" << 'STUB'
#!/usr/bin/env bash
[[ "$1" == refused ]] && { echo "connect to host refused port 22: Connection refused" >&2; exit 255; }
exec cat "$BATS_TEST_TMPDIR/end"
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/"{tmux,ssh}
  tmux -f /dev/null new-session -d -s keep -x 80 -y 20 'sleep 60'
  local ok=1
  {
    TMUX="$BATS_TEST_TMPDIR/t.sock,1,0" "$SSHM/actions.sh" connect refused up
    for ((i = 0; i < 100; i++)); do [[ "$(tmux capture-pane -p -t keep:refused)" == *"press a key"* ]] && break; sleep 0.1; done
    [[ "$(tmux capture-pane -p -t keep:refused)" == *"Connection refused"*"press a key"* ]] || ok="no message"
    # tmux names what ssh runs as, not the bash around it
    for ((i = 0; i < 50; i++)); do [[ "$(tmux display-message -p -t keep:up '#{pane_current_command}')" == cat ]] && break; sleep 0.1; done
    [[ "$(tmux display-message -p -t keep:up '#{pane_current_command}')" == cat ]] || ok="bash named"
    tmux send-keys -t keep:refused x
    timeout 5 bash -c ': > "$BATS_TEST_TMPDIR/end"'
    for ((i = 0; i < 100; i++)); do [[ "$(tmux list-windows -t keep -F '#W' | wc -l)" == 1 ]] && break; sleep 0.1; done
    [[ "$(tmux list-windows -t keep -F '#W' | wc -l)" == 1 ]] || ok="windows left"
  } || :
  tmux kill-server || :
  [ "$ok" = 1 ] || { echo "$ok"; false; }
}

@test "source: a host in wide characters keeps the columns" {
  printf 'Host 例え.jp\n' >> "$FZX_SSH_CONFIG"
  FZX_SORT_HEADER=1 run src
  local l
  for l in "${lines[@]:1}"; do
    [[ "$l" == *例え* ]] && [ "$(cell_of "$l" config)" = "$(cell_of "${lines[0]}" FROM)" ] && return 0
  done
  false
}
