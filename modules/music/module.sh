#!/usr/bin/env bash
# music: MPD's queue, songs, artists, albums and playlists through mpc. `fzx -m music[:songs|:artists|:albums|:playlists]`,
# `fzx -m music:artist --artist A`, `fzx -m music:tracks --artist A --album B | --playlist P`. Enter plays a
# queued song, opens an artist's albums, an album's or a playlist's songs (each a child session: back
# returns), or plays an album or playlist from the song under the cursor; alt-enter plays the selection,
# alt-a adds it, alt-i plays it next. With musicman (smart.sh): `fzx -m music:smart`, its smart playlists, and
# temporary playlists: enter on songs and alt-enter in the library modes remember what played (Spotify
# too) and go back to it when they end, alt-B goes back at once, and the header shows the back point; alt-R puts
# songs like the selection into a Spotify playlist, alt-W picks albums of the artist to download.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

# shellcheck disable=SC2034  # FZX_ACTION_ARGS: read by lib/actions.sh
music::opts() {
  # shellcheck disable=SC2034  # what a confirm names (lib/actions.sh)
  FZX_CONFIRM_ITEMS_FOR['clear']=-
  music::args "${FZX_ARGS[@]}" || return
  local a=""
  ((${#FZX_ARGS[@]})) && printf -v a '%q ' "${FZX_ARGS[@]}"
  a+="--"
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=4
    --accept-nth=3
    --tiebreak=index
    --multi
    --preview "$(fzx::cb preview "$a" '{s1}' '{2}' '{3}')"
    "--preview-window=right,45%,nohidden"
  )
  FZX_ACTION_ARGS="$a {+s1}"
  FZX_ACTION_ARGS_FOR['copy']='{+s3}'
  # queue: the files too, since a position is another song's once the queue has moved on
  FZX_ACTION_ARGS_FOR['play']="$a {+s1} -- {+s3}"
  FZX_ACTION_ARGS_FOR['remove']="$a {+s1} -- {+s3}"
  FZX_ACTION_ARGS_FOR['recommend']="$a {+s1} -- {+s3}"
  FZX_ACTION_ARGS_FOR['discography']="$a {+s1} -- {+s3}"
  # the songs' files, not the queue positions
  FZX_ACTION_ARGS_FOR['rate']="$a {+s3}"
  FZX_ACTION_ARGS_FOR['tags']="$a {+s3}"
  # smart: the query is the new preset's terms (the queue's save takes nothing)
  FZX_ACTION_ARGS_FOR['save']="$a {q}"
  # no row named: fzf runs nothing that names one while the list is empty
  FZX_ACTION_ARGS_FOR['new']="$a"
  FZX_ACTION_ARGS_FOR['modes']="$a"
  FZX_ACTION_ARGS_FOR['back']="$a"
  local header enter="queue, songs: play the song; artists: their albums; albums, playlists: their songs; an album's songs: play from here"
  music::header header
  [[ -n "$header" ]] && FZX_OPTS+=("--header=$header")
  if fzx::in_session; then
    if music::mm_on; then
      enter+="; smart: play it; what plays outside the queue is a temporary playlist, back to what played when it ends"
      # the back point under the header, read again after every load (a play or back reloads)
      FZX_OPTS+=(--bind "load:+transform:$(fzx::cb transform header "$a")")
    fi
    fzx::bind enter "transform:$(fzx::cb transform enter "$a" '{1}' '{n}' '{s3}')" "$enter"
  fi
}

fzx::module_main "$@"
