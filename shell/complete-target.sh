# shellcheck shell=bash
# complete-target.sh: which fzx target `CMD WORDS... **<TAB>` opens, the one mapping behind the zsh and bash
# integrations (shell/fzx.zsh, shell/fzx.bash, both source it: no process per completion) and `fzx _complete
# target`. Written in what bash and zsh both parse (case patterns, no [[ =~ ]], no arrays), run in zsh under
# `emulate -L sh` so the user's options do not change it.

# fzx-complete-target <command> <words...>: the fzx target for completing after the command's words, or nothing
# (exit 1). The words are those after the command, the one being completed left out.
fzx-complete-target() {
  if [ -n "${ZSH_VERSION-}" ]; then emulate -L sh; fi
  local cmd="$1" w sub="" sub2="" last="" user="" target=""
  shift
  # the first two words that are not switches: the subcommand (docker image rm: image, rm); the last word (the
  # switch before the one being completed) and whether --user is among them
  for w in "$@"; do
    last="$w"
    case "$w" in
      --user) user=1 ;;
    esac
    case "$w" in
      -*) continue ;;
    esac
    if [ -z "$sub" ]; then
      sub="$w"
    elif [ -z "$sub2" ]; then
      sub2="$w"
    fi
  done
  case "$cmd" in
    kill) target=ps:user ;;
    ssh) target=ssh:hosts ;;
    systemctl) if [ -n "$user" ]; then target=systemd:user; else target=systemd:system; fi ;;
    docker)
      case "$sub" in
        rmi | history | save | push | tag) target=docker:images ;;
        image) case "$sub2" in rm | inspect | history | push | save | tag) target=docker:images ;; esac ;;
        volume) case "$sub2" in rm | inspect) target=docker:volumes ;; esac ;;
        network) case "$sub2" in rm | inspect | connect | disconnect) target=docker:networks ;; esac ;;
        exec | logs | stop | start | restart | rm | kill | inspect | attach | top | stats | port | pause | unpause | \
          wait | rename | commit | diff | export | update | container)
          target=docker:containers
          ;;
      esac
      ;;
    git)
      case "$sub" in
        add | restore | rm | mv | diff | checkout-index | difftool | mergetool | blame) target=git:status ;;
        checkout | switch | merge | rebase | branch | range-diff) target=git:branches ;;
        # the first operand is a remote, the branches after it
        push | pull | fetch) if [ -n "$sub2" ]; then target=git:branches; else target=git:remotes; fi ;;
        remote) case "$sub2" in rename | remove | rm | show | prune | update | get-url | set-url | set-branches | set-head) target=git:remotes ;; esac ;;
        show | cherry-pick | revert | reset | log | format-patch | bisect) target=git:log ;;
        # commit takes paths; a commit only after the switches that name one
        commit)
          case "$last" in
            --fixup | --squash | -c | -C | --reuse-message | --reedit-message) target=git:log ;;
          esac
          ;;
        tag | describe) target=git:tags ;;
        stash) case "$sub2" in apply | pop | drop | show | branch) target=git:stash ;; esac ;;
        worktree) case "$sub2" in remove | move | lock | unlock | repair) target=git:worktrees ;; esac ;;
      esac
      ;;
  esac
  [ -n "$target" ] || return 1
  printf '%s\n' "$target"
}
