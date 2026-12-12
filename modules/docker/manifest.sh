#!/usr/bin/env bash
# docker menu entries

docker::manifest() {
  fzx::entry docker "Docker containers"
  fzx::entry docker:images "Docker images"
  fzx::entry docker:volumes "Docker volumes"
  fzx::entry docker:compose "Docker compose projects"
}

# only where the daemon answers (docker installed but not running would only show errors)
docker::applicable() {
  command -v docker > /dev/null || return 1
  [[ "$1" != docker:compose ]] || command docker compose version > /dev/null 2>&1 || return 1
  # the daemon is asked once per menu listing, not once per entry
  if [[ -z "${_DOCKER_UP:-}" ]]; then
    timeout 2 docker info --format '{{.ServerVersion}}' > /dev/null 2>&1
    _DOCKER_UP=$?
  fi
  return "$_DOCKER_UP"
}

docker::summary() {
  case "$1" in
    docker) printf '%s running, %s stopped\n' "$(command docker ps -q | wc -l)" "$(command docker ps -aq --filter status=exited | wc -l)" ;;
    docker:images) printf '%s, %s dangling\n' "$(fzx::plural "$(command docker images -q | wc -l)" image)" "$(command docker images -q --filter dangling=true | wc -l)" ;;
    docker:volumes) printf '%s, %s unused\n' "$(fzx::plural "$(command docker volume ls -q | wc -l)" volume)" "$(command docker volume ls -q --filter dangling=true | wc -l)" ;;
    docker:compose) printf '%s\n' "$(fzx::plural "$(command docker compose ls -aq 2> /dev/null | wc -l)" project)" ;;
  esac
}

# the summaries are cached once for every directory: they describe the machine, not the directory
docker::summary_global() { :; }

# docker::detect: piped docker output: `docker ps` (CONTAINER ID) and `docker compose ps` (NAME, IMAGE, SERVICE)
# as containers, `docker images` (IMAGE ID, or docker 25's IMAGE and ID columns) as images, `docker compose ls`
# (NAME, STATUS, CONFIG FILES) as compose
docker::detect() {
  local l
  IFS= read -r l || return 1
  case "$l" in
    "CONTAINER ID"*) printf 'containers' ;;
    REPOSITORY*"IMAGE ID"*) printf 'images' ;;
    # docker 25's images table
    IMAGE*" ID "*) printf 'images' ;;
    # docker compose ps: the project's containers; docker compose ls: the projects
    NAME*IMAGE*SERVICE*) printf 'containers' ;;
    NAME*STATUS*"CONFIG FILES"*) printf 'compose' ;;
    *) return 1 ;;
  esac
}
