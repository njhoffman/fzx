#!/usr/bin/env bash
# music actions on the selected rows' ids (queue positions, artists, "artist<US>album" keys, playlists,
# files, smart playlist names), by mode, and the enter and header transforms

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"
# shellcheck source=./preview.sh
source "$(dirname "${BASH_SOURCE[0]}")/preview.sh"
# shellcheck source=./edit.sh
source "$(dirname "${BASH_SOURCE[0]}")/edit.sh"

# music::files <ids...>: the files the ids stand for under FZX_MODE, one per line, in play order
music::files() {
  local id
  for id; do
    [[ -n "$id" ]] || continue
    case "${FZX_MODE:-queue}" in
      artists) command mpc -f '%file%' find "$MUSIC_TAG" "$id" ;;
      albums | artist) music::album_songs "${id%%"$MUSIC_US"*}" "${id#*"$MUSIC_US"}" | command cut -f1 ;;
      playlists) command mpc -f '%file%' playlist "$id" ;;
      songs | tracks) printf '%s\n' "$id" ;;
    esac
  done
}

# music::queue_at <position> <file> <var>: where the queue has the row's song now: at its position, else the one place
# it is in (the queue moves on: consume, another client, a temporary playlist). Fails, saying so, when it is gone
# or in several others. Without a file the position is taken as it is
music::queue_at() {
  local _qa_all=() _qa_i _qa_at=""
  [[ -n "$2" ]] || { printf -v "$3" '%s' "$1"; return 0; }
  mapfile -t _qa_all < <(command mpc -f '%file%' playlist)
  if [[ "$1" =~ ^[0-9]+$ && "${_qa_all[$1 - 1]:-}" == "$2" ]]; then
    printf -v "$3" '%s' "$1"
    return 0
  fi
  for _qa_i in "${!_qa_all[@]}"; do
    [[ "${_qa_all[_qa_i]}" == "$2" ]] || continue
    [[ -z "$_qa_at" ]] || { _qa_at=""; break; }
    _qa_at=$((_qa_i + 1))
  done
  if [[ -z "$_qa_at" ]]; then
    printf 'music: the queue has changed (reload the list): %s\n' "$2" >&2
    return 1
  fi
  printf -v "$3" '%s' "$_qa_at"
}

# music::action <name> [module args...] -- <ids...>
#   play:     replace the queue with the selection's songs and play (queue: play the first selected)
#   add:      append them; insert: after the song playing, in order
#   remove:   queue: the selected positions; delete: playlists: the selected playlists
#   clear:    the queue; save: the queue as a playlist named on the terminal, in MPD, on Spotify or both
#   pause, next, previous: the player
#   rate, tags: queue, songs and tracks: the songs' rating, or their context, mood and picks (edit.sh); the ids
#   are the files here (FZX_ACTION_ARGS_FOR)
#   modes:    MPD's shuffle and repeat, picked in fzf (musicman player mpd shuffle|repeat)
#   back:     musicman's player back: return to what played before the last side trip
#   recommend: songs like the selected ones into the Spotify playlist of recommendations (musicman recommend,
#   1.129+); discography: the albums of the rows' artist the library lacks, some picked and downloaded (musicman
#   discography)
# With musicman, play in the library modes is a temporary playlist (musicman player mpd play --files),
# which goes back to what played when it ends (musicman 1.109+; before, by the back action), and add puts
# the songs after the one playing, in MPD or Spotify. The smart mode (smart.sh): play, the main list; add; delete; save, the query as
# a preset (its one argument, FZX_ACTION_ARGS_FOR); terms, edit the preset's;
# new and steps, build one or change it step by step (musicman smart new, edit); push, its Spotify playlist
music::action() {
  local action="${1:-}" files=() i name mm text ids=() rows=()
  shift
  music::args "$@" 2> /dev/null || :
  while (($#)) && [[ "$1" != -- ]]; do shift; done
  (($#)) && shift
  if [[ "${FZX_MODE:-queue}" == smart ]]; then
    music::smart_action "$action" "$@"
    return
  fi
  # play, remove, recommend and discography: the rows' files after the ids
  while (($#)) && [[ "$1" != -- ]]; do ids+=("$1"); shift; done
  (($#)) && shift && rows=("$@")
  set -- "${ids[@]}"
  # the queue mode showing Spotify's queue: the Web API cannot remove, reorder or jump within it
  if [[ "${FZX_MODE:-queue}" == queue ]]; then
    local player
    music::shown_player player
    [[ "$player" == spotify:* || "${1:-}" == sp:* ]] && { music::spotify_action "$action" "${player#spotify:}" "$@"; return; }
  fi
  case "$action" in
    play)
      if [[ "${FZX_MODE:-queue}" == queue ]]; then
        [[ -n "${1:-}" ]] || return 0
        music::queue_at "$1" "${rows[0]:-}" i || return
        command mpc -q play "$i"
        return
      fi
      mapfile -t files < <(music::files "$@")
      ((${#files[@]})) || { printf 'music: nothing to play\n' >&2; return 1; }
      music::play_files "${files[@]}"
      ;;
    back) music::back ;;
    modes) music::modes ;;
    recommend)
      if [[ "${FZX_MODE:-queue}" == queue ]]; then
        files=("${rows[@]}")
      else
        mapfile -t files < <(music::files "$@")
      fi
      ((${#files[@]})) || { printf 'music: no songs to look for others like\n' >&2; return 1; }
      printf '%s\n' "${files[@]}" | music::shown musicman recommend --files
      ;;
    discography) music::discography ;;
    new | steps | push) printf 'music: %s works on smart playlists\n' "$action" >&2; return 1 ;;
    terms) printf 'music: terms edits a smart playlist\n' >&2; return 1 ;;
    add | insert)
      [[ "${FZX_MODE:-queue}" == queue ]] && { printf 'music: already queued\n' >&2; return 1; }
      mapfile -t files < <(music::files "$@")
      ((${#files[@]})) || { printf 'music: nothing to %s\n' "$action" >&2; return 1; }
      # musicman adds after the song playing, in MPD or Spotify: insert is the same there (its row is not
      # offered; a bind of the user's still reaches the player in use)
      if music::back_path mm wait; then
        printf '%s\n' "${files[@]}" | command musicman player add --files -
      elif [[ "$action" == add ]]; then
        printf '%s\n' "${files[@]}" | command mpc -q add
      else
        # each insert goes right after the song playing: the last first keeps them in order
        for ((i = ${#files[@]} - 1; i >= 0; i--)); do
          command mpc -q insert "${files[i]}" || return
        done
      fi
      ;;
    remove)
      [[ "${FZX_MODE:-queue}" == queue ]] || { printf 'music: remove works on the queue\n' >&2; return 1; }
      # where each is now; the highest position first, so the others keep theirs
      for ((i = 0; i < ${#ids[@]}; i++)); do
        [[ -n "${ids[i]}" ]] || continue
        music::queue_at "${ids[i]}" "${rows[i]:-}" name || return
        files+=("$name")
      done
      ((${#files[@]})) || return 0
      printf '%s\n' "${files[@]}" | command sort -rn | while IFS= read -r i; do
        [[ "$i" =~ ^[0-9]+$ ]] && command mpc -q del "$i"
      done
      ;;
    delete)
      [[ "${FZX_MODE:-queue}" == playlists ]] || { printf 'music: delete works on playlists\n' >&2; return 1; }
      for name; do
        [[ -n "$name" ]] && { command mpc -q rm "$name" || return; }
      done
      ;;
    clear) command mpc -q clear ;;
    save)
      fzx::tty_read -r -e -p "save the queue as playlist: " name || return 0
      [[ -n "$name" ]] || return 0
      music::save_queue "$name"
      ;;
    rate | tags)
      case "${FZX_MODE:-queue}" in
        queue | songs | tracks) "music::$action" "$@" ;;
        *) printf 'music: %s works on songs (the queue, an album or a playlist)\n' "$action" >&2; return 1 ;;
      esac
      ;;
    pause) command mpc -q toggle ;;
    next) command mpc -q next ;;
    previous) command mpc -q prev ;;
    *) printf 'music: unknown action: %s\n' "$action" >&2; return 2 ;;
  esac
}

# music::spotify_action <action> <player> <ids...>: the actions on Spotify's queue: play skips ahead to the row's
# song, pause, next and previous go to the player; the rest change or read MPD's queue, and refuse
music::spotify_action() {
  local action="$1" player="$2"
  shift 2
  [[ "$player" == mpd || -z "$player" ]] && player="${FZX_MUSIC_SPOTIFY_PLAYERS%% *}" player="${player:-spotify}"
  case "$action" in
    play) music::spotify_skip "$player" "${1:-}" ;;
    pause) command playerctl -p "$player" play-pause ;;
    next) command playerctl -p "$player" next ;;
    previous) command playerctl -p "$player" previous ;;
    remove | clear) printf "music: Spotify's queue cannot be changed from here (the Web API has no %s)\n" "$action" >&2; return 1 ;;
    *) printf "music: %s works on MPD's queue, not Spotify's\n" "$action" >&2; return 1 ;;
  esac
}

# music::spotify_skip <player> <id>: on to the song of a Spotify queue row (sp:N, N songs ahead): next N times
music::spotify_skip() {
  local n="${2#sp:}" i
  [[ "$n" =~ ^[0-9]+$ ]] || { printf 'music: not a Spotify queue row: %s\n' "$2" >&2; return 1; }
  for ((i = 0; i < n; i++)); do
    command playerctl -p "$1" next || return
    ((i + 1 < n)) && command sleep "${FZX_MUSIC_SKIP_WAIT:-0.15}"
  done
  return 0
}

# music::shown <command...>: run it and keep its output on the terminal until a key is pressed (fzf draws over it)
music::shown() {
  local rc
  command "$@"
  rc=$?
  [[ -n "${FZX_SESSION_DIR:-}" ]] && fzx::pause
  return "$rc"
}

# music::artist_of <var>: the one artist of the rows (music::action's ids and rows); fails with none or several
music::artist_of() {
  local _ao_i _ao_name
  local -A _ao_all=()
  for _ao_i in "${!ids[@]}"; do
    [[ -n "${ids[_ao_i]}" ]] || continue
    case "${FZX_MODE:-queue}" in
      artists) _ao_name="${ids[_ao_i]}" ;;
      albums | artist) _ao_name="${ids[_ao_i]%%"$MUSIC_US"*}" ;;
      queue | songs | tracks) _ao_name="$(command mpc -f "$(music::artist_fmt)" ls "${rows[_ao_i]:-}" 2> /dev/null | command head -n 1)" ;;
      *) printf 'music: not for %s\n' "$FZX_MODE" >&2; return 1 ;;
    esac
    [[ -n "$_ao_name" ]] && _ao_all["$_ao_name"]=1
  done
  case ${#_ao_all[@]} in
    1) printf -v "$1" '%s' "${!_ao_all[@]}" ;;
    0) printf 'music: no artist\n' >&2; return 1 ;;
    *) printf 'music: one artist at a time\n' >&2; return 1 ;;
  esac
}

# music::discography: the missing albums of the rows' artist, in musicman's own picker
music::discography() {
  local artist
  music::mm_on || { printf 'music: the discography needs musicman\n' >&2; return 1; }
  music::artist_of artist || return
  music::on_tty music::shown musicman discography "$artist" --fzf
}

# music::play_files <files...>: play them: with musicman as a temporary playlist, else in place of the queue
music::play_files() {
  # shellcheck disable=SC2034  # mm: set through a nameref
  local mm
  if music::back_path mm wait; then
    printf '%s\n' "$@" | command musicman player mpd play --files -
  else
    command mpc -q clear && printf '%s\n' "$@" | command mpc -q add && command mpc -q play
  fi
}

# music::save_queue <name>: the queue as a playlist in MPD, or with musicman (asked) on Spotify or both
music::save_queue() {
  local where=m
  if music::mm_on; then
    fzx::tty_read -r -p "save to (m)pd, (s)potify or (b)oth [m]: " where || return 0
  fi
  case "${where,,}" in
    "" | m) command mpc -q save "$1" ;;
    s) command musicman save "$1" --spotify ;;
    b) command musicman save "$1" --spotify --mpd ;;
    *) printf 'music: m, s or b, not %s\n' "$where" >&2; return 1 ;;
  esac
}

# music::modes: pick one of MPD's shuffle and repeat modes in fzf and set it (musicman 1.115+)
music::modes() {
  local pick
  music::mm_on || { printf 'music: the modes need musicman\n' >&2; return 1; }
  pick="$(printf '%s\n' $'shuffle off\tin order' $'shuffle on\trandom songs' $'shuffle albums\twhole albums in random order' \
    $'shuffle ratings\thigher ratings sooner' $'repeat off\tstop at the end' $'repeat playlist\tthe queue again' \
    $'repeat track\tthis song again' $'repeat consume\tplayed songs leave the queue' $'repeat back\tback to what played before, after this song' |
    command fzf --no-multi --no-sort --delimiter=$'\t' --nth=1 --tabstop=20 --prompt='mode> ')" || return 0
  pick="${pick%%$'\t'*}"
  [[ -n "$pick" ]] || return 0
  command musicman player mpd "${pick%% *}" "${pick#* }"
}

# music::back: musicman's player back, which says why when there is nowhere to go
music::back() {
  local mm
  music::back_path mm wait || { printf 'music: going back needs musicman 1.86+\n' >&2; return 1; }
  command musicman player back
}

# music::smart_action <action> <names...>: the smart mode's actions (save: the query instead of names)
music::smart_action() {
  local action="$1" name text row
  shift
  case "$action" in
    play) music::smart_play main "$@" ;;
    add) music::smart_play add "$@" ;;
    back) music::back ;;
    modes) music::modes ;;
    new) music::on_tty command musicman smart new ;;
    steps)
      [[ -n "${1:-}" ]] || return 0
      music::on_tty command musicman smart edit "$1"
      ;;
    push)
      (($#)) || return 0
      command musicman smart push "$@"
      ;;
    recommend)
      [[ -n "${1:-}" ]] || return 0
      music::shown musicman recommend --smart "$1"
      ;;
    delete)
      (($#)) || return 0
      command musicman smart rm "$@"
      ;;
    save)
      text="${1:-}"
      [[ -n "$text" ]] || { printf 'music: type the search terms as the query first\n' >&2; return 1; }
      fzx::tty_read -r -e -p "save \"$text\" as smart playlist: " name || return 0
      [[ -n "$name" ]] || return 0
      music::smart_save "$name" "$text"
      ;;
    terms)
      name="${1:-}"
      [[ -n "$name" ]] || return 0
      music::smart_row "$name" row || { printf 'music: no smart playlist %s\n' "$name" >&2; return 1; }
      text="$(printf '%s' "$row" | command cut -f2)"
      music::ask text "$name: " "$text" || return 0
      [[ -n "$text" ]] || return 0
      music::smart_save "$name" "$text"
      ;;
    pause) command mpc -q toggle ;;
    next) command mpc -q next ;;
    previous) command mpc -q prev ;;
    clear) command mpc -q clear ;;
    *) printf 'music: %s works on songs, not smart playlists\n' "$action" >&2; return 1 ;;
  esac
}

# music::header_action: the fzf action that shows the module's header with the back point under it
# ("back: artist - title") or without one; nothing without musicman 1.86+. In the header position the
# header goes to meta/header, which fzx's header callback draws under the component line
music::header_action() {
  # shellcheck disable=SC2034  # mm: set through a nameref
  local header point action mm d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m'
  music::back_path mm || return 0
  [[ -n "${NO_COLOR:+x}" ]] && d="" r=""
  music::header header
  if music::back_point point; then
    point="${d}back: $point$r"
    header+="${header:+$'\n'}$point"
  fi
  if [[ "${FZX_HEADER_POSITION:-footer}" == header ]] && fzx::in_session; then
    fzx::meta_set header "$header"
    printf 'transform-header(%s)' "$(fzx::cb header)"
    return
  fi
  fzx::require opts
  fzx::action_arg change-header "$header" action && printf '%s' "$action"
}

# music::transform enter [module args...] -- <id> <index>: queue: play the song; artists: a child session
# with their albums; albums: one with the album's songs; playlists: one with its songs; songs of an album
# or a playlist: the album or playlist plays from the song on (index: fzf's {n}), with musicman as a
# temporary playlist; smart:
# play the preset as a temporary playlist, then reload; songs: play the song as one.
# music::transform header [module args...] --: the header with the back point (bound to load)
music::transform() {
  # shellcheck disable=SC2034  # mm: set through a nameref
  local name="${1:-}" id n args=() files=() mm
  shift
  music::args "$@" 2> /dev/null || :
  while (($#)) && [[ "$1" != -- ]]; do shift; done
  (($#)) && shift
  if [[ "$name" == header ]]; then
    music::header_action
    return 0
  fi
  id="${1:-}" n="${2:-0}"
  [[ "$name" == enter && -n "$id" ]] || return 0
  [[ "$MUSIC_TAG" == artist ]] && args=(--tag artist)
  case "${FZX_MODE:-queue}" in
    smart)
      music::smart_play side "$id" >&2 || return 0
      fzx::require opts
      local reload
      fzx::reload_action "$(fzx::cb source)" reload
      printf '%s' "$reload"
      ;;
    queue)
      if [[ "$id" == sp:* ]]; then
        local player
        music::shown_player player
        music::spotify_action play "${player#spotify:}" "$id" >&2 || return 0
      else
        music::queue_at "$id" "${3:-}" id && command mpc -q play "$id" || return 0
      fi
      fzx::require opts
      local reload
      fzx::reload_action "$(fzx::cb source)" reload
      printf '%s' "$reload"
      ;;
    artists)
      fzx::require nav
      fzx::nav goto music:artist --artist "$id" "${args[@]}"
      ;;
    albums | artist)
      fzx::require nav
      fzx::nav goto music:tracks --artist "${id%%"$MUSIC_US"*}" --album "${id#*"$MUSIC_US"}" "${args[@]}"
      ;;
    playlists)
      fzx::require nav
      fzx::nav goto music:tracks --playlist "$id"
      ;;
    songs)
      music::play_files "$id" >&2 || return 0
      fzx::require opts
      local reload
      fzx::reload_action "$(fzx::cb source)" reload
      printf '%s' "$reload"
      ;;
    tracks)
      [[ "$n" =~ ^[0-9]+$ ]] || n=0
      if music::back_path mm wait; then
        mapfile -t files < <(if [[ -n "$MUSIC_PLAYLIST" ]]; then
          command mpc -f '%file%' playlist "$MUSIC_PLAYLIST"
        else
          music::album_songs "$MUSIC_ARTIST" "$MUSIC_ALBUM" | command cut -f1
        fi)
        ((n < ${#files[@]})) || return 0
        printf '%s\n' "${files[@]:n}" | command musicman player mpd play --straight --files - >&2 || :
        return 0
      fi
      command mpc -q clear || return 0
      if [[ -n "$MUSIC_PLAYLIST" ]]; then
        command mpc -q load "$MUSIC_PLAYLIST"
      else
        music::album_songs "$MUSIC_ARTIST" "$MUSIC_ALBUM" | command cut -f1 | command mpc -q add
      fi && command mpc -q play "$((n + 1))"
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" music
  music::action "$@"
}
