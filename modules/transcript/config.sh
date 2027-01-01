#!/usr/bin/env bash
# transcript defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/transcript/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_KEYS FZX_COLORS

# prompt icon (Nerd Font: message text); FZX_ICON="" keeps fzf's own prompt
FZX_ICON=$'\U000f0369'
FZX_COLORS[transcript_icon]="@brown"

# each kind's mark and text color, handed to claude-log (CLAUDE_LOG_COLORS)
FZX_COLORS[transcript_prompt]="1;@sky"
FZX_COLORS[transcript_reply]="1"
FZX_COLORS[transcript_recap]="@pink"
FZX_COLORS[transcript_notice]="@busy"
FZX_COLORS[transcript_tool]="@green"

# ~/.shell's claude-log, which reads the transcripts
FZX_TRANSCRIPT_CMD="${FZX_TRANSCRIPT_CMD:-claude-log}"
# the list follows the transcript while the session writes to it (0: ctrl-r only)
FZX_TRANSCRIPT_WATCH="${FZX_TRANSCRIPT_WATCH:-1}"
# without inotifywait, how often the watcher looks at the file's size
FZX_TRANSCRIPT_WATCH_POLL="${FZX_TRANSCRIPT_WATCH_POLL:-2}"
# the fewest seconds between the watcher's reloads (also never less than twice the last load's time)
FZX_TRANSCRIPT_WATCH_GAP="${FZX_TRANSCRIPT_WATCH_GAP:-2}"
# the sessions preview reads this many bytes from a transcript's end (the whole file when they hold too little)
FZX_TRANSCRIPT_TAIL_BYTES="${FZX_TRANSCRIPT_TAIL_BYTES:-4000000}"
# sessions listed in the sessions mode
FZX_TRANSCRIPT_SESSIONS="${FZX_TRANSCRIPT_SESSIONS:-60}"

# the transcript grows while it is open: read it on every load
FZX_PERSIST=none

# replies are prose: below the list on narrow terminals, beside it from 150 columns
FZX_PREVIEW_LAYOUTS=("0:down,60%,border-top,wrap" "150:right,55%,wrap")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=development

# an entry is its place in the transcript, kept under the cursor across reloads as the session writes
FZX_ID_NTH=1

# a shell completion inserts session ids (fzx rows); an entry's id is its place in the transcript, no word to type
declare -gA FZX_WORD_NTHS
FZX_WORD_NTHS[log]=none
FZX_WORD_NTHS[prompts]=none
FZX_WORD_NTHS[all]=none

# 0: the watcher polls even where inotifywait is installed
FZX_TRANSCRIPT_WATCH_INOTIFY="${FZX_TRANSCRIPT_WATCH_INOTIFY:-1}"
