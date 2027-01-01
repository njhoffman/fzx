#!/usr/bin/env bats
# the youtube module, against stub yt-dlp, mpv and ffmpeg

load test_helper

YT_DIR="$(readlink -f "$BATS_TEST_DIRNAME/../modules/youtube")"

setup() {
  setup_fzx
  STUBS="$BATS_TEST_TMPDIR/stubs"
  mkdir -p "$STUBS"
  # yt-dlp: records its args (one per line, a call per file), prints $STUB_YT_JSON, exits $STUB_YT_RC
  cat > "$STUBS/yt-dlp" << 'STUB'
#!/usr/bin/env bash
n=$(($(cat "$BATS_TEST_TMPDIR/yt.calls" 2> /dev/null || echo 0) + 1))
echo "$n" > "$BATS_TEST_TMPDIR/yt.calls"
printf '%s\n' "$@" > "$BATS_TEST_TMPDIR/yt.args"
[[ -n "${STUB_YT_JSON:-}" ]] && printf '%s\n' "$STUB_YT_JSON"
exit "${STUB_YT_RC:-0}"
STUB
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" > "$BATS_TEST_TMPDIR/mpv.args"\n' > "$STUBS/mpv"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$STUBS/ffmpeg"
  # curl: records its args, writes "img" to -o unless $STUB_CURL_RC is set; chafa: a marker with its size
  cat > "$STUBS/curl" << 'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$BATS_TEST_TMPDIR/curl.calls"
[[ -n "${STUB_CURL_RC:-}" ]] && exit "$STUB_CURL_RC"
while (($#)); do [[ "$1" == -o ]] && printf img > "$2"; shift; done
STUB
  printf '#!/usr/bin/env bash\nfor a; do [[ "$a" == --size=* ]] && echo "[thumb ${a#--size=}]"; done\n' > "$STUBS/chafa"
  chmod +x "$STUBS"/*
  export PATH="$STUBS:$PATH"
  export STUB_YT_JSON='{"id":"aaa","url":"https://www.youtube.com/watch?v=aaa","title":"First video","channel":"Chan","duration_string":"2:33","view_count":2081261,"description":"about it"}
{"id":"bbb","title":"Tab\there\nand line","channel":null,"duration_string":"58","view_count":999,"description":null}'
}

# source output without colors; keeps the source's exit status
src() {
  local rc
  FZF_QUERY="$1" "$YT_DIR/source.sh" > "$BATS_TEST_TMPDIR/src.out"
  rc=$?
  sed 's/\x1b\[[0-9;:]*m//g' "$BATS_TEST_TMPDIR/src.out"
  return "$rc"
}

yt_calls() { cat "$BATS_TEST_TMPDIR/yt.calls" 2> /dev/null || echo 0; }

@test "empty query: the recent searches, newest first; none yet is a note row" {
  run src ""
  [ "$status" -eq 0 ]
  [[ "$output" == $'\t\t\t\t\t\t'*"type a search"* ]]
  [ "$(yt_calls)" -eq 0 ]
  src "first one" > /dev/null
  src "second one" > /dev/null
  run src "   "
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[0]}" = $'search\tsecond one\t\t\t\t\t  recent  second one' ]
  [ "${lines[1]}" = $'search\tfirst one\t\t\t\t\t  recent  first one' ]
}

@test "search: yt-dlp flat search; url, fields and display; tabs and newlines flattened" {
  run src "  some query "
  [ "$status" -eq 0 ]
  mapfile -t args < "$BATS_TEST_TMPDIR/yt.args"
  [[ " ${args[*]} " == *" --flat-playlist "* ]]
  [ "${args[-1]}" = "ytsearch30:some query" ]
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[0]}" = $'https://www.youtube.com/watch?v=aaa\tFirst video\tChan\t2:33\t2081261\tabout it\t    2:33  First video  Chan · 2.1M views' ]
  # no url: built from the id; 58 seconds shown as 0:58; no channel
  [ "${lines[1]}" = $'https://www.youtube.com/watch?v=bbb\tTab here and line\t\t0:58\t999\t\t    0:58  Tab here and line  999 views' ]
  FZX_YOUTUBE_RESULTS=5 src "other" > /dev/null
  [ "$(tail -n1 "$BATS_TEST_TMPDIR/yt.args")" = "ytsearch5:other" ]
}

@test "search: recorded in the history once, moved to the top, capped; backslashes kept" {
  src 'a\tb' > /dev/null
  src "two" > /dev/null
  src 'a\tb' > /dev/null
  [ "$(cat "$FZX_STATE_DIR/youtube/history")" = $'a\\tb\ntwo' ]
  FZX_YOUTUBE_HISTORY_MAX=2 src "three" > /dev/null
  [ "$(cat "$FZX_STATE_DIR/youtube/history")" = $'three\na\\tb' ]
}

@test "search: the title is drawn without what misaligns a row, and kept whole in its field" {
  local vs thumb
  vs="$(printf '\u2764\ufe0f')" thumb="$(printf '\U1F44D\U1F3FB')"
  STUB_YT_JSON='{"id":"aaa","url":"https://y/aaa","title":"V '"$vs $thumb"'","channel":"C","duration_string":"1:00","view_count":1,"description":"d"}'
  run -0 src q
  [ "$(cut -f2 <<< "$output")" = "V $vs $thumb" ]
  [[ "$(cut -f7 <<< "$output")" == *"V $(printf '\u2764') $(printf '\U1F44D')"* ]]
}

@test "search: cached per query and results count until the ttl" {
  src "q" > /dev/null
  src "q" > /dev/null
  [ "$(yt_calls)" -eq 1 ]
  FZX_YOUTUBE_RESULTS=10 src "q" > /dev/null
  [ "$(yt_calls)" -eq 2 ]
  touch -d '2 hours ago' "$FZX_CACHE_DIR"/youtube/search/*
  run src "q"
  [ "$(yt_calls)" -eq 3 ]
  [ "${#lines[@]}" -eq 2 ]
}

@test "search failure: an error row, exit 1, nothing cached or recorded" {
  # the message goes to stderr (fzx sends it to the log); stdout has only the error row
  STUB_YT_RC=1 run --separate-stderr src "broken"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"search failed: broken"* ]]
  [ "${#lines[@]}" -eq 1 ]
  [[ "${lines[0]}" == $'error\tsearch failed: broken'* ]]
  [ -z "$(ls -A "$FZX_CACHE_DIR/youtube/search" 2> /dev/null)" ]
  [ ! -s "$FZX_STATE_DIR/youtube/history" ]
}

@test "under fzx: the source records the query its list shows" {
  load_libs log session
  fzx::session_create youtube "$YT_DIR"
  FZF_QUERY=" cats " run "$FZX" _cb source
  [ "$status" -eq 0 ]
  [ "$(cat "$FZX_SESSION_DIR/state/youtube_query")" = cats ]
  FZF_QUERY="" run "$FZX" _cb source
  [ "$(cat "$FZX_SESSION_DIR/state/youtube_query")" = "" ]
}

@test "under fzx: enter searches a new query, accepts a video, reruns a recent search" {
  load_libs log session
  fzx::session_create youtube "$YT_DIR"
  fzx::state_set youtube_query ""
  # a new query: search (whatever the cursor is on)
  FZF_QUERY="cats" run "$FZX" _cb transform enter search "old one"
  [[ "$output" == *"reload($FZX _cb source)" ]]
  [[ "$output" != *change-query* ]]
  fzx::state_set youtube_query cats
  FZF_QUERY="cats " run "$FZX" _cb transform enter https://www.youtube.com/watch?v=aaa "First video"
  [ "$output" = accept ]
  # cleared query on the results: still accepts
  FZF_QUERY="" run "$FZX" _cb transform enter https://www.youtube.com/watch?v=aaa "First video"
  [ "$output" = accept ]
  # the recent searches list (empty query): the row's query, with a delimiter the query does not close
  fzx::state_set youtube_query ""
  FZF_QUERY="" run "$FZX" _cb transform enter search "a (b) c"
  [[ "$output" == "change-query[a (b) c]+"*"reload($FZX _cb source)" ]]
  FZF_QUERY="" run "$FZX" _cb transform enter search "plain"
  [[ "$output" == "change-query(plain)+"* ]]
  # nothing to act on
  FZF_QUERY="" run "$FZX" _cb transform enter "" ""
  [ -z "$output" ]
  FZF_QUERY="" run "$FZX" _cb transform enter error "search failed: x"
  [ -z "$output" ]
}

@test "under fzx: FZX_YOUTUBE_ENTER=library runs the library action on the marked videos; a picker accepts" {
  load_libs log session
  fzx::session_create youtube "$YT_DIR"
  fzx::state_set youtube_query cats
  FZX_YOUTUBE_ENTER=library FZF_QUERY="cats" run "$FZX" _cb transform enter https://www.youtube.com/watch?v=aaa "First video"
  [ "$output" = "execute($FZX _cb action library {+1})+clear-multi" ]
  FZX_PRINT=1 FZX_YOUTUBE_ENTER=library FZF_QUERY="cats" run "$FZX" _cb transform enter https://www.youtube.com/watch?v=aaa "First video"
  [ "$output" = accept ]
  # a new query still searches
  FZX_YOUTUBE_ENTER=library FZF_QUERY="dogs" run "$FZX" _cb transform enter https://www.youtube.com/watch?v=aaa "First video"
  [[ "$output" == *"reload($FZX _cb source)" ]]
}

@test "actions: library runs FZX_YOUTUBE_LIBRARY_CMD with the urls; unset, it says how to set it" {
  local u=https://www.youtube.com/watch?v=aaa v=https://www.youtube.com/watch?v=bbb
  load_libs log session
  fzx::session_create youtube "$YT_DIR"
  mkdir -p "$FZX_CONFIG_DIR/modules/youtube"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" > "$BATS_TEST_TMPDIR/lib.args"\n' > "$STUBS/importer"
  chmod +x "$STUBS/importer"
  printf 'FZX_YOUTUBE_LIBRARY_CMD=(importer --flag)\n' > "$FZX_CONFIG_DIR/modules/youtube/config.sh"
  # no terminal: no pause after the output
  run "$FZX" _cb action library search "$u" "$v" "$u"
  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/lib.args")" = $'--flag\n'"$u"$'\n'"$v" ]
  rm "$FZX_CONFIG_DIR/modules/youtube/config.sh"
  run "$YT_DIR/actions.sh" library "$u"
  [ "$status" -eq 1 ]
  [[ "$output" == *"set FZX_YOUTUBE_LIBRARY_CMD"* ]]
}

@test "options: no filtering, enter is the transform; standalone searches as you type" {
  stub_fzf
  run "$FZX" -m youtube
  [ "$status" -eq 0 ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --disabled "* ]]
  [ "$(fzf_bind enter)" = "enter:transform:$FZX _cb transform enter {1} {2}" ]
  ! fzf_bind change || false
  [ "$(fzf_flag --preview)" = "$FZX _cb preview {s1} {2} {3} {4} {5} {6}" ]
  [ "$(fzf_bind alt-m)" = "alt-m:execute($FZX _cb action mp3 {+s1})" ]
  [ "$(fzf_bind alt-L)" = "alt-L:execute($FZX _cb action library {+s1})" ]
  [[ " ${FZF_ARGS[*]} " == *" --multi "* ]]
  run "$YT_DIR/module.sh"
  [ "$(fzf_bind change)" = "change:reload:sleep 0.5; $YT_DIR/source.sh" ]
  ! fzf_bind enter || false
}

@test "actions: play and audio get only the urls; mp3 extracts with yt-dlp into the audio dir" {
  local u=https://www.youtube.com/watch?v=aaa
  "$YT_DIR/actions.sh" audio search "$u" error
  [ "$(cat "$BATS_TEST_TMPDIR/mpv.args")" = $'--no-video\n--\n'"$u" ]
  "$YT_DIR/actions.sh" play "$u"
  for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$BATS_TEST_TMPDIR/mpv.args" ] && grep -qx -- -- "$BATS_TEST_TMPDIR/mpv.args" && ! grep -q no-video "$BATS_TEST_TMPDIR/mpv.args" && break; sleep 0.1; done
  [ "$(cat "$BATS_TEST_TMPDIR/mpv.args")" = $'--\n'"$u" ]
  FZX_YOUTUBE_AUDIO_DIR="$BATS_TEST_TMPDIR/music" run "$YT_DIR/actions.sh" mp3 search "$u"
  [ "$status" -eq 0 ]
  [ -d "$BATS_TEST_TMPDIR/music" ]
  mapfile -t args < "$BATS_TEST_TMPDIR/yt.args"
  [[ " ${args[*]} " == *" -x --audio-format mp3 "* ]]
  [[ " ${args[*]} " == *" -o $BATS_TEST_TMPDIR/music/%(title)s [%(id)s].%(ext)s -- $u " ]]
  # nothing selected that is a video: no call at all
  rm -f "$BATS_TEST_TMPDIR/yt.args"
  run "$YT_DIR/actions.sh" mp3 search
  [ ! -e "$BATS_TEST_TMPDIR/yt.args" ]
}

@test "actions: mp3 without ffmpeg fails before downloading" {
  rm "$STUBS/ffmpeg"
  # a PATH without the system's ffmpeg: the stubs plus what the script itself needs
  local bin="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$bin"
  ln -s "$(command -v bash)" "$(command -v dirname)" "$bin/"
  PATH="$STUBS:$bin" run "$YT_DIR/actions.sh" mp3 https://www.youtube.com/watch?v=aaa
  [ "$status" -eq 1 ]
  [[ "$output" == *"needs ffmpeg"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/yt.args" ]
}

@test "preview: a video from its fields; a recent search with its cached results" {
  run "$YT_DIR/preview.sh" https://www.youtube.com/watch?v=aaa "First video" Chan 2:33 2081261 "about it"
  [ "$status" -eq 0 ]
  [[ "$output" == *"First video"* && "$output" == *"Chan"* && "$output" == *"2:33"* && "$output" == *"about it"* ]]
  [[ "$output" == *"https://www.youtube.com/watch?v=aaa"* ]]
  src "cached q" > /dev/null
  run "$YT_DIR/preview.sh" search "cached q"
  [[ "$output" == *"searches again for"*"cached q"* ]]
  [[ "$output" == *"First video"*"Tab here and line"* ]]
}

@test "manifest: needs yt-dlp and jq; summary counts recent searches" {
  load_libs log
  source "$YT_DIR/manifest.sh"
  youtube::applicable youtube
  run youtube::summary youtube
  [ -z "$output" ]
  src "one" > /dev/null
  [ "$(youtube::summary youtube)" = "1 recent search" ]
}

FORMATS_JSON='{"title":"First video","formats":[
  {"format_id":"sb0","ext":"mhtml","vcodec":"none","acodec":"none"},
  {"format_id":"140","ext":"m4a","vcodec":"none","acodec":"mp4a.40.2","filesize":3400000,"tbr":129.5,"format_note":"medium","resolution":"audio only"},
  {"format_id":"18","ext":"mp4","vcodec":"avc1","acodec":"mp4a","filesize_approx":9000000,"resolution":"640x360","fps":25.0},
  {"format_id":"137","ext":"mp4","vcodec":"avc1.640028","acodec":"none","filesize":52428800,"resolution":"1920x1080","fps":29.97,"format_note":"1080p"}]}'

@test "video ids: watch, youtu.be, shorts, live and embed urls; anything else fails" {
  source "$YT_DIR/source.sh" || :
  local id u
  for u in "https://www.youtube.com/watch?v=dQw4w9WgXcQ" "https://www.youtube.com/watch?feature=x&v=dQw4w9WgXcQ&t=1" \
    "https://youtu.be/dQw4w9WgXcQ?t=3" "https://www.youtube.com/shorts/dQw4w9WgXcQ" \
    "https://www.youtube.com/live/dQw4w9WgXcQ" "https://www.youtube.com/embed/dQw4w9WgXcQ"; do
    id=""
    youtube::video_id "$u" id
    [ "$id" = dQw4w9WgXcQ ]
  done
  ! youtube::video_id "https://www.youtube.com/@channel" id || false
  ! youtube::video_id "https://www.youtube.com/watch?v=short" id || false
}

@test "preview: a video's thumbnail above its fields, fetched once; none on failure or when turned off" {
  local u=https://www.youtube.com/watch?v=dQw4w9WgXcQ
  export FZF_PREVIEW_LINES=40 FZF_PREVIEW_COLUMNS=100
  run "$YT_DIR/preview.sh" "$u" "First video" Chan 2:33 5 "about it"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "[thumb 35x10]" ]
  [[ "$output" == *"First video"* ]]
  [[ "$(cat "$BATS_TEST_TMPDIR/curl.calls")" =~ ^-fsSL\ --max-time\ 3\ -o\ $FZX_CACHE_DIR/tmp/[0-9]+\.[A-Za-z0-9]+\ https://i\.ytimg\.com/vi/dQw4w9WgXcQ/mqdefault\.jpg$ ]]
  [ -s "$FZX_CACHE_DIR/youtube/thumbs/dQw4w9WgXcQ.jpg" ]
  # cached: no second fetch
  run "$YT_DIR/preview.sh" "$u" "First video" Chan 2:33 5 "about it"
  [ "${lines[0]}" = "[thumb 35x10]" ]
  [ "$(wc -l < "$BATS_TEST_TMPDIR/curl.calls")" -eq 1 ]
  # a short preview leaves no room: text only
  FZF_PREVIEW_LINES=10 run "$YT_DIR/preview.sh" "$u" "First video" Chan 2:33 5 "about it"
  [[ "${lines[0]}" == *"First video"* ]]
  # a failed fetch: no thumbnail, nothing cached
  STUB_CURL_RC=22 run "$YT_DIR/preview.sh" https://www.youtube.com/watch?v=bbbbbbbbbbb "B" Chan 1:00 5 ""
  [[ "${lines[0]}" == *B* && "$output" != *thumb* ]]
  [ -z "$(ls "$FZX_CACHE_DIR/youtube/thumbs" | grep bbbb)" ]
  FZX_YOUTUBE_THUMBS=0 run "$YT_DIR/preview.sh" https://www.youtube.com/watch?v=ccccccccccc "C" Chan 1:00 5 ""
  [[ "$output" != *thumb* ]]
  ! grep -q cccc "$BATS_TEST_TMPDIR/curl.calls" || false
}

@test "formats: best first, storyboards left out, kinds and sizes; cached per video; bad arguments fail" {
  local u=https://www.youtube.com/watch?v=dQw4w9WgXcQ
  STUB_YT_JSON="$FORMATS_JSON" FZX_MODE=formats run --separate-stderr "$YT_DIR/source.sh" --url "$u"
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 3 ]
  [ "$(printf '%s\n' "${lines[@]}" | cut -f1,2,3,4,5 | tr '\t\n' ' |')" = "$u 137 First video video 52428800|$u 18 First video both 9000000|$u 140 First video audio 3400000|" ]
  [ "$(cut -f6 <<< "${lines[0]}")" = "format 137; video; mp4; 50M; 1920x1080; 29.97 fps; avc1.640028; 1080p" ]
  [[ "$(cut -f7 <<< "${lines[2]}" | sed 's/\x1b\[[0-9;:]*m//g')" =~ ^140\ +m4a\ +audio\ only\ +audio\ +3M\ +mp4a\.40\.2\ +129k\ +medium$ ]]
  grep -qx -- -J "$BATS_TEST_TMPDIR/yt.args" && grep -qx -- "$u" "$BATS_TEST_TMPDIR/yt.args" || false
  STUB_YT_JSON="$FORMATS_JSON" FZX_MODE=formats run "$YT_DIR/source.sh" --url "$u"
  [ "$(yt_calls)" -eq 1 ]
  FZX_MODE=formats run --separate-stderr "$YT_DIR/source.sh" --url https://example.com/x
  [ "$status" -eq 2 ] && [[ "$stderr" == *"not a video url"* ]] || false
  FZX_MODE=formats run --separate-stderr "$YT_DIR/source.sh"
  [ "$status" -eq 2 ] && [[ "$stderr" == *"needs --url"* ]] || false
  # yt-dlp failing: exit 1, nothing cached
  STUB_YT_RC=1 FZX_MODE=formats run "$YT_DIR/source.sh" --url https://youtu.be/bbbbbbbbbbb
  [ "$status" -eq 1 ] && [ ! -e "$FZX_CACHE_DIR/youtube/formats/bbbbbbbbbbb" ] || false
}

@test "formats preview: the thumbnail, the title and the format's details one per line" {
  export FZF_PREVIEW_LINES=40 FZF_PREVIEW_COLUMNS=100
  FZX_MODE=formats run "$YT_DIR/preview.sh" https://youtu.be/dQw4w9WgXcQ 137 "First video" video 52428800 "format 137; video; mp4"
  [ "${lines[0]}" = "[thumb 35x10]" ]
  [[ "$output" == *"First video"* ]]
  [ "${lines[-3]}" = "format 137" ] && [ "${lines[-2]}" = video ] && [ "${lines[-1]}" = mp4 ] || false
}

@test "download: search mode at best into the videos dir; formats merged, a lone video one with the best audio" {
  local u=https://www.youtube.com/watch?v=dQw4w9WgXcQ args
  export FZX_YOUTUBE_VIDEO_DIR="$BATS_TEST_TMPDIR/videos" FZX_YOUTUBE_AUDIO_DIR="$BATS_TEST_TMPDIR/music"
  run "$YT_DIR/actions.sh" download "$u"
  [ "$status" -eq 0 ]
  mapfile -t args < "$BATS_TEST_TMPDIR/yt.args"
  [[ " ${args[*]} " != *" -f "* && " ${args[*]} " == *" -o $BATS_TEST_TMPDIR/videos/%(title)s [%(id)s].%(ext)s -- $u " ]]
  # the formats come from the cache the formats list wrote
  STUB_YT_JSON="$FORMATS_JSON" FZX_MODE=formats "$YT_DIR/source.sh" --url "$u" > /dev/null
  FZX_MODE=formats run "$YT_DIR/actions.sh" download "$u" 137
  mapfile -t args < "$BATS_TEST_TMPDIR/yt.args"
  [[ " ${args[*]} " == *" -f 137+bestaudio "* && " ${args[*]} " == *"/videos/"* ]]
  FZX_MODE=formats run "$YT_DIR/actions.sh" download "$u" 137 140
  mapfile -t args < "$BATS_TEST_TMPDIR/yt.args"
  [[ " ${args[*]} " == *" -f 137+140 "* ]]
  FZX_MODE=formats run "$YT_DIR/actions.sh" download "$u" 18
  mapfile -t args < "$BATS_TEST_TMPDIR/yt.args"
  [[ " ${args[*]} " == *" -f 18 "* ]]
  # audio only: the audio dir
  FZX_MODE=formats run "$YT_DIR/actions.sh" download "$u" 140
  mapfile -t args < "$BATS_TEST_TMPDIR/yt.args"
  [[ " ${args[*]} " == *" -f 140 "* && " ${args[*]} " == *" -o $BATS_TEST_TMPDIR/music/%(title)s [%(id)s].%(ext)s -- $u " ]]
  [ "$(yt_calls)" -eq 6 ]
  # a recent search has no video
  run "$YT_DIR/actions.sh" download search
  [ "$status" -eq 0 ] && [ "$(yt_calls)" -eq 6 ] || false
  # nothing selected: no call
  FZX_MODE=formats run "$YT_DIR/actions.sh" download "$u"
  [ "$(yt_calls)" -eq 6 ]
}

@test "under fzx: ctrl-o opens a video's formats as a child session; elsewhere a bell" {
  load_libs log session
  fzx::session_create youtube "$YT_DIR"
  run "$FZX" _cb transform formats https://www.youtube.com/watch?v=aaa
  [[ "$output" == "become:$FZX --resume "* ]]
  [ -n "$(ls "$FZX_SESSION_DIR/children")" ]
  run "$FZX" _cb transform formats search
  [ "$output" = bell ]
}

@test "options: search binds ctrl-o; formats accepts the format id and downloads on enter and alt-d" {
  stub_fzf
  run "$FZX" -m youtube
  [ "$(fzf_bind ctrl-o)" = "ctrl-o:transform:$FZX _cb transform formats {1}" ]
  [ "$(fzf_bind alt-d)" = "alt-d:execute($FZX _cb action download {+s1})" ]
  run "$FZX" -m youtube:formats --url https://youtu.be/dQw4w9WgXcQ
  [ "$status" -eq 0 ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --accept-nth=2 "* && " ${FZF_ARGS[*]} " != *" --disabled "* ]]
  [ "$(fzf_bind enter)" = "enter:execute($FZX _cb action download {1} {+2})" ]
  [ "$(fzf_bind alt-d)" = "alt-d:execute($FZX _cb action download {1} {+2})" ]
  [ "$(fzf_bind alt-m)" = "alt-m:execute($FZX _cb action mp3 {+s1})" ]
}

@test "browser: each video opens in the browser" {
  printf '#!/usr/bin/env bash\necho "$1" >> "%s/opened"\n' "$BATS_TEST_TMPDIR" > "$STUBS/xdg-open"
  chmod +x "$STUBS/xdg-open"
  "$YT_DIR/actions.sh" browser search 'https://www.youtube.com/watch?v=aaa' 'https://www.youtube.com/watch?v=bbb'
  [ "$(< "$BATS_TEST_TMPDIR/opened")" = $'https://www.youtube.com/watch?v=aaa\nhttps://www.youtube.com/watch?v=bbb' ]
}
