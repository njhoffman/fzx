#!/usr/bin/env bash
# youtube defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/youtube/config.sh
# shellcheck disable=SC2034  # settings here are read by lib/ and the module

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON=""

# the icon's color in the menu
declare -gA FZX_COLORS
FZX_COLORS[youtube_icon]="38;5;196"

# results per search (yt-dlp "ytsearchN:")
FZX_YOUTUBE_RESULTS="${FZX_YOUTUBE_RESULTS:-30}"
# a search is served from $FZX_CACHE_DIR/youtube/search for this long (90, 90s, 5m, 2h, 1d)
FZX_YOUTUBE_CACHE_TTL="${FZX_YOUTUBE_CACHE_TTL:-1h}"
# recent searches kept in $FZX_STATE_DIR/youtube/history (the list shown before a search)
FZX_YOUTUBE_HISTORY_MAX="${FZX_YOUTUBE_HISTORY_MAX:-200}"
# the play action's command (detached); the audio action adds --no-video and runs in the terminal
FZX_YOUTUBE_PLAYER=(mpv)
# where the mp3 action saves (yt-dlp -x --audio-format mp3, which needs ffmpeg); empty: the XDG music
# directory, else ~/Music. Then its extra yt-dlp args
FZX_YOUTUBE_AUDIO_DIR="${FZX_YOUTUBE_AUDIO_DIR:-}"
FZX_YOUTUBE_MP3_ARGS=(--audio-quality 0 --embed-metadata)

# the library action's command, run in the terminal with the selected videos' urls after it, e.g.
# (musicman youtube) to import them into a music library; empty: the action says so. With
# FZX_YOUTUBE_ENTER=library, enter on a video runs it on the marked videos (or the one under the cursor)
# rather than printing their urls; a picker (--print) still prints
FZX_YOUTUBE_LIBRARY_CMD=()
FZX_YOUTUBE_ENTER="${FZX_YOUTUBE_ENTER:-}"

# where the download action saves (formats mode: audio-only formats go to the audio directory); empty:
# the XDG videos directory, else ~/Videos. Then its extra yt-dlp args
FZX_YOUTUBE_VIDEO_DIR="${FZX_YOUTUBE_VIDEO_DIR:-}"
FZX_YOUTUBE_DOWNLOAD_ARGS=(--embed-metadata)

# thumbnails above the preview (chafa, fetched once with curl): 0 leaves them out; their height in rows;
# the fetch's timeout in seconds
FZX_YOUTUBE_THUMBS="${FZX_YOUTUBE_THUMBS:-1}"
FZX_YOUTUBE_THUMB_ROWS="${FZX_YOUTUBE_THUMB_ROWS:-10}"
FZX_YOUTUBE_THUMB_TIMEOUT="${FZX_YOUTUBE_THUMB_TIMEOUT:-3}"

declare -gA FZX_KEYS
FZX_KEYS[youtube.formats]=ctrl-o # the formats of the video under the cursor (youtube:formats)

# titles and channels make rows wide, the description wraps: right from 150 columns
FZX_PREVIEW_LAYOUTS=("0:down,45%,border-top" "150:right,45%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=other

# --freeze-left (config/defaults.sh): the duration and the title stay
FZX_FREEZE_COL=gap2

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1,2
