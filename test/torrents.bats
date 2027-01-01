#!/usr/bin/env bats
# the torrents module over a stubbed curl: each request's body is logged, and answered by its method from a file

load test_helper

TR="$(readlink -f "$BATS_TEST_DIRNAME/../modules/torrents")"

setup() {
  setup_fzx
  T="$BATS_TEST_TMPDIR"
  export T CALLS="$T/calls" FZX_TTY="$T/tty" TZ=UTC
  mkdir -p "$T/bin"
  : > "$CALLS"
  # as Transmission: the first request, without the session id, gets a 409 that names it
  cat > "$T/bin/curl" << 'STUB'
#!/usr/bin/env bash
[[ -z "${CURL_FAIL:-}" ]] || exit 7
[[ "$*" == *--data-binary* ]] || exit 0
body="$(cat)"
for a in "$@"; do [[ "$a" != /dev/fd/* ]] || cat "$a" >> "$CALLS.conf"; done
printf '%s\n' "$*" >> "$CALLS.argv"
[[ -z "${CURL_CODE:-}" ]] || { printf 'no\n%s ' "$CURL_CODE"; exit 0; }
sid="${CURL_SID:-SID}"
[[ "$*" == *"X-Transmission-Session-Id: $sid"* ]] || { printf 'conflict\n409 %s' "$sid"; exit 0; }
printf '%s\n' "$body" >> "$CALLS"
m="$(jq -r .method <<< "$body")"
if [[ -f "$T/$m.json" ]]; then cat "$T/$m.json"; else printf '{"result":"success","arguments":{}}'; fi
printf '\n200 %s' "$sid"
STUB
  chmod +x "$T/bin/curl"
  cat > "$T/torrent-get.json" << 'J'
{"result":"success","arguments":{"torrents":[
 {"hashString":"aa","name":"Beta\tdisk \\ one","status":4,"error":0,"percentDone":0.425,"metadataPercentComplete":1,"recheckProgress":0,"leftUntilDone":575,"sizeWhenDone":1500000000,"rateDownload":1250000,"rateUpload":2000,"eta":4000,"uploadRatio":0.257,"queuePosition":1,"addedDate":100,"downloadDir":"/dl","magnetLink":"magnet:?xt=aa","files":[{"name":"Beta/one","length":200,"bytesCompleted":50},{"name":"Beta/two","length":0,"bytesCompleted":0}],"fileStats":[{"wanted":true},{"wanted":false}],"trackerStats":[{"host":"tr.example:80","seederCount":-1,"leecherCount":3,"lastAnnounceResult":"Success"}],"errorString":"","haveValid":1,"uploadedEver":5,"doneDate":0,"peersConnected":2,"peersSendingToUs":1,"peersGettingFromUs":0,"comment":""},
 {"hashString":"bb","name":"alpha","status":0,"error":0,"percentDone":1,"metadataPercentComplete":1,"recheckProgress":0,"leftUntilDone":0,"sizeWhenDone":999,"rateDownload":0,"rateUpload":0,"eta":-1,"uploadRatio":2.5,"queuePosition":0,"addedDate":300,"downloadDir":"/dl","magnetLink":"magnet:?xt=bb"},
 {"hashString":"cc","name":"gamma","status":0,"error":0,"percentDone":0,"metadataPercentComplete":0,"recheckProgress":0,"leftUntilDone":0,"sizeWhenDone":0,"rateDownload":0,"rateUpload":0,"eta":-1,"uploadRatio":-1,"queuePosition":2,"addedDate":200,"downloadDir":"/dl","magnetLink":"magnet:?xt=cc"},
 {"hashString":"dd","name":"delta","status":6,"error":3,"percentDone":1,"metadataPercentComplete":1,"recheckProgress":0,"leftUntilDone":0,"sizeWhenDone":5000,"rateDownload":0,"rateUpload":0,"eta":-1,"uploadRatio":1,"queuePosition":3,"addedDate":50,"downloadDir":"/dl","magnetLink":"magnet:?xt=dd"}]}}
J
  export PATH="$T/bin:$PATH"
  unset FZX_TORRENTS_AUTH FZX_TORRENTS_URL
}

plain() { sed 's/\x1b\[[0-9;:]*m//g'; }
src() { FZX_MODE="${1:-all}" "$TR/source.sh" | plain; }
act() { "$TR/actions.sh" "$@"; }
ids() { printf '%s\n' "${lines[@]}" | cut -f1 | paste -sd' '; }

@test "all: in queue order; state, percent, size, speeds, time left and ratio; a name's tabs and backslashes harmless" {
  run src
  [ "$status" -eq 0 ]
  [ "$(ids)" = "bb aa cc dd" ]
  [[ "${lines[0]}" == bb$'\t''✓ '*100%*'999 B'*2.5*alpha$'\t'alpha$'\t'/dl/alpha ]]
  [[ "${lines[1]}" == aa$'\t''↓ '*42%*'1.5 GB'*'↓ 1.2 MB/s'*'↑ 2 kB/s'*1h*0.25*'Beta disk \ one'$'\t''Beta disk \ one'$'\t''/dl/Beta disk \ one' ]]
  [[ "${lines[2]}" == cc$'\t''‖ magnet'*gamma* ]]
  [[ "${lines[3]}" == dd$'\t''! '* ]]
  # the columns line up: every name starts at the same one
  local l at=""
  for l in "${lines[@]}"; do
    l="${l#*$'\t'}"
    l="${l%%$'\t'*}"
    l="${l%%alpha}" l="${l%%Beta*}" l="${l%%gamma}" l="${l%%delta}"
    l="$(LC_ALL=C.UTF-8 wc -m <<< "$l")"
    [ "${at:=$l}" = "$l" ]
  done
}

@test "header row: the columns named over theirs, the sorted one marked" {
  FZX_SORT_HEADER=1 FZX_SORT=size FZX_SORT_DESC=1 FZX_SORTED_ARROWS='^ v' run src
  [[ "${lines[0]}" == $'\t'*DONE*SIZEv*DOWN*UP*LEFT*RATIO*NAME ]]
  local h="${lines[0]#*$'\t'}" r="${lines[3]#*$'\t'}"
  r="${r%%$'\t'*}"
  [ "$(LC_ALL=C.UTF-8 wc -m <<< "${h%NAME}")" = "$(LC_ALL=C.UTF-8 wc -m <<< "${r%alpha}")" ]
}

@test "modes and sorts" {
  run src active
  [ "$(ids)" = "aa dd" ]
  run src done
  [ "$(ids)" = "bb dd" ]
  FZX_SORT=added run src
  [ "$(ids)" = "bb cc aa dd" ]
  FZX_SORT=name run src
  [ "$(ids)" = "bb aa dd cc" ]
  FZX_SORT=size run src
  [ "$(ids)" = "aa dd bb cc" ]
  FZX_SORT=ratio run src
  [ "$(ids)" = "bb dd aa cc" ]
  run env FZX_MODE=nope "$TR/source.sh"
  [ "$status" -eq 2 ]
}

@test "what goes wrong is said: not running (and how to turn it on), a password, an address, an error of its own" {
  CURL_FAIL=1 run "$TR/source.sh"
  [ "$status" -ne 0 ]
  [[ "$output" == *'does not answer at http://127.0.0.1:9091'*'Allow remote access'* ]]
  CURL_CODE=401 run "$TR/source.sh"
  [[ "$output" == *FZX_TORRENTS_AUTH* ]]
  CURL_CODE=403 run "$TR/source.sh"
  [[ "$output" == *'allowed addresses'* ]]
  CURL_CODE=404 run "$TR/source.sh"
  [[ "$output" == *'answered 404'* ]]
  echo '{"result":"method name not recognized"}' > "$T/torrent-get.json"
  run "$TR/source.sh"
  [ "$status" -ne 0 ]
  [[ "$output" == *'method name not recognized'* ]]
  echo '<html>' > "$T/torrent-get.json"
  run "$TR/source.sh"
  [ "$status" -ne 0 ]
}

@test "the password goes through a descriptor, not the command line" {
  FZX_TORRENTS_AUTH='me:se"cr\et' run src
  [ "$status" -eq 0 ]
  ! grep -q cr "$CALLS.argv" || false
  # both requests carry it
  [ "$(grep -cxF 'user = "me:se\"cr\\et"' "$CALLS.conf")" -eq 2 ]
}

@test "actions: toggle resumes the paused and pauses the rest; start, stop, verify, announce" {
  cat > "$T/torrent-get.json" << 'J'
{"result":"success","arguments":{"torrents":[{"hashString":"aa","status":4},{"hashString":"bb","status":0}]}}
J
  run act toggle aa bb
  [ "$status" -eq 0 ]
  grep -qxF '{"method":"torrent-start","arguments":{"ids":["bb"]}}' "$CALLS"
  grep -qxF '{"method":"torrent-stop","arguments":{"ids":["aa"]}}' "$CALLS"
  act verify aa
  act announce aa bb
  grep -qxF '{"method":"torrent-verify","arguments":{"ids":["aa"]}}' "$CALLS"
  grep -qxF '{"method":"torrent-reannounce","arguments":{"ids":["aa","bb"]}}' "$CALLS"
  # nothing selected: nothing sent (no ids means every torrent to Transmission)
  : > "$CALLS"
  for a in toggle start stop verify announce remove delete magnet; do act "$a"; done
  [ ! -s "$CALLS" ]
  run act nope aa
  [ "$status" -eq 2 ]
}

@test "remove and delete ask, naming the torrents; only delete takes the files" {
  printf n > "$FZX_TTY"
  run act delete aa
  ! grep -q torrent-remove "$CALLS" || false
  grep -q 'DELETE THE DOWNLOADED FILES' "$FZX_TTY"
  grep -q alpha "$FZX_TTY"
  printf y > "$FZX_TTY"
  run act remove aa
  grep -qxF '{"method":"torrent-remove","arguments":{"delete-local-data":false,"ids":["aa"]}}' "$CALLS"
  printf y > "$FZX_TTY"
  run act delete aa
  grep -qxF '{"method":"torrent-remove","arguments":{"delete-local-data":true,"ids":["aa"]}}' "$CALLS"
  # gone already: nothing to ask
  echo '{"result":"success","arguments":{"torrents":[]}}' > "$T/torrent-get.json"
  run act remove zz
  [ "$status" -ne 0 ]
  [[ "$output" == *'not there any more'* ]]
}

@test "add: a magnet link, a URL, a file; one already there; what is none of them" {
  echo '{"result":"success","arguments":{"torrent-added":{"name":"new"}}}' > "$T/torrent-add.json"
  source "$FZX_REPO/lib/core.sh"
  source "$TR/actions.sh" || :
  run torrents::add 'magnet:?xt=urn:btih:00&dn=a b'
  [ "$output" = "added: new" ]
  grep -qxF '{"method":"torrent-add","arguments":{"filename":"magnet:?xt=urn:btih:00&dn=a b"}}' "$CALLS"
  printf 'data' > "$T/x.torrent"
  HOME="$T" run torrents::add '~/x.torrent'
  grep -qxF '{"method":"torrent-add","arguments":{"metainfo":"ZGF0YQ=="}}' "$CALLS"
  echo '{"result":"success","arguments":{"torrent-duplicate":{"name":"old"}}}' > "$T/torrent-add.json"
  run torrents::add https://example.org/a.torrent
  [ "$output" = "already there: old" ]
  run torrents::add /nowhere
  [ "$status" -ne 0 ]
  [[ "$output" == *'not a magnet link'* ]]
}

@test "magnet: the links are copied" {
  DISPLAY=:0 WAYLAND_DISPLAY='' run act magnet aa
  [ "$status" -eq 0 ]
  [ "$(head -1 "$T/clipboard")" = 'magnet:?xt=aa' ]
}

@test "preview: state, size, trackers and files; one that is gone" {
  run "$TR/preview.sh" aa
  [ "$status" -eq 0 ]
  local p
  p="$(plain <<< "$output")"
  [[ "$p" == 'Beta disk \ one'*'state       downloading, 42%, 1h left'*'size        1.5 GB, 575 B to go'*'tr.example:80  ? seeds, 3 peers'* ]]
  [[ "$p" == *' 25%      200 B  Beta/one'*'skip        0 B  Beta/two'* ]]
  grep -q '"ids":\["aa"\]' "$CALLS"
  echo '{"result":"success","arguments":{"torrents":[]}}' > "$T/torrent-get.json"
  run "$TR/preview.sh" zz
  [ "$output" = 'not there any more' ]
  CURL_FAIL=1 run "$TR/preview.sh" aa
  [ "$status" -ne 0 ]
  [[ "$output" == *'does not answer'* ]]
}

@test "menu: where Transmission answers; under fzx, enter pauses and resumes" {
  load_libs log config menu
  fzx::config_load "$TR" torrents
  fzx::menu_entries torrents "$TR"
  torrents::applicable torrents
  echo '{"result":"success","arguments":{"torrentCount":4,"activeTorrentCount":1,"downloadSpeed":1250000}}' > "$T/session-stats.json"
  [ "$(torrents::summary torrents)" = '4 torrents, 1 active, ↓ 1.2 MB/s' ]
  export CURL_FAIL=1
  ! torrents::applicable torrents || false
  unset CURL_FAIL
  stub_fzf
  run "$FZX" -m torrents
  [ "$status" -eq 0 ]
  [[ "$(fzf_bind enter)" == *"_cb notify toggle"* ]]
  [[ "$(fzf_bind ctrl-o)" == *"_cb nav goto files {4}"* ]]
  [[ "$(fzf_bind ctrl-y)" == *"_cb notify copy {+3}"* ]]
}

@test "rpc: the session id is kept, so a call is one request; a new id costs one 409 again" {
  requests() { wc -l < "$CALLS.argv"; }
  src > /dev/null
  [ "$(requests)" -eq 2 ]
  src > /dev/null
  [ "$(requests)" -eq 3 ]
  # Transmission restarted: a new id, asked for once and kept
  CURL_SID=NEW src > /dev/null
  [ "$(requests)" -eq 5 ]
  CURL_SID=NEW src > /dev/null
  [ "$(requests)" -eq 6 ]
  # kept per URL: another daemon starts over
  FZX_TORRENTS_URL=http://other:9091/transmission/rpc CURL_SID=NEW src > /dev/null
  [ "$(requests)" -eq 8 ]
}

@test "all: what a tracker refuses is said beside the name; the state stays" {
  jq '(.arguments.torrents[] | select(.hashString == "aa")) += {error: 2, errorString: "Unregistered\ttorrent"}
    | (.arguments.torrents[] | select(.hashString == "bb")) += {error: 1}' "$T/torrent-get.json" > "$T/t" && mv "$T/t" "$T/torrent-get.json"
  run src
  [[ "${lines[0]}" == bb$'\t''✓ '*'alpha  ! tracker error'$'\t'alpha$'\t'/dl/alpha ]]
  [[ "${lines[1]}" == aa$'\t''↓ '*'Beta disk \ one  ! Unregistered torrent'$'\t''Beta disk \ one'$'\t'* ]]
  [[ "${lines[2]}" == *gamma$'\t'gamma$'\t'* ]]
}

@test "no torrents, or none the mode lists: a note under the header row" {
  echo '{"result":"success","arguments":{"torrents":[]}}' > "$T/torrent-get.json"
  FZX_SORT_HEADER=1 run src active
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[1]}" = $'\tno torrent is downloading or seeding' ]
  run src done
  [ "$output" = $'\tno torrent is complete' ]
  run src all
  [ "$output" = $'\tno torrents in Transmission' ]
  # one that does not answer is a failure, not an empty list
  CURL_FAIL=1 run "$TR/source.sh"
  [ "$status" -ne 0 ]
  [[ "$output" != *"no torrent"* ]]
}
