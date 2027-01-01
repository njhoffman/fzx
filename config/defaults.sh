#!/usr/bin/env bash
# Global defaults. User and module config files override these by reassigning them.
# fzf also reads the user's FZF_DEFAULT_OPTS / FZF_DEFAULT_OPTS_FILE; options here are passed on the
# command line and take precedence where they overlap.

# shellcheck disable=SC2034  # every setting here is read by lib/ or the modules

# keys handled by fzx itself in every module; a comma list binds several keys to one action ("f12,ctrl-_")
declare -gA FZX_KEYS=(
  [reload_hard]=ctrl-r
  [reload_soft]=alt-r
  [mode_next]=alt-0
  [mode_prev]=alt-9
  # ctrl-_ is what ctrl-shift-_ (and ctrl-/) send; it takes ctrl-/ from fzf's toggle-wrap-word
  [sort_next]="f12,ctrl-_"
  [sort_prev]=f11
  # the columns the query matches, in modules that list search scopes (history, git's log, ps)
  [scope]=alt-q
  # wrapping: the list's rows, and the preview. fzf has no ctrl-shift-w (a terminal sends it as ctrl-w unless
  # told otherwise): alacritty.toml sends it as alt-w, which is the key to name here
  [wrap]=ctrl-w
  [preview_wrap]=alt-w
  # a second preview under (or beside) the first, in the modules that have one (git, files)
  [preview2]="alt-;"
  [back]=alt-left
  # marking several items: mark the one under the cursor and move down or up (with tab and shift-tab, which
  # move the other way round); reserved, so no module takes them
  [mark_down]=alt-n
  [mark_up]=alt-p
  [menu]=alt-o
  # fzx:history from any screen; on a screen opened from it (enter there, fzx --resume), the next older and
  # newer entry in its place (alt-shift-, and alt-shift-.)
  [history]=alt-H
  [history_older]="alt-<"
  [history_newer]="alt->"
  [escape]=esc
  [popout]="ctrl-^"
  # between a popup and the plain terminal only (alt-shift-6: terminals send ESC ^)
  [popup_toggle]="alt-^"
  # the popup, split or float over the whole window, or an inline --height over the whole terminal, and back
  [zoom]="alt-z"
  [help]=f1
  [debug]=f2
  [actions]="ctrl-\\"
  # print the selection and close, in every module (what enter does when fzx runs as a picker: --print,
  # FZX_PRINT=1), so a browser screen whose enter acts can still hand back the selection
  [print]="ctrl-]"
  # with --to or --loop (lib/output.sh): pick the pane enter sends to (tmux's pane numbers: press one, esc
  # keeps the target), and keep the list open after enter or close it. alt-shift-g and alt-shift-a: free in every
  # module, and not among the keys tmux setups resize panes with (`fzx keys --conflicts`). An empty entry leaves the key unbound
  [output_target]="alt-G"
  [output_loop]="alt-A"
)

# toggles also flip with alt-1 .. alt-8, numbered as the footer shows them: those the current mode has, in the
# order of components.tsv (alt-9 and alt-0 switch modes), and with the digits' shifted symbols alt-! .. alt-* (US layout: what a terminal can send for
# Ctrl+Shift+N, which fzf cannot bind itself); a key another component or FZX_KEYS entry has is skipped
# (alt-^, the popup toggle). 0 turns this off
FZX_TOGGLE_DIGIT_KEYS=1

# how keys are shown in the help page, its grid and the menu preview: full (fzf's names: ctrl-x, alt-left),
# short (^X, M-left) or glyph (⌃X, ⌥←; needs a font with the symbols). Binds and FZX_KEYS keep fzf's names.
FZX_KEY_STYLE=full

# keys taken before fzf sees them, shown in the help page (their own section and color, left out of the free
# keys; a key fzx binds that one of them takes is marked): tmux's root table (inside tmux), i3's default-mode
# bindings without super, alacritty's key bindings. "" turns it off. The config files are found as i3 and
# alacritty find them; FZX_KEYS_I3_CONFIG and FZX_KEYS_ALACRITTY_CONFIG name others
FZX_KEYS_OUTSIDE="${FZX_KEYS_OUTSIDE-tmux i3 alacritty}"
# a terminal binding that types another key (ctrl-/ sending alt-/): listed by the key pressed (original) or by
# the key fzf gets (target)
FZX_KEYS_REMAP_SHOW="${FZX_KEYS_REMAP_SHOW:-original}"

# keys modules may not take: scrolling, query editing, marking (alt-n, alt-p), the wrap toggles (ctrl-w, alt-w) and print (ctrl-]). A module binding on one of these is skipped with a warning in the log (fzx's own keys are not
# checked); drop a key from the list to let modules have it
FZX_RESERVED_KEYS=(ctrl-f ctrl-b ctrl-u ctrl-w ctrl-g alt-g ctrl-p ctrl-n alt-n alt-p up down alt-b alt-f alt-w scroll-up scroll-down "ctrl-]")

# size and position of a plain popup (fzf's --popup on tmux/Zellij) and float (a floating tmux pane, tmux
# new-pane) by the width of the whole tmux window (not the calling pane: they cover its splits), else the
# terminal: "MINCOLS:SPEC" entries, the one with the largest MINCOLS that fits applies. SPEC is fzf's
# --popup syntax, [center|top|bottom|left|right][,W[%]][,H[%]]. Set per module in its config.sh;
# --popup=OPTS / --float=OPTS and popup:OPTS / float:OPTS placements win.
FZX_POPUP_LAYOUTS=("0:center,100%" "140:center,90%,85%" "220:center,80%")
# one fixed spec for every popup / float instead (set in the user's config.sh, it wins over every module's
# FZX_POPUP_LAYOUTS); empty uses the layouts, and center,80% when they are () or no entry fits
FZX_POPUP_OPTS=""
FZX_FLOAT_OPTS=""

# piping (cmd | fzx): the modules asked first whether they recognise the input's first lines
# (FZX_STDIN_DETECT_LINES of them, waited for at most FZX_STDIN_WAIT_MS), then every other module with a detect
# hook; the first that does runs on the lines, none: the stdin module, the lines alone. Where it opens: a
# placement as in FZX_PLACEMENTS (inline: in the terminal), unless --popup/--fit/--split/--float says; the
# environment's wins for one run (FZX_STDIN_PLACEMENT=inline cmd | fzx). FZX_STDIN_OFF=1 (in the environment)
# leaves stdin alone
FZX_STDIN_DETECT=(git docker ps files)
FZX_STDIN_DETECT_LINES=20
FZX_STDIN_WAIT_MS=1000
FZX_STDIN_PLACEMENT="${FZX_STDIN_PLACEMENT:-fit}"

# fit: a popup sized to its rows (the "fit" placement): as many rows as the list has and as wide as its widest,
# plus fzf's chrome (FZX_POPUP_FIT_COLS columns; FZX_PREVIEW_FIT_ROWS rows) and the preview's share when it stands
# beside or under the list, never smaller than FZX_POPUP_MIN (columns rows) nor larger than the window. A launch
# with no measurement yet opens at the plain popup's size and is resized once its source has run; the
# measurement is kept per module and view for the next launch. FZX_POPUP_FIT=1 (in a module's config.sh) sizes
# its plain popups so too, and drops fit from its placement cycle
FZX_POPUP_FIT=0
FZX_POPUP_MIN=(60 12)
FZX_POPUP_FIT_COLS=6
# the rows measured: the first this many (more fill the window anyway), as soon as they have come, or what has come
# when the source pauses this long (a stream)
FZX_POPUP_FIT_SAMPLE=100
FZX_POPUP_FIT_WAIT_MS=500

# what the placement key (ctrl-^, FZX_KEYS[popout]) cycles through; entries that cannot run here are
# skipped (popup needs tmux or Zellij, split needs tmux, float needs a tmux with new-pane). With FZF_TMUX
# set (fzf's shell integration setting), FZF_TMUX_OPTS (fzf-tmux syntax) picks where fzx starts:
# -p[W[,H]] a popup, -d/-u/-l/-r [SIZE] a split, anything else a popup; --popup/--split/--float win:
#   inline              in the calling terminal
#   popup[:OPTS]        an fzf popup (--popup syntax; plain "popup" uses FZX_POPUP_LAYOUTS)
#   fit                 an fzf popup sized to its rows (FZX_POPUP_MIN and the window bound it)
#   split:DIR[,SIZE]    a tmux split pane: DIR up, down, left or right; SIZE lines, columns or a percentage
#   float[:OPTS]        a floating tmux pane (plain "float" uses FZX_POPUP_LAYOUTS)
FZX_PLACEMENTS=(inline "split:down,40%" popup fit float)

# files in previews (`fzx preview` too): the command for text and code ("" draws with bat or nvcat); commands by type or
# name, "KEY=COMMAND;KEY=COMMAND", a KEY being a type (markdown, mp3, audio, video, image, pdf, archive, compressed, json,
# sqlite, cert, document, binary, text) or a glob (*.log); a path is appended, or replaces {}
FZX_PREVIEW_TEXT="${FZX_PREVIEW_TEXT:-}"
FZX_PREVIEW_VIEWERS="${FZX_PREVIEW_VIEWERS:-}"
# chafa's --format, bat's --style ("": its own config)
FZX_PREVIEW_IMAGE_FORMAT="${FZX_PREVIEW_IMAGE_FORMAT:-symbols}"
FZX_PREVIEW_BAT_STYLE="${FZX_PREVIEW_BAT_STYLE:-}"
# the source lines nvcat draws of a file (0: bat draws them all), and whether its output is kept
FZX_PREVIEW_NVCAT_MAX_LINES="${FZX_PREVIEW_NVCAT_MAX_LINES:-300}"
FZX_PREVIEW_NVCAT_CACHE="${FZX_PREVIEW_NVCAT_CACHE:-1}"
# a first line saying how the file was recognised and drawn, and how long it took
FZX_PREVIEW_DEBUG="${FZX_PREVIEW_DEBUG:-0}"

# a popup follows its window's size once that stays the same for this many milliseconds
FZX_RESIZE_SETTLE_MS="${FZX_RESIZE_SETTLE_MS:-300}"

# the preview window by terminal width: "MINCOLS:SPEC" entries, the one with the largest MINCOLS that fits
# applies (on start and on every resize, through change-preview-window). SPEC is in --preview-window
# syntax on top of the module's own --preview-window; empty means the module's own, "hidden" hides it. A
# preview hidden by hand stays hidden across breakpoints. Set per module in its config.sh; () turns it off.
# "~" at the end of an up or down SPEC ("0:down,50%,border-top~") lets the preview take the rows a short list leaves
# empty, its own size being the least; the list's height comes from FZX_PREVIEW_FIT_ROWS, the rows of the window that
# are neither list nor preview (borders, prompt, header, footer).
FZX_PREVIEW_LAYOUTS=("0:down,50%,border-top" "120:")
FZX_PREVIEW_FIT_ROWS=8

# what happens to loaded data (set per module in its config.sh; users can override per module):
#   none         no cache: every load runs the source
#   session      cache for the life of the session tree, deleted when fzx exits
#   cache:<ttl>  also keep it across runs for the same module, args and directory; ttl as 90, 90s, 5m, 2h, 1d
FZX_PERSIST=session

# persistent cache entries older than this many days are removed by `fzx gc`
FZX_CACHE_MAX_AGE_DAYS=7

# once the log ($FZX_STATE_DIR/fzx.log) passes this many KiB, its end is kept as fzx.log.1 (replacing the previous
# one) and it starts again empty: checked at launch, by `fzx gc`, and every FZX_LOG_CHECK seconds while fzx runs
# (0: not then)
FZX_LOG_MAX_KB=1024
FZX_LOG_CHECK=15
# whether the log names what a callback was given (ids, and for some actions whole rows); a module with private
# rows sets 0 in its config.sh
FZX_LOG_ARGS=1
# how much of one callback's error output goes into the log, in KB; past it only how many lines were left out
FZX_LOG_STDERR_KB=64

# menu entry summaries are cached per directory for this many seconds, and each may run this long
FZX_SUMMARY_TTL=300
FZX_SUMMARY_TIMEOUT="${FZX_SUMMARY_TIMEOUT:-3}"
# how many menu summaries run at once; the rest wait their turn (their timeout starts when they run).
# Empty: one per CPU core (nproc)
FZX_SUMMARY_JOBS="${FZX_SUMMARY_JOBS:-}"

# a directory of links named after each ghq repository (~/git/fzx -> ~/ghq/github.com/njhoffman/fzx), kept
# by the repos module's links action, the shell's `repos` and every clone fzx makes; empty: none. The
# default is ~/git when that directory exists
[[ -n "${FZX_REPOS_LINKS_DIR+x}" ]] || { FZX_REPOS_LINKS_DIR=""; [[ -d "$HOME/git" ]] && FZX_REPOS_LINKS_DIR="$HOME/git"; }
# a module whose menu entries (its manifest and applicable checks) take longer than this many seconds is
# left out of that menu listing, so one slow check cannot hold up the menu
FZX_APPLICABLE_TIMEOUT="${FZX_APPLICABLE_TIMEOUT:-2}"

# usage statistics in $FZX_STATE_DIR/stats.tsv (see `fzx stats`); 0 turns recording off
FZX_STATS="${FZX_STATS:-1}"
# once the stats file passes 1 MiB, `fzx gc` drops rows older than this many days
FZX_STATS_MAX_AGE_DAYS=90
# fzx stats: a source load of this many ms or more counts as slow
FZX_STATS_SLOW_MS=1000
# a preview of this many ms or more counts as slow (previews run on every cursor move); every slow preview is
# recorded, and one in FZX_STATS_PREVIEW_SAMPLE of the others (0: none of them), for the times (fzx:times)
FZX_STATS_PREVIEW_SLOW_MS="${FZX_STATS_PREVIEW_SLOW_MS:-300}"
FZX_STATS_PREVIEW_SAMPLE="${FZX_STATS_PREVIEW_SAMPLE:-5}"

# fzx bench: what a bare run leaves out (they are timed only when named): the network, a password prompt or a
# privileged command, side effects, fzx's own screens; and the seconds one run may take
FZX_BENCH_NAMED_ONLY=(aws github youtube torrents kdeconnect bluetooth pass gpg firewall sandbox tests menu actions fzx sessions stdin fzftab)
FZX_BENCH_TIMEOUT="${FZX_BENCH_TIMEOUT:-20}"

# The palette: the colors by name, which FZX_COLORS takes its defaults from, here and in every module. First the hues and
# grays, then the roles, which name one of them (@NAME). A color is 0-255, #rrggbb, @NAME, or SGR parameters that may hold
# @NAME ("1;@indigo": bold). To change one everywhere, use fzx -m colors:fzf (its first rows), or set it in
# FZX_PALETTE in ~/.config/fzx/config.sh:
#   FZX_PALETTE[green]=#a6e3a1   FZX_PALETTE[ok]=@teal
declare -gA FZX_PALETTE_BASE=(
  [red]="38;5;203" [brown]="38;5;173" [orange]="38;5;214" [yellow]="38;5;221" [gold]="38;5;180" [green]="38;5;114"
  [teal]="38;5;80" [cyan]="38;5;81" [mist]="38;5;152" [sky]="38;5;117" [blue]="38;5;75" [indigo]="38;5;111"
  [steel]="38;5;110" [purple]="38;5;141" [pink]="38;5;176"
  [white]="38;5;255" [text]="38;5;252" [dim]="38;5;244" [faint]="38;5;240" [surface]="48;5;236"
  # what fzx highlights: the mode, the sort, the loaded prompt; the other columns of a header row
  [accent]="38;5;45" [header]="38;2;0;126;149"
  # states: fine or on, failed or dangerous, needs a look, under way
  [ok]=@green [bad]=@red [warn]=@orange [busy]=@yellow
  # an item's name, the label before a value, a number
  [name]="1;@indigo" [label]=@steel [number]=@gold
)
# where the hues and grays come from: empty (the ones above), terminal (the terminal's own 16 colors) or a base16 scheme
# (fzx -m colors:presets lists them: nord, gruvbox-dark-hard). FZX_PALETTE wins over it
FZX_THEME="${FZX_THEME:-}"

# SGR parameters (the part between ESC[ and m) for what fzx draws itself; @NAME is a color of the palette
declare -gA FZX_COLORS=(
  # a screen opened from the history: its place in it ("3/15") at the start of the header
  [history_pos]="2;37"
  [mode_active]="@accent;1"
  [mode_inactive]="@faint"
  [toggle_on]="38;5;43"
  [toggle_off]="@faint"
  [sort]="@accent"
  # round and triangle component styles: 256-color numbers for the background and text of on/off items
  [pill_on]=24
  [pill_on_fg]=195
  [pill_off]=237
  [pill_off_fg]=248
  [menu_target]="@steel"
  [menu_summary]="@dim"
  [menu_group]="1;@dim"
  # the grays and states sources and previews use without a key of their own
  [dim]="@dim"
  [faint]="@faint"
  [text]="@text"
  [white]="@white"
  [label]="@label"
  [name]="@name"
  [ok]="@ok"
  [bad]="@bad"
  # previews' shared layout (lib/pv.sh): the title, and the labels before the values (empty: dim's)
  [pv_title]="1"
  [pv_label]=""
  # the shortcuts page (f1): keycaps, and the section titles for this screen, fzx, global, free keys and the keys
  # taken before fzf (tmux, i3, the terminal); help_age: how old the version at its top is
  [help_key]="1;@white;@surface"
  [help_module]="1;@accent"
  [help_fzx]="1;@pink"
  [help_global]="1;@steel"
  [help_free]="1;@green"
  [help_outside]="1;@orange"
  [help_age]="@green"
  # the debug preview (f2): section headings, row names, and values: plain, numbers and sizes, paths, a live owner,
  # failures (a dead owner, errors; the module's debug lines that report one too)
  [debug_heading]="1;@blue"
  [debug_key]="@label"
  [debug_value]="@text"
  [debug_number]="@number"
  [debug_path]="@green"
  [debug_ok]="@ok"
  [debug_bad]="@bad"
  # the prompt icon once the list is loaded, and while it loads
  [prompt_loaded]="@accent;1"
  [prompt_loading]="@faint"
  # footer messages after an action that notifies (copies): done, failed
  [notify_ok]="@teal"
  [notify_fail]="@bad"
  # the icons before preview labels (lib/icons.sh)
  [preview_icon]="@steel"
  # --loop's mark in the border title; --to's mark on the info line: its icon, then the pane (lib/output.sh)
  [title_loop]="1;@orange"
  [output_target]="1;@orange"
  [output_pane]="@dim"
)

# the second preview's share of the preview (fzf's --preview2-window syntax); it starts hidden: FZX_KEYS[preview2] shows
# and hides it
FZX_PREVIEW2_WINDOW="${FZX_PREVIEW2_WINDOW:-35%}"

# how the column a list is sorted by (ps, docker, tmux, ...) is drawn on top of its own color: decorations,
# space-separated, from
#   bold dim italic underline blink reverse overline underdouble undercurl underdotted underdashed
# The last four need a terminal that has underline styles (kitty, WezTerm, foot, ...; tmux passes them on),
# others show a plain underline; fzf drops overline. "" adds nothing. Setting FZX_COLORS[sorted] (raw SGR
# parameters) instead overrides both settings.
FZX_SORTED_STYLE="${FZX_SORTED_STYLE-underdashed}"
# the color of its underline: #rrggbb, a 256-color number, or "" for the text's own color
FZX_SORTED_UNDERLINE_COLOR="${FZX_SORTED_UNDERLINE_COLOR-#6e6e6e}"
# where the sort shows: header (a header row naming the columns, the sorted one marked; the rows plain), rows
# (the sorted column in every row, as above, and no header rows), or both. With header or both, every module
# that sorts by a column shows a header row in the modes that have a sort (switching between modes with and
# without one restarts fzf, which cannot change its header lines in place)
FZX_SORTED_SHOW="${FZX_SORTED_SHOW-header}"
# the header row: its columns' color (#rrggbb, a 256-color number, or "" for fzf's header color), the sorted
# column's decorations (names as above) and color, and its arrows ("ascending descending"; "" for none).
# FZX_COLORS[header_column] and [header_sorted] (raw SGR parameters) override them
FZX_HEADER_COLUMN_COLOR="${FZX_HEADER_COLUMN_COLOR-@header}"
FZX_SORTED_HEADER_STYLE="${FZX_SORTED_HEADER_STYLE-bold underline}"
FZX_SORTED_HEADER_COLOR="${FZX_SORTED_HEADER_COLOR-@accent}"
FZX_SORTED_ARROWS="${FZX_SORTED_ARROWS-↑ ↓}"
# set by a module that sorts without a column to mark (files, todos): 0 shows no header row
FZX_SORTED_COLUMNS=1

# fields fzf keeps on screen at the left of a row while the rest scrolls to a match (--freeze-left); 0 for none.
# A row's display is one tab-separated field, so fzx splits it where the frozen part ends and puts the rest in a
# new last field (no field a binding reads moves). Where it ends, per module or per mode:
#   gap   the first run of two or more spaces (the default)   gap2  the second such run
#   word  the first space                                     N     the first space from column N on
#   nbsp  the first no-break space (a source's own mark)      none  nowhere
FZX_FREEZE_LEFT="${FZX_FREEZE_LEFT-1}"
FZX_FREEZE_COL=gap
declare -gA FZX_FREEZE_COLS=()

# the fields that name a row's item (--id-nth: 1, "1,2"), per module or per mode: a toggle, sort, reload or action
# that loads the list again keeps the cursor on its item, unless it is on the first row. Empty: the cursor stays
# on its row. The modules that have an id set it; only a mode flagged restart can have its own
FZX_ID_NTH=""
declare -gA FZX_ID_NTHS=()

# the field a shell completion inserts for a row (`fzx rows`, `fzx preview-item`: fzf-tab), per module or per mode,
# where it is not the one enter prints (--accept-nth): docker and tmux print ids, a completion names them; none:
# the list has no word a shell takes (fzx rows refuses it)
FZX_WORD_NTH=""
declare -gA FZX_WORD_NTHS=()
# the field whose value "error" marks a row that is no completion (a failed listing); empty: none
FZX_ROWS_KIND_NTH=""
# the longest a module's source may take for `fzx rows` (seconds; 0: no limit): stopped then, with what it started,
# and the completion keeps its own rows
FZX_ROWS_TIMEOUT="${FZX_ROWS_TIMEOUT:-5}"

# the border title, the path of screens ("menu:list > glyphs:nerd"): the color of where you came from and of
# the screen you are on (#rrggbb, a 256-color number, or "" for fzf's label color). The current one is also
# bold. FZX_COLORS[title] and [title_current] (raw SGR parameters) override them
FZX_TITLE_COLOR="${FZX_TITLE_COLOR-7}"
FZX_TITLE_CURRENT_COLOR="${FZX_TITLE_CURRENT_COLOR-15}"

# the prompt: {icon} is FZX_ICON (set per module in its config.sh) in FZX_COLORS[prompt_loaded], or in
# [prompt_loading] while the list loads. A prompt that is empty or blank leaves fzf's own prompt alone,
# so with no icon nothing changes. Prompts cannot contain ")".
FZX_ICON=""
# the menu's icon per mode ([mode]=glyph), for modes that differ from FZX_ICON; their colors are
# FZX_COLORS[<module>_icon_<mode>], the module's FZX_COLORS[<module>_icon]
declare -gA FZX_ICON_MODES=()
FZX_PROMPT="{icon}  "
FZX_PROMPT_LOADING="{icon}  "

# fzf events logged (info level) with the query, cursor, counts and size, e.g. "start,load,resize" or
# "all"; focus and change start a process per keystroke or cursor move, so tracing is off by default
FZX_TRACE="${FZX_TRACE:-}"

# how the component line (modes, toggles, sort) is drawn: minimal (colored text; a toggle's state is its
# color), icon (colored text, toggles with an on/off marker), round (rounded pills), triangle (powerline
# arrows), none (no line; keys keep working). round and triangle need a Nerd Font; the sort keeps its icon
# in every style. Empty: FZX_HEADER_STYLE (its older name, where bubble was round), else minimal
FZX_COMPONENT_STYLE=""
# the icon style's toggle markers: switch (the icon set's on/off switch) or dot (● / ○)
FZX_TOGGLE_ICONS=switch
# where it goes: footer, or header (merged with a header the module sets itself)
FZX_HEADER_POSITION=footer

# how long a footer message after an action that notifies (copy, copy-line, rows flagged notify) stays
# before the component line comes back, in seconds (sleep's syntax)
FZX_NOTIFY_SECONDS=2

# the spinner on the info line while a list is read: fzf (its own), none, or the characters to show one after another
# ("|/-\\"); empty: fzf's own, and none where the list is read again every few seconds (ps:top, transcript)
FZX_SPINNER="${FZX_SPINNER:-}"

# how long fzf waits after esc for the rest of an alt key or arrow sequence, in ms (exported to fzf as ESCDELAY):
# esc acts only after it. fzf's own default is 100; over a slow link (ssh without tmux) an alt key may then
# arrive as esc and a letter. "" leaves ESCDELAY as it is
FZX_ESCDELAY="${FZX_ESCDELAY-${ESCDELAY:-25}}"

# emoji whose width fzf and the terminal count differently (a variation selector, skin tone, joiner or keycap: tmux
# with variation-selector-always-wide draws them wider or narrower than fzf plans, and the row pushes the border)
# lose those parts in the lists and previews that show other people's text (kdeconnect, browser, history): 1, or 0
# to keep them (a terminal that counts them as fzf does). Exported: sources and previews read it
export FZX_GLYPHS_PLAIN="${FZX_GLYPHS_PLAIN:-1}"

# icons and colors from prettypath in the files and dirs lists: auto (when prettypath 0.2.0 or later is
# installed; an older one is ignored), 1 or 0
FZX_PRETTY="${FZX_PRETTY:-auto}"

# tmux workspaces (~/.config/tmux/scripts/workspace, tmux 0.36.0+): the command the workspaces module lists
# and opens through, and that repos and dirs open a directory as a workspace with (their alt-O)
FZX_WORKSPACE_CMD="${FZX_WORKSPACE_CMD:-$HOME/.config/tmux/scripts/workspace}"

# icons in rows and previews (lib/icons.sh): nerd (Nerd Font glyphs), unicode (plain symbols, for terminals
# without a Nerd Font) or none
FZX_ICONS="${FZX_ICONS:-nerd}"

# passed to fzf as --color when set (e.g. "dark,hl:208,border:240"); empty keeps the user's fzf colors
FZX_FZF_COLORS=""

# history entries (fzx:history, `fzx --resume` with no session): when a session tree ends, the last screen of it that
# is not a menu is saved, with its mode, arguments, toggles, sort, query, layout, cursor and selection; 0 saves none.
# FZX_SNAPSHOT_MAX entries stay ($FZX_STATE_DIR/snapshots/); modules in FZX_SNAPSHOT_SKIP are never saved
FZX_SNAPSHOTS="${FZX_SNAPSHOTS:-1}"
FZX_SNAPSHOT_MAX="${FZX_SNAPSHOT_MAX:-200}"
FZX_SNAPSHOT_SKIP=(menu actions fzx sessions)

# 1 (a module's config, todos'): launched in tmux with no --to, --loop or --print, the list sends to the window's
# Claude Code pane as --to PANE --loop (in a popup, --to PANE alone); with several, the one in the same git project
FZX_OUTPUT_CLAUDE=0

# 1 (a module's config, todos'): --loop by default, the list staying open after enter (in a popup too; no
# Claude pane needed: enter then prints); --print alone keeps a launch a one-shot pick
FZX_OUTPUT_LOOP=0

# one query history per module ($FZX_STATE_DIR/history/<module>) instead of the user's global --history;
# 0 leaves fzf's history alone
FZX_HISTORY="${FZX_HISTORY:-1}"

# the pane a module opens beside fzx for a tool of its own (sandbox's target, tests' watch, colors' sample):
# split, or float (a floating pane over the same side, tmux next-3.9's new-pane; a split where tmux has none)
FZX_SIDE_PANE="${FZX_SIDE_PANE:-split}"

# go (enter on a screen of paths) opens files in an nvim already running: window, one in a pane of the tmux
# window fzx was started from (the one fzx runs in, by $NVIM, before any); session, anywhere in that session;
# off, never: $EDITOR always starts, as it does when there is none
FZX_GO_NVIM="${FZX_GO_NVIM:-window}"

# base fzf options for every module. --multi: actions take every marked item ({+...}), whatever the fzf defaults
# say; a module that picks one adds --no-multi after it
FZX_FZF_OPTS=(
  --ansi
  "--with-shell=bash -c"
  --multi
)
