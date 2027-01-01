#!/usr/bin/env bash
# audio source, through pactl (PulseAudio or PipeWire's pulse server) and playerctl. Lines are
# "id<TAB>kind<TAB>display": the id is a sink's or source's name, a stream's index or a player's name.
# Mode from $FZX_MODE: sinks (outputs; `--move N`: where to move stream N), sources (inputs; monitors with
# the monitors toggle), streams (what plays, per application), players (MPRIS media players).

# audio::args [--move INDEX] [--]: AUDIO_MOVE, the stream the sinks list picks a new output for
audio::args() {
  declare -g AUDIO_MOVE=""
  while (($#)); do
    case "$1" in
      --move)
        # a stream index; checked, or a missing one would leave shift 2 failing in a loop that never ends
        [[ "${2:-}" =~ ^[0-9]+$ ]] || { printf 'audio: --move needs a stream index\n' >&2; return 2; }
        AUDIO_MOVE="$2"
        shift 2
        ;;
      --) shift; break ;;
      *) printf 'audio: unknown argument: %s\n' "$1" >&2; return 2 ;;
    esac
  done
}

# audio::json <sinks|sources|sink-inputs>: pactl's list as JSON
audio::json() {
  command pactl -f json list "$1"
}

# shellcheck disable=SC2016  # jq, not shell
# the jq functions: a device's or stream's volume (the channels' mean, in percent)
AUDIO_JQ='def vol: [.volume[]?.value_percent | rtrimstr("%") | tonumber] | if length == 0 then 0 else (add / length | round) end;
  def bar($p): ([($p + 5) / 10 | floor, 10] | min) as $n | ([range(0; $n)] | map("█") | join("")) + ([range($n; 10)] | map("░") | join(""));'

# audio::devices <sinks|sources>: the default marked, the description, the volume bar and percent, muted,
# the state; sources leave the outputs' monitors out (the default aside) unless the monitors toggle is on; with AUDIO_MOVE, the stream's
# current output is marked instead of the default
audio::devices() {
  local kind="$1" def monitors=false current=""
  local a=$'\e['"${FZX_COLORS[audio_default]:-1;38;5;114}m" m=$'\e['"${FZX_COLORS[audio_muted]:-38;5;203}m"
  local n=$'\e['"${FZX_COLORS[name]:-1;38;5;111}m"
  local d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && a="" n="" m="" d="" r=""
  [[ " ${FZX_TOGGLES:-} " == *" monitors "* ]] && monitors=true
  def="$(command pactl "get-default-${kind%s}" 2> /dev/null)"
  if [[ -n "$AUDIO_MOVE" && "$kind" == sinks ]]; then
    current="$(audio::json sink-inputs | command jq -r --argjson i "$AUDIO_MOVE" '.[] | select(.index == $i) | .sink')"
  fi
  audio::json "$kind" | command jq -r --arg def "$def" --arg cur "$current" --argjson mon "$monitors" \
    --arg a "$a" --arg n "$n" --arg m "$m" --arg d "$d" --arg r "$r" "$AUDIO_JQ$FZX_JQ_CELLS"'
    # a monitor: PipeWire marks the class, PulseAudio names the sink (n/a when it is none); the default stays
    def monitor: (.properties["device.class"] // "") == "monitor" or ((.monitor_of_sink // "n/a") | tostring | . != "n/a" and . != "");
    # cut in the middle: devices of one card share a long start and differ at the end ("... HDMI 3 Output")
    .[] | select($mon or .name == $def or (monitor | not)) |
    (if $cur != "" then (.index | tostring) == $cur else .name == $def end) as $on | vol as $v |
    [.name, "device",
     ((if $on then $a + "● " + $r else "  " end) + $n + ((.description // .name) | cell_padm(44)) + $r + " " +
      (if .mute then $m + bar($v) + " muted" + $r else bar($v) + " \($v)%" end) + "  " + $d + (.state | ascii_downcase) + $r)]
    | join("\t")'
}

# audio::streams: per playing stream, the application, what it plays, the output and the volume
audio::streams() {
  local m=$'\e['"${FZX_COLORS[audio_muted]:-38;5;203}m" n=$'\e['"${FZX_COLORS[audio_app]:-1;38;5;111}m"
  local d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && m="" n="" d="" r=""
  command jq -r -n --arg m "$m" --arg n "$n" --arg d "$d" --arg r "$r" \
    --slurpfile sinks <(audio::json sinks) --slurpfile inputs <(audio::json sink-inputs) "$AUDIO_JQ$FZX_JQ_CELLS"'
    ($sinks[0] | map({key: (.index | tostring), value: (.description // .name)}) | from_entries) as $out |
    $inputs[0][] | vol as $v | .properties as $p |
    [(.index | tostring), "stream",
     ($n + (($p["application.name"] // $p["application.process.binary"] // "?") | cell_pad(20)) + $r + " " +
      (($p["media.name"] // "") | gsub("[\t\r\n]+"; " ") | cell_pad(30)) + " " +
      (if .mute then $m + bar($v) + " muted" + $r else bar($v) + " \($v)%" end) + "  " + $d + "→ " + ($out[.sink | tostring] // "?") + $r)]
    | join("\t")'
}

# audio::players: per MPRIS player, its state, the artist and title
audio::players() {
  local p shown status artist title icon a=$'\e['"${FZX_COLORS[audio_default]:-1;38;5;114}m"
  local n=$'\e['"${FZX_COLORS[name]:-1;38;5;111}m"
  local d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m' i_play i_pause i_stop
  [[ -n "${NO_COLOR:+x}" ]] && a="" n="" d="" r=""
  command -v playerctl > /dev/null || { printf 'audio: players need playerctl\n' >&2; return 2; }
  fzx::require icons
  fzx::icon running i_play
  fzx::icon paused i_pause
  fzx::icon stopped i_stop
  while IFS= read -r p; do
    [[ -n "$p" ]] || continue
    IFS=$'\t' read -r status artist title < <(command playerctl -p "$p" metadata \
      --format $'{{status}}\t{{artist}}\t{{title}}' 2> /dev/null || command playerctl -p "$p" status 2> /dev/null)
    # other people's text: a tab or carriage return in a title would split or garble the row
    title="${title//[$'\t\r']/ }" artist="${artist//[$'\r']/ }"
    case "$status" in
      Playing) icon="$a${i_play:-P}$r" ;;
      Paused) icon="${i_pause:-=}" ;;
      *) icon="$d${i_stop:-S}$r" ;;
    esac
    fzx::cell_pad "$p" 28 shown
    printf '%s\tplayer\t%s %s %s%s%s\n' "$p" "$icon" "$n$shown$r" "$artist" "${artist:+${title:+ - }}" "$title"
  done < <(command playerctl -l 2> /dev/null)
}

audio::source() {
  audio::args "$@" || return
  case "${FZX_MODE:-sinks}" in
    sinks | sources)
      command -v pactl > /dev/null || { printf 'audio: needs pactl\n' >&2; return 2; }
      # no answer from the sound server is a failure that says so, not an empty list
      command pactl info > /dev/null 2>&1 || { printf 'audio: pactl reaches no sound server (PulseAudio or PipeWire)\n' >&2; return 1; }
      audio::devices "${FZX_MODE:-sinks}" | fzx::or_note 2 "no ${FZX_MODE:-sinks}"
      return "${PIPESTATUS[0]}"
      ;;
    streams)
      command -v pactl > /dev/null || { printf 'audio: needs pactl\n' >&2; return 2; }
      # the stream titles and track names are other people's text: the display column through fzx::glyphs_plain
      fzx::noted 2 "nothing is playing" audio::streams | fzx::glyphs_plain 3
      return "${PIPESTATUS[0]}"
      ;;
    players)
      audio::players | fzx::glyphs_plain 3 | fzx::or_note 2 "no media players running (playerctl lists none)"
      return "${PIPESTATUS[0]}"
      ;;
    *)
      printf 'audio: unknown mode: %s\n' "$FZX_MODE" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" audio
  audio::source "$@"
}
