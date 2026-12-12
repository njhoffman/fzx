#!/usr/bin/env zsh
# header.zsh ORDER NMAP PATTERNS... SGRS... NCYCLE SGRS... NAMES...: one fzf-tab list's groups as its header
# shows them: NAMES (a list's group names, in the order they came) sorted by ORDER (fzf-tab's group-order,
# patterns joined with | outside parentheses; a lone * places every name no other pattern matches), one
# "NAME<TAB>SGR<TAB>BY" line each. SGR is the first map PATTERN's matching the name, else the cycle's color
# for its place, from the cycle without the colors the patterns give (as fzf-tab 1.3.0+nj.38); BY is the
# pattern or "cycle N" (N its number in the whole cycle).
emulate -L zsh -o extended_glob
local order=$1 c buf= tab=$'\t'
integer depth np nc i j k rest=0
shift
# split the order on | at depth 0
local -a opats=()
for c in ${(s::)order}; do
  case $c in
    ('(') (( depth++ )); buf+=$c ;;
    (')') (( depth-- )); buf+=$c ;;
    ('|') if (( depth )); then buf+=$c; else opats+=("$buf"); buf=; fi ;;
    (*) buf+=$c ;;
  esac
done
[[ -n $buf ]] && opats+=("$buf")
np=$1
shift
local -a pats=("${@[1,np]}") psgr=("${@[np+1,2*np]}")
shift $(( 2 * np ))
nc=$1
shift
local -a cyc=("${@[1,nc]}")
shift $nc
local -a names=("$@") ranked=() cycle=() place=()
# the rank of each name: its first order pattern; the * rank for the rest (the end without a *)
for (( i = 1; i <= $#opats; i++ )); do [[ $opats[i] == '*' ]] && rest=i; done
(( rest )) || rest=$(( $#opats + 1 ))
local n
for (( k = 1; k <= $#opats + 1; k++ )); do
  for n in $names; do
    integer r=$rest
    for (( i = 1; i <= $#opats; i++ )); do
      [[ $opats[i] == '*' ]] && continue
      if [[ $n == ${~opats[i]} ]]; then r=i; break; fi
    done
    (( r == k )) && ranked+=("$n")
  done
done
# (place: each kept color's number in the whole cycle, as the editor's cycle rows count them)
for (( i = 1; i <= $#cyc; i++ )); do
  (( $psgr[(Ie)$cyc[i]] )) || { cycle+=("$cyc[i]"); place+=($i); }
done
if (( ! $#cycle )); then
  cycle=($cyc)
  for (( i = 1; i <= $#cyc; i++ )); do place+=($i); done
fi
for (( i = 1; i <= $#ranked; i++ )); do
  n=$ranked[i]
  for (( j = 1; j <= np; j++ )); do
    if [[ $n == ${~pats[j]} ]]; then
      print -r -- "$n$tab$psgr[j]$tab$pats[j]"
      continue 2
    fi
  done
  if (( $#cycle )); then
    (( k = (i - 1) % $#cycle + 1 ))
    print -r -- "$n$tab$cycle[k]${tab}cycle $place[k]"
  else
    print -r -- "$n${tab}39${tab}none"
  fi
done
