# Settings

Generated from `config/defaults.sh` and the modules' `config.sh` by `just settings`: edit those. Override any of them
in `~/.config/fzx/config.sh`, or for one module in `~/.config/fzx/modules/<module>/config.sh`; `fzx config -m MODULE`
shows what they come to. Keys (`FZX_KEYS`), colors (`FZX_COLORS`) and what every module sets (icon, layouts, persist
policy) are in [design.md](design.md#configuration).

## All modules

- `FZX_TOGGLE_DIGIT_KEYS` = `1`: toggles also flip with alt-1 .. alt-8, numbered as the footer shows them: those the current mode has, in the order of components.tsv (alt-9 and alt-0 switch modes), and with the digits' shifted symbols alt-! .. alt-* (US layout: what a terminal can send for Ctrl+Shift+N, which fzf cannot bind itself); a key another component or FZX_KEYS entry has is skipped (alt-^, the popup toggle). 0 turns this off
- `FZX_KEY_STYLE` = `full`: how keys are shown in the help page, its grid and the menu preview: full (fzf's names: ctrl-x, alt-left), short (^X, M-left) or glyph (⌃X, ⌥←; needs a font with the symbols). Binds and FZX_KEYS keep fzf's names.
- `FZX_KEYS_OUTSIDE` = `tmux i3 alacritty`: keys taken before fzf sees them, shown in the help page (their own section and color, left out of the free keys; a key fzx binds that one of them takes is marked): tmux's root table (inside tmux), i3's default-mode bindings without super, alacritty's key bindings. "" turns it off. The config files are found as i3 and alacritty find them; FZX_KEYS_I3_CONFIG and FZX_KEYS_ALACRITTY_CONFIG name others
- `FZX_KEYS_REMAP_SHOW` = `original`: a terminal binding that types another key (ctrl-/ sending alt-/): listed by the key pressed (original) or by the key fzf gets (target)
- `FZX_RESERVED_KEYS` = `(ctrl-f ctrl-b ctrl-u ctrl-w ctrl-g alt-g ctrl-p ctrl-n alt-n alt-p up down alt-b alt-f alt-w scroll-up scroll-down "ctrl-]")`: keys modules may not take: scrolling, query editing, marking (alt-n, alt-p), the wrap toggles (ctrl-w, alt-w) and print (ctrl-]). A module binding on one of these is skipped with a warning in the log (fzx's own keys are not checked); drop a key from the list to let modules have it
- `FZX_POPUP_LAYOUTS` = `("0:center,100%" "140:center,90%,85%" "220:center,80%")`: size and position of a plain popup (fzf's --popup on tmux/Zellij) and float (a floating tmux pane, tmux new-pane) by the width of the whole tmux window (not the calling pane: they cover its splits), else the terminal: "MINCOLS:SPEC" entries, the one with the largest MINCOLS that fits applies. SPEC is fzf's --popup syntax, [center|top|bottom|left|right][,W[%]][,H[%]]. Set per module in its config.sh; --popup=OPTS / --float=OPTS and popup:OPTS / float:OPTS placements win.
- `FZX_POPUP_OPTS` = `""`: one fixed spec for every popup / float instead (set in the user's config.sh, it wins over every module's FZX_POPUP_LAYOUTS); empty uses the layouts, and center,80% when they are () or no entry fits
- `FZX_FLOAT_OPTS` = `""` (as above)
- `FZX_STDIN_DETECT` = `(git docker ps files)`: piping (cmd | fzx): the modules asked first whether they recognise the input's first lines (FZX_STDIN_DETECT_LINES of them, waited for at most FZX_STDIN_WAIT_MS), then every other module with a detect hook; the first that does runs on the lines, none: the stdin module, the lines alone. Where it opens: a placement as in FZX_PLACEMENTS (inline: in the terminal), unless --popup/--fit/--split/--float says; the environment's wins for one run (FZX_STDIN_PLACEMENT=inline cmd | fzx). FZX_STDIN_OFF=1 (in the environment) leaves stdin alone
- `FZX_STDIN_DETECT_LINES` = `20` (as above)
- `FZX_STDIN_WAIT_MS` = `1000` (as above)
- `FZX_STDIN_PLACEMENT` = `fit` (as above)
- `FZX_POPUP_FIT` = `0`: fit: a popup sized to its rows (the "fit" placement): as many rows as the list has and as wide as its widest, plus fzf's chrome (FZX_POPUP_FIT_COLS columns; FZX_PREVIEW_FIT_ROWS rows) and the preview's share when it stands beside or under the list, never smaller than FZX_POPUP_MIN (columns rows) nor larger than the window. A launch with no measurement yet opens at the plain popup's size and is resized once its source has run; the measurement is kept per module and view for the next launch. FZX_POPUP_FIT=1 (in a module's config.sh) sizes its plain popups so too, and drops fit from its placement cycle
- `FZX_POPUP_MIN` = `(60 12)` (as above)
- `FZX_POPUP_FIT_COLS` = `6` (as above)
- `FZX_POPUP_FIT_SAMPLE` = `100`: the rows measured: the first this many (more fill the window anyway), as soon as they have come, or what has come when the source pauses this long (a stream)
- `FZX_POPUP_FIT_WAIT_MS` = `500` (as above)
- `FZX_PLACEMENTS` = `(inline "split:down,40%" popup fit float)`: what the placement key (ctrl-^, FZX_KEYS[popout]) cycles through; entries that cannot run here are skipped (popup needs tmux or Zellij, split needs tmux, float needs a tmux with new-pane). With FZF_TMUX set (fzf's shell integration setting), FZF_TMUX_OPTS (fzf-tmux syntax) picks where fzx starts: -p[W[,H]] a popup, -d/-u/-l/-r [SIZE] a split, anything else a popup; --popup/--split/--float win:   inline              in the calling terminal   popup[:OPTS]        an fzf popup (--popup syntax; plain "popup" uses FZX_POPUP_LAYOUTS)   fit                 an fzf popup sized to its rows (FZX_POPUP_MIN and the window bound it)   split:DIR[,SIZE]    a tmux split pane: DIR up, down, left or right; SIZE lines, columns or a percentage   float[:OPTS]        a floating tmux pane (plain "float" uses FZX_POPUP_LAYOUTS)
- `FZX_PREVIEW_TEXT` = `""`: files in previews (`fzx preview` too): the command for text and code ("" draws with bat or nvcat); commands by type or name, "KEY=COMMAND;KEY=COMMAND", a KEY being a type (markdown, mp3, audio, video, image, pdf, archive, compressed, json, sqlite, cert, document, binary, text) or a glob (*.log); a path is appended, or replaces {}
- `FZX_PREVIEW_VIEWERS` = `""` (as above)
- `FZX_PREVIEW_IMAGE_FORMAT` = `symbols`: chafa's --format, bat's --style ("": its own config)
- `FZX_PREVIEW_BAT_STYLE` = `""` (as above)
- `FZX_PREVIEW_NVCAT_MAX_LINES` = `300`: the source lines nvcat draws of a file (0: bat draws them all), and whether its output is kept
- `FZX_PREVIEW_NVCAT_CACHE` = `1` (as above)
- `FZX_PREVIEW_DEBUG` = `0`: a first line saying how the file was recognised and drawn, and how long it took
- `FZX_RESIZE_SETTLE_MS` = `300`: a popup follows its window's size once that stays the same for this many milliseconds
- `FZX_PREVIEW_LAYOUTS` = `("0:down,50%,border-top" "120:")`: the preview window by terminal width: "MINCOLS:SPEC" entries, the one with the largest MINCOLS that fits applies (on start and on every resize, through change-preview-window). SPEC is in --preview-window syntax on top of the module's own --preview-window; empty means the module's own, "hidden" hides it. A preview hidden by hand stays hidden across breakpoints. Set per module in its config.sh; () turns it off. "~" at the end of an up or down SPEC ("0:down,50%,border-top~") lets the preview take the rows a short list leaves empty, its own size being the least; the list's height comes from FZX_PREVIEW_FIT_ROWS, the rows of the window that are neither list nor preview (borders, prompt, header, footer).
- `FZX_PREVIEW_FIT_ROWS` = `8` (as above)
- `FZX_PERSIST` = `session`: what happens to loaded data (set per module in its config.sh; users can override per module):   none         no cache: every load runs the source   session      cache for the life of the session tree, deleted when fzx exits   cache:<ttl>  also keep it across runs for the same module, args and directory; ttl as 90, 90s, 5m, 2h, 1d
- `FZX_CACHE_MAX_AGE_DAYS` = `7`: persistent cache entries older than this many days are removed by `fzx gc`
- `FZX_LOG_MAX_KB` = `1024`: once the log ($FZX_STATE_DIR/fzx.log) passes this many KiB, its end is kept as fzx.log.1 (replacing the previous one) and it starts again empty: checked at launch, by `fzx gc`, and every FZX_LOG_CHECK seconds while fzx runs (0: not then)
- `FZX_LOG_CHECK` = `15` (as above)
- `FZX_LOG_ARGS` = `1`: whether the log names what a callback was given (ids, and for some actions whole rows); a module with private rows sets 0 in its config.sh
- `FZX_LOG_STDERR_KB` = `64`: how much of one callback's error output goes into the log, in KB; past it only how many lines were left out
- `FZX_SUMMARY_TTL` = `300`: menu entry summaries are cached per directory for this many seconds, and each may run this long
- `FZX_SUMMARY_TIMEOUT` = `3` (as above)
- `FZX_SUMMARY_JOBS` = `""`: how many menu summaries run at once; the rest wait their turn (their timeout starts when they run). Empty: one per CPU core (nproc)
- `FZX_REPOS_LINKS_DIR` = `""; [[ -d "$HOME/git" ]] && FZX_REPOS_LINKS_DIR="$HOME/git"`: a directory of links named after each ghq repository (~/git/fzx -> ~/ghq/github.com/njhoffman/fzx), kept by the repos module's links action, the shell's `repos` and every clone fzx makes; empty: none. The default is ~/git when that directory exists
- `FZX_APPLICABLE_TIMEOUT` = `2`: a module whose menu entries (its manifest and applicable checks) take longer than this many seconds is left out of that menu listing, so one slow check cannot hold up the menu
- `FZX_STATS` = `1`: usage statistics in $FZX_STATE_DIR/stats.tsv (see `fzx stats`); 0 turns recording off
- `FZX_STATS_MAX_AGE_DAYS` = `90`: once the stats file passes 1 MiB, `fzx gc` drops rows older than this many days
- `FZX_STATS_SLOW_MS` = `1000`: fzx stats: a source load of this many ms or more counts as slow
- `FZX_STATS_PREVIEW_SLOW_MS` = `300`: a preview of this many ms or more counts as slow (previews run on every cursor move); every slow preview is recorded, and one in FZX_STATS_PREVIEW_SAMPLE of the others (0: none of them), for the times (fzx:times)
- `FZX_STATS_PREVIEW_SAMPLE` = `5` (as above)
- `FZX_BENCH_NAMED_ONLY` = `(aws github youtube torrents kdeconnect bluetooth pass gpg firewall sandbox tests menu actions fzx sessions stdin fzftab)`: fzx bench: what a bare run leaves out (they are timed only when named): the network, a password prompt or a privileged command, side effects, fzx's own screens; and the seconds one run may take
- `FZX_BENCH_TIMEOUT` = `20` (as above)
- `FZX_PALETTE_BASE` = `( ... [red]="38;5;203" [brown]="38;5;173" [orange]="38;5;214" [yellow]="38;5;221" [gold]="38;5;180" [green]="38;5;114" [teal]="38;5;80" [cyan]="38;5;81" [mist]="38;5;152" [sky]="38;5;117" [blue]="38;5;75" [indigo]="38;5;111" [steel]="38;5;110" [purple]="38;5;141" [pink]="38;5;176" [white]="38;5;255" [text]="38;5;252" [dim]="38;5;244" [faint]="38;5;240" [surface]="48;5;236" [accent]="38;5;45" [header]="38;2;0;126;149" [ok]=@green [bad]=@red [warn]=@orange [busy]=@yellow [name]="@indigo" [label]=@steel [number]=@gold )`: The palette: the colors by name, which FZX_COLORS takes its defaults from, here and in every module. First the hues and grays, then the roles, which name one of them (@NAME). A color is 0-255, #rrggbb, @NAME, or SGR parameters that may hold @NAME ("1;@indigo": bold). To change one everywhere, use fzx -m colors:fzf (its first rows), or set it in FZX_PALETTE in ~/.config/fzx/config.sh:   FZX_PALETTE[green]=#a6e3a1   FZX_PALETTE[ok]=@teal
- `FZX_THEME` = `""`: where the hues and grays come from: empty (the ones above), terminal (the terminal's own 16 colors) or a base16 scheme (fzx -m colors:presets lists them: nord, gruvbox-dark-hard). FZX_PALETTE wins over it
- `FZX_PREVIEW2_WINDOW` = `35%`: the second preview's share of the preview (fzf's --preview2-window syntax); it starts hidden: FZX_KEYS[preview2] shows and hides it
- `FZX_SORTED_STYLE` = `underdashed`: how the column a list is sorted by (ps, docker, tmux, ...) is drawn on top of its own color: decorations, space-separated, from   bold dim italic underline blink reverse overline underdouble undercurl underdotted underdashed The last four need a terminal that has underline styles (kitty, WezTerm, foot, ...; tmux passes them on), others show a plain underline; fzf drops overline. "" adds nothing. Setting FZX_COLORS[sorted] (raw SGR parameters) instead overrides both settings.
- `FZX_SORTED_UNDERLINE_COLOR` = `#6e6e6e`: the color of its underline: #rrggbb, a 256-color number, or "" for the text's own color
- `FZX_SORTED_SHOW` = `header`: where the sort shows: header (a header row naming the columns, the sorted one marked; the rows plain), rows (the sorted column in every row, as above, and no header rows), or both. With header or both, every module that sorts by a column shows a header row in the modes that have a sort (switching between modes with and without one restarts fzf, which cannot change its header lines in place)
- `FZX_HEADER_COLUMN_COLOR` = `@header`: the header row: its columns' color (#rrggbb, a 256-color number, or "" for fzf's header color), the sorted column's decorations (names as above) and color, and its arrows ("ascending descending"; "" for none). FZX_COLORS[header_column] and [header_sorted] (raw SGR parameters) override them
- `FZX_SORTED_HEADER_STYLE` = `bold underline` (as above)
- `FZX_SORTED_HEADER_COLOR` = `@accent` (as above)
- `FZX_SORTED_ARROWS` = `↑ ↓` (as above)
- `FZX_SORTED_COLUMNS` = `1`: set by a module that sorts without a column to mark (files, todos): 0 shows no header row
- `FZX_FREEZE_LEFT` = `1`: fields fzf keeps on screen at the left of a row while the rest scrolls to a match (--freeze-left); 0 for none. A row's display is one tab-separated field, so fzx splits it where the frozen part ends and puts the rest in a new last field (no field a binding reads moves). Where it ends, per module or per mode:   gap   the first run of two or more spaces (the default)   gap2  the second such run   word  the first space                                     N     the first space from column N on   nbsp  the first no-break space (a source's own mark)      none  nowhere
- `FZX_FREEZE_COL` = `gap` (as above)
- `FZX_FREEZE_COLS` = `()` (as above)
- `FZX_ID_NTH` = `""`: the fields that name a row's item (--id-nth: 1, "1,2"), per module or per mode: a toggle, sort, reload or action that loads the list again keeps the cursor on its item, unless it is on the first row. Empty: the cursor stays on its row. The modules that have an id set it; only a mode flagged restart can have its own
- `FZX_ID_NTHS` = `()` (as above)
- `FZX_WORD_NTH` = `""`: the field a shell completion inserts for a row (`fzx rows`, `fzx preview-item`: fzf-tab), per module or per mode, where it is not the one enter prints (--accept-nth): docker and tmux print ids, a completion names them; none: the list has no word a shell takes (fzx rows refuses it)
- `FZX_WORD_NTHS` = `()` (as above)
- `FZX_ROWS_KIND_NTH` = `""`: the field whose value "error" marks a row that is no completion (a failed listing); empty: none
- `FZX_ROWS_TIMEOUT` = `5`: the longest a module's source may take for `fzx rows` (seconds; 0: no limit): stopped then, with what it started, and the completion keeps its own rows
- `FZX_TITLE_COLOR` = `7`: the border title, the path of screens ("menu:list > glyphs:nerd"): the color of where you came from and of the screen you are on (#rrggbb, a 256-color number, or "" for fzf's label color). The current one is also bold. FZX_COLORS[title] and [title_current] (raw SGR parameters) override them
- `FZX_TITLE_CURRENT_COLOR` = `15` (as above)
- `FZX_ICON` = `""`: the prompt: {icon} is FZX_ICON (set per module in its config.sh) in FZX_COLORS[prompt_loaded], or in [prompt_loading] while the list loads. A prompt that is empty or blank leaves fzf's own prompt alone, so with no icon nothing changes. Prompts cannot contain ")".
- `FZX_ICON_MODES` = `()`: the menu's icon per mode ([mode]=glyph), for modes that differ from FZX_ICON; their colors are FZX_COLORS[<module>_icon_<mode>], the module's FZX_COLORS[<module>_icon]
- `FZX_PROMPT` = `"{icon} "` (as above)
- `FZX_PROMPT_LOADING` = `"{icon} "` (as above)
- `FZX_TRACE` = `""`: fzf events logged (info level) with the query, cursor, counts and size, e.g. "start,load,resize" or "all"; focus and change start a process per keystroke or cursor move, so tracing is off by default
- `FZX_COMPONENT_STYLE` = `""`: how the component line (modes, toggles, sort) is drawn: minimal (colored text; a toggle's state is its color), icon (colored text, toggles with an on/off marker), round (rounded pills), triangle (powerline arrows), none (no line; keys keep working). round and triangle need a Nerd Font; the sort keeps its icon in every style. Empty: FZX_HEADER_STYLE (its older name, where bubble was round), else minimal
- `FZX_TOGGLE_ICONS` = `switch`: the icon style's toggle markers: switch (the icon set's on/off switch) or dot (● / ○)
- `FZX_HEADER_POSITION` = `footer`: where it goes: footer, or header (merged with a header the module sets itself)
- `FZX_NOTIFY_SECONDS` = `2`: how long a footer message after an action that notifies (copy, copy-line, rows flagged notify) stays before the component line comes back, in seconds (sleep's syntax)
- `FZX_SPINNER` = `""`: the spinner on the info line while a list is read: fzf (its own), none, or the characters to show one after another ("|/-\\"); empty: fzf's own, and none where the list is read again every few seconds (ps:top, transcript)
- `FZX_ESCDELAY` = `${ESCDELAY:-25}`: how long fzf waits after esc for the rest of an alt key or arrow sequence, in ms (exported to fzf as ESCDELAY): esc acts only after it. fzf's own default is 100; over a slow link (ssh without tmux) an alt key may then arrive as esc and a letter. "" leaves ESCDELAY as it is
- `FZX_GLYPHS_PLAIN` = `1`: emoji whose width fzf and the terminal count differently (a variation selector, skin tone, joiner or keycap: tmux with variation-selector-always-wide draws them wider or narrower than fzf plans, and the row pushes the border) lose those parts in the lists and previews that show other people's text (kdeconnect, browser, history): 1, or 0 to keep them (a terminal that counts them as fzf does). Exported: sources and previews read it
- `FZX_PRETTY` = `auto`: icons and colors from prettypath in the files and dirs lists: auto (when prettypath 0.2.0 or later is installed; an older one is ignored), 1 or 0
- `FZX_WORKSPACE_CMD` = `$HOME/.config/tmux/scripts/workspace`: tmux workspaces (~/.config/tmux/scripts/workspace, tmux 0.36.0+): the command the workspaces module lists and opens through, and that repos and dirs open a directory as a workspace with (their alt-O)
- `FZX_ICONS` = `nerd`: icons in rows and previews (lib/icons.sh): nerd (Nerd Font glyphs), unicode (plain symbols, for terminals without a Nerd Font) or none
- `FZX_FZF_COLORS` = `""`: passed to fzf as --color when set (e.g. "dark,hl:208,border:240"); empty keeps the user's fzf colors
- `FZX_SNAPSHOTS` = `1`: history entries (fzx:history, `fzx --resume` with no session): when a session tree ends, the last screen of it that is not a menu is saved, with its mode, arguments, toggles, sort, query, layout, cursor and selection; 0 saves none. FZX_SNAPSHOT_MAX entries stay ($FZX_STATE_DIR/snapshots/); modules in FZX_SNAPSHOT_SKIP are never saved
- `FZX_SNAPSHOT_MAX` = `200` (as above)
- `FZX_SNAPSHOT_SKIP` = `(menu actions fzx sessions)` (as above)
- `FZX_OUTPUT_CLAUDE` = `0`: 1 (a module's config, todos'): launched in tmux with no --to, --loop or --print, the list sends to the window's Claude Code pane as --to PANE --loop (in a popup, --to PANE alone); with several, the one in the same git project
- `FZX_OUTPUT_LOOP` = `0`: 1 (a module's config, todos'): --loop by default, the list staying open after enter (in a popup too; no Claude pane needed: enter then prints); --print alone keeps a launch a one-shot pick
- `FZX_HISTORY` = `1`: one query history per module ($FZX_STATE_DIR/history/<module>) instead of the user's global --history; 0 leaves fzf's history alone
- `FZX_SIDE_PANE` = `split`: the pane a module opens beside fzx for a tool of its own (sandbox's target, tests' watch, colors' sample): split, or float (a floating pane over the same side, tmux next-3.9's new-pane; a split where tmux has none)
- `FZX_GO_NVIM` = `window`: go (enter on a screen of paths) opens files in an nvim already running: window, one in a pane of the tmux window fzx was started from (the one fzx runs in, by $NVIM, before any); session, anywhere in that session; off, never: $EDITOR always starts, as it does when there is none
- `FZX_FZF_OPTS` = `( ... --ansi "--with-shell=bash -c" --multi )`: base fzf options for every module. --multi: actions take every marked item ({+...}), whatever the fzf defaults say; a module that picks one adds --no-multi after it

## actions

- `FZX_POPUP_FIT` = `1`: a plain popup is sized to the rows (lib/fit.sh)

## applications

- `FZX_APPLICATIONS_DIRS` = `()`: where desktop entries are read, highest precedence first (an entry hides those with its ID in later directories); empty: $XDG_DATA_HOME and $XDG_DATA_DIRS, each with /applications
- `FZX_APPLICATIONS_ICON_THEME` = `""`: the icon theme the preview looks icons up in (then the theme it inherits, then hicolor and pixmaps); empty: gtk-icon-theme-name from ~/.config/gtk-3.0/settings.ini, else gsettings' icon-theme
- `FZX_APPLICATIONS_ICON_ROWS` = `8`: rows the icon takes at the top of the preview (0: no icon; it needs chafa)

## audio

- `FZX_AUDIO_STEP` = `5`: volume steps (percent) and the most alt-up goes to
- `FZX_AUDIO_MAX` = `100` (as above)

## audit

- `FZX_AUDIT_COMMANDS` = `(system environment packages repos files backups containers configs scripts ai history)`: the scans whose findings are listed, in this order, and the least severe one shown (critical, error, warning, notice, info)
- `FZX_AUDIT_SEVERITY` = `info` (as above)
- `FZX_AUDIT_RUNS` = `200`: how many saved runs and fixes are listed (0: all)
- `FZX_AUDIT_FIXES` = `500` (as above)

## aws

- `FZX_AWS_TIMEOUT` = `10`: seconds for the CLI to connect and to read an answer, and how many times it tries
- `FZX_AWS_ATTEMPTS` = `2` (as above)
- `FZX_AWS_VAULT` = `auto`: aws-vault's profiles in the profiles mode, when it is installed: auto or off
- `FZX_AWS_JOBS` = `8`: describe-cluster requests at a time, for the EKS list
- `FZX_AWS_PREVIEW_TTL` = `60`: seconds a preview's request (log events, ECS services, EKS node groups) is kept in the session; 0: not kept
- `FZX_AWS_LOG_LINES` = `40`: events of the latest stream in a log group's preview
- `FZX_AWS_TAIL_SINCE` = `1h`: how far back following a log group starts

## bluetooth

- `FZX_BLUETOOTH_SCAN_RUN` = `60`: the scan toggle runs one `bluetoothctl scan on` this many seconds, then starts the next (a scanner killed hard leaves discovery on this long at most)
- `FZX_BLUETOOTH_BATTERY_LOW` = `20`: a battery at or below this percent is drawn in bluetooth_off (preview)

## browser

- `FZX_BROWSER_FIREFOX_DIR` = `""`: Firefox: the directories with a profiles.ini (the usual one, the XDG one, the snap's and the flatpak's; those that do not exist are skipped), or the only one in FZX_BROWSER_FIREFOX_DIR; and the command that opens a URL (with --profile DIR). Empty picks one per profile: Developer Edition's (firefox-devedition, /usr/lib/firefox-devedition/firefox) for the profiles it names dev-edition-*, flatpak run for the flatpak's, else firefox
- `FZX_BROWSER_FIREFOX_CMD` = `""` (as above)
- `FZX_BROWSER_HISTORY_MAX` = `5000`: history entries read per profile, the most recent first

## capture

- `FZX_CAPTURE_LINES` = `""`: how many lines of scrollback above the screen to read; "" reads all of it (the pane's history-limit)
- `FZX_CAPTURE_PROMPT` = `"^(.*─)?(❯|λ) +|^[^ ]+@[^ ]+[^\$#%]*[\$#%] +|^(bash|sh|zsh)-[0-9.]+[\$#%] +|^[\$%] +"`: the commands mode: what comes before a command on its line, as an extended regex (tmux does not say where a prompt ends). A right-hand prompt, three blanks or more after the command, is left out
- `FZX_CAPTURE_FINGERS_CMD` = `""`: the fingers mode: the tmux-fingers to ask (empty: the one this tmux runs), and the height of its split
- `FZX_CAPTURE_SPLIT_SIZE` = `40%` (as above)
- `FZX_WORD_NTH` = `none`: fzx rows (a shell completion list, lib/rows.sh): pane text by line, no word a shell takes

## claude

- `FZX_CLAUDE_CMD` = `claude`: the command the claude and resume actions run (resume adds --continue)
- `FZX_CLAUDE_WORKSPACE` = `"${XDG_CONFIG_HOME:-$HOME/.config}/tmux/scripts/workspace"`: in tmux, the actions go through this `workspace claude` (tmux config 0.40.0+): the Claude already running in the project, else a new one in its main-<name> session. It always runs plain claude, so with another FZX_CLAUDE_CMD set this to "" (a new tmux window per project, running FZX_CLAUDE_CMD)
- `FZX_CLAUDE_TTL` = `120`: the background scan (claude-projects --tsv, a few seconds): at most once per FZX_CLAUDE_TTL seconds
- `FZX_CLAUDE_ACTIVE_DAYS` = `7`: the active mode: projects with a session in this many days (or uncommitted or unpushed work)

## clipboard

- `FZX_SNIPPETS_HISTORY_MAX` = `200`: the paste history (lib/snippets.sh): how many pastes it keeps; FZX_SNIPPETS_HISTORY=0 records none (set both in ~/.config/fzx/config.sh: the capture and tmux modules record too)

## colors

- `FZX_COLORS_CUSTOM_FILE` = `${FZX_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/fzx}/colors.tsv`: your own colors (first in 256, where you add them; also offered in pick): "#rrggbb<TAB>name" per line
- `FZX_COLORS_TERM_ASK` = `1`: term mode: ask the terminal for its colors as the list opens (0: only what its config file says)
- `FZX_COLORS_TERM_CONFIG` = `""`: term mode: the terminal and its config file as NAME:FILE (alacritty or kitty); empty: the terminal on screen and the file it runs with
- `FZX_COLORS_CLAUDE_THEME` = `""`: claude mode: the theme to show, as Claude Code's settings name it (dark, custom:SLUG); empty: the one in use here

## cron

- `FZX_CRON_SYSTEM_FILES` = `/etc/crontab /etc/cron.d`: where the system's entries are: files and directories of crontabs with a user field, anacron's table and its timestamps, and the run-parts directories
- `FZX_CRON_ANACRONTAB` = `/etc/anacrontab` (as above)
- `FZX_CRON_ANACRON_SPOOL` = `/var/spool/anacron` (as above)
- `FZX_CRON_SPOOL_DIR` = `""`: every user's crontab, read with a cached sudo (all and system modes; yours is read through crontab -l): empty is Debian's /var/spool/cron/crontabs where it exists, else cronie's /var/spool/cron
- `FZX_CRON_HONORS_TZ` = `""`: whether cron takes CRON_TZ= lines (next runs then follow the zone): 1, 0, or empty for "when cronie's crond is installed" (Debian's cron ignores CRON_TZ)
- `FZX_CRON_SCRIPT_DIRS` = `/etc/cron.hourly /etc/cron.daily /etc/cron.weekly /etc/cron.monthly /etc/cron.yearly` (as above)
- `FZX_CRON_PREVIEW_RUNS` = `5`: how many next runs the preview lists
- `FZX_WORD_NTH` = `none`: fzx rows (a shell completion list, lib/rows.sh): entries are schedules and commands, no word a shell takes

## dirs

- `FZX_DIRS_BOOKMARKS` = `()`: named directories for the bookmarks mode (name -> path), besides the ones alt-m keeps in $FZX_STATE_DIR/dirs/bookmarks, where a name both have takes that path
- `FZX_DIRS_ALL_DEPTH` = `6`: the all mode, every directory under ~ (what g falls back to): how deep fd goes and what it skips. Unlimited, ~ can hold hundreds of thousands of directories and take most of a minute to walk.
- `FZX_DIRS_ALL_EXCLUDES` = `(.git node_modules .cache .npm .cargo/registry .rustup go/pkg .local/share/Trash snap)` (as above)
- `FZX_DIRS_ALL_TTL` = `60`: opening shows the list kept from last time at once and walks again behind it, unless that list is this young

## displays

- `FZX_DISPLAYS_PREVIEW_MODES` = `12`: how many of an output's modes its preview lists (enter lists them all)
- `FZX_DISPLAYS_DISPLAYD` = `displayd`: displayd (~/git/displayd), for the profiles mode, monitor names and the header; empty or missing: xrandr alone

## docker

- `FZX_DOCKER_LOG_LINES` = `40`: log lines shown in the container preview and before following
- `FZX_DOCKER_SHELLS` = `(zsh bash ash sh)`: shells tried by exec, in order
- `FZX_WORD_NTHS[containers]` = `3`: a shell completion inserts names (fzx rows): a container's, an image's REPOSITORY:TAG, a network's; a volume and a compose project are named by their id already
- `FZX_WORD_NTHS[images]` = `3` (as above)
- `FZX_WORD_NTHS[networks]` = `3` (as above)

## files

- `FZX_FILES_EXCLUDES` = `(.git .ruff_cache .mypy_cache .pytest_cache __pycache__ .hypothesis .tox)`: never listed or searched, whatever the toggles: tool caches that ignore their own contents (their own .gitignore holds "*") but would still show up as directories
- `FZX_FILES_IMAGE_FORMAT` = `symbols`: image previews through chafa: symbols works everywhere (tmux popups included); sixels or kitty draw real pixels where the terminal (and tmux's allow-passthrough) supports them
- `FZX_FILES_HISTORY_MAX` = `50`: the second preview (the path's git log): how many commits at most
- `FZX_FILES_LOCATE_LIMIT` = `2000`: locate mode: the most paths it lists, and the database whose age the header shows (empty: plocate's, else mlocate's)
- `FZX_FILES_LOCATE_DB` = `""` (as above)
- `FZX_FILES_REPLACE_KEEP` = `20`: replace: how many replacements keep their backups (under $FZX_STATE_DIR/files/replace; undo puts the newest back)
- `FZX_FILES_REPLACE_CONTEXT` = `3`: replace mode's preview: lines shown on each side of a match

## firewall

- `FZX_FIREWALL_CONF` = `/etc/ufw/ufw.conf`: ufw's files read without root: its config (on or off) and the application profiles
- `FZX_FIREWALL_APPS_DIR` = `/etc/ufw/applications.d` (as above)
- `FZX_FIREWALL_RULE_HISTORY` = `100`: typed rules kept for the add and insert prompts (up and down), in $FZX_STATE_DIR/firewall/rule_history

## fonts

- `FZX_FONTS_SAMPLE` = `The quick brown fox jumps\nover the lazy dog 0123456789\n{\}[]()<>=+-*/ !?&@#\$%`: the sample the preview draws in the font (rendered by ImageMagick, drawn by chafa, cached per font file): its text (lines split on \n), colors (#rrggbb or a name; background "none" is transparent), size in points, and the rows it takes at most (0: no sample)
- `FZX_FONTS_SAMPLE_FG` = `#d0d0d0` (as above)
- `FZX_FONTS_SAMPLE_BG` = `none` (as above)
- `FZX_FONTS_SAMPLE_POINTS` = `48` (as above)
- `FZX_FONTS_SAMPLE_ROWS` = `10` (as above)

## fzftab

- `FZX_FZFTAB_COLORS_FILE` = `${SHELL_ROOT:-$HOME/.shell}/zsh/plugin-configs/fzf-tab-colors.tsv`: fzf-tab's group colors (map and cycle rows), which ~/.shell's fzf-tab.zsh reads
- `FZX_FZFTAB_SPEC` = `""`: fzf-tab's zstyle spec (zstyles.tsv), the settings mode's catalog; empty: looked for in $FZF_TAB_HOME, zinit's plugin directory (njhoffman---fzf-tab) and ~/ghq/github.com/njhoffman/fzf-tab, in data/ then lib/, the first found
- `FZX_FZFTAB_SOURCES_FILE` = `${SHELL_ROOT:-$HOME/.shell}/zsh/plugin-configs/fzf-tab-sources.tsv`: command lines whose lists and previews an fzx module draws (the sources mode, read only)
- `FZX_FZFTAB_GROUP_LOG` = `${XDG_STATE_HOME:-$HOME/.local/state}/fzf-tab/groups.tsv`: the group names fzf-tab has met, NAME<TAB>COMMAND<TAB>DATE (fzf-tab's group-log zstyle)
- `FZX_FZFTAB_PREVIEW_CMD` = `fzf-tab-preview`: a command printing PATTERN<TAB>WHAT for the group names it treats in a way of its own (--groups is passed); "" for none
- `FZX_FZFTAB_ORDER` = `*command*|(*option*|*switch*|*flag*)|*|(*file*|*director*|*path*)|*example*`: fzf-tab's group-order (zsh globs): the first pattern's groups come first, the second's next, the last's last; "*" stands for the rest
- `FZX_FZFTAB_DESCRIPTION_STYLE` = `#5f87af italic`: a row's " -- description" in the preview's sample list, as fzf-tab's description-style
- `FZX_WORD_NTH` = `none`: fzx rows (a shell completion list, lib/rows.sh): fzf-tab's own sources and seen names, no word a shell takes

## git

- `FZX_GIT_TEMPLATES_TTL` = `7d`: how long the .gitignore templates (gh api /gitignore/templates) are kept
- `FZX_GIT_DOTBARE_DIR` = `${DOTBARE_DIR:-$HOME/.cfg}`: the dotbare repository `--dotfiles` opens (a bare git directory and its work tree; dotbare's own variables first, as the todos module reads them); the menu lists it wherever the directory exists
- `FZX_GIT_DOTBARE_TREE` = `${DOTBARE_TREE:-$HOME}` (as above)
- `FZX_GIT_EMOJI` = `1`: gitmoji's :name: notation in subjects (log, reflog, stash, branches, tags) drawn as emoji when emojify is installed; 0 leaves the text
- `FZX_GIT_LOG_LIMIT` = `1000`: commits listed in log mode
- `FZX_GIT_HISTORY_MAX` = `50`: the second preview (a file's history): how many commits at most
- `FZX_GIT_DIFF_FILTER` = `auto`: diffs in the preview are piped through this command: "auto" is delta when it is installed (at the preview's width), "" none, anything else a command line, e.g. "diff-so-fancy"
- `FZX_GIT_DESTRUCTIVE` = `0`: the destructive verbs (drop, fixup, squash, reword, rebase; components.tsv) are bound only when 1, and ask first even then; amend of a pushed commit is allowed too. Exported: the components table is a script
- `FZX_GIT_COLOR_CONFIG` = `("color.decorate.tag=bold 117" "color.diff.commit=252")`: git color settings applied to every git call here (`-c KEY=VALUE`), over the user's: git's defaults draw tags, commit hashes and the decoration parentheses in yellow; cool colors instead

## github

- `FZX_GITHUB_LIMIT` = `100`: results per search (gh search --limit, at most 100 for code)
- `FZX_GITHUB_CACHE_TTL` = `1h`: a search, your repositories and your stars are served from $FZX_CACHE_DIR/github for this long (90, 90s, 5m, 2h, 1d; ctrl-r does not refresh them: star/unstar does, or `fzx gc`); file contents and trees are cached by their sha and never expire
- `FZX_GITHUB_ISSUES_TTL` = `2m`: issue, pull request, notification and workflow run lists (and a repository's hub) (they change more often) are kept this long; an action on one drops them
- `FZX_GITHUB_LIMITS_TTL` = `20s`: the searches left that the search and error previews show are asked again after this long
- `FZX_GITHUB_HUNK_LINES` = `4`: a pull request's review threads in its preview: how many lines of the diff above each thread's comments
- `FZX_GITHUB_HISTORY_MAX` = `200`: recent searches per mode, kept in $FZX_STATE_DIR/github/history-<mode>
- `FZX_GITHUB_CLONE_SSH` = `mine`: clones (alt-c, `clone`, `repos --clone-missing`) over ssh: mine (your own repositories, which you push to), always or never
- `FZX_GITHUB_FETCH_DIR` = `""`: where fetch (alt-d) writes; empty: the directory fzx was started in
- `FZX_GITHUB_PREVIEW_MAX` = `1000000`: files larger than this (bytes) are not previewed
- `FZX_ROWS_KIND_NTH` = `2`: fzx rows (lib/rows.sh): rows whose second field is "error" (a failed listing or search) are not completions

## glyphs

- `FZX_GLYPHS_UNICODE_DIR` = `/usr/share/unicode`: where the Unicode data is (UnicodeData.txt, Blocks.txt, emoji/emoji-test.txt; the unicode-data package)
- `FZX_GLYPHS_NERD_URL` = `https://raw.githubusercontent.com/ryanoasis/nerd-fonts/master/glyphnames.json`: what the update action downloads (into $FZX_STATE_DIR/glyphs, used instead of the module's own copy)
- `FZX_GLYPHS_GITMOJI_URL` = `https://raw.githubusercontent.com/carloscuesta/gitmoji/master/packages/gitmojis/src/gitmojis.json` (as above)
- `FZX_GLYPHS_PALETTE_CMD` = `(colors.print -g)`: what the palette action runs, with the marked glyphs as its last argument

## history

- `FZX_HISTDB_FILE` = `${HISTDB_FILE:-$HOME/.histdb/zsh-history.db}`: zsh-histdb's database
- `FZX_HISTORY_MULTILINE` = `1`: a command over several lines as an item over several lines (1), or joined by ↵ on one (0); at most FZX_HISTORY_MAX_LINES of its lines, then "… +N lines" (the preview always has all of it)
- `FZX_HISTORY_MAX_LINES` = `4` (as above)
- `FZX_HISTORY_INTERRUPTED` = `130 141`: exit statuses that mean the run was interrupted, not that it failed: 130 is ctrl-c (and esc in fzf), 141 a closed pipe (cmd | head). Interrupted runs are not red, the failed toggle leaves them out, the succeeded toggle keeps them, and the preview's success rate does not count them.

## kdeconnect

- `FZX_KDECONNECT_BATTERY_LOW` = `20`: a battery at or below this percent is drawn in kdeconnect_low
- `FZX_KDECONNECT_TIMEOUT` = `15`: seconds to wait for kdeconnect-cli, whose requests go to the device
- `FZX_KDECONNECT_SMS_MESSAGES` = `30`: messages shown in a conversation's preview, newest first
- `FZX_KDECONNECT_SMS_WAIT` = `8`: seconds to wait for the phone: a conversation's messages, or the first sync of the list
- `FZX_KDECONNECT_SMS_IDLE` = `1`: once messages arrive, the seconds without another that end the wait (phones that never say they are done)
- `FZX_KDECONNECT_CHAT_MESSAGES` = `50`: the chat screen (enter on a conversation): messages it shows, newest next to the prompt; 1 reloads it when a message comes in or goes out (a D-Bus watcher, stopped when you leave), 0 only on ctrl-r and after sending
- `FZX_KDECONNECT_CHAT_LIVE` = `1` (as above)

## keybindings

- `FZX_KEYBINDINGS_ZSH_TTL` = `86400`: the zsh dump (shell/fzx.zsh refreshes it whenever an fzx widget runs) is used while younger than this many seconds; older or missing, an interactive `zsh -ic` dumps them (about a second)
- `FZX_KEYBINDINGS_ZSH_SKIP` = `(self-insert self-insert-unmeta undefined-key digit-argument)`: widgets bound to these are not listed

## logs

- `FZX_LOGS_FILES` = `( ... [auth]=/var/log/auth.log [dmesg]=/var/log/dmesg [kern]=/var/log/kern.log [syslog]=/var/log/syslog [mpd]="$HOME/.mpd/mpd.log" )`: named log files; missing or unreadable ones are skipped
- `FZX_LOGS_GLOBS` = `( ... "$HOME/.local/state/nvim/*.log" "$HOME/.local/share/nvim/*.log" "$HOME/.cache/nvim/*.log" "/tmp/*.log" )`: globs whose matches are listed by file name
- `FZX_LOGS_AGE_DOT` = `"●"`: a dot before each file, in its age's color (green under a minute, darker under an hour and a day, grey older); "" leaves it out
- `FZX_LOGS_LINES` = `200`: lines shown in the preview and before following
- `FZX_LOGS_PREVIEW_FOLLOW` = `1`: the preview follows the log while the row has focus (0: a snapshot)
- `FZX_LOGS_FOLLOW_CHECK` = `2`: how often (seconds) a followed preview asks fzf's socket whether its row still has focus, so a follow left behind (the pane or popup closed under fzf, become()) stops instead of running on
- `FZX_LOGS_COLORIZER` = `(builtin)`: files and container logs pass through this, line by line; () shows them plain (files: bat's log highlighting). builtin: modules/logs/colorize.awk, in the colors below (about 60 ms for 200 lines, a line costing its length: 200 JSON lines of 4.7 KB in 0.15s); or (ccze -A) (more formats, about half a second for 200 lines), or grcat with one of grc's configs: (grcat conf.log)
- `FZX_LOGS_STATUS_LINES` = `8`: lines of `systemctl status` pinned above a unit's journal

## man

- `FZX_MAN_SECTIONS` = `(1 8)`: sections listed in commands mode: a page is listed when its section starts with one of these (1 also takes 1p, 1ssl and the like)
- `FZX_MAN_TLDR_PLATFORMS` = `(linux)`: tldr platforms listed after common, and tealdeer's pages directory ("" asks tealdeer)
- `FZX_MAN_TLDR_PAGES` = `""` (as above)
- `FZX_MAN_CHEAT_URL` = `https://cht.sh`: where cheat sheets come from (the page's name is sent there; "" leaves them out) and how long one is kept
- `FZX_MAN_CHEAT_TTL` = `1d` (as above)
- `FZX_MAN_CONTENT_MIN` = `3`: content mode: the shortest query searched for (every page is read)

## menu

- `FZX_MENU_RECENT` = `5`: groups mode: the most used entries shown first under "recent" (0: none), and the order of the groups below it (a module's FZX_MENU_GROUP; groups not listed follow by name)
- `FZX_MENU_GROUPS` = `(files shell development system terminal other)` (as above)
- `FZX_MENU_HALF_LIFE_DAYS` = `7`: how use is weighed: a use counts half after FZX_MENU_HALF_LIFE_DAYS, nothing after FZX_MENU_STATS_DAYS
- `FZX_MENU_STATS_DAYS` = `90` (as above)
- `FZX_POPUP_FIT` = `1`: a plain popup is sized to the rows (lib/fit.sh)
- `FZX_WORD_NTH` = `4`: fzx rows (a shell completion list, lib/rows.sh): the module's name (field 4), not the entry's internal id

## music

- `FZX_MUSIC_MUSICMAN` = `auto`: musicman (github.com/njhoffman/musicman) adds its library tags to a song's preview: auto (when it is installed) or off. Its answers are cached per file until the file changes
- `FZX_MUSIC_SMART_SONGS` = `30`: smart playlists (the smart mode): how many of a preset's songs its preview lists
- `FZX_MUSIC_TAGS` = `(rating grouping context mood picks type)`: the musicman fields shown, in this order
- `FZX_MUSIC_EDIT_FIELDS` = `(context mood picks)`: the multi value fields the tags action edits (musicman edit field=+a,-b), in this order
- `FZX_MUSIC_DIR` = `""`: MPD's music_directory, for musicman's paths; empty: read from ~/.config/mpd/mpd.conf or ~/.mpdconf
- `FZX_MUSIC_COVER_ROWS` = `14`: the cover's height in the preview, in rows at most (it also keeps to half the preview's width)
- `FZX_MUSIC_SPOTIFY_PLAYERS` = `soloist spotify spotifyd`: Spotify's players, first found first: while one plays (and has not stalled while MPD plays too) the queue mode lists Spotify's queue (musicman player spotify queue, this many songs ahead at most; the Web API gives about 20); enter on a row skips ahead to it, next that many times, this many seconds apart
- `FZX_MUSIC_SPOTIFY_QUEUE` = `50` (as above)
- `FZX_MUSIC_SKIP_WAIT` = `0.15` (as above)
- `FZX_MUSIC_STALL_WAIT` = `0.3`: how long the Spotify app's position is watched for moving when it says playing while MPD plays too

## network

- `FZX_NETWORK_SERVICES_TTL` = `10m`: the mDNS browse (avahi-browse -art, about 5s) is kept in $FZX_CACHE_DIR/network for this long (90, 90s, 5m, 2h, 1d); alt-s browses again
- `FZX_NETWORK_SERVICES_TIMEOUT` = `8`: how long one browse may take
- `FZX_WORD_NTHS[interfaces]` = `1`: fzx rows (lib/rows.sh): an interface completes to its name (field 1), not its address

## nvim

- `FZX_NVIM_TIMEOUT` = `2`: seconds to wait for an nvim to answer: one stuck on a prompt never does

## packages

- `FZX_PACKAGES_GEM_DIRS` = `("user:$HOME/.local/share/gem/ruby/*" "system:/var/lib/gems/*" "system:/usr/local/lib/ruby/gems/*")`: gem homes listed in the gem mode, "scope:glob" (scope user or system); the gems apt installs under /usr/lib/ruby and rubygems-integration belong to apt and are left out
- `FZX_PACKAGES_SEARCH_LIMIT` = `20`: a registry search (npm, crates.io, PyPI, RubyGems): results from each, and the seconds each may take
- `FZX_PACKAGES_NET_TIMEOUT` = `10` (as above)
- `FZX_PACKAGES_SNAP_TTL` = `1h`: an installed snap's preview (snap info asks the store) is kept per revision under the cache and shown from there; once older than this it is asked again in the background, for the next look

## pass

- `FZX_PASS_DIR` = `${PASSWORD_STORE_DIR:-$HOME/.password-store}`: the store (pass's PASSWORD_STORE_DIR) and the command
- `FZX_PASS_CMD` = `pass` (as above)
- `FZX_PASS_LENGTH` = `25`: generate's length; how long a copied secret stays before the clipboard is given back (default: pass's PASSWORD_STORE_CLIP_TIME)
- `FZX_PASS_CLIP_TIME` = `${PASSWORD_STORE_CLIP_TIME:-45}` (as above)
- `FZX_PASS_TYPE_DELAY` = `0.4`: type: seconds to wait for the focus to go back before typing

## ps

- `FZX_PS_TOP_INTERVAL` = `2`: seconds between refreshes in top mode (fractions work: 0.5)

## quick

- `FZX_QUICK[path]` = `'the directories in $PATH, in order, with how many commands each holds'`: the directories in $PATH, in order, with how many commands each holds; enter prints the directory
- `FZX_QUICK_SOURCE[path]` = `'IFS=: read -ra ds <<< "$PATH"; for d in "${ds[@]}"; do` (as above)
- `FZX_QUICK_PREVIEW[path]` = `'ls -C --color=always -w "${FZF_PREVIEW_COLUMNS:-80}" -- {1} 2> /dev/null'` (as above)
- `FZX_QUICK_ACCEPT[path]` = `1` (as above)
- `FZX_QUICK_DELIM[path]` = `tab` (as above)
- `FZX_QUICK[mounts]` = `'mounted filesystems: where, from what, type, size and use'`: mounted filesystems, snap's squashfs images and tmpfs left out; enter prints the mount point
- `FZX_QUICK_SOURCE[mounts]` = `'findmnt --real -r -t nosquashfs,notmpfs,nodevtmpfs -o TARGET,SOURCE,FSTYPE,SIZE,USE% | column -t'`: raw output (a blank in a path is \x20) aligned by column, so each field is one word; the preview decodes it
- `FZX_QUICK_PREVIEW[mounts]` = `'t=$(printf %b {1}); findmnt -o TARGET,SOURCE,FSTYPE,OPTIONS -T "$t"; echo` (as above)
- `FZX_QUICK_ACCEPT[mounts]` = `1` (as above)
- `FZX_QUICK_HEADER_LINES[mounts]` = `1` (as above)
- `FZX_QUICK_NEEDS[mounts]` = `'findmnt column'` (as above)
- `FZX_QUICK[disks]` = `'block devices and partitions: size, type, filesystem, mount point, model'`: block devices and partitions (loop devices left out); enter prints the device
- `FZX_QUICK_SOURCE[disks]` = `'lsblk -lp -e 7 -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT,MODEL'` (as above)
- `FZX_QUICK_PREVIEW[disks]` = `'lsblk -p -o NAME,SIZE,FSTYPE,FSVER,LABEL,UUID,MOUNTPOINTS -- {1}; echo` (as above)
- `FZX_QUICK_ACCEPT[disks]` = `1` (as above)
- `FZX_QUICK_HEADER_LINES[disks]` = `1` (as above)
- `FZX_QUICK_NEEDS[disks]` = `lsblk` (as above)
- `FZX_QUICK[usb]` = `'USB devices: bus, device, vendor:product and name'`: USB devices; the preview is the device's descriptors (some fields only as root); enter prints vendor:product
- `FZX_QUICK_SOURCE[usb]` = `'lsusb | sort'` (as above)
- `FZX_QUICK_PREVIEW[usb]` = `'d={4}; lsusb -v -s {2}:${d%:} 2> /dev/null | grep -E "^ *(idVendor|idProduct|bcdUSB|iManufacturer|iProduct|iSerial|bMaxPower|bInterfaceClass) " | sed "s/^ *//"'` (as above)
- `FZX_QUICK_ACCEPT[usb]` = `6` (as above)
- `FZX_QUICK_ID[usb]` = `2,4`: vendor:product is the same for alike devices (two root hubs): bus and device name one
- `FZX_QUICK_NEEDS[usb]` = `lsusb` (as above)

## recent

- `FZX_RECENT_NVIM_DB` = `$HOME/.local/share/nvim/file_frecency.sqlite3`: telescope-frecency's database (nvim), for the nvim mode (the default when it exists)
- `FZX_RECENT_JUMP_MODE` = `""`: `fzx jump --files` (v): the mode it matches with ("" = the default mode), and how many matches it opens at once before it asks with a picker instead
- `FZX_RECENT_JUMP_MAX` = `10` (as above)
- `FZX_RECENT_ZLUA` = `""`: z.lua for the zlua mode (the jump default when found): its script, "" to look in $ZLUA_SCRIPT, zinit's plugin directories and ~/.local/share/z.lua, or "none"; and the Lua that runs it
- `FZX_RECENT_ZLUA_LUA` = `${ZLUA_LUAEXE:-lua}` (as above)
- `FZX_RECENT_DIRS_JUMP_MODE` = `""`: the directories `fzx jump` (g, gg, alt-j) matches with: a directory mode of this module (zlua, dirs, fasd-dirs, visited) or MODULE:MODE of another (dirs:bookmarks); "" takes zlua, else dirs, else fasd-dirs

## repl

- `FZX_REPL_QUERY` = `([jq]=. [yq]=. [awk]='{ print }' [sed]='' [grep]='' [sh]='cat')`: the query each mode starts with
- `FZX_REPL_TIMEOUT` = `10`: a filter that does not end: the seconds it may run as you type, and the pipeline alt-e runs; and the output shown, in KB
- `FZX_REPL_RUN_TIMEOUT` = `60` (as above)
- `FZX_REPL_MAX_KB` = `2048` (as above)

## repos

- `FZX_REPOS_OWNERS` = `()`: owners for the mine mode (the directory above the repository under ghq); empty: git's github.user, else ghq.user, else the user gh is logged in as (~/.config/gh/hosts.yml), else the login name
- `FZX_REPOS_ROOTS` = `()`: directories searched for repositories besides ghq's (FZX_REPOS_DEPTH levels deep); links into ghq collapse
- `FZX_REPOS_DEPTH` = `3` (as above)
- `FZX_REPOS_TTL` = `120`: the background scan: at most once per FZX_REPOS_TTL seconds, FZX_REPOS_JOBS repositories at a time, each git status given FZX_REPOS_TIMEOUT seconds (a huge checkout shows blank state rather than holding it up)
- `FZX_REPOS_JOBS` = `8` (as above)
- `FZX_REPOS_TIMEOUT` = `10` (as above)
- `FZX_REPOS_GHQ_ROOT` = `""`: where ghq keeps its repositories; empty: what `ghq root` says

## sandbox

- `FZX_SANDBOX_WIDTH` = `50%`: the target's pane beside this one: its width (cells or N%), a split or, with FZX_SIDE_PANE=float, a float
- `FZX_SANDBOX_INTERVAL` = `1`: how often the events list looks for new lines while it is open (seconds)
- `FZX_WORD_NTH` = `none`: fzx rows (a shell completion list, lib/rows.sh): options and their values, no word a shell takes

## shell

- `FZX_SHELL_DUMP_TTL` = `86400`: the zsh dump (shell/fzx.zsh writes it at the first prompt; its shell widget before opening the module) is used while younger than this many seconds; older or missing, an interactive `zsh -ic` dumps the shell
- `FZX_SHELL_SECRETS` = `TOKEN|SECRET|PASSWORD|PASSWD|PASSPHRASE|CREDENTIAL|API_?KEY|_KEY\$|PASS\$|(^|_)PAT\$`: parameters and zstyles whose upper-cased names (a style's - as _) match this extended regular expression have their values masked, as do those with a password in a URL (the reveal toggle shows exported ones). The zsh side reads FZX_SHELL_SECRETS from its own environment, with the same default: set it there too (zshrc) when you change it
- `FZX_SHELL_ZSTYLE_PATHS` = `("${ZDOTDIR:-$HOME}/.zshrc")`: where the zstyles mode's edit (ctrl-e) looks for the line that sets a style: files, and directories searched whole. zsh does not record where a style was set, so one set in a loop or through a variable is not found
- `FZX_SHELL_ZSH_COMPLETE` = `""`: the completions mode lists zsh-complete's bindings (~/.shell's completion manager): the command (empty: zsh-complete on PATH, else $SHELL_ROOT or ~/.shell's scripts/zsh-complete). Listing them takes it 15s or more, so its list is kept in $FZX_CACHE_DIR/shell/completions.tsv this many seconds; the reload key (ctrl-r) asks again
- `FZX_SHELL_COMPLETIONS_TTL` = `86400` (as above)
- `FZX_SHELL_COMPLETION_SOURCES` = `${XDG_DATA_HOME:-$HOME/.local/share}/zsh/completions/sources`: where zsh-complete keeps the completions it downloads, a directory per source (the other sources in the preview)
- `FZX_SHELL_COMPLETIONS_OWN` = `$HOME/.shell/zsh/completions`: where your own completions (its source static) are
- `FZX_SHELL_LOAD_MAX` = `4`: the preview's average time leaves out completions made at a load per CPU above this, unless there are no others

## ssh

- `FZX_SSH_CONFIG` = `$HOME/.ssh/config`: where the hosts come from: ssh's config (its Include files too), known_hosts, zsh-histdb's database
- `FZX_SSH_KNOWN_HOSTS` = `$HOME/.ssh/known_hosts` (as above)
- `FZX_SSH_HISTDB` = `${HISTDB_FILE:-$HOME/.histdb/zsh-history.db}` (as above)
- `FZX_SSH_PREVIEW_COMMANDS` = `8`: how many of the commands that named the host the preview lists
- `FZX_SSH_RSYNC` = `rsync`: send and fetch copy with rsync (-a, with its progress) when this is installed, else scp -r; empty: scp
- `FZX_SSH_TIMEOUT` = `8`: ssh:files: how long to wait for the host, the most files listed, whether the preview reads the file there, and how many bytes of it
- `FZX_SSH_FILES_LIMIT` = `50000` (as above)
- `FZX_SSH_PREVIEW_REMOTE` = `1` (as above)
- `FZX_SSH_PREVIEW_BYTES` = `262144` (as above)
- `FZX_SSH_CONTROL_PERSIST` = `60`: one connection for the listing and the previews, closed this many seconds after the last; empty: one each

## stdin

- `FZX_POPUP_FIT` = `1`: a popup is sized to the lines (lib/fit.sh)

## tasks

- `FZX_TASKS_ROOTS` = `()`: directories searched for repositories besides ghq's (FZX_TASKS_DEPTH levels deep)
- `FZX_TASKS_DEPTH` = `3` (as above)
- `FZX_TASKS_TTL` = `1h`: the scan of every repository is kept in $FZX_CACHE_DIR/tasks/index for this long (90, 90s, 5m, 2h, 1d; the reload key, ctrl-r, scans again), FZX_TASKS_JOBS repositories at a time; the repository you are in is read every time
- `FZX_TASKS_JOBS` = `8` (as above)

## tests

- `FZX_TESTS_CMD` = `test-progress`: the test-progress command (~/.shell/scripts/test-progress)
- `FZX_TESTS_RUNS` = `400`: how many runs are read (test-progress keeps 20 per project)
- `FZX_TESTS_INTERVAL` = `2`: while a run is going, the list reloads every this many seconds
- `FZX_TESTS_FLAKY_RUNS` = `20`: the flaky mode: how many of a project's latest runs it compares

## tmux-env

- `FZX_WORD_NTHS[keys]` = `none`: a shell completion inserts a command's, an option's or a variable's name, their id (fzx rows); a key binding's row is its whole bind-key line, no word a shell takes

## tmux

- `FZX_TMUX_HELPERS` = `${XDG_CONFIG_HOME:-$HOME/.config}/tmux/scripts`: Optional installed helpers used by the tmux.* aliases. Override for another layout.
- `FZX_WORD_NTHS[sessions]` = `4`: a shell completion inserts names (fzx rows): SESSION, SESSION:W, SESSION:W.P
- `FZX_WORD_NTHS[windows]` = `4` (as above)
- `FZX_WORD_NTHS[panes]` = `4` (as above)

## todos

- `FZX_TODOS_WIP_ICON` = `◐`: an item being worked on ("- [~]": pasted into a pane, alt-s, or marked by Claude Code): its mark in the first column, in place of the open box, and its color
- `FZX_TODOS_STALE_ICON` = `◌`: one left behind: a Claude Code session claimed it (~/.shell's todo-claims: the submit hook, or Claude marking it) and is gone without giving it back. FZX_TODOS_CLAIMS: the command listing the claims ("" for none)
- `FZX_TODOS_CLAIMS` = `todo-claims` (as above)
- `FZX_TODOS_DONE_ICON` = `""`: done items (the done toggle): their box (dim green), and the brighter one of those finished since the system booted (their "(done YYYY-MM-DD HH:MM)" tag, else when their checkbox line last changed; listed first among the done items in the urgency and updated sorts, title not dimmed). FZX_TODOS_SINCE: an epoch to measure from in place of the boot. Empty: nf-md-checkbox_marked_outline and nf-md-checkbox_marked with FZX_ICONS=nerd, else ☑ for both (the color tells them apart)
- `FZX_TODOS_FRESH_ICON` = `""` (as above)
- `FZX_TODOS_CATEGORY_ICONS[bug]` = `"󰃤"`: the category column with the icons toggle (alt-i, on at start): an icon per category in place of its name, with FZX_ICONS=nerd (else the names stay). "*" is any category without its own. The names stay in the copied lines and the preview; with the toggle on, a query matches the icon, not the name (alt-i: the names) Nerd Font Material Design glyphs: bug nf-md-bug, feature nf-md-creation (sparkles), refactor nf-md-recycle, docs nf-md-book_open_variant, test nf-md-test_tube, chore nf-md-broom, perf nf-md-speedometer, module nf-md-puzzle, any other nf-md-tag_outline
- `FZX_TODOS_CATEGORY_ICONS[feature]` = `"󰙴"` (as above)
- `FZX_TODOS_CATEGORY_ICONS[refactor]` = `"󰑌"` (as above)
- `FZX_TODOS_CATEGORY_ICONS[docs]` = `"󱓷"` (as above)
- `FZX_TODOS_CATEGORY_ICONS[test]` = `"󰙨"` (as above)
- `FZX_TODOS_CATEGORY_ICONS[chore]` = `"󰃢"` (as above)
- `FZX_TODOS_CATEGORY_ICONS[perf]` = `"󰓅"` (as above)
- `FZX_TODOS_CATEGORY_ICONS[module]` = `"󰐱"` (as above)
- `FZX_TODOS_CATEGORY_ICONS[*]` = `"󰓼"` (as above)
- `FZX_TODOS_ACTIVE_ICON` = `▶`: the [~] item a running Claude Code session works on now (todo-claims: the one it started, else the first it claimed), as against its others, queued behind it (FZX_TODOS_WIP_ICON)
- `FZX_TODOS_UNPUSHED_ICON` = `●`: an item ticked but not pushed yet (its repository's upstream, or dotbare's for the files it tracks, has it open or not at all; ticked in the file or in a commit not pushed): listed first, with the open items whatever the done toggle, as this icon in this color. A push (or fetch) of the upstream makes it done; without an upstream a ticked item is done
- `FZX_TODOS_ROOTS` = `()`: directories searched for TODO.md files in the all mode besides ghq's repositories, and single files
- `FZX_TODOS_TREE_DEPTH` = `4`: outside a git repository, the child modes come from a walk this many directories down for TODO.md files (fd's walk, else find's; hidden directories and node_modules skipped), and only when the directory itself has a TODO.md, CLAUDE.md or VERSION
- `FZX_TODOS_FILES` = `()` (as above)
- `FZX_TODOS_DOTBARE_DIR` = `${DOTBARE_DIR:-$HOME/.cfg}`: the all mode also reads the TODO.md files the dotbare repository tracks (~/.config/tmux/TODO.md ...): its git directory ("" leaves them out; default $DOTBARE_DIR, else ~/.cfg) and work tree ($DOTBARE_TREE, else ~)
- `FZX_TODOS_DOTBARE_TREE` = `${DOTBARE_TREE:-$HOME}` (as above)
- `FZX_TODOS_HOME_REPOS` = `1`: and the top-level TODO.md of git repositories directly under ~ (~/.shell); 0 leaves them out
- `FZX_TODOS_WATCH` = `1`: follow the files while the list is open: a change to one (Claude Code ticking an item, a save in an editor) reloads the list, keeping the focused item. 0: only ctrl-r and the list's own actions reload it
- `FZX_TODOS_WATCH_POLL` = `2`: without inotifywait (inotify-tools), the files are checked every this many seconds instead
- `FZX_TODOS_BLAME_JOBS` = `8`: the updated sort: files blamed at a time
- `FZX_TODOS_WATCH_INOTIFY` = `1`: 0: the watcher polls even where inotifywait is installed
- `FZX_OUTPUT_CLAUDE` = `1`: launched in tmux with no --to or --paste: enter sends the picks to the window's Claude Code pane; 0 leaves todos a plain list there (--print alone is always a one-shot pick)
- `FZX_OUTPUT_LOOP` = `1`: the list stays open after enter (--loop by default), in a popup too; the loop key (or 0 here) turns it off
- `FZX_WORD_NTH` = `none`: fzx rows (a shell completion list, lib/rows.sh): items are lines of TODO files, no word a shell takes

## torrents

- `FZX_TORRENTS_URL` = `http://127.0.0.1:9091/transmission/rpc`: Transmission's web API: its remote access (the app's preferences, or transmission-daemon)
- `FZX_TORRENTS_AUTH` = `""`: NAME:PASSWORD, when remote access asks for one
- `FZX_TORRENTS_TIMEOUT` = `5`: seconds to wait for an answer

## transcript

- `FZX_TRANSCRIPT_CMD` = `claude-log`: ~/.shell's claude-log, which reads the transcripts
- `FZX_TRANSCRIPT_WATCH` = `1`: the list follows the transcript while the session writes to it (0: ctrl-r only)
- `FZX_TRANSCRIPT_WATCH_POLL` = `2`: without inotifywait, how often the watcher looks at the file's size
- `FZX_TRANSCRIPT_WATCH_GAP` = `2`: the fewest seconds between the watcher's reloads (also never less than twice the last load's time)
- `FZX_TRANSCRIPT_TAIL_BYTES` = `4000000`: the sessions preview reads this many bytes from a transcript's end (the whole file when they hold too little)
- `FZX_TRANSCRIPT_SESSIONS` = `60`: sessions listed in the sessions mode
- `FZX_WORD_NTHS[log]` = `none`: a shell completion inserts session ids (fzx rows); an entry's id is its place in the transcript, no word to type
- `FZX_WORD_NTHS[prompts]` = `none` (as above)
- `FZX_WORD_NTHS[all]` = `none` (as above)
- `FZX_TRANSCRIPT_WATCH_INOTIFY` = `1`: 0: the watcher polls even where inotifywait is installed

## workspaces

- `FZX_WORKSPACES_ICONS[claude]` = `$'\U000f06a9'`: each type's icon (Nerd Font, as escapes; FZX_ICONS other than nerd shows none) and color: claude, git, generic (layouts/NN-TYPE.sh), session (made by hand) and predefined (layouts/NAME.sh, and any other type)
- `FZX_WORKSPACES_ICONS[git]` = `$'\ue702'` (as above)
- `FZX_WORKSPACES_ICONS[generic]` = `$'\uf07b'` (as above)
- `FZX_WORKSPACES_ICONS[session]` = `$'\uf120'` (as above)
- `FZX_WORKSPACES_ICONS[predefined]` = `$'\uf013'` (as above)

## youtube

- `FZX_YOUTUBE_RESULTS` = `30`: results per search (yt-dlp "ytsearchN:")
- `FZX_YOUTUBE_CACHE_TTL` = `1h`: a search is served from $FZX_CACHE_DIR/youtube/search for this long (90, 90s, 5m, 2h, 1d)
- `FZX_YOUTUBE_HISTORY_MAX` = `200`: recent searches kept in $FZX_STATE_DIR/youtube/history (the list shown before a search)
- `FZX_YOUTUBE_PLAYER` = `(mpv)`: the play action's command (detached); the audio action adds --no-video and runs in the terminal
- `FZX_YOUTUBE_AUDIO_DIR` = `""`: where the mp3 action saves (yt-dlp -x --audio-format mp3, which needs ffmpeg); empty: the XDG music directory, else ~/Music. Then its extra yt-dlp args
- `FZX_YOUTUBE_MP3_ARGS` = `(--audio-quality 0 --embed-metadata)` (as above)
- `FZX_YOUTUBE_LIBRARY_CMD` = `()`: the library action's command, run in the terminal with the selected videos' urls after it, e.g. (musicman youtube) to import them into a music library; empty: the action says so. With FZX_YOUTUBE_ENTER=library, enter on a video runs it on the marked videos (or the one under the cursor) rather than printing their urls; a picker (--print) still prints
- `FZX_YOUTUBE_ENTER` = `""` (as above)
- `FZX_YOUTUBE_VIDEO_DIR` = `""`: where the download action saves (formats mode: audio-only formats go to the audio directory); empty: the XDG videos directory, else ~/Videos. Then its extra yt-dlp args
- `FZX_YOUTUBE_DOWNLOAD_ARGS` = `(--embed-metadata)` (as above)
- `FZX_YOUTUBE_THUMBS` = `1`: thumbnails above the preview (chafa, fetched once with curl): 0 leaves them out; their height in rows; the fetch's timeout in seconds
- `FZX_YOUTUBE_THUMB_ROWS` = `10` (as above)
- `FZX_YOUTUBE_THUMB_TIMEOUT` = `3` (as above)
