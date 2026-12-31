#!/usr/bin/env bash
# aws actions on the selected ids of the current mode. Only start, stop and reboot of EC2 instances change
# anything in AWS, each confirmed first; nothing here terminates or deletes. Rows with an empty id (an empty or
# unreadable list) are skipped.

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# aws::console_url <mode> <region> <id>: the resource's page in the AWS console. The console reads a log
# group's name with its / and # encoded twice, as $252F and $2523
aws::console_url() {
  local base="https://$2.console.aws.amazon.com" id="$3"
  case "$1" in
    ec2) printf '%s/ec2/home?region=%s#InstanceDetails:instanceId=%s\n' "$base" "$2" "$id" ;;
    logs)
      id="${id//\//\$252F}"
      id="${id//#/\$2523}"
      printf '%s/cloudwatch/home?region=%s#logsV2:log-groups/log-group/%s\n' "$base" "$2" "$id"
      ;;
    ecs) printf '%s/ecs/v2/clusters/%s?region=%s\n' "$base" "$id" "$2" ;;
    eks) printf '%s/eks/home?region=%s#/clusters/%s\n' "$base" "$2" "$id" ;;
    rds) printf '%s/rds/home?region=%s#database:id=%s;is-cluster=false\n' "$base" "$2" "$id" ;;
    volumes) printf '%s/ec2/home?region=%s#VolumeDetails:volumeId=%s\n' "$base" "$2" "$id" ;;
    vpcs) printf '%s/vpcconsole/home?region=%s#VpcDetails:VpcId=%s\n' "$base" "$2" "$id" ;;
    subnets) printf '%s/vpcconsole/home?region=%s#SubnetDetails:subnetId=%s\n' "$base" "$2" "$id" ;;
    sgs) printf '%s/ec2/home?region=%s#SecurityGroup:groupId=%s\n' "$base" "$2" "$id" ;;
    db-subnets) printf '%s/rds/home?region=%s#db-subnet-group:id=%s\n' "$base" "$2" "$id" ;;
    cache) printf '%s/elasticache/home?region=%s#/redis/%s\n' "$base" "$2" "$id" ;;
    cache-subnets) printf '%s/elasticache/home?region=%s#/subnet-groups\n' "$base" "$2" ;;
  esac
}

# aws::logs_merged <group...>: follow several log groups at once, each line prefixed with its group's name
# in its own color; ctrl-c stops them all
aws::logs_merged() {
  local id i=0 rc=0 pids=() colors=(81 114 255 147 117 159) prefix
  for id in "$@"; do
    printf -v prefix '\e[38;5;%sm[%s]\e[0m ' "${colors[i % 6]}" "$id"
    (
      set -o pipefail
      aws::cli logs tail "$id" --follow --format short --since "${FZX_AWS_TAIL_SINCE:-1h}" 2>&1 |
        awk -v p="$prefix" '{ print p $0; fflush() }'
    ) &
    pids+=("$!")
    i=$((i + 1))
  done
  printf '\e[2mfollowing %s log groups (ctrl-c returns)\e[0m\n' "$#"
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

# aws::_json_or_err <aws args...>: one call's answer, its JSON colored when jq is there and it parses (else as it
# came); on failure what the CLI said on stderr, never a jq parse error in its place. Its status
aws::_json_or_err() {
  local out err rc tmp
  fzx::mktemp tmp || return 1
  out="$(aws::cli "$@" --output json 2> "$tmp")"
  rc=$?
  err="$(< "$tmp")"
  rm -f -- "$tmp"
  if ((rc)); then
    printf 'aws %s %s: %s\n' "$1" "$2" "${err:-failed (status $rc)}"
    return "$rc"
  fi
  [[ -n "$err" ]] && printf '%s\n' "$err"
  [[ -n "$out" ]] || return 0
  command -v jq > /dev/null && jq -C . 2> /dev/null <<< "$out" && return 0
  printf '%s\n' "$out"
}

# aws::_inspect <mode> <ids...>: the resources as the API describes them, in the pager; a failing id leaves the
# others shown. The CLI's status when one failed, after a pause that says so
aws::_inspect() {
  local mode="$1" id r=0 n=0 tmp
  shift
  fzx::mktemp tmp || return 1
  {
    case "$mode" in
      ec2) aws::_json_or_err ec2 describe-instances --instance-ids "$@" || r=$? ;;
      # the API takes a prefix: only the exact group
      logs) for id; do aws::_json_or_err logs describe-log-groups "--log-group-name-prefix=$id" --query "logGroups[?logGroupName=='$id'] | [0]" || { r=$?; ((++n)); }; done ;;
      ecs) aws::_json_or_err ecs describe-clusters --clusters "$@" || r=$? ;;
      eks) for id; do aws::_json_or_err eks describe-cluster --name "$id" || { r=$?; ((++n)); }; done ;;
      rds) for id; do aws::_json_or_err rds describe-db-instances --db-instance-identifier "$id" || { r=$?; ((++n)); }; done ;;
      volumes) aws::_json_or_err ec2 describe-volumes --volume-ids "$@" || r=$? ;;
      vpcs) aws::_json_or_err ec2 describe-vpcs --vpc-ids "$@" || r=$? ;;
      subnets) aws::_json_or_err ec2 describe-subnets --subnet-ids "$@" || r=$? ;;
      sgs) aws::_json_or_err ec2 describe-security-groups --group-ids "$@" || r=$? ;;
      db-subnets) for id; do aws::_json_or_err rds describe-db-subnet-groups --db-subnet-group-name "$id" || { r=$?; ((++n)); }; done ;;
      cache) for id; do aws::_json_or_err elasticache describe-cache-clusters --cache-cluster-id "$id" --show-cache-node-info || { r=$?; ((++n)); }; done ;;
      cache-subnets) for id; do aws::_json_or_err elasticache describe-cache-subnet-groups --cache-subnet-group-name "$id" || { r=$?; ((++n)); }; done ;;
      *) aws::_not_here inspect "$mode" || r=$? ;;
    esac
  } > "$tmp" 2>&1
  ${PAGER:-less -R} < "$tmp"
  if ((r)); then
    # what failed, on the terminal too: the pager has gone
    grep -E '^aws [^ ]+ [^ ]+: ' "$tmp" >&2
    ((n > 1)) && printf 'aws: %s of %s failed\n' "$n" "$#" >&2
    fzx::pause "$r" || :
  fi
  rm -f -- "$tmp"
  return "$r"
}

# aws::_not_here <action> <mode>: refuse an action the mode has no use for
aws::_not_here() {
  printf 'aws: %s does not apply to %s\n' "$1" "$2" >&2
  return 2
}

# aws::_use <profile>: use it from now on (- : back to what the CLI resolves unaided). What the session kept was
# read as the other profile
aws::_use() {
  local vault kind=profile
  mkdir -p -- "$FZX_STATE_DIR/aws" || return
  if [[ "$1" == - ]]; then
    rm -f -- "$FZX_STATE_DIR/aws/profile"
  else
    vault="$(aws::_vault_profiles)"
    grep -qxF -- "$1" <<< "$vault" && kind=vault
    printf '%s %s\n' "$kind" "$1" > "$FZX_STATE_DIR/aws/profile"
  fi
  [[ -z "${FZX_SESSION_DIR:-}" ]] || rm -rf -- "$FZX_SESSION_DIR"/data/* "$FZX_SESSION_DIR/aws_preview"
}

# aws::action <action> <id...>
aws::action() {
  local action="${1:-}" mode="${FZX_MODE:-ec2}" id ids=() rc=0 region
  shift
  for id in "$@"; do [[ -z "$id" ]] || ids+=("$id"); done
  ((${#ids[@]})) || return 0
  case "$action:$mode" in
    console:profiles | inspect:profiles) aws::_not_here "$action" "$mode" || rc=$? ;;
    console:*)
      region="$(aws::region)"
      [[ -n "$region" ]] || { printf 'aws: no Region configured\n' >&2; return 2; }
      fzx::require builtin
      for id in "${ids[@]}"; do fzx::open_url "$(aws::console_url "$mode" "$region" "$id")" || rc=$?; done
      ;;
    logs:ec2)
      # the loop runs in the pipeline's subshell: its failures come back through PIPESTATUS
      (
        r=0
        for id in "${ids[@]}"; do
          printf '=== %s\n' "$id"
          aws::cli ec2 get-console-output --instance-id "$id" --latest --query Output --output text 2>&1 || r=$?
        done
        exit "$r"
      ) | aws::clean | ${PAGER:-less -R}
      local st="${PIPESTATUS[0]}"
      ((st == 0)) || rc="$st"
      ;;
    logs:logs)
      if ((${#ids[@]} == 1)); then
        printf '\e[2maws logs tail %s --follow (ctrl-c returns)\e[0m\n' "${ids[0]}"
        fzx::follow aws::cli logs tail "${ids[0]}" --follow --format short --since "${FZX_AWS_TAIL_SINCE:-1h}" || rc=$?
      else
        fzx::follow aws::logs_merged "${ids[@]}" || rc=$?
      fi
      ;;
    inspect:*) aws::_inspect "$mode" "${ids[@]}" || rc=$? ;;
    start:ec2 | stop:ec2 | reboot:ec2)
      aws::cli ec2 "$action-instances" --instance-ids "${ids[@]}" --output text --query 'length(@)' > /dev/null || rc=$?
      fzx::pause "$rc" || :
      ;;
    use:profiles) aws::_use "${ids[0]}" ;;
    login:profiles)
      [[ "${ids[0]}" != - ]] || { printf 'aws: the environment has no aws-vault login\n' >&2; return 2; }
      command -v aws-vault > /dev/null || { printf 'aws: aws-vault is not installed\n' >&2; return 2; }
      env -u AWS_VAULT aws-vault login "${ids[0]}" || rc=$?
      ;;
    logs:* | start:* | stop:* | reboot:* | use:* | login:*) aws::_not_here "$action" "$mode" || rc=$? ;;
    *)
      printf 'aws: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
  return "$rc"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" aws
  aws::action "$@"
}
