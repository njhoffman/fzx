#!/usr/bin/env bash
# docker actions on the selected ids of the current mode; an action that does not apply to the mode says
# so and does nothing. Compose projects are addressed by name (docker compose -p).

# docker::not_here <action>: report an action that does not apply to the current mode
docker::not_here() {
  printf 'docker: %s does not apply to %s\n' "$1" "${FZX_MODE:-containers}" >&2
  return 2
}

# docker::exec <container>: the first of FZX_DOCKER_SHELLS the container has
docker::exec() {
  local shell
  for shell in "${FZX_DOCKER_SHELLS[@]:-sh}"; do
    if command docker exec "$1" sh -c "command -v $shell" > /dev/null 2>&1; then
      command docker exec -it "$1" "$shell"
      return
    fi
  done
  # no sh in the image either: let docker say why
  command docker exec -it "$1" sh
}

# docker::cmd_history: where the commands typed for the cmd action are kept (newest last)
docker::cmd_history() { printf '%s/docker/cmd_history' "$FZX_STATE_DIR"; }

# docker::cmd_remember <command>: add it to the history (once, as the newest; FZX_DOCKER_CMD_HISTORY kept)
docker::cmd_remember() {
  fzx::require ask
  fzx::ask_remember "$(docker::cmd_history)" "$1" "${FZX_DOCKER_CMD_HISTORY:-200}"
}

# docker::cmd_ask <var>: read a command line on the terminal, with readline and the history (up and down)
docker::cmd_ask() {
  fzx::require ask
  fzx::ask "$(docker::cmd_history)" command: "$1" "${FZX_DOCKER_CMD_HISTORY:-200}"
}

# docker::cmd_run <command> <container...>: run the command in each container, under a header naming it:
# through the container's sh when it has one (pipes, globs, variables), else split into words and run as is
# (images without a shell)
docker::cmd_run() {
  local cmd="$1" id name words rc=0 tty=()
  shift
  [[ -t 0 ]] && tty=(-it)
  for id in "$@"; do
    name="$(command docker inspect --format '{{.Name}}' "$id" 2> /dev/null)"
    printf '\e[2m── \e[0m\e[1m%s\e[0m\e[2m: %s\e[0m\n' "${name#/}" "$cmd"
    if command docker exec "$id" sh -c : > /dev/null 2>&1; then
      command docker exec "${tty[@]}" "$id" sh -c "$cmd" || rc=$?
    else
      read -ra words <<< "$cmd"
      command docker exec "${tty[@]}" "$id" "${words[@]}" || rc=$?
    fi
    (($# > 1)) && printf '\n'
  done
  return "$rc"
}

# docker::logs_merged <container...>: follow several containers at once, each line prefixed with its
# container's name in its own color (docker-fzf's dla); ctrl-c stops them all
docker::logs_merged() {
  local id name i=0 rc=0 pids=() colors=(81 114 255 147 117 159)
  for id in "$@"; do
    name="$(command docker inspect --format '{{.Name}}' "$id" 2> /dev/null)"
    name="${name#/}"
    (
      set -o pipefail
      command docker logs -f --tail "${FZX_DOCKER_LOG_LINES:-40}" "$id" 2>&1 |
        fzx::sed_lines "s/^/$(printf '\e[38;5;%sm' "${colors[i % 6]}")[${name//\//_}]$(printf '\e[0m') /"
    ) &
    pids+=("$!")
    i=$((i + 1))
  done
  printf '\e[2mfollowing %s containers (ctrl-c returns)\e[0m\n' "$#"
  # each follower's status; over 128 is ctrl-c, which leaves the others following: stopped below
  for id in "${pids[@]}"; do
    wait "$id" 2> /dev/null || { rc=$?; ((rc > 128)) && break; }
  done
  for id in "${pids[@]}"; do
    pkill -TERM -P "$id" 2> /dev/null
    kill "$id" 2> /dev/null
  done
  return "$rc"
}

# docker::_compose <project> <command...>: docker compose on a project, by the files it was made from: without -f it reads
# the current directory's. Files that are gone stop what needs them (up, pull); the rest goes by the project's
# containers, from / where there is no file to find
docker::_compose() {
  local project="$1" file files=() args=() gone=""
  shift
  IFS=, read -ra files <<< "$(command docker compose ls -a --format json 2> /dev/null | python3 -c '
import json, sys
for p in json.load(sys.stdin) or []:
    if p.get("Name") == sys.argv[1]:
        print(p.get("ConfigFiles", ""))
' "$project" 2> /dev/null)"
  for file in "${files[@]}"; do
    [[ -f "$file" ]] || gone="$file"
    args+=(-f "$file")
  done
  if [[ -n "$gone" || ${#files[@]} -eq 0 ]]; then
    if [[ "$1" == up || "$1" == pull ]]; then
      printf 'docker: the compose file of %s is gone%s\n' "$project" "${gone:+: $gone}" >&2
      return 1
    fi
    (cd / && command docker compose -p "$project" "$@")
    return
  fi
  command docker compose -p "$project" "${args[@]}" "$@"
}

# docker::action <action> <id...>
docker::action() {
  local action="${1:-}" mode="${FZX_MODE:-containers}" id rc=0
  shift
  (($#)) || [[ "$action" == prune || "$action" == df ]] || return 0
  case "$action:$mode" in
    start:containers) command docker start "$@" ;;
    start:compose) for id in "$@"; do docker::_compose "$id" up -d || rc=$?; done ;;
    stop:containers) command docker stop "$@" ;;
    # stop keeps the project's containers and networks, as ctrl-x does elsewhere; down (alt-x, confirmed) removes them
    stop:compose) for id in "$@"; do docker::_compose "$id" stop || rc=$?; done ;;
    restart:containers) command docker restart "$@" ;;
    restart:compose) for id in "$@"; do docker::_compose "$id" restart || rc=$?; done ;;
    kill:containers) command docker kill "$@" ;;
    remove:containers) command docker rm -f "$@" ;;
    remove:images) command docker rmi -f "$@" ;;
    remove:volumes) command docker volume rm -f "$@" ;;
    remove:networks) command docker network rm "$@" ;;
    remove:compose) for id in "$@"; do docker::_compose "$id" down || rc=$?; done ;;
    exec:containers) docker::exec "$1" ;;
    cmd:containers)
      local line
      docker::cmd_ask line || return 0
      docker::cmd_run "$line" "$@" || rc=$?
      fzx::pause
      ;;
    # disk use by images, containers, volumes and the build cache, then per item; any mode
    df:*) { command docker system df && printf '\n' && command docker system df -v; } | ${PAGER:-less -R} ;;
    logs:containers)
      if (($# == 1)); then
        printf '\e[2mdocker logs -f %s (ctrl-c returns)\e[0m\n' "$1"
        fzx::follow command docker logs -f --tail "${FZX_DOCKER_LOG_LINES:-40}" "$1" || rc=$?
      else
        fzx::follow docker::logs_merged "$@" || rc=$?
      fi
      ;;
    logs:compose)
      printf '\e[2mdocker compose -p %s logs -f (ctrl-c returns)\e[0m\n' "$1"
      fzx::follow docker::_compose "$1" logs -f --tail "${FZX_DOCKER_LOG_LINES:-40}" || rc=$?
      ;;
    inspect:containers | inspect:images | inspect:volumes | inspect:networks)
      local kind="${mode%s}"
      command docker "$kind" inspect "$@" | { if command -v jq > /dev/null; then jq -C .; else cat; fi; } |
        ${PAGER:-less -R}
      ;;
    run:images)
      local opts cmd here
      # runc's prompts: the run options (this directory mounted at /work by default), then the command
      # (run by the image's sh, in place of its entrypoint, which would take it for arguments; empty: the first shell the image
      # has). The directory is single-quoted (it may hold spaces), and the
      # options are split as the shell would, quotes and backslashes honored, nothing evaluated (xargs)
      here="'${PWD//\'/\'\\\'\'}'"
      fzx::tty_read -r -e -p $'\e[1mdocker run options:\e[0m ' -i "-it --rm -v $here:/work -w /work" opts < "${FZX_TTY:-/dev/tty}" || return 0
      fzx::tty_read -r -e -p $'\e[1mcommand, run by sh (empty: a shell):\e[0m ' cmd < "${FZX_TTY:-/dev/tty}" || return 0
      printf '%s' "$opts" | xargs -r printf '' 2> /dev/null ||
        { printf 'docker: the options do not parse (an unmatched quote?)\n' >&2; fzx::pause; return 1; }
      mapfile -d '' -t opts < <(printf '%s' "$opts" | xargs -r printf '%s\0')
      if [[ -n "$cmd" ]]; then
        command docker run "${opts[@]}" --entrypoint sh "$1" -c "$cmd" || fzx::pause
      else
        # shellcheck disable=SC2016  # $s is the container shell's
        command docker run "${opts[@]}" --entrypoint sh "$1" -c 'for s in zsh bash ash sh; do command -v $s > /dev/null && exec $s; done' ||
          fzx::pause
      fi
      ;;
    pull:images)
      for id in "$@"; do
        # the row's tag; an image without one has nothing to pull
        [[ "$id" == *:* ]] || { printf 'docker: %s has no tag to pull\n' "$id" >&2; rc=1; continue; }
        command docker pull "$id" || rc=$?
      done
      fzx::pause
      ;;
    pull:compose)
      for id in "$@"; do docker::_compose "$id" pull || rc=$?; done
      fzx::pause
      ;;
    prune:containers) command docker container prune -f ;;
    prune:images) command docker image prune -f ;;
    # -a: named volumes too (Docker 23 on prunes only anonymous ones by default); confirm says so first
    prune:volumes) command docker volume prune -a -f ;;
    prune:networks) command docker network prune -f ;;
    start:* | stop:* | restart:* | kill:* | remove:* | exec:* | cmd:* | logs:* | inspect:* | run:* | pull:* | prune:*)
      docker::not_here "$action"
      ;;
    *)
      printf 'docker: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac || rc=$?
  return "$rc"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" docker
  docker::action "$@"
}
