#!/usr/bin/env bats
# the docker module with a stubbed docker command (calls are logged; nothing touches a real daemon)

load test_helper

DOCKER="$(readlink -f "$BATS_TEST_DIRNAME/../modules/docker")"

setup() {
  setup_fzx
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  CALLS="$BATS_TEST_TMPDIR/calls"
  cat > "$BATS_TEST_TMPDIR/bin/docker" << STUB
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$CALLS"
case "\$*" in
  'ps -a --format'*|'ps --format'*)
    printf 'c1\texited\told-job\tbusybox\tExited (0) 2 days ago\t\n'
    [[ "\$*" == 'ps -a'* ]] || exit 0
    printf 'c2\trunning\tweb\tnginx:1\tUp 3 hours\t0.0.0.0:80->80/tcp\n' ;;
  'images -q --filter dangling=true') echo i2 ;;
  'images --format'*) printf 'i1\tnginx\t1\t2 weeks ago\t180MB\ni2\t<none>\t<none>\t3 months ago\t12MB\n' ;;
  'volume ls -q --filter dangling=true') echo spare ;;
  'volume ls --format'*) printf 'data\tlocal\t/var/lib/docker/volumes/data/_data\nspare\tlocal\t/var/lib/docker/volumes/spare/_data\n' ;;
  'network ls --format'*) printf 'n1\tbridge\tbridge\tlocal\n' ;;
  'compose version') echo 'Docker Compose version v2' ;;
  'compose ls -a --format json') echo '[{"Name":"site","Status":"running(2)","ConfigFiles":"/srv/site/compose.yml"}]' ;;
  'exec c2 sh -c command -v zsh') exit 1 ;;
  'exec c2 sh -c command -v bash') exit 0 ;;
  # c3: an image without a shell
  'exec c3 sh -c :') exit 126 ;;
  'inspect --format {{.Name}} c2') echo /web ;;
  'inspect --format {{.Name}} c3') echo /distroless ;;
esac
exit 0
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/docker"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

plain() { sed 's/\x1b\[[0-9;:]*m//g'; }
src() { FZX_MODE="$1" "$DOCKER/source.sh" | plain; }
act() { FZX_MODE="$1" "$DOCKER/actions.sh" "${@:2}"; }

@test "containers: the running ones; the all toggle (alt-a) asks for every state, running first" {
  run src containers
  [ "${#lines[@]}" -eq 1 ]
  grep -qxF 'ps --format {{.ID}}\t{{.State}}\t{{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}' "$CALLS"
  FZX_TOGGLES=all run src containers
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == c2$'\t'*web*nginx:1*'Up 3 hours'*'0.0.0.0:80->80/tcp'$'\t'web ]]
  [[ "${lines[1]}" == c1$'\t'*old-job* ]]
}

@test "images: references, dangling ones dim; volumes: unused ones dim" {
  run bash -c "FZX_MODE=images '$DOCKER/source.sh'"
  [[ "${lines[0]}" == i1$'\t'*'nginx:1'* && "${lines[0]}" != i1$'\t'$'\e[38;5;244m'* ]]
  [[ "${lines[1]}" == i2$'\t'$'\e[38;5;244m<none>'* ]]
  run src volumes
  [[ "${lines[0]}" == data$'\t'*'in use'* && "${lines[1]}" == spare$'\t'*unused* ]]
}

@test "networks and compose projects" {
  run src networks
  [[ "$output" == n1$'\t'*bridge*local* ]]
  run src compose
  [ "$status" -eq 0 ]
  [[ "$output" == site$'\t'*'running(2)'*'/srv/site/compose.yml'$'\t'site ]]
}

@test "actions map to the mode's docker command" {
  act containers start c1 c2
  act compose stop site
  act compose remove web
  act images remove i1 i2
  act volumes remove spare
  act containers prune
  act volumes prune
  grep -qx 'start c1 c2' "$CALLS"
  # ctrl-x stops a project's services; down is alt-x's, confirmed
  grep -qx 'compose -p site stop' "$CALLS"
  grep -qx 'compose -p web down' "$CALLS"
  grep -qx 'rmi -f i1 i2' "$CALLS"
  grep -qx 'volume rm -f spare' "$CALLS"
  grep -qx 'container prune -f' "$CALLS"
  # named volumes too (Docker 23 on prunes only anonymous ones without -a)
  grep -qx 'volume prune -a -f' "$CALLS"
}

@test "run: the options split as the shell would (a directory with spaces and quotes mounts whole), nothing evaluated" {
  local d="$BATS_TEST_TMPDIR/my dir's" opts
  mkdir -p "$d"
  # what is typed at the two prompts (one pipe: each prompt opens the tty anew): the prefill as quoted, no command
  opts="-it --rm -v '${d//\'/\'\\\'\'}':/work -w /work -e X=\$(touch $BATS_TEST_TMPDIR/evaluated)"
  (cd "$d" && FZX_TTY=/dev/fd/3 act images run img 3< <(printf '%s\n' "$opts" ""))
  grep -qxF -- "run -it --rm -v $d:/work -w /work -e X=\$(touch $BATS_TEST_TMPDIR/evaluated) --entrypoint sh img -c for s in zsh bash ash sh; do command -v \$s > /dev/null && exec \$s; done" "$CALLS"
  [ ! -e "$BATS_TEST_TMPDIR/evaluated" ]
  # a command: the image's sh runs it, whatever its entrypoint is
  (cd "$d" && FZX_TTY=/dev/fd/3 act images run img 3< <(printf '%s\n' "--rm" "env | sort"))
  grep -qxF -- "run --rm --entrypoint sh img -c env | sort" "$CALLS"
  # an unmatched quote: refused, docker not run
  : > "$CALLS"
  (cd "$d" && FZX_TTY=/dev/fd/3 FZX_PAUSE=0 act images run img 3< <(printf '%s\n' "-it -v 'open" "")) || :
  ! grep -q '^run' "$CALLS"
}

@test "an action outside its modes does nothing and says so" {
  run act images exec i1
  [ "$status" -eq 2 ]
  [[ "$output" == *'exec does not apply to images'* ]]
  [ ! -f "$CALLS" ] || ! grep -q '^exec' "$CALLS"
}

# run a docker:: function with the module's actions loaded
docker_fn() { FZX_REPO="$FZX_REPO" bash -c 'source "$FZX_REPO/lib/core.sh"; source "$1/actions.sh"; shift; "$@"' _ "$DOCKER" "$@"; }

@test "cmd: through the container's sh when it has one, as words without; a header per container" {
  run docker_fn docker::cmd_run 'ls / | head -1' c2 c3
  [ "$status" -eq 0 ]
  grep -qxF 'exec c2 sh -c ls / | head -1' "$CALLS"
  grep -qxF 'exec c3 ls / | head -1' "$CALLS"
  [[ "$(printf '%s\n' "$output" | plain)" == *'── web: ls / | head -1'*'── distroless: ls / | head -1'* ]]
}

@test "cmd history: newest last, once each, capped at FZX_DOCKER_CMD_HISTORY" {
  docker_fn docker::cmd_remember 'ls /'
  docker_fn docker::cmd_remember 'uname -a'
  docker_fn docker::cmd_remember 'ls /'
  [ "$(cat "$FZX_STATE_DIR/docker/cmd_history")" = $'uname -a\nls /' ]
  FZX_DOCKER_CMD_HISTORY=1 docker_fn docker::cmd_remember 'id'
  [ "$(cat "$FZX_STATE_DIR/docker/cmd_history")" = id ]
}

@test "cmd applies to containers only; df in any mode, into the pager" {
  run act images cmd i1
  [[ "$output" == *'cmd does not apply to images'* ]]
  PAGER=cat run act volumes df
  [ "$status" -eq 0 ]
  grep -qx 'system df' "$CALLS" && grep -qx 'system df -v' "$CALLS" || false
}

@test "exec: the first shell the container has" {
  run act containers exec c2
  grep -qx 'exec -it c2 bash' "$CALLS"
}

@test "under fzx: mode, toggle and action keys are bound" {
  stub_fzf
  run "$FZX" -m docker
  [ "$status" -eq 0 ]
  [[ "$(fzf_bind alt-a)" == *'_cb toggle all'* ]]
  [[ "$(fzf_bind alt-s)" == *'_cb action start'* ]]
  [[ "$(fzf_bind alt-x)" == *'confirm'*'remove'* || "$(fzf_bind alt-x)" == *'_cb action remove'* ]]
}

@test "logs of several containers: merged, each line prefixed with its container's name" {
  # inspect gives the name, logs prints two lines and ends
  cat > "$BATS_TEST_TMPDIR/bin/docker" << STUB
#!/usr/bin/env bash
case "\$1" in
  inspect) echo "/name-\${@: -1}" ;;
  logs) printf 'line one of %s\nline two of %s\n' "\${@: -1}" "\${@: -1}" ;;
esac
STUB
  run bash -c "FZX_MODE=containers '$DOCKER/actions.sh' logs c1 c2 | sed 's/\x1b\[[0-9;:]*m//g' | sort"
  [ "$status" -eq 0 ]
  [[ "$output" == *'[name-c1] line one of c1'* && "$output" == *'[name-c2] line two of c2'* ]]
}

@test "sorts: containers by state or name, images by created, size or name; the sorted column underlined" {
  FZX_TOGGLES=all FZX_SORT=name run src containers
  [[ "${lines[0]}" == c1$'\t'*old-job* && "${lines[1]}" == c2$'\t'*web* ]]
  run bash -c "FZX_TOGGLES=all FZX_SORT=name FZX_MODE=containers '$DOCKER/source.sh'"
  [[ "${lines[1]}" == *$'\e[4mweb\e[0m'* ]]
  run bash -c "FZX_SORT=size FZX_MODE=images '$DOCKER/source.sh'"
  [[ "${lines[0]}" == i1$'\t'* && "${lines[0]}" == *$'\e[4m180MB\e[0m'* ]]
  FZX_SORT=name run src images
  # untagged images last
  [[ "${lines[0]}" == i1$'\t'* && "${lines[1]}" == i2$'\t'* ]]
  run bash -c "FZX_SORT=created FZX_MODE=images '$DOCKER/source.sh'"
  [[ "${lines[0]}" == i1$'\t'* && "${lines[0]}" == *$'4m2 weeks ago\e[0m'* ]]
}

@test "header row (FZX_SORTED_SHOW=header): the columns named over the rows, the sorted one marked, the rows plain" {
  run env FZX_TOGGLES=all FZX_SORTED_SHOW=header FZX_SORT_HEADER=1 FZX_SORT=name FZX_MODE=containers FZX_SORTED_ARROWS='^ v' "$DOCKER/source.sh"
  [ "${#lines[@]}" -eq 3 ]
  [[ "${lines[0]}" == $'\t'*$'mNAME^\e[0m'* && "${lines[1]}" != *$'\e[4m'* ]]
  local head row
  head="$(plain <<< "${lines[0]}")" row="$(plain <<< "${lines[1]}")"
  [[ "$head" == $'\t  NAME^'*IMAGE*STATUS*PORTS ]]
  # IMAGE starts where the image does
  local pre="${head%%IMAGE*}" rpre="${row#*$'\t'}"
  pre="${pre#*$'\t'}" rpre="${rpre%%busybox*}"
  [ "${#pre}" -eq "${#rpre}" ]
  run env FZX_SORTED_SHOW=both FZX_SORT_HEADER=1 FZX_SORT=size FZX_SORT_DESC=1 FZX_MODE=images FZX_SORTED_ARROWS='^ v' "$DOCKER/source.sh"
  [[ "$(plain <<< "${lines[0]}")" == $'\tREPOSITORY:TAG'*"IMAGE ID"*CREATED*SIZEv ]]
  [[ "${lines[1]}" == *$'\e[4m180MB\e[0m'* ]]
  # no header row without FZX_SORT_HEADER
  run env FZX_SORTED_SHOW=header FZX_SORT=size FZX_MODE=images "$DOCKER/source.sh"
  [[ "${lines[0]}" == i1$'\t'* ]]
  # volumes, networks and compose have theirs too, sorted by name (their only sort)
  run env FZX_SORTED_SHOW=header FZX_SORT_HEADER=1 FZX_SORT=name FZX_MODE=volumes FZX_SORTED_ARROWS='^ v' "$DOCKER/source.sh"
  [[ "$(plain <<< "${lines[0]}")" == $'\tNAME^'*DRIVER*USE*MOUNTPOINT ]]
  [[ "${lines[1]}" == data$'\t'* && "${lines[2]}" == spare$'\t'* ]]
  head="$(plain <<< "${lines[0]}")" row="$(plain <<< "${lines[1]}")"
  pre="${head#*$'\t'}" rpre="${row#*$'\t'}"
  pre="${pre%%DRIVER*}" rpre="${rpre%%local*}"
  [ "${#pre}" -eq "${#rpre}" ]
  run env FZX_SORTED_SHOW=header FZX_SORT_HEADER=1 FZX_SORT=name FZX_MODE=networks "$DOCKER/source.sh"
  [[ "$(plain <<< "${lines[0]}")" == $'\tNAME'*DRIVER*SCOPE*ID ]]
}

@test "ctrl-y copies the name: a container's, an image's reference, a network's; the id stays first for the commands" {
  run bash -c "FZX_TOGGLES=all FZX_MODE=containers '$DOCKER/source.sh' | cut -f1,3 | sort"
  [ "$output" = $'c1\told-job\nc2\tweb' ]
  run bash -c "FZX_MODE=images '$DOCKER/source.sh' | cut -f1,3"
  # untagged: its id is all it has
  [ "$output" = $'i1\tnginx:1\ni2\ti2' ]
  run bash -c "FZX_MODE=networks '$DOCKER/source.sh' | cut -f1,3"
  [ "$output" = $'n1\tbridge' ]
  run bash -c "FZX_MODE=volumes '$DOCKER/source.sh' | cut -f3"
  [ "${lines[0]}" = data ]
  run bash -c "FZX_MODE=compose '$DOCKER/source.sh' | cut -f3"
  [ "$output" = site ]
  stub_fzf
  run "$FZX" -m docker
  [[ "$(fzf_bind ctrl-y)" == *"_cb notify copy {+3}"* ]]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --accept-nth=1 "* ]]
}

@test "menu: the daemon is asked once for all the module's entries; compose needs the compose plugin" {
  load_libs log config menu
  fzx::menu_entries docker "$DOCKER"
  local t
  for t in "${FZX_ENTRY_TARGETS[@]}"; do docker::applicable "$t"; done
  [ "$(grep -c '^info' "$CALLS")" -eq 1 ]
  # a stopped daemon hides every entry
  _DOCKER_UP=1
  run docker::applicable docker
  [ "$status" -eq 1 ]
}

@test "images: remove and pull take the row's tag, the id without one" {
  act images remove app:old
  grep -qx 'rmi -f app:old' "$CALLS"
  act images pull app:old < /dev/null || :
  grep -qx 'pull app:old' "$CALLS"
  run act images pull i2 < /dev/null
  [[ "$output" == *"i2 has no tag to pull"* ]]
  stub_fzf
  "$FZX" --dry-run -m docker:images | grep -q "action remove {+3}"
  FZX_MODE=images run "$DOCKER/source.sh"
  [[ "$output" == *$'\tnginx:1'* && "${lines[-1]}" == *$'\ti2' ]]
}

@test "logs of several containers: ctrl-c leaves no follower behind" {
  printf '#!/usr/bin/env bash\n[[ "$1" == inspect ]] && { echo "/n"; exit; }\ntrap "" INT\necho $$ >> "%s/pids"\nexec sleep 47\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/docker"
  # ctrl-c as a terminal's: a parallel suite starts its jobs with SIGINT ignored, which bash cannot undo
  local SECONDS=0
  set -m
  FZX_MODE=containers /usr/bin/python3 -c 'import os, signal, sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.execv(sys.argv[1], sys.argv[1:])' \
    "$DOCKER/actions.sh" logs c1 c2 > /dev/null 2>&1 3>&- &
  local job=$! i
  set +m
  for ((i = 0; i < 100; i++)); do [ "$(cat "$BATS_TEST_TMPDIR/pids" 2> /dev/null | wc -l)" -eq 2 ] && break; sleep 0.1; done
  kill -INT -- "-$job"
  wait "$job" || :
  # gone within 5s (the followers get TERM; a loaded machine takes its time)
  local p n
  for ((n = 0; n < 50; n++)); do
    for p in $(cat "$BATS_TEST_TMPDIR/pids"); do kill -0 "$p" 2> /dev/null && break; p=""; done
    [[ -z "$p" ]] && break
    sleep 0.1
  done
  for i in $(cat "$BATS_TEST_TMPDIR/pids"); do run kill -0 "$i"; [ "$status" -ne 0 ]; done
  # not because they ended by themselves
  ((SECONDS < 30))
}

@test "compose: by the project's own files; up and pull refuse when they are gone, the rest goes by its containers" {
  mkdir "$BATS_TEST_TMPDIR/site" && echo > "$BATS_TEST_TMPDIR/site/compose.yml"
  sed -i "s|/srv/site/compose.yml|$BATS_TEST_TMPDIR/site/compose.yml|" "$BATS_TEST_TMPDIR/bin/docker"
  act compose start site
  grep -qxF "compose -p site -f $BATS_TEST_TMPDIR/site/compose.yml up -d" "$CALLS"
  rm "$BATS_TEST_TMPDIR/site/compose.yml"
  run act compose start site
  [ "$status" -ne 0 ]
  [[ "$output" == *"the compose file of site is gone: $BATS_TEST_TMPDIR/site/compose.yml"* ]]
  act compose stop site
  grep -qx 'compose -p site stop' "$CALLS"
  act compose remove site
  grep -qx 'compose -p site down' "$CALLS"
}

@test "restart: containers by id, a compose project's services" {
  act containers restart c1 c2
  act compose restart site
  grep -qx 'restart c1 c2' "$CALLS"
  grep -qx 'compose -p site restart' "$CALLS"
}

@test "lists: the daemon down or nothing there is a message row, not an empty list; long names are cut" {
  local stub="$BATS_TEST_TMPDIR/bin/docker"
  printf '#!/usr/bin/env bash\necho "Cannot connect to the Docker daemon at unix:///var/run/docker.sock. Is the docker daemon running?" >&2\nexit 1\n' > "$stub"
  run src containers
  [ "$status" -eq 0 ]
  [ "${lines[-1]}" = $'\tdocker: Cannot connect to the Docker daemon at unix:///var/run/docker.sock. Is the docker daemon running? (ctrl-r tries again)' ]
  printf '#!/usr/bin/env bash\n[[ "$*" == "compose ls"* ]] && echo "[]"\nexit 0\n' > "$stub"
  local m
  for m in containers images volumes networks compose; do
    run src "$m"
    [[ "${lines[-1]}" == $'\tno '* ]] || { echo "$m: ${lines[-1]}"; return 1; }
  done
  FZX_TOGGLES=all run src containers
  [ "${lines[-1]}" = $'\tno containers' ]
  # a name past its column is cut with an ellipsis: the image column starts where it does on a short row
  printf '#!/usr/bin/env bash\n[[ "$1" == ps ]] && printf "c1\\trunning\\t%%s\\tbusybox\\tUp\\t\\nc2\\trunning\\tweb\\tbusybox\\tUp\\t\\n" "a-very-long-container-name-past-the-column"\nexit 0\n' > "$stub"
  FZX_ICONS=none run src containers
  [[ "${lines[-2]}" == *"a-very-long-container-name-…"* ]]
  [ "$(LC_ALL=C.UTF-8 awk -F'\t' '{ print index($2, "busybox") }' <<< "${lines[-2]}")" = "$(LC_ALL=C.UTF-8 awk -F'\t' '{ print index($2, "busybox") }' <<< "${lines[-1]}")" ]
}

@test "logs: a follower that fails is a failure, one container or several; ctrl-c's status is not" {
  printf '#!/usr/bin/env bash\n[[ "$1" == inspect ]] && { echo "/n"; exit; }\n[[ "${@: -1}" == bad ]] || exit 0\necho "no such container"\nexit 1\n' > "$BATS_TEST_TMPDIR/bin/docker"
  FZX_MODE=containers run "$DOCKER/actions.sh" logs bad
  [ "$status" -eq 1 ]
  FZX_MODE=containers run "$DOCKER/actions.sh" logs bad c1
  [ "$status" -eq 1 ]
  [[ "$output" == *"no such container"* ]]
  FZX_MODE=containers run "$DOCKER/actions.sh" logs c1 c2
  [ "$status" -eq 0 ]
  printf '#!/usr/bin/env bash\nexit 130\n' > "$BATS_TEST_TMPDIR/bin/docker"
  FZX_MODE=containers run "$DOCKER/actions.sh" logs c1
  [ "$status" -eq 0 ]
}

@test "networks: a wide name takes two columns a character" {
  printf '#!/usr/bin/env bash\nprintf "n1\\t网络\\tbridge\\tlocal\\n"\n' > "$BATS_TEST_TMPDIR/bin/docker"
  run src networks
  [[ "$output" == *"网络$(printf '%28s' '') bridge"* ]]
}
