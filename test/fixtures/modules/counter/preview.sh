#!/usr/bin/env bash

counter::preview() {
  if [[ -n "${COUNTER_COLOR:-}" ]]; then printf '\e[33mpreview:%s\e[0m\n' "$*"; else printf 'preview:%s\n' "$*"; fi
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && counter::preview "$@"
