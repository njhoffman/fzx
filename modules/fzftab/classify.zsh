#!/usr/bin/env zsh
# classify.zsh NPATTERNS PATTERNS... NNAMES NAMES... SPECIALS...: for each name, "NAME<TAB>N<TAB>WHY; WHY":
# N the first pattern matching it (1-based, 0 none), the WHYs of the specials ("PATTERN<TAB>WHY") matching.
# The patterns are fzf-tab's: zsh globs with extended_glob, matched against the group's plain name.
emulate -L zsh -o extended_glob
integer np=$1 nn i m
shift
local -a pats=("${@[1,np]}")
shift $np
nn=$1
shift
local -a names=("${@[1,nn]}")
shift $nn
local -a spec=("$@") why
local n s tab=$'\t'
for n in "${names[@]}"; do
  m=0 why=()
  for (( i = 1; i <= np; i++ )); do
    if [[ $n == ${~pats[i]} ]]; then
      m=i
      break
    fi
  done
  for s in "${spec[@]}"; do
    [[ $n == ${~s%%$tab*} ]] && why+=("${s#*$tab}")
  done
  print -r -- "$n$tab$m$tab${(j:; :)why}"
done
