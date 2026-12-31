#!/usr/bin/env zsh
# header.zsh ORDER NMAP PATTERNS... SGRS... NCYCLE SGRS... NAMES...: one fzf-tab list's groups as its header
# shows them: NAMES (a list's group names, in the order they came) sorted by ORDER (fzf-tab's group-order,
# patterns joined with | outside parentheses; a lone * places every name no other pattern matches), one
# "NAME<TAB>SGR<TAB>BY" line each. SGR is the first map PATTERN's matching the name, else the cycle's color
# for its place, from the cycle without the colors the patterns give this list's names, whatever their attributes
# (as fzf-tab 1.3.0+nj.109); BY is the pattern or "cycle N" (N its number in the whole cycle). A list of two groups or
# more starts with the name all, in the color of the pattern `all` (BY all), unless $FZFTAB_ALL is 0.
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
# REPLY: the color alone of SGR parameters, without the attributes
color-only() {
  local m
  local -a match mbegin mend
  REPLY=$1
  for m in '38;2;<->;<->;<->' '38;5;<->' '[39][0-79]'; do
    [[ ";$1;" == (#b)*\;(${~m})\;* ]] && { REPLY=$match[1]; return; }
  done
}
# hit: the pattern each name takes, 0 for none; mapped: the colors those give, and all's
local REPLY all_sgr=
integer with_all=$(( $#ranked > 1 && ${FZFTAB_ALL:-1} ))
local -a hit=() mapped=()
for (( i = 1; i <= $#ranked; i++ )); do
  hit[i]=0
  for (( j = 1; j <= np; j++ )); do
    [[ $ranked[i] == ${~pats[j]} ]] || continue
    hit[i]=$j
    color-only $psgr[j]
    mapped+=($REPLY)
    break
  done
done
j=${pats[(Ie)all]}
if (( with_all )); then
  (( j )) && { all_sgr=$psgr[j]; color-only $all_sgr; mapped+=($REPLY); }
  print -r -- "all$tab${all_sgr:-39}${tab}all"
fi
# (place: each kept color's number in the whole cycle, as the editor's cycle rows count them)
for (( i = 1; i <= $#cyc; i++ )); do
  color-only $cyc[i]
  (( $mapped[(Ie)$REPLY] )) || { cycle+=("$cyc[i]"); place+=($i); }
done
if (( ! $#cycle )); then
  cycle=($cyc)
  for (( i = 1; i <= $#cyc; i++ )); do place+=($i); done
fi
for (( i = 1; i <= $#ranked; i++ )); do
  n=$ranked[i]
  if (( j = hit[i] )); then
    print -r -- "$n$tab$psgr[j]$tab$pats[j]"
  elif (( $#cycle )); then
    (( k = (i - 1) % $#cycle + 1 ))
    print -r -- "$n$tab$cycle[k]${tab}cycle $place[k]"
  else
    print -r -- "$n${tab}39${tab}none"
  fi
done
