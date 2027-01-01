#!/usr/bin/env bash
# help: fzx's --help, in help-format v1, from one spec (fzx::help_spec) that also writes the man page (lib/man.sh),
# the README's usage block and the zsh and bash completions (lib/complete.sh), so they cannot drift apart.
#   fzx --help, fzx help                 the top-level page: Usage, Commands, Switches, Examples
#   fzx SUB --help, SUB -h, help SUB     a command's page (fzx debug tail --help: a command under a command)
#   fzx MODULE --help, help MODULE[:MODE]  a module's page: its modes, keys and settings
# Help loads nothing but core and this file (fzf-tab previews run it on every cursor move), writes nothing and
# needs no config. Wrapped to FZF_PREVIEW_COLUMNS, else COLUMNS, else the terminal's width, at most 100 (80 when
# none is known); colored on a terminal or with CLICOLOR_FORCE=1, never with NO_COLOR.

# fzx::help_spec: the spec. A block per command, from its "@" line to the next:
#   @  NAME<TAB>summary           "fzx", "fzx gc", "fzx debug tail": a page; the summary is line 1, the command's
#                                 row in its parent's Commands and its completion description (at most 70 columns)
#   u  USAGE                      a Usage line, the full command
#   d  TEXT                       Description: lines run together into a paragraph; an empty d ends one
#   a  WORD<TAB>desc[<TAB>comp]   Arguments: an operand or a literal value it takes
#   s  SWITCHES<TAB>desc[<TAB>comp[<TAB>group]]  Switches: "-s, --long" or "--long=VALUE" ("--long[=VALUE]":
#                                 the value may be left out)
#   e  NAME<TAB>desc              Environment
#   f  PATH<TAB>desc              Files
#   x  COMMAND<TAB>explanation    Examples
#   see  TEXT                     See also
#   %  WORD<TAB>summary           a topic: a literal value a switch or operand takes, with a page of its own
#                                 (fzx help WORD) from the u, d and x lines under it
# comp is what completes the value or operand: _fzx_targets, _fzx_modules, _fzx_sessions, _fzx_panes, _files, a
# list of words in parentheses, or " " (anything). group: switches sharing one exclude each other.
# A block's Commands are the blocks one word under it, in order.
fzx::help_spec() {
  command cat << 'EOF'
@	fzx	Run fzf modules: lists with their own modes, previews and actions
u	fzx [MODULE[:MODE]] [switches] [-- ARGS...]
u	fzx -m MODULE[:MODE] [switches] [-- ARGS...]
u	fzx --resume[=SID] [-m :MODE]
u	fzx COMMAND [ARGS...]
d	Each module is a list (processes, git refs, files, GitHub issues, tmux panes, packages, ...) with its own modes,
d	toggles, sort orders, previews and actions, and fzx runs them all with one interface: the same keys, help (f1),
d	placements and navigation between lists. Without a module it opens the menu of modules; arguments fzx does
d	not recognise are passed to the module. Piped lines open in the module that recognises them.
s	-m, --mode=MODULE[:MODE]	Run MODULE (searched in $FZX_MODULE_PATH), in MODE; with --resume, only :MODE	_fzx_targets
s	--resume[=SID]	Restart a session, reusing its cached data (default: $FZX_SESSION, else the newest history entry)	_fzx_sessions
s	--popup[=OPTS]	Start in a tmux or Zellij popup (fzf --popup syntax; default: from FZX_POPUP_LAYOUTS)	 	placement
s	--fit	Start in a popup sized to its rows (FZX_POPUP_MIN and the window bound it)		placement
s	--float[=OPTS]	Start in a floating tmux pane (--popup syntax; default: from FZX_POPUP_LAYOUTS)	 	placement
s	--split[=DIR,SIZE]	Start in a tmux split pane, DIR of this one, SIZE of it (default: down,40%)	(up down left right)	placement
s	--query=QUERY	Start with QUERY typed in
s	--print	A picker: enter prints the selection instead of running a default action (FZX_PRINT=1)
s	--to=PANE	A picker: enter pastes the selection into a tmux pane (%N, a tmux target, or left, right, up, down of this one)	_fzx_panes
s	--submit	With --to: press Enter in the pane after the paste
s	--loop	A picker that stays open: enter prints (or pastes) the selection and reloads; ctrl-] does it and closes
s	--dry-run	Print the resolved fzf command instead of running it
s	--keep	Keep the session directory after exit (until fzx gc --all)
s	-h, --help	Show this help (fzx COMMAND --help, fzx MODULE --help: theirs)
s	-V, --version	Print the version
e	FZX_MODULE_PATH	Directories searched for modules, colon-separated (default: $FZX_CONFIG_DIR/modules, then the repository's modules)
e	FZX_CONFIG_DIR	Where fzx reads its configuration (default: $XDG_CONFIG_HOME/fzx)
e	FZX_STATE_DIR	Where it keeps history and statistics (default: $XDG_STATE_HOME/fzx)
e	FZX_CACHE_DIR	Where it keeps caches (default: $XDG_CACHE_HOME/fzx)
e	FZX_RUNTIME_DIR	Where it keeps sessions (default: $XDG_RUNTIME_DIR/fzx)
e	FZX_LOG_LEVEL	debug: log every callback, its duration and the fzf actions it returns (fzx debug tail)
e	FZX_PREVIEW_DEBUG	1: previews start with a line saying how the file was detected and rendered
e	FZX_PRINT	1: the same as --print
e	NO_COLOR	Set: the help is printed without colors (CLICOLOR_FORCE=1: with them, into a pipe)
f	<repository>/config/defaults.sh	fzx's defaults
f	<module>/config.sh	A module's own defaults: its keys, colors and caching
f	~/.config/fzx/config.sh	Your settings, for every module
f	~/.config/fzx/theme.sh	The colors colors:fzf saves
f	~/.config/fzx/modules/MODULE/config.sh	Your settings for one module; modules of your own go in ~/.config/fzx/modules too
x	fzx	The menu of every module's entries
x	fzx git:branches	The git module in its branches mode
x	fzx -m files --popup -- ~/src	Files under ~/src, in a tmux popup
x	fzx -m todos --to left --loop	Stay open; enter pastes the picks into the pane on the left
x	fzx -m ps --dry-run	Print the fzf command the ps module would run
see	fzf(1), tmux(1)

@	fzx gc	Remove dead sessions, orphaned children and stale cache entries
u	fzx gc [switches]
d	Runs quietly on every new session too. A session whose owner died (a crash, a killed terminal) is removed
d	with its children; so are temporary files whose process is gone.
s	--all	Also the sessions kept with --keep
s	--quiet	Print nothing
x	fzx gc	Remove what dead sessions left
x	fzx gc --all	Kept sessions too

@	fzx stats	Show how each module is used: its runs and loads, and how fast
u	fzx stats [switches]
d	Per module the median and 95th percentile of its runs and source loads, and how many loads were slow
d	(FZX_STATS_SLOW_MS). fzx bench times them cold, apart from these.
s	--since=AGE	Only what ran since AGE ago: seconds, minutes, hours or days (90s, 5m, 2h, 7d)	 
s	--module=NAME	Only this module	_fzx_modules
s	--raw	The rows as they are kept
x	fzx stats --since 7d	The last week
x	fzx stats --module git --raw	Every recorded git run

@	fzx bench	Time modules' rows and previews cold
u	fzx bench [switches] [MODULE[:MODE]...]
d	Results go to bench.tsv, apart from the stats; fzx:times shows them. Without targets every module runs, but
d	the network, password prompts and fzx's own screens only when named (FZX_BENCH_NAMED_ONLY).
a	MODULE[:MODE] ...	The modules or modes to time (default: all of them)	_fzx_targets
s	--runs=N	Runs of each target (default: 3)	 
s	--report	Print the latest run of each target instead of running
x	fzx bench git files:all	Time two targets, three runs each
x	fzx bench --report	The latest results

@	fzx config	Show a module's resolved config: layers, keys, colors, settings
u	fzx config [-m] [MODULE]
d	Every layer in the order it is read, each overriding the ones before: fzx's defaults, the module's config.sh,
d	your config.sh, theme.sh and your config.sh for the module.
a	MODULE	The module (default: fzx's own settings only)	_fzx_modules
s	-m, --mode=MODULE	The same as MODULE	_fzx_modules
x	fzx config -m git	The git module's settings, keys and colors

@	fzx jump	Print the directory g and gg cd into, or the files v opens
u	fzx jump [switches] [--] [WORDS...]
d	A single word that is a directory is that directory; no words open the picker over every frecent directory.
d	g takes the best match (when $PWD is one, the next, so repeating it steps through them); gg (--pick) opens
d	the picker when several match. Prints nothing and fails when nothing was chosen. shell/fzx.zsh defines
d	g, gg and v.
a	WORDS ...	What the directory's path matches
s	--pick	Open the picker when several directories match
s	--files	The files v opens instead of a directory
x	fzx jump fzx	The best frecent match for fzx
x	fzx jump --pick src	Pick among the directories matching src

@	fzx keys	Show the keys in use and the free ones, or the ones taken first
u	fzx keys [KEY...]
u	fzx keys --conflicts
d	The keys fzx binds, your fzf binds and fzf's defaults, then the free keys. --conflicts lists the keys fzx and
d	its modules bind that tmux, i3 or the terminal take before fzf sees them, and exits 1 when there are any.
a	KEY ...	Only these keys (fzf's names: ctrl-x, alt-enter, f1)
s	--conflicts	The keys something else takes first
x	fzx keys	Every key: in use, and free
x	fzx keys --conflicts	The keys fzf never sees

@	fzx builtin	Run a built-in action on lines, as its key does
u	fzx builtin ACTION [ARGS...]
x	fzx builtin copy some text	Copy "some text" to the clipboard

@	fzx builtin copy	Copy the arguments, a line each, to the clipboard
u	fzx builtin copy [LINE...]
d	The first of wl-copy, xclip, xsel, pbcopy and tmux's buffer that is there.
x	fzx builtin copy a b	Copy two lines

@	fzx builtin copy-line	Copy the lines as the list shows them, without hidden fields
u	fzx builtin copy-line [LINE...]
x	fzx builtin copy-line "$(printf 'a\tb')"	Copy one line

@	fzx builtin view	Show the module's preview of the lines in a pager
u	fzx builtin view [LINE...]
d	The pager is $PAGER, else less -R. Outside fzx without a module, the lines themselves.
x	fzx builtin view README.md	README.md in the pager

@	fzx builtin go	Open the lines' files in the editor, or cd into their directory
u	fzx builtin go [LINE...]
d	Each line is a path or a grep hit (path:line:...): a text file opens at its line, a directory is cd'd into,
d	anything else opens with its application.
x	fzx builtin go lib/core.sh:10	lib/core.sh at line 10

@	fzx builtin confirm	Ask a yes or no question on the terminal
u	fzx builtin confirm WHAT [ARGS...]
d	Succeeds on y. FZX_TTY names the terminal (default: /dev/tty).
x	fzx builtin confirm Delete a.txt	Ask "Delete a.txt [y/N]"

@	fzx preview	Show a file as previews draw it, by its type
u	fzx preview PATH[:LINE] [LINE]
d	The same body every module's preview gives a path or a grep hit. Plain fzf: ~/.shell/scripts/fzf-preview.
a	PATH[:LINE]	A file or directory, or a grep hit (path:line:...)	_files
a	LINE	The line to show and mark
e	FZX_PREVIEW_DEBUG	1: a first line saying which detector and renderer drew it
x	fzx preview lib/core.sh:20	lib/core.sh around line 20

@	fzx rows	Print a module's rows for a shell completion list (fzf-tab)
u	fzx rows MODULE[:MODE]
d	WORD<TAB>ROW a line, the column titles first. Rows whose plain text repeats an earlier one are left out; a
d	module with none to give prints nothing and fails, so the completion keeps its own: 1 when its list is empty,
d	3 when the mode is not one a completion can list (its rows are no words, or NUL-separated).
a	MODULE[:MODE]	The module, or one of its modes	_fzx_targets
x	fzx rows ps	The processes, as fzf-tab lists them

@	fzx preview-item	Show the module's preview of a completion's item (fzf-tab)
u	fzx preview-item MODULE[:MODE] WORD
d	The preview of the first row whose word is WORD, with the module's own preview command and placeholders.
a	MODULE[:MODE]	The module, or one of its modes	_fzx_targets
a	WORD	The word the completion inserts
x	fzx preview-item ps:all 1	The preview of process 1 (every user's processes: ps:all)

@	fzx debug	Inspect and drive sessions, and follow the log
u	fzx debug COMMAND [ARGS...]
d	SID defaults to the newest session whose fzf is listening: the one on screen.
x	fzx debug tail	Follow the log of every session

@	fzx debug ls	List the sessions, their module and mode, parent and owner
u	fzx debug ls
x	fzx debug ls	Every live session

@	fzx debug tail	Follow the log: callbacks, how long they took, the actions they return
u	fzx debug tail [SID]
a	SID	One session (default: every session)	_fzx_sessions
e	FZX_LOG_LEVEL	debug: callbacks are logged (set it where fzx runs)
x	fzx debug tail	Follow every session's log (with FZX_LOG_LEVEL=debug where fzx runs)

@	fzx debug attach	Open a prompt that inspects and drives the fzf on screen
u	fzx debug attach [SID]
d	help at the prompt lists its commands; ctrl-d leaves.
a	SID	The session	_fzx_sessions
x	fzx debug attach	Attach to the fzf on screen

@	fzx debug state	Print a session's fzf state once, as JSON
u	fzx debug state [SID] [LIMIT]
a	SID	The session	_fzx_sessions
a	LIMIT	The most items to include
x	fzx debug state	The state of the fzf on screen

@	fzx debug send	Send one action to the fzf on screen
u	fzx debug send ACTION [SID]
a	ACTION	An fzf action: change-query(foo), down, reload(...)
a	SID	The session	_fzx_sessions
x	fzx debug send 'change-query(foo)'	Type foo into the query

@	fzx completion	Print a shell completion script
u	fzx completion zsh | bash
d	Modules, modes and sessions are asked of fzx while completing, so new modules need no new script.
x	fzx completion zsh > "${fpath[1]}/_fzx"	Install the zsh completion (before compinit)
x	fzx completion bash > ~/.local/share/bash-completion/completions/fzx	Install the bash completion

@	fzx completion zsh	Print the zsh completion function
u	fzx completion zsh
x	fzx completion zsh > "${fpath[1]}/_fzx"	Install it (before compinit)

@	fzx completion bash	Print the bash completion function
u	fzx completion bash
x	fzx completion bash > ~/.local/share/bash-completion/completions/fzx	Install it

@	fzx doctor	Check fzf, tmux and the tools fzx uses, and its installed files
u	fzx doctor
d	A row each, marked fine, missing but optional (with what goes without it), or broken. bash 5.1 and fzf 0.77
d	are needed; tmux, jq, curl, python3 and prettypath are optional. The installed man page and the zsh and bash
d	completions are compared with what this fzx prints now (fzx _man, fzx completion zsh|bash): a stale copy
d	documents and completes what was. Exits 1 when a row is broken.
x	fzx doctor	Check this installation

@	fzx help	Show the help of fzx, one of its commands or a module
u	fzx help [COMMAND [SUBCOMMAND] | MODULE[:MODE]]
d	The same text as COMMAND --help (or MODULE --help). A module's page lists its modes, its keys and where its
d	settings are.
a	COMMAND	A command: gc, stats, debug, ...	(gc stats bench config jump keys builtin preview rows preview-item debug completion doctor help)
a	MODULE[:MODE]	A module, or one of its modes	_fzx_targets
x	fzx help debug tail	The help of fzx debug tail
x	fzx help git:branches	The git module's page, its branches mode first

%	left	The pane to the left of this one, or a split opened there
u	fzx --to left | fzx --split=left,SIZE
d	For --to, the tmux pane left of the one fzx starts in, found at launch and followed when it moves; for
d	--split, a new pane split off to the left.
x	fzx -m todos --to left --loop	Paste picks into the pane on the left
x	fzx -m git --split=left,50%	git in a split on the left, half the width

%	right	The pane to the right of this one, or a split opened there
u	fzx --to right | fzx --split=right,SIZE
d	For --to, the tmux pane right of the one fzx starts in; for --split, a new pane split off to the right.
x	fzx -m files --to right	Paste the picked files into the pane on the right
x	fzx -m git --split=right,40%	git in a split on the right

%	up	The pane above this one, or a split opened there
u	fzx --to up | fzx --split=up,SIZE
d	For --to, the tmux pane above the one fzx starts in; for --split, a new pane split off above.
x	fzx -m ps --split=up,30%	ps in a split above, 30% of the height

%	down	The pane below this one, or a split opened there
u	fzx --to down | fzx --split=down,SIZE
d	For --to, the tmux pane below the one fzx starts in; for --split, a new pane below (the default, at 40%).
x	fzx -m git --split	git in a split below, 40% of the height
EOF
}

# fzx::_help_style: the help's colors into _H_* (empty without them): headings bold, command and switch names in
# one accent, placeholders and defaults dim. A terminal, or CLICOLOR_FORCE=1; never with NO_COLOR
fzx::_help_style() {
  _H_HEAD="" _H_NAME="" _H_DIM="" _H_RST=""
  [[ -z "${NO_COLOR:-}" ]] || return 0
  [[ -t 1 || "${CLICOLOR_FORCE:-0}" == 1 ]] || return 0
  _H_HEAD=$'\e[1m' _H_NAME=$'\e[38;5;73m' _H_DIM=$'\e[38;5;244m' _H_RST=$'\e[0m'
}

# fzx::_help_width <var>: FZF_PREVIEW_COLUMNS, else COLUMNS, else the terminal's width; at most 100, 80 unknown
fzx::_help_width() {
  local _w="${FZF_PREVIEW_COLUMNS:-${COLUMNS:-}}" _s
  if [[ ! "$_w" =~ ^[1-9][0-9]*$ ]] && [[ -t 1 ]] && _s="$(stty size < /dev/tty 2> /dev/null)"; then _w="${_s#* }"; fi
  [[ "$_w" =~ ^[1-9][0-9]*$ ]] || _w=80
  ((_w > 100)) && _w=100
  ((_w < 40)) && _w=40
  printf -v "$1" '%s' "$_w"
}

# fzx::_help_awk <program>: awk over the spec with the renderer's functions: wrap, two-column tables, colors
fzx::_help_awk() {
  local width
  fzx::_help_width width
  fzx::_help_style
  awk -F'\t' -v W="$width" -v HEAD="$_H_HEAD" -v NAME="$_H_NAME" -v DIM="$_H_DIM" -v RST="$_H_RST" '
    # wrap(text, room): words into L[1..NL], at most room wide (a longer word stays whole)
    function wrap(text, room,   w, n, i, line) {
      n = split(text, w, " "); NL = 0; line = ""
      for (i = 1; i <= n; i++) {
        if (line != "" && length(line) + 1 + length(w[i]) > room) { L[++NL] = line; line = w[i] }
        else line = (line == "" ? w[i] : line " " w[i])
      }
      L[++NL] = line
    }
    # paint_left(s): a command or switch name in the accent, its placeholders (CAPITALS) dim
    function paint_left(s,   out, rest) {
      if (RST == "") return s
      out = ""
      while (match(s, /[A-Z][A-Z_]+/)) {
        out = out NAME substr(s, 1, RSTART - 1) RST DIM substr(s, RSTART, RLENGTH) RST
        s = substr(s, RSTART + RLENGTH)
      }
      return out (s == "" ? "" : NAME s RST)
    }
    # paint_text(s): "(default: ...)" and the allowed values dim
    function paint_text(s) {
      if (RST != "" && match(s, /\([^()]*default:[^()]*\)$/)) s = substr(s, 1, RSTART - 1) DIM substr(s, RSTART) RST
      return s
    }
    function heading(t) { print ""; print HEAD t ":" RST }
    function para(text,   i) { wrap(text, W - 2); for (i = 1; i <= NL; i++) print "  " L[i] }
    # table(n): rows T[1..n] (left) and D[1..n]: the descriptions in one column; a left side too wide for it
    # gets a line of its own
    function table(n,   i, j, col, pad, room, left) {
      col = 0
      for (i = 1; i <= n; i++) if (length(T[i]) > col && length(T[i]) <= 28) col = length(T[i])
      if (col < 8) col = 8
      room = W - col - 4
      if (room < 20) room = 20
      pad = sprintf("%" (col + 4) "s", "")
      for (i = 1; i <= n; i++) {
        wrap(D[i], room)
        left = T[i]
        if (length(left) > col) { print "  " paint_left(left); printf "%s%s\n", pad, paint_text(L[1]) }
        else printf "  %s%s  %s\n", paint_left(left), sprintf("%" (col - length(left)) "s", ""), paint_text(L[1])
        for (j = 2; j <= NL; j++) printf "%s%s\n", pad, paint_text(L[j])
      }
    }
    BEGIN { want = ENVIRON["FZX_HELP_WANT"] }
    '"$1"
}

# fzx::help_names: every page's name (fzx, fzx gc, fzx debug tail, ...), topics as "fzx WORD"
fzx::help_names() { fzx::help_spec | awk -F'\t' '$1 == "@" { print $2 } $1 == "%" { print "fzx " $2 }'; }

# fzx::help_topics: "WORD<TAB>summary" of every topic
fzx::help_topics() { fzx::help_spec | awk -F'\t' '$1 == "%" { print $2 "\t" $3 }'; }

# fzx::help_page <name>: the page of "fzx", "fzx gc", "fzx debug tail"; fails when there is none
fzx::help_page() {
  local name="$1"
  fzx::help_spec | FZX_HELP_WANT="$name" fzx::_help_awk '
    $1 == "@" { cur = $2; sum[cur] = $3; order[++np] = cur; next }
    $1 == "%" { cur = "fzx " $2; sum[cur] = $3; topic[cur] = 1; next }
    $1 == "" { next }
    cur == want { k = $1; n[k]++; A[k, n[k]] = $2; B[k, n[k]] = $3 }
    END {
      if (!(want in sum)) exit 3
      print HEAD want RST " - " sum[want]
      if (want in topic) {
        heading("Usage"); for (i = 1; i <= n["u"]; i++) print "  " paint_left(A["u", i])
        heading("Description"); text = ""; for (i = 1; i <= n["d"]; i++) text = text " " A["d", i]; para(text)
        heading("Examples")
        for (i = 1; i <= n["x"]; i++) { print "  " A["x", i]; wrap(B["x", i], W - 6); for (j = 1; j <= NL; j++) print "      " L[j] }
        exit
      }
      heading("Usage"); for (i = 1; i <= n["u"]; i++) print "  " paint_left(A["u", i])
      if (n["d"]) {
        heading("Description"); text = ""
        for (i = 1; i <= n["d"]; i++) text = text " " A["d", i]
        para(text)
      }
      # commands: the pages one word under this one
      m = 0
      for (i = 1; i <= np; i++) {
        c = order[i]
        if (index(c, want " ") == 1 && split(substr(c, length(want) + 2), w, " ") == 1) { T[++m] = w[1]; D[m] = sum[c] }
      }
      if (m) { heading("Commands"); table(m) }
      if (n["a"]) { heading("Arguments"); for (i = 1; i <= n["a"]; i++) { T[i] = A["a", i]; D[i] = B["a", i] }; table(n["a"]) }
      if (n["s"] || want != "fzx") {
        heading("Switches")
        for (i = 1; i <= n["s"]; i++) { T[i] = A["s", i]; D[i] = B["s", i] }
        if (n["s"]) table(n["s"])
        if (want != "fzx") print "  Global switches: fzx --help"
      }
      if (n["e"]) { heading("Environment"); for (i = 1; i <= n["e"]; i++) { T[i] = A["e", i]; D[i] = B["e", i] }; table(n["e"]) }
      if (n["f"]) { heading("Files"); for (i = 1; i <= n["f"]; i++) { T[i] = A["f", i]; D[i] = B["f", i] }; table(n["f"]) }
      if (n["x"]) {
        heading("Examples")
        for (i = 1; i <= n["x"]; i++) { print "  " A["x", i]; wrap(B["x", i], W - 6); for (j = 1; j <= NL; j++) print "      " L[j] }
      }
      if (n["see"]) { heading("See also"); for (i = 1; i <= n["see"]; i++) print "  " A["see", i] }
      if (want == "fzx") {
        print ""; wrap("Run fzx COMMAND --help or fzx MODULE --help for details.", W)
        for (i = 1; i <= NL; i++) print L[i]
      }
    }'
}

# fzx::help_module <module[:mode]>: a module's page: line 1 its description (a mode's, for module:mode), its
# modes as arguments (the one asked for first), its keys, and where its settings are
fzx::help_module() {
  local target="$1" name dir desc
  fzx::moved target
  name="${target%%:*}"
  fzx::require complete components
  dir="$(fzx::_complete_dirs | awk -F'\t' -v n="$name" '$1 == n { print $2; exit }')"
  [[ -n "$dir" ]] || return 3
  desc="$(fzx::_complete_desc "$dir/module.sh")"
  # the module's rows; with a mode asked for, a key whose description is scoped by mode ("status: stage; log:
  # cherry-pick") gets that mode's part, and is left out where no part names it (as f1 does)
  local rows=() row kind rn rkey rdesc rflags modes=() part mode=""
  [[ "$target" == *:* ]] && mode="${target#*:}"
  mapfile -t rows < <(FZX_MODULE_DIR="$dir" FZX_MODULE="$name" fzx::_comp_read "$dir/components.tsv" 2> /dev/null)
  for row in "${rows[@]}"; do
    IFS=$'\t' read -r kind rn _ <<< "$row"
    [[ "$kind" == mode ]] && modes+=("$rn")
  done
  {
    printf 'H\t%s\t%s\n' "$target" "$desc"
    # the module's header comment, up to its first blank comment line, as the description
    sed -n '2,/^[^#]/{/^#!/d; /^# *$/q; /^[^#]/q; s/^# *//; p}' -- "$dir/module.sh" | awk '{ print "d\t" $0 }'
    for row in "${rows[@]}"; do
      IFS=$'\t' read -r kind rn rkey rdesc rflags <<< "$row"
      if [[ -n "$mode" && "$kind" != mode ]] && ((${#modes[@]})); then
        fzx::mode_desc "$rdesc" "$mode" part "${modes[@]}" || continue
        rdesc="$part"
      fi
      printf 'c\t%s\t%s\t%s\t%s\t%s\n' "$kind" "$rn" "$rkey" "$rdesc" "$rflags"
    done
  } | fzx::_help_awk '
    $1 == "H" { name = $2; sub(/:.*/, "", name); target = $2; desc = $3; next }
    $1 == "d" { if (text == "") sub("^" name ": *", "", $2); text = text " " $2; next }
    $1 == "c" && $2 == "mode" {
      if ($6 ~ /(^|,)hidden(,|$)/) next
      nm++; mn[nm] = $3; md[nm] = ($5 == "-" ? "" : $5); next
    }
    $1 == "c" && ($2 == "action" || $2 == "toggle" || $2 == "sort") && $4 != "-" && $4 != "" {
      nk++; kk[nk] = $4; kd[nk] = ($5 == "-" || $5 == "" ? $3 : $5)
    }
    END {
      want = (index(target, ":") ? substr(target, index(target, ":") + 1) : "")
      line1 = desc
      if (want != "") {
        found = 0
        for (i = 1; i <= nm; i++) if (mn[i] == want) { found = i }
        if (!found) exit 3
        line1 = md[found]; sub(/[.:;(].*/, "", line1); if (length(line1) > 70) line1 = substr(line1, 1, 70)
      }
      print HEAD "fzx " target RST " - " line1
      heading("Usage")
      print "  " paint_left("fzx " name (nm ? "[:MODE]" : "") " [switches] [-- ARGS...]")
      print "  " paint_left("fzx -m " name (nm ? "[:MODE]" : "") " [switches] [-- ARGS...]")
      heading("Description")
      sub(/^ +/, "", text)
      para(text != "" ? text : desc)
      print ""
      para("f1 in the list shows every key; fzx config -m " name " its settings, keys and colors.")
      if (nk) {
        print ""; print "  Keys:"
        for (i = 1; i <= nk; i++) { T[i] = "  " kk[i]; D[i] = kd[i] }
        table(nk)
      }
      if (nm) {
        heading("Arguments")
        m = 0
        if (want != "") { T[++m] = name ":" want; D[m] = md[found] }
        for (i = 1; i <= nm; i++) if (mn[i] != want) { T[++m] = name ":" mn[i]; D[m] = md[i] }
        table(m)
      }
      heading("Switches"); print "  Global switches: fzx --help"
      heading("Examples")
      print "  fzx " name; print "      The list" (nm ? ", in its first mode" : "")
      if (nm > 1) { print "  fzx " name ":" mn[2]; print "      In its " mn[2] " mode" }
      print "  fzx -m " name " --popup"; print "      In a tmux popup"
      heading("See also"); print "  fzx config -m " name ", fzx keys"
    }'
}

# fzx::help [words...]: the page for the words: none, a command (one or two words), or a module[:mode]. An
# unknown word is an error on stderr, exit 2
fzx::help() {
  local name="fzx" w rc=0
  for w; do
    case "$w" in
      -h | --help | --) break ;;
      # (after a command they are its own)
      -*) [[ "$name" == fzx ]] || break; printf 'fzx: help: unknown switch: %s\n' "$w" >&2; return 2 ;;
    esac
    if grep -qxF -- "$name $w" <<< "$(fzx::help_names)"; then
      name+=" $w"
      continue
    fi
    if [[ "$name" == fzx ]]; then
      fzx::help_module "$w" && return 0
      rc=$?
      ((rc == 3)) && { printf 'fzx: no such command or module: %s; fzx --help\n' "$w" >&2; return 2; }
      return "$rc"
    fi
    # a word under a command with commands of its own that names none of them: an error (help-format v1);
    # under one without (an operand): the command's page
    if grep -q "^$name " <<< "$(fzx::help_names)"; then
      printf 'fzx: %s: no such command: %s; %s --help\n' "${name#fzx }" "$w" "$name" >&2
      return 2
    fi
    break
  done
  fzx::help_page "$name"
}

# fzx::help_wanted <args...>: true when the words ask for help: -h or --help before any "--"
fzx::help_wanted() {
  local a
  for a; do
    case "$a" in -h | --help) return 0 ;; --) return 1 ;; esac
  done
  return 1
}

# fzx::help_readme: the README's usage block: the top-level page, plain and 100 wide, in a code fence
fzx::help_readme() {
  printf '```\n'
  NO_COLOR=1 FZF_PREVIEW_COLUMNS=100 fzx::help_page fzx
  printf '```\n'
}
