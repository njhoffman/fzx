#!/usr/bin/env bash
# remote: a git remote's address as a web address, for the repos and github modules

# fzx::remote_web <remote> <var>: the web address of a remote as git has it, https://HOST/PATH without .git: HOST:PATH
# (scp's form, with or without a user), ssh://, git:// and http(s)://. A name and a token in it are left out, and so is
# the port, except a web server's own. The hosts that answer ssh on port 443 are their site's. Fails for a path
fzx::remote_web() {
  local _rw_u="$1" _rw_scheme=ssh _rw_host _rw_port="" _rw_path
  local _rw_re='^(\[[^]]*\]|[^/:]+)(:([0-9]*))?(/.*)?$'
  if [[ "$_rw_u" =~ ^([A-Za-z][A-Za-z0-9+.-]*)://(.+)$ ]]; then
    _rw_scheme="${BASH_REMATCH[1],,}" _rw_u="${BASH_REMATCH[2]}"
    _rw_host="${_rw_u%%/*}"
    # the user ends at the last @ before the path
    _rw_u="${_rw_host##*@}${_rw_u:${#_rw_host}}"
    [[ "$_rw_u" =~ $_rw_re ]] || return 1
    _rw_host="${BASH_REMATCH[1]}" _rw_port="${BASH_REMATCH[3]}" _rw_path="${BASH_REMATCH[4]}"
  elif [[ "$_rw_u" =~ ^([^/@]*@)?(\[[^]]*\]|[^/:]+):(.+)$ ]]; then
    _rw_host="${BASH_REMATCH[2]}" _rw_path="/${BASH_REMATCH[3]#/}"
  else
    return 1
  fi
  case "$_rw_scheme" in
    http | https) ;;
    ssh | git | git+ssh | ssh+git) _rw_scheme=https _rw_port="" ;;
    *) return 1 ;;
  esac
  _rw_host="${_rw_host,,}"
  case "$_rw_host" in
    ssh.github.com | altssh.gitlab.com | altssh.bitbucket.org) _rw_host="${_rw_host#*.}" ;;
  esac
  while [[ "$_rw_path" == */ ]]; do _rw_path="${_rw_path%/}"; done
  printf -v "$2" '%s://%s%s%s' "$_rw_scheme" "$_rw_host" "${_rw_port:+:$_rw_port}" "${_rw_path%.git}"
}

# fzx::remote_shown <remote> <var>: a remote's address as it may be shown: of http(s) without the user (a token can be one),
# of any other scheme without the password; scp's form and paths have none
fzx::remote_shown() {
  local _rs_u="$1" _rs_host _rs_user
  if [[ "$_rs_u" =~ ^([A-Za-z][A-Za-z0-9+.-]*://)([^/]*)@(.*)$ ]]; then
    _rs_user="${BASH_REMATCH[2]}" _rs_host="${BASH_REMATCH[3]}"
    case "${BASH_REMATCH[1],,}" in
      http*) _rs_u="${BASH_REMATCH[1]}$_rs_host" ;;
      *) _rs_u="${BASH_REMATCH[1]}${_rs_user%%:*}@$_rs_host" ;;
    esac
  fi
  printf -v "$2" '%s' "$_rs_u"
}
