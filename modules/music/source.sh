#!/usr/bin/env bash
# music source, through mpc (MPD). Lines are "id<TAB>kind<TAB>label<TAB>display":
#   queue      id: the queue position; label: the file. While Spotify plays, its queue: id sp:N (N songs
#              ahead, 0 the one playing), kind spotify, label "artist - title"
#   songs      id: the file; label: the file (every song of the library)
#   artists    id: the artist; label: the artist
#   albums     id: "artist<US>album" (US: \x1f); label: "artist - album"
#   playlists  id: the playlist; label: the playlist
#   tracks     id: the file; label: the file
#   smart      id: the preset's name; label: its search terms (musicman, smart.sh)
# Modes from $FZX_MODE: queue, songs, artists, albums, playlists; artist (the albums of --artist A) and tracks
# (an album's songs, --artist A --album B, or a playlist's, --playlist P) are the drill-downs.
# Artists are album artists (MPD falls back to the artist when a song has none); the byartist toggle, or
# --tag artist in a drill-down, lists them by the artist tag instead.

MUSIC_US=$'\x1f'

# shellcheck source=./smart.sh
source "$(dirname "${BASH_SOURCE[0]}")/smart.sh"

# music::args [--artist A] [--album B] [--playlist P] [--tag albumartist|artist] [--]
music::args() {
  declare -g MUSIC_ARTIST="" MUSIC_ALBUM="" MUSIC_PLAYLIST="" MUSIC_TAG="" MUSIC_HAS_ALBUM=0
  while (($#)); do
    case "$1" in
      --artist) MUSIC_ARTIST="${2:-}" && shift 2 ;;
      --album) MUSIC_ALBUM="${2:-}" MUSIC_HAS_ALBUM=1 && shift 2 ;;
      --playlist) MUSIC_PLAYLIST="${2:-}" && shift 2 ;;
      --tag)
        case "${2:-}" in
          albumartist | artist) MUSIC_TAG="$2" ;;
          *) printf 'music: --tag takes albumartist or artist: %s\n' "${2:-}" >&2; return 2 ;;
        esac
        shift 2
        ;;
      --) shift; break ;;
      *) printf 'music: unknown argument: %s\n' "$1" >&2; return 2 ;;
    esac
  done
  if [[ -z "$MUSIC_TAG" ]]; then
    MUSIC_TAG=albumartist
    [[ " ${FZX_TOGGLES:-} " == *" byartist "* ]] && MUSIC_TAG=artist
  fi
  return 0
}

# music::artist_fmt: the mpc format of the artist field under MUSIC_TAG
music::artist_fmt() {
  if [[ "$MUSIC_TAG" == artist ]]; then echo '[%artist%]'; else echo '[%albumartist%|%artist%]'; fi
}

# music::_db_stamp: MPD's "DB Updated" and the server it is (MPD_HOST, MPD_PORT) in MUSIC_DB_STAMP, once per
# process; empty when MPD does not say (down, or an mpc without it)
music::_db_stamp() {
  [[ -n "${MUSIC_DB_STAMP+x}" ]] && return 0
  MUSIC_DB_STAMP="$(command mpc stats 2> /dev/null | command sed -n 's/^DB Updated: *//p')"
  [[ -n "$MUSIC_DB_STAMP" ]] && MUSIC_DB_STAMP+="@${MPD_HOST:-}:${MPD_PORT:-}"
  return 0
}

# music::_lib_cached <name> <mpc args...>: mpc's answer for a whole-library read, kept under
# FZX_CACHE_DIR/music/library until MPD's database changes (its "DB Updated"): every load and every reload after
# play, add or insert would read the whole library again. Without a stamp, mpc is asked each time
music::_lib_cached() {
  local name="$1" dir out tmp stamp
  shift
  music::_db_stamp
  if [[ -z "$MUSIC_DB_STAMP" ]] || ! dir="$(music::cache_dir library)"; then
    command mpc "$@"
    return
  fi
  stamp="${MUSIC_DB_STAMP//[^A-Za-z0-9]/_}"
  out="$dir/$name.$stamp"
  if [[ -s "$out" ]]; then
    command cat -- "$out"
    return 0
  fi
  fzx::mktemp tmp || { command mpc "$@"; return; }
  if command mpc "$@" > "$tmp"; then
    # an older database's answer goes
    rm -f -- "$dir/$name".*
    mv -f -- "$tmp" "$out"
    command cat -- "$out"
  else
    rm -f -- "$tmp"
    return 1
  fi
}

# music::library [find args...]: "artist<TAB>album<TAB>date<TAB>time" per song, every song without
# arguments (search filename "" matches all; cached, music::_lib_cached)
music::library() {
  local fmt
  fmt="$(music::artist_fmt)"$'\t[%album%]\t[%date%]\t[%time%]'
  if (($#)); then
    command mpc -f "$fmt" find "$@"
  else
    music::_lib_cached "library-${MUSIC_TAG:-albumartist}" -f "$fmt" search filename ""
  fi
}

# music::colors: the escapes the rows use (r, d: dim, a: artist, al: album, y: year, c: current)
music::colors() {
  declare -g MC_R=$'\e[0m' MC_D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m"
  declare -g MC_A=$'\e['"${FZX_COLORS[music_artist]:-38;5;180}m" MC_AL=$'\e['"${FZX_COLORS[music_album]:-38;5;111}m"
  declare -g MC_Y=$'\e['"${FZX_COLORS[music_year]:-38;5;244}m" MC_C=$'\e['"${FZX_COLORS[music_current]:-1;38;5;114}m"
  if [[ -n "${NO_COLOR:+x}" ]]; then MC_R="" MC_D="" MC_A="" MC_AL="" MC_Y="" MC_C=""; fi
}

# music::artists: each artist with its album and song counts, by name
music::artists() {
  music::colors
  music::library | LC_ALL=C command awk -F'\t' -v d="$MC_D" -v r="$MC_R" '
    $1 == "" { next }
    { songs[$1]++; if (!(($1 SUBSEP $2) in seen)) { seen[$1, $2] = 1; albums[$1]++ } }
    END { for (a in songs) printf "%s\t%s\t%s\t%s  %s%d album%s, %d song%s%s\n", a, "artist", a, a, d,
      albums[a], albums[a] == 1 ? "" : "s", songs[a], songs[a] == 1 ? "" : "s", r }' |
    command sort -t$'\t' -k1,1 -f
}

# music::albums [artist]: albums with their year, artist (all albums only) and song count; one artist's
# by year, all of them by artist then year
music::albums() {
  local one=0
  music::colors
  # set before the pipeline: its first part runs in a subshell
  (($#)) && one=1
  if ((one)); then
    music::library "$MUSIC_TAG" "$1"
  else
    music::library
  fi | LC_ALL=C command awk -F'\t' -v one="$one" -v us="$MUSIC_US" -v d="$MC_D" -v r="$MC_R" \
    -v cy="$MC_Y" -v ca="$MC_A" -v cal="$MC_AL" '
    one == 0 && $1 == "" { next }
    {
      k = $1 SUBSEP $2
      if (!(k in n)) { order[++c] = k; art[k] = $1; alb[k] = $2 }
      # %time% is m:ss (h:mm:ss past an hour)
      m = split($4, tp, ":"); sec = 0; for (j = 1; j <= m; j++) sec = sec * 60 + tp[j]
      n[k]++; secs[k] += sec
      y = substr($3, 1, 4)
      if (y ~ /^[0-9]{4}$/ && (!(k in year) || y < year[k])) year[k] = y
    }
    END {
      for (i = 1; i <= c; i++) {
        k = order[i]; y = (k in year) ? year[k] : "    "; name = alb[k] == "" ? "(no album)" : alb[k]
        t = int(secs[k] / 60)
        line = cy y r "  " cal name r
        if (!one) line = line "  " ca art[k] r
        line = line "  " d n[k] " song" (n[k] == 1 ? "" : "s") ", " t " min" r
        # the sort key leads, cut off below
        printf "%s\t%s\t%s%s%s\talbum\t%s - %s\t%s\n", (one ? "" : tolower(art[k])), y, art[k], us, alb[k], art[k], alb[k], line
      }
    }' | command sort -t$'\t' -k1,1 -k2,2 | command cut -f3-
}

# music::album_songs <artist> <album>: "file<TAB>disc<TAB>track<TAB>title<TAB>artist<TAB>time" of an
# album's songs, in disc and track order
music::album_songs() {
  command mpc -f $'%file%\t[%disc%]\t[%track%]\t[%title%]\t[%artist%]\t[%time%]' find "$MUSIC_TAG" "$1" album "$2" |
    command sort -t$'\t' -k2,2n -k3,3n -k1,1
}

# music::playlist_songs <playlist>: the same fields for a stored playlist's songs, in its order
music::playlist_songs() {
  command mpc -f $'%file%\t[%disc%]\t[%track%]\t[%title%]\t[%artist%]\t[%time%]' playlist "$1"
}

# music::tracks: the songs of --artist/--album or --playlist; an album's numbered, a playlist's with
# their artist
music::tracks() {
  music::colors
  if [[ -z "$MUSIC_PLAYLIST" ]] && ! ((MUSIC_HAS_ALBUM)); then
    printf 'music: tracks need --artist and --album, or --playlist\n' >&2
    return 2
  fi
  if [[ -n "$MUSIC_PLAYLIST" ]]; then
    music::playlist_songs "$MUSIC_PLAYLIST"
  else
    music::album_songs "$MUSIC_ARTIST" "$MUSIC_ALBUM"
  fi | command awk -F'\t' -v pl="${MUSIC_PLAYLIST:+1}" -v artist="$MUSIC_ARTIST" -v d="$MC_D" -v r="$MC_R" -v ca="$MC_A" '
    {
      title = $4; if (title == "") { title = $1; sub(/.*\//, "", title) }
      no = $3; sub(/\/.*/, "", no)
      if (pl) line = sprintf("%3d  %s%s%s - %s", NR, ca, $5, r, title)
      else {
        line = sprintf("%s%3s%s  %s", d, no, r, title)
        if ($5 != "" && $5 != artist) line = line "  " ca $5 r
      }
      printf "%s\tsong\t%s\t%s  %s%s%s\n", $1, $1, line, d, $6, r
    }'
}

# music::songs: every song of the library, by artist, album and place in it
music::songs() {
  music::colors
  music::_lib_cached songs -f $'%file%\t[%artist%]\t[%title%]\t[%album%]\t[%time%]\t[%disc%]\t[%track%]' search filename "" |
    command sort -t$'\t' -f -k2,2 -k4,4 -k6,6n -k7,7n -k1,1 |
    command awk -F'\t' -v d="$MC_D" -v r="$MC_R" -v ca="$MC_A" -v cal="$MC_AL" '
      {
        title = $3; if (title == "") { title = $1; sub(/.*\//, "", title) }
        line = ($2 != "" ? ca $2 r " - " : "") title "  " d $5 r
        if ($4 != "") line = line "  " cal $4 r
        printf "%s\tsong\t%s\t%s\n", $1, $1, line
      }'
}

# music::spotify_player <var>: the Spotify player playing (playerctl's name), as i3_music.sh picks it: the first of
# FZX_MUSIC_SPOTIFY_PLAYERS (Soloist, the app, spotifyd) whose status is Playing, unless MPD plays too and its
# position stands still (the app can say playing while stuck); fails when none plays, or without playerctl
music::spotify_player() {
  local _sp_rows _sp_name _sp_row _sp_status _sp_found="" _sp_a _sp_b
  local _sp_all=()
  read -r -a _sp_all <<< "${FZX_MUSIC_SPOTIFY_PLAYERS:-soloist spotify spotifyd}"
  command -v playerctl > /dev/null || return 1
  _sp_rows="$(IFS=,; command playerctl -a -p "${_sp_all[*]}" status --format '{{playerName}} {{status}}' 2> /dev/null)"
  for _sp_name in "${_sp_all[@]}"; do
    while read -r _sp_row _sp_status; do
      [[ "$_sp_row" == "$_sp_name" && "$_sp_status" == Playing ]] && { _sp_found="$_sp_name"; break 2; }
    done <<< "$_sp_rows"
  done
  [[ -n "$_sp_found" ]] || return 1
  local _sp_mpd
  _sp_mpd="$(command mpc status 2> /dev/null)"
  if [[ $'\n'"$_sp_mpd" == *$'\n[playing]'* ]]; then
    _sp_a="$(command playerctl -p "$_sp_found" position 2> /dev/null)" &&
      command sleep "${FZX_MUSIC_STALL_WAIT:-0.3}" &&
      _sp_b="$(command playerctl -p "$_sp_found" position 2> /dev/null)" &&
      command awk -v a="$_sp_a" -v b="$_sp_b" 'BEGIN { d = b - a; exit !(d < 0.05 && d > -0.05) }' && return 1
  fi
  printf -v "$1" '%s' "$_sp_found"
}

# music::queue_player <var>: whose queue the queue mode lists: "spotify:NAME" when a Spotify player plays (and
# musicman and jq can list its queue), else "mpd". Kept in the session's state, so that the actions and the
# header go by what the list shows
music::queue_player() {
  local _qp="mpd" _qp_name
  if music::mm_on && music::spotify_player _qp_name; then _qp="spotify:$_qp_name"; fi
  [[ -n "${FZX_SESSION_DIR:-}" && -d "$FZX_SESSION_DIR/state" ]] && printf '%s\n' "$_qp" > "$FZX_SESSION_DIR/state/music_player"
  printf -v "$1" '%s' "$_qp"
}

# music::shown_player <var>: the player the list last showed the queue of (music::queue_player's state); asked
# now when none is kept (the header at launch, before the first load)
music::shown_player() {
  local _sh=""
  [[ -n "${FZX_SESSION_DIR:-}" && -f "$FZX_SESSION_DIR/state/music_player" ]] && IFS= read -r _sh < "$FZX_SESSION_DIR/state/music_player"
  [[ -n "$_sh" ]] || music::queue_player _sh
  printf -v "$1" '%s' "${_sh:-mpd}"
}

# music::spotify_queue <player>: Spotify's queue: the song playing (MPRIS, from the player), then the next ones
# (musicman player spotify queue: the Web API's, about 20). Rows "sp:N<TAB>spotify<TAB>artist - title<TAB>display",
# N 0 for the song playing, else how many songs ahead it is
music::spotify_queue() {
  local i_play now
  music::colors
  fzx::require icons
  fzx::icon running i_play
  now="$(command playerctl -p "$1" metadata --format $'{{xesam:artist}}\t{{xesam:title}}\t{{xesam:album}}\t{{duration(mpris:length)}}' 2> /dev/null)"
  {
    [[ -n "$now" ]] && printf '0\t%s\n' "$now"
    command musicman player spotify queue "${FZX_MUSIC_SPOTIFY_QUEUE:-50}" --format=json 2> /dev/null |
      command jq -r '.tracks // [] | to_entries[] | [(.key + 1), .value.artist, .value.title, "",
        ((.value.duration // 0) | floor | "\(. / 60 | floor):\(. % 60 | tostring | if length < 2 then "0" + . else . end)")] | @tsv' 2> /dev/null
  } | command awk -F'\t' -v play="${i_play:->}" -v d="$MC_D" -v r="$MC_R" -v ca="$MC_A" -v cal="$MC_AL" -v cc="$MC_C" '
      {
        gsub(/[\t\r]/, " ", $2); gsub(/[\t\r]/, " ", $3)
        on = $1 == 0
        line = sprintf("%s%3d  %s%s%s - %s%s%s", (on ? play " " : "  "), $1, ca, $2, r, (on ? cc : ""), $3, r)
        if ($5 != "" && $5 != "0:00") line = line "  " d $5 r
        if ($4 != "") line = line "  " cal $4 r
        printf "sp:%d\tspotify\t%s - %s\t%s\n", $1, $2, $3, line
      }'
}

# music::queue: the queue of the player playing (music::queue_player): Spotify's, else MPD's in order with the
# current song marked
music::queue() {
  local cur i_play i_pause player
  music::queue_player player
  if [[ "$player" == spotify:* ]]; then
    music::spotify_queue "${player#spotify:}"
    return
  fi
  music::colors
  fzx::require icons
  fzx::icon running i_play
  fzx::icon paused i_pause
  cur="$(command mpc status '%songpos% %state%' 2> /dev/null)"
  command mpc -f $'%position%\t%file%\t[%artist%]\t[%title%]\t[%album%]\t[%time%]' playlist |
    command awk -F'\t' -v cur="$cur" -v play="${i_play:->}" -v pause="${i_pause:-=}" \
      -v d="$MC_D" -v r="$MC_R" -v ca="$MC_A" -v cal="$MC_AL" -v cc="$MC_C" '
      BEGIN { split(cur, s, " ") }
      {
        title = $4; if (title == "") { title = $2; sub(/.*\//, "", title) }
        mark = "  "; on = 0
        if ($1 == s[1] && s[2] != "stopped") { mark = (s[2] == "playing" ? play : pause) " "; on = 1 }
        line = sprintf("%s%3d  %s%s%s - %s%s%s", mark, $1, ca, $3, r, (on ? cc : ""), title, r)
        line = line "  " d $6 r
        if ($5 != "") line = line "  " cal $5 r
        printf "%s\tsong\t%s\t%s\n", $1, $2, line
      }'
}

# music::playlists: the stored playlists with their song counts
music::playlists() {
  local p n
  music::colors
  while IFS= read -r p; do
    [[ -n "$p" ]] || continue
    n="$(command mpc playlist "$p" 2> /dev/null | command wc -l)"
    printf '%s\tplaylist\t%s\t%s  %s%d song%s%s\n' "$p" "$p" "$p" "$MC_D" "$n" "$( ((n == 1)) || echo s)" "$MC_R"
  done < <(command mpc lsplaylists | LC_ALL=C command sort -f)
}

# music::header <var>: the module's header for the mode (a drill-down's artist, album or playlist)
music::header() {
  local -n _hd_out="$1"
  _hd_out=""
  case "${FZX_MODE:-queue}" in
    queue)
      local _hd_p
      music::shown_player _hd_p
      [[ "$_hd_p" == spotify:* ]] && _hd_out="Spotify's queue (${_hd_p#spotify:}): enter skips ahead to the song"
      ;;
    artist) _hd_out="albums of $MUSIC_ARTIST" ;;
    tracks)
      if [[ -n "$MUSIC_PLAYLIST" ]]; then
        _hd_out="playlist $MUSIC_PLAYLIST"
      else
        _hd_out="${MUSIC_ALBUM:-(no album)} by $MUSIC_ARTIST"
      fi
      ;;
  esac
}

music::source() {
  local none="no songs"
  case "${FZX_MODE:-queue}" in
    queue) none="the queue is empty" ;;
    songs) none="no songs in MPD's library" ;;
    artists) none="no artists in MPD's library" ;;
    albums | artist) none="no albums" ;;
    playlists) none="no stored playlists" ;;
    smart) none="no smart playlists: musicman saves search terms as one" ;;
  esac
  fzx::noted 3 "$none" music::_source "$@" | fzx::glyphs_plain 4
  return "${PIPESTATUS[0]}"
}

# the rows as they are; the source drops what misaligns a row from their display (tags are other people's text)
music::_source() {
  music::args "$@" || return
  if [[ "${FZX_MODE:-queue}" == smart ]]; then
    music::mm_on || { printf 'music: smart playlists need musicman and jq\n' >&2; return 2; }
    music::smart_rows
    return
  fi
  command -v mpc > /dev/null || { printf 'music: needs mpc\n' >&2; return 2; }
  case "${FZX_MODE:-queue}" in
    queue) music::queue ;;
    songs) music::songs ;;
    artists) music::artists ;;
    albums) music::albums ;;
    artist)
      [[ -n "$MUSIC_ARTIST" ]] || { printf 'music: artist needs --artist\n' >&2; return 2; }
      music::albums "$MUSIC_ARTIST"
      ;;
    tracks) music::tracks ;;
    playlists) music::playlists ;;
    *)
      printf 'music: unknown mode: %s\n' "$FZX_MODE" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" music
  music::source "$@"
}
