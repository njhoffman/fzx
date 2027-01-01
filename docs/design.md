# fzx design

fzx is a manager and wrapper for fzf "modules": self-contained folders that produce data, previews and
actions, which fzx launches with shared defaults, persistent session state, logging and statistics.

## Lessons from previous attempts

| Attempt | Runtime model | Where it stalled |
|---|---|---|
| `fzfmenu` (zsh) | `while` loop around `fzf --expect`; every mode/sort/toggle change kills and restarts fzf | One library probing for hook functions; modules not standalone or testable |
| `fzf` / `fzfer` (bash) | One long-lived fzf, piddir state, large inline transform strings | Never got past bootstrap; no module contract |
| `fzfg` (Go) | YAML compiled into `FZF_DEFAULT_OPTS` | No runtime, state or navigation; heavy validation infrastructure |

Each started with infrastructure and never fixed the process model or the module contract. Those two
decisions drive everything else, so they are fixed here.

## Decisions

1. **Core language: bash.** fzf callbacks are shell commands and module loaders import their source
   script. The module contract is plain executables, so the core can be ported later if needed.
2. **Manifest/config format: sourced bash.** No dependencies; layering is sourcing order. No schema
   validation (configs are code).
3. **Granularity:** a module is one domain (`git`, `ps`); subscreens are *modes* inside a module. Menu
   entries point at `module:mode`.
4. **Callback latency is a hard rule:** `fzx _cb` loads `core.sh` plus only the libs the handler needs,
   never the whole library.

## Process model

Every fzf callback (`reload`, `transform`, `preview`, `execute`) runs in a fresh process. The program is
therefore a coordinator plus many short-lived callbacks, and all state lives on disk in a session
directory.

On start, `fzx` creates a session and exports `FZX_SESSION=<sid>` before launching fzf. Callbacks inherit
it, so bind strings never interpolate state and stay short:

```
--bind 'start:reload:fzx _cb load'
--bind 'ctrl-r:reload:fzx _cb source'
--preview 'fzx _cb preview {1}'
```

All logic lives in bash functions behind `fzx _cb`, which are unit-testable. fzf also exports
`FZF_QUERY`, `FZF_KEY`, `FZF_POS`, `FZF_SOCK`, etc. to callbacks.

fzf is always launched with `--with-shell 'bash -c'` (the login shell may be zsh) and stdin from
`/dev/null`; data arrives through `start:reload`, so the first launch and a resume share one path.

Only the owner (below) runs fzf as a child. Every other launch (`--resume`, a mode restart, navigation)
`exec`s fzf, so a `become()` chain stays at constant depth (owner bash, then fzf) no matter how often the
user navigates.

The user's `FZF_DEFAULT_OPTS` / `FZF_DEFAULT_OPTS_FILE` are inherited. fzx and module options are passed
on the command line and therefore win where they overlap.

## Session directory

`$XDG_RUNTIME_DIR/fzx/sessions/<sid>/` (falls back to `$TMPDIR/fzx-$UID/fzx`).

```
meta/         one file per key: module, module_dir, cwd, owner_pid, owner_start, started_ms,
              args (NUL-separated), cache_key, root, parent (children only), keep (--keep);
              rewritten on every launch: modes (NUL-separated), persist, preview_layouts
              (tab-separated)
state/        one file per key, mutable: mode, query, pos (saved before every become()),
              placement, relaunch, current (root only: the tree's placement, a pending relaunch
              for a placement change, the session on screen), fresh (next load runs the source),
              layout (the FZX_PREVIEW_LAYOUTS entry applied last), preview_hidden (a preview
              hidden by hand, saved before every become())
data/<mode>   cached source output, one file per mode
data/store-<name>  what a source read, for its previews (fzx::store_keep, fzx::stored); never private text
children/     <hash(module, args)> -> child sid, so navigating to the same target reuses its session (a
              hidden mode's target is module:mode: its session has that mode alone)
fzf.sock      fzf --listen socket
```

One file per key (rather than one `key=value` file) makes concurrent callback writes safe without
locking, and makes the state inspectable with `ls`/`cat`.

### Session tree, ownership and lifecycle

Navigating to another module or subscreen creates a **child session** (`meta/parent`), and every session
in a tree records the root's id in `meta/root`. "Back" resumes the parent, so no separate history stack is
needed. Each session keeps exactly one module, its own cache and its saved query and cursor position, so
going back and forth costs a cache read.

The process that creates the root session is its **owner**. It runs fzf as a child (never `exec`), so it is
still waiting when fzf replaces itself through `become(...)`, and it applies cleanup when the whole chain
finishes. Processes started with `--resume` never clean up. The owner destroys the root and every session whose
`meta/root` is the root.

`--keep` / `FZX_KEEP=1` skips the cleanup and marks the root with `meta/keep`.

A source's temporary files come from `fzx::mktemp` (`$FZX_CACHE_DIR/tmp/PID.*`): fzf kills a reload that another
replaces, and gc removes those whose process is gone.

**Dead sessions** (owner crashed or its terminal was killed) are swept by `fzx gc`, which also runs
quietly before every new session. A tree is dead when its owner pid no longer runs *with the same start
time* (`meta/owner_start`, field 22 of `/proc/<pid>/stat`), so a recycled pid does not keep a tree
alive. Kept trees survive until `fzx gc --all`; children whose root is gone are removed too.

### Persist policies

Set per module with `FZX_PERSIST` in its `config.sh`; a user can override it per module in
`~/.config/fzx/modules/<m>/config.sh`. The resolved value is recorded in `meta/persist` at launch, so
callbacks need not load config.

| Policy | During the session | After fzx exits |
|---|---|---|
| `none` | no cache; every load runs the source | nothing |
| `session` (default) | `data/<mode>` | deleted with the tree |
| `cache:<ttl>` (`90`, `90s`, `5m`, `2h`, `1d`) | `data/<mode>` | also written through to `$XDG_CACHE_HOME/fzx/<module>/<cache_key>/<mode>` on every successful source |

`cache_key` is a hash of module, cwd and args, so "the same view" in the same directory reuses its data.
A load with no session cache serves a persistent entry younger than the ttl and seeds the session cache
from it; an older entry is refreshed by running the source. A failing source never touches either
cache. `fzx gc` removes persistent entries older than `FZX_CACHE_MAX_AGE_DAYS` (default 7).
A mode flagged `nopersist` in components.tsv stays at `session` under a `cache:<ttl>` module: its rows
follow the query (`files:grep`), so a later launch must not start with the last query's hits.

### Reloading and navigation

| Operation | Key | Mechanism |
|---|---|---|
| Hard reload | `ctrl-r` | `reload(fzx _cb source)`: rerun the source, rewrite `data/<mode>` |
| Soft reload | `alt-r` | `transform(fzx _cb nav resume)`: save query/pos, `become(fzx --resume <sid>)`; options re-resolved, data from cache |
| Mode change | `alt-0` / `alt-9` | `transform(fzx _cb mode next\|prev)`: `change-border-label`, `change-footer`, `reload`; fzf keeps running and keeps the query. When the mode left or entered has the `restart` flag, it restarts instead: `become(fzx --resume <sid> -m :<mode>)` |
| Go to module/subscreen | module-defined | `transform(fzx _cb nav goto <module[:mode]> [args])`: save query/pos, find or create the child, `become(fzx --resume <child>)` |
| Click the footer | mouse | `click-footer`: `transform(fzx _cb click)`: the mode or toggle clicked, or the next sort or scope (`FZX_HEADER_POSITION=footer`) |
| Back | `alt-left` | `transform(fzx _cb nav back)`: `become` the parent; `bell` at the root |
| Menu | `alt-o` | `transform(fzx _cb nav menu)`: `become` the menu in the session's path, else a new menu as a child, so `alt-left` returns; not bound in the menu. In tmux, `M-o` opens the menu in a popup unless the pane runs fzf, which then gets the key |
| Escape | `esc` (`FZX_KEYS[escape]`) | `transform(fzx _cb nav escape)`: `become` the parent; `abort` at the root. The root of a tree that is not kept binds plain `abort`, no callback (the owner's exit row records it). fzf acts on Esc after `ESCDELAY` ms, exported from `FZX_ESCDELAY` (25; fzf's default 100). Ctrl-C keeps fzf's abort behavior. Standalone modules keep fzf's Escape behavior. |
| Placement | `ctrl-^` | `transform(fzx _cb nav placement next)`: the next `FZX_PLACEMENTS` entry that can run here into the root's `state/placement`, save query/pos; inline/popup: `become(fzx --resume <sid>)`; into or out of a tmux pane (split, float): `state/relaunch` + `abort`, and the owner relaunches; `bell` when there is nowhere to go |
| Popup or inline | `alt-^` (`FZX_KEYS[popup_toggle]`) | `transform(fzx _cb nav placement popup-toggle)`: from a popup to inline, from anywhere else (inline, a split, a float) to the first popup entry of `FZX_PLACEMENTS` (none: a plain popup), as the placement key moves; `bell` where no popup can run. Terminals send ESC ^ for alt-shift-6 |
| Zoom | `alt-z` (`FZX_KEYS[zoom]`) | fzf's `toggle-zoom` (an inline `--height`, a popup); in a split or float fzx made, where fzf has the whole pane already, `tmux resize-pane -Z` on that pane |

**One redraw on a mode switch.** Actions that change how the list reads (`change-nth` for a search scope, `change-header-lines`)
apply to the old rows at once: they showed filtered by the new columns, and their preview ran, until the new list was in. With the
new list cached, `fzx::_nav_refresh` sends `reload-sync(...)+wait` instead of `reload(...)`, and fzf draws it all together. Not for a
list still to be made: while fzf waits nothing can be typed. A reload alone keeps the old rows by itself and needs neither.

**Placement** belongs to the session tree (`state/placement` on the root): `inline`, `popup[:OPTS]`, `fit`,
`split:DIR[,SIZE]` (DIR up/down/left/right) or `float[:OPTS]`. `fzx -m ps --popup[=OPTS]`, `--fit`,
`--split[=DIR,SIZE]` or `--float[=OPTS]` starts there; ctrl-^ cycles through `FZX_PLACEMENTS` (default
`inline split:down,40% popup fit float`), skipping entries that cannot run here (popups need tmux 3.3+ or
Zellij, splits tmux, floats a tmux with `new-pane`).

Floats are floating tmux panes (`tmux new-pane`), made by the owner like splits (`fzx::_fzf_pane`), not
fzf's `--popup`: inside one, `become()` keeps working as in a split. OPTS use the `--popup` syntax
(`[center|top|bottom|left|right][,W[%]][,H[%]]`), resolved to cells against the window's size, since
`new-pane` places a pane by its top-left corner. They are made with `-A` where `new-pane` has it (without, tmux
unzooms a zoomed window and leaves it so) and `-T`, the screen they open with. In a split or float fzf runs full-screen in the pane, so fzx passes `--height=100%`:
a `--height` from the user's `FZF_DEFAULT_OPTS(_FILE)` (`-1` is common, for a shell line above inline fzf)
would leave rows empty under its border. Inline launches keep the user's `--height`.

**Popup geometry.** A plain `popup` or `float` (no OPTS) is sized by `FZX_POPUP_LAYOUTS`, `MINCOLS:SPEC`
entries like the preview layouts: the entry with the largest MINCOLS at most the width of the whole tmux
window applies (`#{window_width}`, not the calling pane: popups and floats cover its splits; outside tmux
the terminal's width). SPEC is in `--popup` syntax. Modules set their own in `config.sh` (default
`0:center,100%` `140:center,90%,85%` `220:center,80%`). `FZX_POPUP_OPTS` / `FZX_FLOAT_OPTS`, when set, are
one fixed spec that wins over the layouts (a user's global setting, which no module undoes); with no
layouts, or none that fits, `center,80%`. Explicit OPTS (`--popup=OPTS`, `popup:OPTS` placements) win over
both. Every popup launch asks for the popup again, so a `become()` into another module opens at that
module's size; the width is read at each launch.

**Fit.** `fit` is a popup sized to its rows (lib/fit.sh), after fzf-tab's ftb-tmux-popup: as many rows as the
list has plus `FZX_PREVIEW_FIT_ROWS` (prompt, info, header, footer, borders), as wide as the widest display plus
`FZX_POPUP_FIT_COLS`, colors left out; for tab-separated rows only the `--with-nth` fields count, so hidden ids
do not widen it. A preview beside the list widens the popup by its share, one above or below adds its rows: the
module's `--preview-window` (fzf's `right,50%` without one) under the `FZX_PREVIEW_LAYOUTS` entry for the
popup's own width, which may put a side preview under a narrow list. The result stays between `FZX_POPUP_MIN`
(default `60 12`) and the window: unlike ftb-tmux-popup, whose minimum defaults to nothing, the popup does
not shrink to a few rows, and a window smaller than the minimum gets the window. The rows are measured where
they are known: the session's cached data for the view at launch, else the last measurement of the module and
view (`FZX_CACHE_DIR/fit/<module>/<view>`). A launch with neither opens at the plain popup's size with
`meta/fit_pending`; the source callback measures its rows on the way to fzf (a `tee` branch, only when the
launch fits) without waiting for the source to end: the first `FZX_POPUP_FIT_SAMPLE` (100) rows, or what has come
when no row has for `FZX_POPUP_FIT_WAIT_MS` (500) after the first (a stream, `tail -f`, a slow command). It caches
the measurement and tells the fzf on screen to `relayout` once, which restarts it at the fitted size. A launch that had a measurement is not resized as its list changes (ps's refresh would make it
jump). A module with few, known rows (menu, actions) sets `FZX_POPUP_FIT=1`: its plain popups fit, and `fit`
leaves its cycle, where it would be the same placement twice.

**Popups follow the window.** tmux does not resize a running popup when its window grows, and only clamps it
when the window shrinks, so the first popup launch of a tree in tmux sets a `window-resized` hook on the
caller's window (`window-resized[N]`, N from the root's id, recorded in the root's `state/resize_hook`;
the owner removes it on exit, and a hook whose tree is gone removes itself). The hook runs
`fzx _resized ROOT_DIR N PANE`, which waits `FZX_RESIZE_SETTLE_MS` (300) and acts only if the size held, so
a drag relaunches once, then posts `transform(fzx _cb nav relayout)` to the fzf on screen (the root's
`state/current`). relayout compares the popup's geometry, its spec and the window's size, with the one
its launch recorded (`state/popup_geometry`) and restarts it in place through `become()` when they differ;
the query and position are saved as for any navigation. Explicit popup OPTS follow the window too, since
their percentages do. Floats follow it without a restart: the owner records the float's pane and the
geometry it was made for on the root (`state/float_pane`, `state/float_geometry`) and sets the same hook,
and relayout resizes and moves the pane (`tmux resize-pane -x W -y H`, `move-pane -X X -Y Y`, measured
as `new-pane` measures, border included) when the geometry for the window's new size differs; fzf
redraws on the resize.

With `FZF_TMUX` set (fzf's shell integration setting, not `0`) and inside tmux, a new run without a
placement flag starts where `FZF_TMUX_OPTS` points, read in fzf-tmux syntax: `-p[W[,H]]` (and `-w`/`-h`)
a popup, `-d`/`-u`/`-l`/`-r` `[SIZE]` a split; no options, or none recognised, a popup (fzf's own
widgets default to `-d 40%`). Only the start: the placement key still cycles from there.

Popups are fzf's `--popup`, applied on **every** launch. This relies on observed fzf 0.74 behaviour that
the man page does not describe: a popup is two fzf processes, the original one in the caller's terminal
and one inside the popup, and `become()` from inside the popup is executed by the original one, in the
caller's terminal. A launch that did not ask for the popup again would therefore drop back inline. If a
later fzf runs `become()` inside the popup instead, `_placement` must skip `--popup` when already in one.
`just test-live` checks it (test/live.bats, "fzf: become() inside a --popup ..."): run it after every fzf upgrade.

Splits are made by the owner (`fzx::_fzf_split`): `tmux split-window -P -F '#{pane_id}' -c $PWD -v|-h [-b]
[-l SIZE]` running `fzx --resume <sid>` with its output and exit status in `split.out` / `split.rc` in the
session dir, which the owner prints once the pane is done. It does not poll: it blocks on `tmux wait-for
fzx-<sid>-<pid>`, which the pane's shell signals from an EXIT trap (fzf ended, or the pane was killed: tmux
hangs it up), as fzf's own floats do; tmux keeps a signal sent before anyone waits. A watchdog checks every
`FZX_PANE_WATCH` seconds (default 2) with `has-session -t PANE` and signals for a pane gone without its trap
(a SIGKILL); a pane closed by hand counts as an abort. Floats (`new-pane`) go the same way.
fzf-tmux is not used: it passes only `TERM` and the `FZF_*` options into the pane, while callbacks need
the whole environment, so the owner writes `export -p` (minus `PWD`, `TMUX_PANE`, ...) to `split.env` and
the pane sources it. The pane's fzx is not the owner, so it execs fzf, and `become()` inside a split pane
runs in that pane (checked with fzf-tmux on fzf 0.74): navigation works there like anywhere else. Only a
move into or out of a split needs the owner: the placement callback sets `state/relaunch` and prints
`abort`; when its fzf (or pane) ends, the owner relaunches `state/current` in the new placement, and
repeats while a relaunch is pending.

Navigation callbacks are `transform`s rather than plain `become`s so they can save `FZF_QUERY` and
`FZF_POS` first; a launch restores them with `--query` and `--bind 'result-final:pos(N)+unbind(result-final)'`. The border
label shows the path from the root (`ps:user > ps:user`) and the footer lists the modes with the active
one highlighted (only when a module has more than one mode).

## Module contract

```
modules/<name>/
  module.sh     loader: sources lib/core.sh and source.sh, defines <name>::opts; runnable directly.
                Optionally <name>::start_mode <mode> <var>: a launch that names no mode (no -m name:mode,
                no FZX_MODE) may start in another (todos: all when there is no TODO.md here), and
                <name>::mode_titles, filling FZX_MODE_TITLES[mode]: what the border title says for a
                mode instead of its name (todos: here is the project's directory, `todos:fzx`)
  components.tsv  optional: modes, toggles, sort orders and actions, one row each; see Modes
  source.sh     defines <name>::source [args]; prints lines. Runnable directly
  preview.sh    defines <name>::preview <fields>; runnable directly. Optionally <name>::debug: a
                section of its own in the debug view (f2)
  actions.sh    defines <name>::action <action> <items...> for its action rows; runnable directly
  config.sh     optional overrides of global config
  manifest.sh   optional: menu entries (<name>::manifest) and the <name>::applicable and
                <name>::summary hooks; see Menu. Optionally <name>::detect: whether piped lines are
                the module's (see Piping), with <name>::stdin_rows in source.sh
```

Each script defines namespaced functions and ends with a guard so it is both importable and executable:

```bash
[[ "${BASH_SOURCE[0]}" == "$0" ]] && ps::source "$@"
```

Callbacks source these scripts inside a function, so module scripts must declare globals with
`declare -g` (plain `declare -A` would be local to the loader). Stderr from `source`, and from an `action` without the terminal, goes to the
log; stderr from `preview` shows in the preview window. A prompt therefore goes through `fzx::tty_read`: `read -p` and
readline's echo write to stderr, so a bare one shows nothing and puts what is typed in the log.

The fzx module's hooks are `fzx::opts`, `fzx::source`, `fzx::preview` and so on, in the library's namespace: lib/
defines no function named for a hook (test/snapshot.bats checks the list), and the module's own helpers are `fzx::_fm_*`.

Functions that return through a variable name (`fzx::session_label label`) prefix their locals with `_`,
because bash's dynamic scoping would otherwise let a same-named local swallow the result.

### New-module checklist

What a module ships with, beyond the scripts above:

- **Components**: modes, toggles, sort orders and actions in `components.tsv`, each with a description
  (f1 lists them). Order toggles by how often they are used: alt-1 .. alt-8 follow the table, counting only the mode's own. Copies and
  other silent actions whose effect is not visible get the `notify` flag (the copy built-ins have it); test/components.bats
  holds the few that need none. Where the rows' ids are numbers, `FZX_NOTE_ITEMS_FOR[copy]='{+2}'` in the opts hook says
  which field a copy's note names (passed after `$FZX_CONFIRM_SEP`, as a confirm's items are; the action never sees it).
- **Preview**: `preview.sh` draws from the item's fields, colors through `FZX_COLORS` (no hard-coded
  escapes, nothing that reads as bright yellow), icons through `fzx::icon` / `fzx::icon_label`. Its layout:
  `fzx::pv_title TEXT [NOTE]` (bold, cut to the width, a blank line after), then `fzx::pv_kv LABEL VALUE ...`
  (lib/pv.sh: labels padded to the widest, dim; values wrapped to FZF_PREVIEW_COLUMNS under their column). `NO_COLOR` needs no
  check of its own: fzx strips the SGR escapes from every module's rows and previews (`fzx::sgr_strip`, in the
  source and preview callbacks and `fzx rows` / `preview-item`), so a tool's `--color=always` is fine too.
- **The item**: `FZX_ID_NTH` in `config.sh`, the fields whose value is unique to a row (its id).
- **Preview layouts**: `FZX_PREVIEW_LAYOUTS` in `config.sh`, tuned to the content: long lines (logs,
  diffs, man pages) want the preview below on narrow terminals and wide on the right; short details
  (colors, tasks, keybindings) fit a right preview early, unless the rows themselves are what is read (ps
  command lines keep the whole width until 220). Breakpoints compare with `$FZF_COLUMNS`, 4 less than the
  terminal (fzx's border): a 120-column terminal is 116 to them, so an entry meant for it starts at 110 or
  so. Content that reads wide (logs, diffs, pane captures) also gets a larger `FZX_POPUP_LAYOUTS`. Check
  each live at 80, 120 and 200 columns.
- **Other people's text**: rows and previews of text from elsewhere (messages, page titles, commands) pass
  through `fzx::glyphs_plain` (lib/core.sh; display fields only, never ids): fzf and tmux count a variation
  selector, skin tone, zero-width joiner or keycap differently, and the row pushes the border out of line.
- **Keys**: the same verb takes the same key in every module. alt-x removes or deletes (forget, uninstall, drop);
  ctrl-x stops or kills what is running (a container, a unit, a process, a run, a window). A kill, or the quit of
  an editor that may be someone's in another window, asks first (`confirm`, or `asks` when it asks itself).
  rename is alt-R, edit ctrl-e, run and rerun alt-enter, new and add alt-N (shift: alt-n marks), follow a log ctrl-l, save alt-s and reset
  alt-X (test/components.bats checks them); next and previous (a song, a track) alt-. and alt-,. alt-R is free for
  another verb in a module with no rename (git's revert, displays' rotate). alt-n and alt-p mark items (moving
  down and up) on every screen: they are in FZX_RESERVED_KEYS, and no module takes them.
  alt-a widens a list to all (displays' disconnected outputs, history's every run, docker's and aws' stopped ones):
  a list that opens narrowed has an `all` toggle, never a toggle that narrows on alt-a.
  A rescan (a source's cache built again: repos, tasks, claude, shell's completions, kdeconnect's devices) is the
  reload key: its row's key is `reload`. A hint names a key through `fzx::key_hint`, never in its text, and a key
  shown anywhere goes through `fzx::key_label` (FZX_KEY_STYLE). `--header` holds context, never key hints: f1 and
  the actions menu list the keys.
  ctrl-o drills into the item (a child list: a process's children, a repository's git, a video's formats), alt-d
  browses its files, alt-O opens it outside fzx (the browser, a tmux workspace), and alt-Y copies a second form of
  it (ctrl-y being the first).
- **Columns**: a list with columns has a header row through `fzx::header_print` (lib/header.sh), and a sort for
  each mode that has one. Ages are short and newest first (`fzx::age_short`, awk `age_short()` from
  `FZX_AWK_AGE`); padding counts screen cells, not characters (`cells()` and `cell_pad()` from `FZX_AWK_CELLS`,
  awk under a UTF-8 locale), so wide characters and emoji keep the columns after them in place.
- **Empty lists**: a list with nothing to show says why in a note row, never blank: `fzx::note_row [-z] N
  MESSAGE` (N empty id fields, then the message, dim; after any header row) or `... | fzx::or_note N MESSAGE` (the
  list, or the note when nothing came; `-h H` when its first H rows are the header's), or `fzx::noted N MESSAGE
  COMMAND...` to keep the command's status; test/empty.bats lists every mode with nothing to show. A search mode with no query says what to type. Its ids are empty, so `fzx
  rows` skips it and actions get what an empty list gives them. A failure (no daemon, no access) exits non-zero
  with the reason on stderr, which the footer shows; docker keeps a note row too, since the footer note fades.
- **Icon and menu color**: `FZX_ICON` and `FZX_COLORS[<module>_icon]`; modes with an icon of their own in
  `FZX_ICON_MODES` and `FZX_COLORS[<module>_icon_<mode>]`.
- **Menu**: `manifest.sh` with an entry per mode worth listing, `<module>::applicable` when the module
  needs a tool or a place (a git repository), and `<module>::summary` lines that stay within
  `FZX_SUMMARY_TIMEOUT` (and the manifest within `FZX_APPLICABLE_TIMEOUT`); slow counts belong in the
  cache, not in the summary. `<module>::summary_global <target>` succeeds for entries whose summary is the
  same in every directory (most modules: the machine, a server, an account), so it is cached once for all;
  leave it out where the directory matters (files, git, this repository's issues). A module whose summaries
  are slow by nature sets its own `FZX_SUMMARY_TTL` / `FZX_SUMMARY_TIMEOUT` in config.sh (aws: 3600 / 15).
  `FZX_MENU_GROUP` in config.sh, one of the menu's `FZX_MENU_GROUPS`
  (files, shell, development, system, terminal, other; test/menu.bats checks it).
- **Tests**: `test/<module>.bats` through `setup_fzx`: the source per mode and toggle (with stubbed tools
  where the real ones are not on every machine), the preview, the actions, and the bindings under fzx.
- **Docs**: a paragraph under Modules below, a CHANGELOG entry, the module in TODO.md's status line, and
  `just man` (man/fzx.1 lists every module and mode; test/manpage.bats fails until it is regenerated).

Every module has these parts (checked 2026-11-03); the actions menu keeps the global preview layouts, as it
shows the parent screen's rows.

### Modes

Modes (and the other components, `docs/components.md`) are rows of the module's `components.tsv`:

```
# kind  name  key  description                              flags
mode    user  -    your processes, busiest first            default
mode    all   -    all processes, busiest first             -
mode    tree  -    process tree (input order: sorting off)  restart
```

Columns split on tabs or runs of 2+ spaces; `key`/`flags` may be `-`. An executable table is run and its
output read (dirs lists only the modes whose tool is installed, files the trash action only with a trash
tool). Such a table prints every row when `fzx::comp_all` is true (`FZX_COMPONENTS_ALL=1`, set by `fzx _man`),
so the man page lists every mode whatever the machine building it has installed; test/manpage.bats builds it
on a PATH of basic tools alone. `~/.config/fzx/modules/<m>/components.tsv`
replaces rows by kind+name (`=` keeps a field, the flag `off` removes the row, new names are added). The
resolved table is stored in `meta/components`, so callbacks read it without config. Without mode rows a
module has the single mode `main`; the row flagged `default` (else the first) starts; a mode row with a key
gets a binding straight to that mode. A mode flagged `hidden` is left out of the cycle and only opened by
name (`-m git:commit`, or `fzx::nav goto` from a drill-down key); a session opened in one has that mode alone.
An action's description may be scoped by mode, "; "-separated parts of the form `MODE[, MODE]: text`
(`status: stage the files; stash: pop the stash`): the f1 help and the actions menu show the current mode's
part and leave the action out in modes no part names (`fzx::mode_desc`). A part starts only at a "; " followed by mode names and ": "; any other "; " is part of the text (`(asks soft or mixed; hard with ...)`), and test/components.bats checks that every scoped row in the modules names modes its table has. One key then serves as a verb
whose meaning follows the mode.

The current mode is exported as `FZX_MODE` to the source, preview, action and opts hooks, so a script reads
it the same way under fzx and standalone (`FZX_MODE=tree modules/ps/source.sh`). Select it with
`fzx -m ps:tree`. Mode names match `[A-Za-z0-9_-]+`.

The `restart` flag marks a mode that needs options fzf cannot change while running; entering or leaving
it restarts fzf (query kept). fzf only has `toggle-sort` and does not export the sort state (the user's
own `ctrl-s` toggles it too), so `ps` marks `tree`, which needs `--no-sort`.

Options a running fzf can change need no restart: a module whose modes or toggles differ only in its
header or in whether fzf filters (`--disabled`) defines `<module>::refresh` in its module.sh. After an
in-place mode, toggle or sort change, `fzx::_nav_refresh` sources module.sh (`fzx::module_main` returns when
sourced) and calls it with the new `FZX_MODE`, `FZX_TOGGLES`, `FZX_SORT` and the session's `FZX_ARGS`; it
sets `FZX_REFRESH_HEADER` (the new header; unset leaves it), `FZX_REFRESH_SEARCH` (`on` or `off`:
`enable-search` / `disable-search`; empty leaves it) and `FZX_REFRESH_CHANGE` (`on` or `off`: `rebind(change)` /
`unbind(change)`, for a mode that reloads as you type: the module binds change at launch in every mode, with
`start:+unbind(change)` where it does not apply; empty leaves it). packages uses it for search. Options fzf
cannot change while it runs still need the `restart` flag: files:grep, ps:top, ps:tree. `--with-nth` is not
one of them (`change-with-nth` since fzf 0.70.0, given a `--with-nth` at launch; `transform-with-nth`), but
`--accept-nth`, `--scheme` and `--keep-right` are, and sorting: files:grep's rows have a line field the path
modes lack, which every action's arguments (`FZX_ACTION_ARGS`, baked into the binds) and the preview depend
on, and the path modes score with `--scheme=path` and keep the right end in view. In the footer position the header goes out as
`change-header`, in the header position into `meta/header`, which the header callback draws under the
component line. A failing hook is logged and the refresh goes on without it. github builds its header in
`github::header` for both the launch and the hook, so no github mode or toggle restarts fzf.

Lists whose order is a ranking (frecency, recency, priority, the screen) keep fzf's sorting on with
`--tiebreak=index`: the best matches rise to the top and equal ones keep the list's order, and with no
query the list shows as it came. After a `--scheme`, which sets its own tiebreak, the option has to come
later to win. Only an order that is the content itself (ps's tree) turns sorting off.

A mode that went to another module keeps its old name: the module's `moved.tsv` has a line `MODE  MODULE:MODE  [ARGS...]`
for it, which `fzx::moved` (lib/core.sh) follows wherever a `MODULE:MODE` is opened (a launch, `nav goto`, a history entry,
`fzx rows`, `fzx help`); the arguments given come after the line's own (`tmux:styles` is `tmux-env:options --kind styles`).

### Toggles and sort

`toggle` rows are independent switches (flag `on` = on at start; flag `values=A+B+C` gives one several states, its key going
off, A, B, C and off again, `on=B` the one it starts at: `FZX_TOGGLES` then has `NAME=B`, the footer `NAME:B` (`B` alone with the flag `bare`), and
`fzx::comp_value` reads it), `sort` rows the sort orders (flag
`default`, else the first). They reach every module script as `FZX_TOGGLES` (the names that are on,
space-separated) and `FZX_SORT`, exactly like `FZX_MODE`, and live in `state/toggles` / `state/sort`;
standalone runs take them from the environment. A toggle row's key flips it, and so does alt-1 .. alt-8 by
the toggle's place among those the mode on screen has, as the footer shows them (`_cb toggle +N`: the bindings stay across
modes, so the callback counts), and alt-! .. alt-* (the digit's shifted symbol on a US layout, alt-shift-N; fzf cannot bind ctrl-digits, so a terminal can send Ctrl+Shift+N as these, and Ctrl+N as alt-N; tmux could translate Ctrl+N in a pane, but a popup gets its keys from tmux directly, past every binding, so only the terminal reaches popups) (`FZX_TOGGLE_DIGIT_KEYS`; a key another row or `FZX_KEYS` has is skipped: alt-^ is the popup toggle); f11/f12 (`FZX_KEYS[sort_prev]`,
`[sort_next]`, which also has ctrl-_) cycle the sort when there are two or more, and a sort row's key selects it. Changes reload
in place (`transform(fzx _cb toggle NAME)`, `fzx _cb sort next|prev|NAME`); a row flagged `restart` restarts
fzf instead. The cache key is the view, not just the mode: `<mode>[+<toggles on>][@<sort>]`
(`data/all+kernel@mem`; `#header` appended for a view with a header row, and `%V` when the module's opts
write a path-safe V to `meta/view`: files keeps a hash of its alt-a flags there), so each combination is cached
once. A sort row flagged `desc` orders its column's values from the largest (most stars, the newest
date); the header row's arrow points down for it (`FZX_SORT_DESC`). The footer shows modes, toggles and the sort
key, active ones highlighted (`FZX_COLORS[toggle_on|toggle_off|sort]`).

`--freeze-left` (`FZX_FREEZE_LEFT`, 1 by default, 0 for none; a module's own option wins) counts fields of the
displayed text, and a row's display is one field, so on its own it would do nothing. `fzx::_freeze_opts`
therefore, under a session and without `--read0`, turns `--with-nth=K` into `--with-nth=K,-1` (and `--nth=1`
into `--nth=1,2`), adds `--tabstop=1` and records K in `meta/freeze`; `fzx::freeze_rows`, between the source and
fzf or the cache, then cuts field K at the space `FZX_FREEZE_COLS[mode]` or `FZX_FREEZE_COL` names (`gap`,
`gap2`, `word`, a column, `nbsp`, `none`) and appends what follows as a new last field. The tab takes the replaced
space's column, so nothing shifts, and every field a binding reads keeps its number. The display is whole again
for what needs it: copy-line rejoins it and tmux's preview takes `{-1}`. The cache key gets `~K`.

A click on a column of the header row sorts by it: `click-header` runs `fzx _cb sort click`, and
`fzx::_nav_clicked_sort` matches the word under the click, its arrow dropped, against the mode's sorts, by a sort
row's flag `column=NAME[+NAME...]`, else by its name in capitals (`name`, NAME). fzf names the field clicked, and a
display is one field, so the word comes from the place of the click in the header row: the first row of the view's
data, or of `state/header_row`, which `fzx::_cb_header_row` keeps for a source that is not cached. The column the
list is sorted by already does nothing.

`scope` rows are the search scopes: which columns the query matches, as fzf's `--nth` in the flag `nth=N` (fields
of the row as `--with-nth` shows it; several as `nth=1+3`; every column without one). `FZX_KEYS[scope]` (alt-q)
cycles them where a mode has two or more, a row's key picks it, and the component line names the current one. It is
kept in `state/scope`; `fzx::nav_scope` answers `change-nth`, with no reload, and the sources never see it, so it is
not part of the cache key. Rows may be scoped by mode as sorts are; a mode switch sets the new mode's columns
(`..` where it has none). A row's columns must be fields to be told apart: history gives the host one, ps has fzf's
whitespace fields, and git log's are the two that `FZX_FREEZE_COLS[log]=nbsp` splits at the no-break space its
source draws after the author (so it lists none under `FZX_FREEZE_LEFT=0`).

A toggle, a sort and the reload key also keep the marked items marked (`reload-sync`, only while some are: the old
rows stay until the new list is complete); an action's reload drops the marks, so that it is not done twice to them.

Reloads keep the cursor on its item: `FZX_ID_NTH` in a module's `config.sh` (`FZX_ID_NTHS[mode]` for a mode
flagged restart) names the fields that identify a row, opts_build passes them as `--id-nth`, and
`fzx::reload_action` puts `transform([[ ${FZF_POS:-1} -gt 1 ]] && echo track-current)` before the reload, so the
first row stays the first. A caller whose reload brings another list passes `moved` (a mode switch, a search),
as do the watchers that post `track-current` themselves. fzf blocks typing until the item is found again or the
list is read. The ids must be unique among the rows, since fzf takes the first match; capture, whose rows are
text off a screen, sets none.

A toggle row's description may be scoped by mode too (`params: exported ones only`; `fzx::comp_toggle_names`): it shows in
the footer only in the modes it names, its key does nothing elsewhere (fzf keeps its bindings across modes,
so it stays bound; `ignore`), and it stays out of those modes' cache key, so turning it on elsewhere
does not make them read their list again. Its state is kept for when you come back.

A sort row's description may be scoped by mode as an action's is (`branches: last commit first`,
`mine, starred: most stars first`): the row then exists only in the modes it names
(`fzx::comp_sort_names`), and a mode no row names has no sort (`FZX_SORT` empty, no footer item, f11/f12
do nothing; ps's tree, whose order is the content). The default is the row flagged `default`, else the
first, among the rows the mode has. A scoped description must name modes that exist: one naming only
modes the table lacks applies everywhere, so computed tables print such rows only with their mode (dirs'
bookmarks).

Sources draw the column a list is sorted by in `FZX_COLORS[sorted]` on top of the column's own color.
`fzx::config_load` derives it from `FZX_SORTED_STYLE` (decoration names, default `underdashed`) and
`FZX_SORTED_UNDERLINE_COLOR` (default `#6e6e6e`) unless a layer sets it; it may hold colons (`4:5`), so
anything stripping SGR must allow `[0-9;:]`. It is drawn in the text and not its padding, header included
where there is one. It is done in the source and not with fzf's `change-nth` and `--color nth`, because `change-nth` also narrows what
the query matches to that column.

`FZX_SORTED_SHOW` picks where the sort shows: `header` (the default), `rows` (the above, no header rows)
or `both`. With
header or both, a view that has a sort (`fzx::sort_header_on`: the mode has one and the module marks a
column, `FZX_SORTED_COLUMNS` not 0; files and todos set it to 0) gets a header row, and lib/components.sh
exports `FZX_SORT_HEADER=1` with the view: opts_build adds `--header-lines=1` (unless the module always has
one, ps and network) and the source prints the row first, before anything that could fail into a row of
its own (github's error rows), and before any sort or filter its rows pass through. lib/header.sh builds it:
`fzx::header_print [-z] <hidden fields> <sorted name> NAME WIDTH RIGHT...` for sources in bash (empty id
fields, cells one space apart, an empty 0-wide cell for a two-space gap, a `\t` cell for a field break,
`-z` for `--read0` lists), `fzx::header_vars` (`hcell`, `hwidth` in `FZX_HEADER_AWK`) for sources that size
their columns in awk. Cells are padded like the rows' columns (a label wider than its column would shift
the rest: github's issue count, 5 wide without its icon, is OPEN then), colored in the text only:
`FZX_COLORS[header_column]` (from `FZX_HEADER_COLUMN_COLOR`, default `#007e95`; "" leaves fzf's own `header`
color) and, for the sorted column and its arrow, `[header_sorted]` (`FZX_SORTED_HEADER_STYLE`, default
`bold underline`, and `FZX_SORTED_HEADER_COLOR`, default `#00d7ff`).
The arrows are `FZX_SORTED_ARROWS` ("ascending descending", default `↑ ↓`; "" for none). Under header the
rows' `FZX_COLORS[sorted]` is 24, so they stay plain. A mode switch between a mode
with a header row and one without adds or drops the line in place (`change-header-lines`, fzf 0.75; `fzx::mode_has_header`
in `fzx::nav_mode`). tmux pads its sessions, windows and panes into columns only when there is a header row.
Sorted columns: ps (cpu, mem, age, pid), docker containers (state, name)
and images (created, size, name), tmux sessions, windows and panes (order, recent: an activity age column,
name), systemd (name, state), recent (rank: the score, path), dirs bookmarks (name, path), logs files
(recent, size, name), git (status, diff, commit: path, state; log: recent, author; branches: recent, name, upstream; tags: recent, version; stash: recent, branch; reflog: recent, action; worktrees: path, branch), github mine and starred (listed: mine's push age,
stars, name), repos (recent, name), history (recent: the age, frequent: the count), claude (recent, name),
cron (next), colors (number, name, hue, from, author; header only), browser history (recent: the date; header only) and packages (name, apt's size). files (path,
modification time) and todos (urgency, updated) sort without a column to mark.

### Actions

`action` rows name what can be done to the selection; `lib/actions.sh` turns them into bindings. Flags:

| Flag | Binding |
|---|---|
| `silent` | `execute-silent`: no screen change (signals, database updates) |
| `foreground` (default) | `execute`: the action gets the terminal (editors, sudo, followers); one that fails waits for a key ("failed (exit N), press a key") before fzf draws over what it printed (`fzx::follow` runs a follower: ctrl-c is no failure), unless it paused itself with `fzx::pause [rc]` (lib/core.sh: no rc always, an rc only when it is not 0; nothing off a terminal) |
| `become`, `print` | `become`: fzf is replaced by the action, whose output is fzx's result |
| `reload` | `+reload(source)` afterwards |
| `restart` | `+transform(nav restart)`: the interface restarts with fresh data (standalone: reload) |
| `confirm` | ask `[y/N]` on the terminal first (in the callback; standalone in the binding); runs in the foreground |
| `asks` | the action asks on the terminal itself (`fzx::confirm`, e.g. one question per kind of target, as git's drop of local and remote branches); listed as asking first and run in the foreground, but fzx asks nothing |
| `default` | also bound to enter; without one, enter prints the selection as before |
| `builtin` | fzx's own (`lib/builtin.sh`), not the module's `actions.sh` |
| `background` | under fzx, `bg-transform(fzx _cb notify NAME ARGS)`: the list stays usable while it runs, the footer says when it is done, and with `reload` (or `restart`) the callback's answer reloads (restarts) only then, the loading prompt showing meanwhile (repos' rescan, ~10s). Not with `confirm`, `asks`, `become` or `print`; standalone it is `silent` |
| `notify` | silent, and under fzx `transform(fzx _cb notify NAME ARGS)`: the callback runs the action, puts "copied ITEM", "copied N items" or "✓ DESCRIPTION" (on failure "✗ NAME failed: first stderr line") in the footer and brings the component line back after `FZX_NOTIFY_SECONDS` (`bg-transform(sleep N; fzx _cb footer SEQ)`, from the state then: only the latest note's timer restores it, and no `bg-cancel`, which would drop the other background results, a refresh's reload among them). The `copy` and `copy-line` built-ins always notify |

**Enter, print and pickers.** On a module's screen enter runs its `default` action when it has one; without
one it prints the selection (fzf's accept). `FZX_KEYS[print]` (ctrl-], reserved for fzx) prints the selection
and closes on every screen but the menus, whatever enter does there. fzx runs as a picker when the caller
wants what it prints: `--print`, or `FZX_PRINT=1` in the environment (the zsh widgets set it in `fzx-run`,
a caller of yours); then a default action that does not print is left off enter, which
prints, while one flagged `print` (history's insert) keeps it. Being an environment variable, it reaches the
callbacks and every screen of the tree. The tmux `M-o` popup is not a picker: enter acts there, and ctrl-]
hands the selection to the popup script, which pastes it into the pane.

**Output: --to and --loop** (lib/output.sh). Both make fzx a picker (`FZX_PRINT=1`) and bind enter and
`FZX_KEYS[print]` to `fzx _cb output`, on every screen of the tree but the menus, and not where the module's
opts hook bound enter itself (it keeps it); standalone they do nothing. A hook that sets `FZX_OUTPUT_ENTER_ASKS=1`
keeps its enter and gets the sending action in the screen's `meta/output_enter`, for its own enter callback to
answer with where enter means "pick" (glyphs: on a glyph; in blocks enter still opens the block).

- `--to TARGET`: the selection goes into a tmux pane as a bracketed paste (nothing runs), `--submit`
  (`FZX_OUTPUT_SUBMIT=1`) presses Enter after it, the text then without its last newline. TARGET is a pane
  id, any tmux target (`SESSION:W.P`, `{last}`), or `left|right|up|down`: the neighbour of the pane fzx
  starts in (`$TMUX_PANE`; from a popup or float the pane that opened it), the nearest pane sharing rows
  (columns) with it, the one sharing most when several are as near; floating panes are left out, and so
  are panes carrying a `FZX_OUTPUT_SKIP_MARKS` pane option (default `@test_progress`: test-progress's pane,
  split off Claude's, between it and the todos picker), so the pane beyond is found. bin/fzx
  resolves it once, into `FZX_OUTPUT_PANE` (an environment variable, so callbacks and later screens see it):
  a pane id stays the pane's when it is moved, swapped or broken out, so the text follows it. Inline, fzx's
  own pane is refused. Each send loads a buffer of its own (`fzx-out-PID-RANDOM`), so sends close together
  cannot overwrite one another; a send that closes fzf (enter without `--loop`, ctrl-]) hands the paste to
  the server 0.3s later, as todos `--paste` did, since a popup's caller may still be busy opening it.
  todos `--paste PANE` is `--to PANE` now.
- `--loop` (`FZX_LOOP=1`): enter's `transform(fzx _cb output loop ...)` sends: the selection goes out, the
  footer says so ("✓ sent to %12 (3)", or why not, keeping the selection), then clear-selection and a
  reload; ctrl-] sends and closes, esc quits. Without `--to` the lines go to the root's `out` file and the
  owner prints them: streamed while fzf runs when its stdout is not a terminal (`tail --pid=OWNER -f`, which
  prints the rest and exits once the owner is gone), else all at once when fzf closes, since lines on the
  terminal would land on fzf's screen.
- The Claude Code pane (`FZX_OUTPUT_CLAUDE=1`, todos' config): a launch in tmux with no `--to`, no target
  the opts hook set (todos `--paste`) and not `--print` alone (`--loop` given counts as no target) sends to
  the window's pane whose `pane_current_command` is `claude` (or `X.Y.Z`, a native install's binary), as
  `--to PANE --loop`; in a popup (fzx's popup or float, a tmux
  display-popup: tmux 3.9 makes it a floating pane, `pane_floating_flag`, an older one leaves TMUX_PANE unset)
  as `--to PANE` alone, so the popup closes after the send. With several Claude panes the one whose directory
  is in the git project of `FZX_OUTPUT_CLAUDE_DIR` (todos `--dir`, else here) wins, and none when that leaves
  none or several; inline, fzx's own pane is no candidate. `FZX_OUTPUT_LOOP=1` (todos' config) makes
  `--loop` the default on top of that: in a popup too, with a `--paste` target, and with no Claude pane
  (enter prints and the list stays); `--print` alone stays a one-shot pick. `fzx::output_auto` decides on the tree's first
  launch only (`state/output_auto`) and writes the root's `state/output_pane` and `output_loop` as the keys
  below do, so those keys stay the user's for the rest of the tree.

Both can change while fzf runs, for the whole tree: `FZX_KEYS[output_target]` (alt-G) shows tmux's pane
numbers over fzx's pane (`display-panes -P`, a pane mode in tmux 3.9 that prints the pane picked; esc keeps
the target) and makes the pane picked the target, fzx's own refused inline; `FZX_KEYS[output_loop]`
(alt-A) turns the loop on or off, the title's mark with it. On every focus change a `bg-transform` checks
the target is still there (`fzx _cb output check`, one `tmux display-message`); when it is gone, or a send
finds it gone, the target is dropped, the footer says so for `FZX_NOTIFY_SECONDS`, and enter prints from
then on (collected in the root's `out` file, printed when fzf closes). The changes live on the root, in
`state/output_pane` and `state/output_loop`, read over the launch's environment by `fzx::output_state` in
every callback and launch of the tree. So that the loop can go off at runtime, enter is always
`transform(fzx _cb output loop ...)`: with the loop off it answers with the closing `become()` kept in
`meta/output_close`. The keys and the check are bound on every screen of a tree launched with `--to` or
`--loop`, even after both were turned off.

The screen says so: with `--loop` the border title ends in the `loop` icon (nf-md-infinity) in
`FZX_COLORS[title_loop]`, kept in `meta/title_marks` so the in-place refreshes after a mode or toggle change
(`fzx::session_title`) keep it; with `--to` the info line ends in the `output` icon (nf-md-console_line) in
`FZX_COLORS[output_target]` and the pane id, subdued in `FZX_COLORS[output_pane]` (`(gone)` after it when it
is not there), through an `--info-command` that prints `$FZF_INFO` and the mark, written into the command
(launched only with a target). fzf runs it on every info update and waits for it, so it starts nothing but
the shell; tmux is asked once per launch, and again when the target changes (picked, or dropped as gone),
whose callback answers with `change-info-command(...)` holding the new mark (fzf redraws the line at once),
or `change-info-command()` for fzf's own line when there is no target now. Screens that send nothing (the menus, a module's own enter) show neither; on a
module's own enter a `start` bind says in the footer that the flags do nothing there.

What goes out is what accept would print: the `--accept-nth` fields, its template included (`{1}:{2}`), or
the whole row. fzf's placeholders ignore `--accept-nth`, so `meta/accept` holds the template and the
binding passes `{+n} -- {+E}...`, one placeholder per expression; the callback fills the template in per
row. A default action flagged `print` (history's and snippets' insert) sends what it prints instead, and so
does the action the module's opts hook names in `FZX_OUTPUT_ACTION` (tasks' `line`: the command line, when a
pane is the target; printed, a task stays `project:task`). The text ends with a newline unless the opts hook
sets `FZX_OUTPUT_NEWLINE=0` (tasks: the cursor stays on the pasted command), kept in `meta/output_newline`
so the screens after it set their own.

**Go.** The `go` built-in (lib/go.sh) is the default action of the screens whose rows are paths: files
(grep: `{1}:{2}`, the focused match at its line), recent, dirs, repos and todos (its `todos::go_targets` hook
turns an item id into `FILE<tab>LINE`). It is not in `config/components.tsv`: a module opts in with its own
row, `action go - ... default,become,builtin`. A text file opens in `$VISUAL`/`$EDITOR` (several: all of
them, at the first one's line), a directory becomes the shell's, anything else (a binary, a URL from a hook)
is `xdg-open`ed at once, detached, so it outlives a popup. Files and directories need the terminal fzx was
started from, which fzf in a popup, a split or a float does not have, so the action only records them in
the root's `state/go` and the owner carries them out once fzf is gone (`fzx::go_pending`, after the
relaunch loop in `fzx::run_new`; standalone, the action does it itself):

- From the tmux `M-o` popup (`FZX_ORIGIN_PANE`, from fzx-popup.sh): when the pane runs zsh and has the pane
  option `@fzx_zsh` (shell/fzx.zsh sets it to its go key in hex), the command line `builtin cd -- DIR &&
  EDITOR +LINE -- FILE...` goes into the pane's `@fzx_go` and the key is sent: `fzx-go-widget` sets what
  was typed aside (push-line), runs the line, and the typed text comes back. Any other pane (claude, nvim, a
  shell without the integration) gets a new window after it, in the directory (or the first file's,
  running the editor).
- Inline: the editor runs on the terminal. A process cannot change its shell's directory: zsh's `fzx`
  function (shell/fzx.zsh) passes `FZX_GO_FILE` and cds where fzx writes there; without it the directory is
  printed, as enter printed it before.

Before either, files go to an nvim already running (`fzx::go_nvim`, `FZX_GO_NVIM`): the one fzx runs in
(`$NVIM`, its `:terminal`; the file opens in the window before the terminal's), else one in a pane of the
tmux window of the pane fzx was started from (`FZX_ORIGIN_PANE`, else `TMUX_PANE`; `session`: any window of
its session, that window's first). Its server is found by the socket its process listens on, whatever its name
(`ss`, lib/nvim.sh: `nvim --listen`; without ss, `$XDG_RUNTIME_DIR/nvim.PID.N`), where the process is a pane's or
under it (one `ps` walked up). Several: the origin pane's own, the window's active
pane, its last one, then tmux's order. `nvim --server S --remote-send` gets `<C-\><C-n>` (out of insert or
terminal mode) and `:exe 'badd '.fnameescape(...)` for the rest, then `:exe 'edit +LINE '.fnameescape(...)`
for the first file, and its pane is selected. None found, `off`, or the keys refused: the editor as above.
A directory still goes to the shell.

The key `reload` in an action row is fzx's reload key (`FZX_KEYS[reload_hard]`, ctrl-r): `lib/components.sh`
resolves it and flags the row `reload-key`, and `lib/actions.sh` drops fzx's plain reload from the help, so
the row takes the key without the bound-twice warning (a module whose source reads a cache: repos' rescan,
which ctrl-r would otherwise only re-read).

Built-ins come from `config/components.tsv` and every module gets them, listed after its own rows:
`copy` (the ids, `{+s1}`), `copy-line` (`{+}`) and `view` (the module's preview of the item in `$PAGER`).
Clipboard: wl-copy, xclip, xsel, pbcopy, else tmux's paste buffer. A module row of the same name replaces
a built-in, and the flag `off` removes it from the help and the actions menu (the menu and actions modules switch
all three off). The yank keys stay bound in every session even so: ctrl-y and alt-y copy `{+s1}` and `{+}` with the
footer's report (lib/opts.sh), so a key bound in FZF_DEFAULT_OPTS, which may copy hidden fields, never reaches one.

Arguments are fzf placeholders appended to `fzx _cb action NAME`: `FZX_ACTION_ARGS` (default `{+s1}`, whose `s`
keeps a field's own blanks, which fzf trims; `{+1}` without a `--delimiter`, where blanks only pad columns) for the module's actions and `FZX_ACTION_ARGS_FOR[name]` for one action, built-ins included, both set in the
module's opts hook (it can depend on the mode). `view` takes the arguments of the module's `--preview`
callback. git passes its module args (`$a {+s1}`), logs `{1} {2}`, files in grep mode `{1} {2}`.

A confirm's question names the arguments, one beside the question, several a line each (ten, then how many more). Where
they are ids nobody reads (tmux's `$3`, a con id, a container's hash), the opts hook sets `FZX_CONFIRM_ITEMS` to the
placeholder of the field to name (`{+3}`), or `FZX_CONFIRM_ITEMS_FOR[name]` for one action; `-` names nothing, for an
action that does not go by the selection (docker's prune, ufw's enable). They follow `FZX_CONFIRM_SEP` in the binding;
the callback takes them off before the action runs, and standalone the binding's `fzx builtin confirm` gets them alone.

The actions menu (`ctrl-\`, `FZX_KEYS[actions]`) is a child session of the built-in `actions` module, so
back, help, stats and debugging work as on any screen; its own key there goes back to the screen it was
opened from. The binding passes the selection already expanded,
grouped by argument template: `nav goto actions term,kill,copy {+1} --fzx-- copy-line {+} --fzx-- ...`.
The menu lists the parent's rows (from its `meta/components`): an icon for how each runs (in the terminal,
in the background, in fzf's place, asking first) and a reload mark, the name (built-ins dimmer), the key as a
keycap and ⏎ on the default action, colored by `FZX_COLORS[actions_*]`. When enter is not a default action
(the module's opts hook bound it, as todos `--paste` does, or it is fzf's accept, which prints the
selection), a first row `enter` carries the ⏎ and says what it does: the help description of the module's
enter binding, else `FZX_ENTER_DESC` (set in the opts hook: repos' "print the repository's path"), else
"print the selection" (`meta/enter`); enter on that row goes back; the preview shows the key, the flags
in the same colors and the arguments; enter runs `FZX_SESSION=<parent> fzx _cb action NAME ARGS` in the foreground and goes back
(`become` and `print` actions take over instead). An action flagged `reload` or `restart` sets the parent's
`state/fresh`, so its next load runs the source instead of serving the cache; `nav restart` uses the same
flag.

`FZX_COMPONENT_STYLE` draws that line: `minimal` (colored text, the default; a toggle's state is its
color), `icon` (colored text, toggles with an on/off marker: `FZX_TOGGLE_ICONS=switch` or `dot`), `round` (a
rounded pill per item), `triangle` (one powerline with arrows), `none` (no line; every key still works). The
sort keeps its icon in every style. `FZX_HEADER_STYLE` (with `bubble` for `round`) is the older name, read
when `FZX_COMPONENT_STYLE` is empty. Pills use `FZX_COLORS[pill_on|pill_off]` (background) and
`[pill_on_fg|pill_off_fg]` (text) as 256-color numbers; round and triangle need a Nerd Font. `FZX_HEADER_POSITION=footer` (default) or `header`: in the header
the line sits above the module's own `--header` (kept in `meta/header`), and in-place refreshes rebuild
both with `transform-header(fzx _cb header)`, since a module header can hold text that cannot be quoted
into `change-header(...)`. Standalone runs show the line too.

`<name>::opts` appends to the `FZX_OPTS` array. Key bindings go through
`fzx::bind <key>[,<key>...] <action> <description>`, which records them for the help key (f1,
`FZX_KEYS[help]`). A comma list binds several keys to one action (`FZX_KEYS[back]="alt-left,ctrl-bspace"`,
or a component row's key field; a comma after a dash is the comma key, `alt-,`); each key gets its own `--bind` and is recorded, checked against `FZX_RESERVED_KEYS` and for double
binding on its own. f1 runs `transform:fzx keys --toggle s:STYLE ...` with every recorded binding
(`k:SCOPE<TAB>KEY<TAB>DESC`), the component rows (`c:...`) and the module's name as arguments; it answers
`show-preview+preview:fzx keys ...` and lib/keys.sh draws the page, so help needs no callback and works
standalone. Pressed again while the page shows (fzf's `FZF_ACTION` is still that `show-preview`), it
answers the grid instead (`l:grid`, ending in `ignore` so a third press brings the list back): a row per
modifier (none, ctrl, alt, alt-shift, shift, ctrl-alt, ctrl-shift) with the keys fzf 0.74 to 0.77 accept with it
(letters, digits, function keys, movement, editing; fzf has no shift-f1), each colored by who binds it.
Sections of the page, each under a colored title: the components (modes, toggles, sort orders, actions
with their keys), this screen's keys (the module's bindings, including component keys and action rows),
fzx's keys (every fzx screen), the global keys (the user's `--bind`s from `FZF_DEFAULT_OPTS_FILE` and
`FZF_DEFAULT_OPTS`, then fzf's defaults from a static table of the fzf 0.77 man page (alt-z since 0.76); the first that binds
a key wins), then the free ctrl, alt, alt-shift and function keys. `FZX_KEY_STYLE` sets how keys are shown
there and in the menu preview (`fzx::key_label`): `full` (fzf's names, the default), `short` (`^X`,
`M-left`) or `glyph` (`⌃X`, `⌥←`). Keys are keycaps
(`FZX_COLORS[help_key]`); a key fzx takes over from a global binding says what it shadows ("over yours:
...", "over fzf: ..."); lines are cut to `FZF_PREVIEW_COLUMNS`. The user's options are split into shell words
by an awk tokenizer (quotes, escapes, continuations, comments; nothing is evaluated) and fzf's key synonyms
are folded (`return` is `enter`, `bs` is `bspace`). It runs only when f1 is pressed (~70ms). Moving the
cursor returns to the normal preview. Descriptions must not contain `{...}`, which fzf would substitute.
`fzx::key_hints <var>` turns the module's bindings into a header. Non-key events
(`start`, `change`, `load`) still use plain `--bind`. It builds command strings through `fzx::cb <verb> [fzf
placeholders]`, which resolves differently depending on how the module was launched:

| Verb | Under fzx | Standalone (`modules/ps/module.sh`) |
|---|---|---|
| `load` | `fzx _cb load` (cache, else source) | `source.sh <args>` |
| `source` | `fzx _cb source` | `source.sh <args>` |
| `preview` | `fzx _cb preview ...` | `preview.sh ...` |
| `action` | `fzx _cb action ...` | `actions.sh ...` |
| `transform` | `fzx _cb transform <name> ...`: `<name>::transform` in actions.sh, prints fzf actions | not available |
| `mode`, `nav` | `fzx _cb mode/nav ...` | not available |

Running `module.sh` directly gives the same interface with global defaults but no session, cache,
navigation, mode keys or logging of callbacks; `FZX_MODE` picks the mode. Modules guard session-only
bindings with `fzx::in_session`.

Modules are found in `$FZX_MODULE_PATH` (default `~/.config/fzx/modules:<repo>/modules`).

## Configuration

Every setting with its default is in [settings.md](settings.md), generated from the config files (`just settings`).

Sourced in order; later layers override earlier ones by reassignment:

1. `config/defaults.sh` (repo)
2. `modules/<m>/config.sh` (the module's own defaults: its keys, settings, persist policy)
3. `~/.config/fzx/config.sh` (the user, for every module)
4. `~/.config/fzx/theme.sh` (what `colors:fzf` saves; written by it, so hand edits belong in config.sh;
   `FZX_THEME_SKIP=1` leaves it out)
5. `~/.config/fzx/modules/<m>/config.sh` (the user, for one module)
6. CLI flags

Module defaults come before the user's config, so a key or setting the user sets globally is never
undone by a module. Module code running in callbacks (source, preview, action, transform) gets the same
resolved config: the callback loads the layers just before the first module function runs.

`fzx preview` loads them too (without a module). The environment wins over config/defaults.sh, and a config file over
both. Two checks follow the layers: a setting whose name says it is a whole number (`*_MS`, `*_KB`, `*_DAYS`, `*_TTL`,
`*_MAX`...) but holds something else, `1M` or `7d`, is named on stderr and gets its default back
(`fzx::_config_numbers`; a `*_TTL` takes a duration, made seconds there); and the exported `FZX_STATS*` switches start from what the first fzx was given, so one
module's `FZX_STATS=0` does not reach the screens opened from it (`fzx::_config_env`).

### Palette

`FZX_COLORS` values name colors of the palette (`FZX_PALETTE_BASE` in config/defaults.sh) as `@NAME`, alone or among
other SGR parameters (`"1;@indigo"`, `"@gold;@surface"`). It has hues and grays (red to pink, `white`, `text`, `dim`,
`faint`, `surface`) and roles that name one of them: `ok`, `bad`, `warn`, `busy`, `name`, `label`, `number`, with `accent`
and `header` for fzx's own parts. A module uses a role where the color means something and a hue where it only tells
things apart (icons, categories). `FZX_PALETTE[NAME]` changes one (by hand, or in colors:fzf), and `FZX_THEME` fills the hues from the terminal's 16
colors or a base16 scheme (modules/colors/presets.tsv); a value is 0-255, `#rrggbb`, `@NAME` or SGR parameters.

`fzx::_palette_apply` replaces the names once every layer is read, so the user's palette reaches the modules' defaults, which
are read before it; code after `fzx::config_load` sees SGR only. It runs for every preview, so it works on the whole table
as one string (bash 5.1's `@K`) and not key by key, which cost 25 ms. `fzx::palette_sgr` resolves one value. The column that names a row (a host, a unit, a package, a menu entry) is always `@name`; free text (titles, commands, log
lines) stays plain, paths keep prettypath's colors, and a state colors its mark or its own column (test/palette.bats).
Raw colors stay where they were chosen apart from the rest: man's page and todos' states, and the pills, which are 256-color
numbers; test/palette.bats fails on a new one. A source that needs a plain gray or state has `FZX_COLORS[faint]`, `[text]`,
`[white]`, `[label]`, `[name]`, `[ok]` and `[bad]`.

| Setting | Default | Meaning |
|---|---|---|
| `FZX_FZF_OPTS` | `--ansi --with-shell='bash -c'` | base fzf options for every module |
| `FZX_KEYS` | core: `reload_hard` ctrl-r, `reload_soft` alt-r, `mode_next` alt-0, `mode_prev` alt-9, `back` alt-left, `escape` esc, `popout` ctrl-^, `popup_toggle` alt-^, `actions` ctrl-\\, `print` ctrl-], with `--to`/`--loop` `output_target` alt-G and `output_loop` alt-A | module navigation keys are `<module>.<name>` (`ps.children`, `files.into`), set in the module's `config.sh`; action keys are in the action rows of `components.tsv` |
| `FZX_TOGGLE_DIGIT_KEYS` | `1` | toggles also flip with alt-1 .. alt-8 in the footer's order, and alt-! .. alt-* (the shifted digits); `0` turns it off |
| `FZX_RESERVED_KEYS` | ctrl-f ctrl-b ctrl-u ctrl-w ctrl-g alt-g ctrl-p ctrl-n alt-n alt-p up down alt-b alt-f alt-w scroll-up scroll-down ctrl-] | keys modules may not bind (the user's scrolling, query editing and preview wrap toggle); `fzx::bind` skips a module binding on one and logs a warning. fzx's own keys are not checked. Modules may still take keys the user binds elsewhere (ctrl-e edit replaces the user's `become(nvim)` with a per-module editor action) |
| `FZX_COLORS` | `mode_active`, `mode_inactive`, `menu_target`, `menu_summary`, `menu_group`, `dim`, `sorted` | SGR parameters, with `@NAME` for the palette's, for what fzx draws itself (`sorted`: added to the column a list is sorted by) |
| `FZX_FZF_COLORS` | empty | passed as `--color` when set; empty keeps the user's fzf theme |
| `FZX_NOTIFY_SECONDS` | `2` | how long an action's footer message stays (`FZX_COLORS[notify_ok\|notify_fail]`) |
| `FZX_HISTORY` | `1` | per-module `--history=$XDG_STATE_HOME/fzx/history/<module>`; `0` leaves fzf's history alone |
| `FZX_ICON`, `FZX_PROMPT`, `FZX_PROMPT_LOADING` | icon per module (Nerd Font), `{icon} ` | the prompt: `{icon}` in `FZX_COLORS[prompt_loading]` from start until `load`, then `[prompt_loaded]`; every reload (ctrl-r, mode/toggle/sort switches, reload actions) goes back to loading first. A blank prompt (`FZX_ICON=""`) keeps fzf's own prompt and binds nothing. A mode with an icon of its own (`FZX_ICON_MODES[mode]`) shows it instead of `FZX_ICON`; since an in-place mode switch cannot change the load bind, such modules keep each mode's loaded prompt in `meta/prompt.<mode>` and bind `load:transform-prompt(fzx _cb prompt)`, which reads the mode and that file (no config); other modules keep a fixed `change-prompt`. The hard reload key's loading form is fixed at start, so after a switch it shows the start mode's icon until the load ends. `)` is dropped (it would end `change-prompt(...)`) |
| `FZX_ICONS` | `nerd` | icons in rows and previews (lib/icons.sh, `fzx::icon NAME`): `nerd` (Nerd Font glyphs), `unicode` (plain symbols, for terminals without a Nerd Font) or `none`. Used by the menu (each module's `FZX_ICON`, or `FZX_ICON_MODES[mode]` for a mode that opens a different list, in `FZX_COLORS[<module>_icon_<mode>]` or `[<module>_icon]`; nerd only), git status (added, modified, deleted, renamed, untracked, conflict), repos (branch, changed, ahead, behind, todos), docker containers and logs (running, paused, stopped, created; file, unit), history (failed); the footer's toggles (on/off) and sort; the ps, history and repos previews' labels (`fzx::icon_label`, icons in `FZX_COLORS[preview_icon]`) |
| `FZX_PREVIEW_LAYOUTS` | `0:down,50%,border-top` `120:` (menu: `0:down,50%,border-top` `180:right,40%`) | the preview window by terminal width, see below; `()` turns it off |
| `FZX_PREVIEW_TEXT` | empty (bat) | the command file previews (lib/preview.sh) use for text and code; the path is appended, or replaces `{}` |
| `FZX_PREVIEW_VIEWERS` | empty | per-type preview commands, `KEY=COMMAND;KEY=COMMAND`: KEY is a type (`markdown`, `mp3`, `audio`, `video`, `image`, `pdf`, `archive`, `compressed`, `json`, `sqlite`, `cert`, `document`, `binary`, `text`) or a glob on the file name (`*.log`); a glob wins over a type, a type over `FZX_PREVIEW_TEXT`. Commands run through bash, so they may hold options and pipes, but not `;` |
| `FZX_PREVIEW_DEBUG` | `0` | `1`: file previews start with a dim line saying how the file was detected, what drew it and how long it took (`ext:markdown -> nvcat (230ms)`) |
| `FZX_PREVIEW_NVCAT_MAX_LINES` | `300` | how many source lines of a file nvcat draws, at most 900 screen rows of them; a dim last line counts what is left out. `0`: bat draws every file |
| `FZX_PREVIEW_NVCAT_CACHE` | `1` | keep nvcat's output in `$FZX_CACHE_DIR/preview/nvcat`, so a file it drew shows at once the next time; `0`: run nvcat on every focus change |
| `FZX_READ0` | `0` | `1` (a module's opts hook may set it): the source's items end with NUL and may span lines; fzf gets `--read0 --highlight-line`, and the callbacks count items by NUL (`meta/read0`). history sets it unless `FZX_HISTORY_MULTILINE=0` |
| `FZX_POPUP_LAYOUTS` | `0:center,100%` `140:center,90%,85%` `220:center,80%` | popup and float size by the tmux window's width, see "Popup geometry" |
| `FZX_RESIZE_SETTLE_MS` | `300` | how long the window's size must hold before a popup is reopened at the new size |
| `FZX_PERSIST`, `FZX_POPUP_OPTS`, `FZX_FLOAT_OPTS`, `FZX_STATS`, `FZX_SUMMARY_TTL`, `FZX_SUMMARY_JOBS`, `FZX_TRACE`, ... | | see their sections |

**Yanking.** ctrl-y and alt-y are global in the user's fzfrc (the first field, the whole line). Modules refine
them, and both report in the footer rather than by fzfrc's notify-send: the built-in `copy` is ctrl-y everywhere
(`{+1}`; a module's `copy` row or `FZX_ACTION_ARGS_FOR[copy]` says what it means by the row, a URL, a family
name: docker's and tmux's rows carry a field of their own for it, since their ids are hashes and `$N`), and the
built-in `copy-line` is alt-y everywhere, copying the display as it shows rather than fzf's `{}`, which holds
the hidden fields. Other copies a module offers use alt-Y.

**Second preview.** A module whose opts hook gives fzf a `--preview2` (`fzx::cb preview2 ARGS`, answered by `<name>::preview2`
in preview.sh; git and files have one, a file's commits) gets `--preview2-window` from `FZX_PREVIEW2_WINDOW`, hidden at every launch,
and `FZX_KEYS[preview2]` (alt-;) to show and hide it. fzf puts it under a preview on the side and beside one above or below.

**Wrapping keys.** `FZX_KEYS[wrap]` (ctrl-w) toggles word wrap in the list and `[preview_wrap]` (alt-w) the
preview's, in every module; both are in `FZX_RESERVED_KEYS`. fzf has no ctrl-shift-w: the terminal has to send
something else for it, and alacritty.toml sends alt-w. The sort keys are bound in every module too, to `ignore`
where there is nothing to switch to, or fzf's own ctrl-/ (ctrl-\_) would wrap the list.

**Wrapping.** Previews do not wrap: no module but stdin (your own text) asks for `wrap` in its `--preview-window`, so the user's own setting applies (fzf's default and FZF_DEFAULT_OPTS', `nowrap` here) and their key for `toggle-preview-wrap` (alt-w here) turns it on. Module keys leave alt-w alone for that reason (github's and repos' browser actions are alt-W). logs and systemd say `nowrap` outright: their lines are read as they are.

**Responsive preview.** `FZX_PREVIEW_LAYOUTS` entries are `MINCOLS:SPEC`; the entry with the largest
MINCOLS that is at most `$FZF_COLUMNS` applies, through `change-preview-window(SPEC)`. SPEC is in
`--preview-window` syntax and, as fzf does for that action, sits on top of the module's own
`--preview-window`: an empty SPEC is the module's own layout, `hidden` hides it, and any other SPEC shows the
preview (fzf: a spec without `hidden` shows it, even over a default that hides it). opts_build keeps the
entries in `meta/preview_layouts` and appends `start:+transform(fzx _cb layout start)` and
`resize:+transform(fzx _cb layout resize)`, so the callback loads no config (about 6ms). Width only: fzf's
native `<SIZE(ALT)` alternative is one breakpoint measured on the preview itself, so it cannot express a
hidden tier plus two positions. Sessions only: standalone runs keep the module's layout.

An up or down SPEC ending in `~` (`0:down,50%~`; fzx's own, stripped before fzf sees it) is as tall as the rows the
list leaves: `result:+bg-transform(fzx _cb layout fit)`, bound only when an entry has one, sizes it by
`FZF_LINES - FZF_MATCH_COUNT - FZX_PREVIEW_FIT_ROWS`, at least the SPEC's own size and leaving the list three rows. fzf
exports no height for the list, hence the setting. It prints nothing for a preview that has the height, is hidden or
was moved beside the list, and in lists whose items can span lines (`FZX_READ0`).

A resize within the same entry prints nothing, so a manual toggle stays. When the entry changes and the
preview is hidden (`FZF_PREVIEW_COLUMNS` is empty; fzf 0.74 exports it only while the preview shows) but the
last entry showed it, the user hid it: the new SPEC is applied with `,hidden`, so toggling it back shows the
new layout. A preview shown by hand (the last entry hid it) stays when the new entry also hides it. Across
`become()` the navigation callbacks save a hand-hidden preview in `state/preview_hidden`, and the next
`start` applies the entry with `,hidden`.

`fzx config [-m MODULE]` prints the layers that were loaded and the resolved keys, colors, base options
and settings.

**File previews.** `lib/preview.sh` draws a file by its type, for the files module (under its own
header line) and for plain fzf through `fzx preview ITEM [LINE]` (~/.shell/scripts/fzf-preview runs it).
ITEM may be a grep hit, `path:line[:col:text]`: the shortest prefix that exists, followed by digits, is the
path. Detection takes the extension first and runs `file --mime` only for names it does not know (about
20ms); a `.db` must start with SQLite's magic. Each type has a chain, the first tool installed and
succeeding wins: text and code bat (cat), or nvcat for the files `nvcat-dispatch --print` claims (most
languages, config formats bat has no syntax for; not for a grep hit's line, which bat highlights); markdown nvcat (bat); mp3 mid3v2's tags named and ordered,
under mediainfo's stream line (mediainfo, ffprobe); audio and video mediainfo (ffprobe); images a size line
and chafa (an svg's source); pdf pdftotext's first three pages; archives bsdtar (7z, unzip, tar; dpkg-deb for
.deb); compressed files their decompressed first megabyte, highlighted for the inner name; json jq up to
1M (bat); sqlite the tables and schema, read-only; certificates openssl, PEM or DER, while a private key
(DER and compressed ones too; any DER file without openssl) is named and never shown; office documents and epub pandoc; other binaries file's description and hexyl
(xxd below 79 columns); directories eza's tree two levels deep (lsd, ls). Every preview logs
`preview PATH: ext:TYPE -> TOOL (Nms)` at debug level. nvcat is skipped (bat draws) under `NO_COLOR`, and of
a long file draws the first `FZX_PREVIEW_NVCAT_MAX_LINES`; a grep hit in markdown below those goes to bat.

nvcat starts Neovim for each file (0.3-1.2s, most of it opening the file and rendering), so its output is
cached (`FZX_PREVIEW_NVCAT_CACHE`): `$FZX_CACHE_DIR/preview/nvcat/<md5>`, keyed by the file's absolute
path, mtime and size, the width, the filetype and a stamp of what nvcat draws with (`fzx::nvcat_stamp`:
the newest mtime under `$XDG_CONFIG_HOME/nvim` without `.git` and `node_modules`, and nvcat's and nvim's
own). The stamp is taken once per launch, by its first preview nvcat draws (`meta/nvcat_stamp`, one `find`, ~25ms;
a launch drops the last one's), not per preview and not by launches that never draw with nvcat, so a theme or
config change shows from the next launch on; `fzx preview` outside a session
takes it itself. A hit refreshes the entry's mtime, so `fzx gc` (files older than
`FZX_CACHE_MAX_AGE_DAYS`) drops only unused ones. A failed or empty render keeps nothing, stdin spooled to
a temporary file is not kept, and without `md5sum` or a writable cache directory nvcat runs uncached.

**Renderers.** `lib/render.sh` holds the text and markdown renderers for every preview: `lib/preview.sh` and
the modules' own (github, history, logs, man, shell, todos) source it by path, since module previews run as
scripts without core.sh. `fzx::render_text [--language L] [--name NAME] [--style S] [--line N] [--mark N]
[--wrap] [FILE]` and `fzx::render_markdown [--width N] [FILE]` read stdin without a FILE (spooled to a
temporary file for the tools that open their input by name), honor `NO_COLOR` and `FZF_PREVIEW_COLUMNS`, and
apply `FZX_PREVIEW_VIEWERS`: a markdown viewer always, a text viewer when `--name` names the file. Snippets
given only a `--language` (zsh commands, logs) go to bat. Man pages do not: the man module asks man for its own
markup (`MAN_KEEP_FORMATTING=1`, overstruck bold and underline) and colors it itself (`man::style`: commands,
options, arguments, references, ruled section headings, subsections, in `FZX_COLORS[man_*]`).

## Modules

| Module | Modes | Args | Keys | Enter prints |
|---|---|---|---|---|
| `ps` | user, all, top (all processes, reloaded every `FZX_PS_TOP_INTERVAL` seconds, 2 by default, the cursor and selection kept on their pids), tree; toggle kernel (alt-k: kernel threads too, but for user) | `--ppid PID` | ctrl-x SIGTERM, kill (SIGKILL, confirm; menu only), both through `sudo -n` for a process that is not yours (else the footer says so); sudo-term, sudo-kill (menu only: sudo asks for the password); alt-t strace (every call), alt-T strace -Z (failing calls only), both following threads, through sudo unless ptrace allows it (root, or yours with ptrace_scope 0), ctrl-c returns; ctrl-o children, alt-d open files (network:files) | pids |
| `files` | files, dirs, grep (as you type; names with a tab or a line break are left out of every list: a row could not hold them), locate (plocate, else locate, when installed: every word in the query, any case, under the directory, or the whole database with the everywhere toggle; hidden and `FZX_FILES_EXCLUDES` paths left out as in files, paths gone since the last updatedb dropped, at most `FZX_FILES_LOCATE_LIMIT` (2000), in sort order; the header says how old the database is); replace (hidden, ripgrep only: a grep term's matches, `--term T`, a child of grep from alt-s; the query is the replacement, `$1` a group, so the rows show each line as `rg --replace` leaves it and the preview the line before and after in context; enter applies it to the selected matches, every match when none are selected, after a question naming the lines and files: ripgrep rewrites each file (`--passthru`) and only those lines are taken from its output, so a file's other matches stay, written in place with `cat >` (mode, owner and links kept) and a missing last newline kept missing; a replacement that would change a file's line count leaves it alone; every changed file is copied first under `$FZX_STATE_DIR/files/replace/<time>`, the newest `FZX_FILES_REPLACE_KEEP` (20) kept); toggles hidden (on), ignored, follow, everywhere (locate), multiline (grep: ripgrep's `-U --multiline-dotall`, `\n` in the term, each line of a match its own row); args (hidden, a child from alt-a in files, dirs and grep, `--tool rg|fd`: the query is the flags to add to fd (files, dirs) or rg (grep, replace), from a list the rows show (rg: `-t -T -g --iglob -F -w -x -s -i -P -d -m --max-filesize`; fd: `-e -E -d --min-depth -S --changed-within --changed-before -o`; nothing that changes the rows' format, rg's `-e`, or fd's `-t` and `-g`), words split on blanks, joined and attached short forms allowed; the preview checks them as you type, enter saves them (refused ones keep the screen open, saying why) in the session tree's root state, so they stay through into, up, alt-r and mode changes, and go back; the header names them (`  rg: FLAGS`) and they key the cache); dest (hidden, a child from alt-M or alt-C, `--op move|copy --from FILE`: the paths, NUL-ended, in the state of the session they were picked in): `.`, `..` and the directories below, enter asks and moves or copies there (`mv -n`, `cp -a`; what the directory has already is left alone) and goes back to that session, read again, however many dest screens ctrl-o and alt-up opened on the way; sort path/recent | `[DIR]` | enter go (a text file in $EDITOR, grep: at the line; a directory as the shell's; else xdg-open), ctrl-e edit, alt-x trash (confirm; trash-put, else gio trash; offered when either is installed; grep: the files of the selected matches), ctrl-o into directory, alt-up parent, ctrl-t grep/filter, alt-s replace (grep), alt-a flags (files, dirs, grep), alt-M move and alt-C copy to a directory picked on the dest screen, alt-R rename (one: its name asked; several: their paths as a list in $EDITOR, a line each, checked before any is renamed: names taken, doubled or exchanged), alt-N make a file, or a directory for a name ending in /, alt-u undo the last replacement (grep, replace: asks; files changed since are left alone), alt-h/alt-i/alt-l/alt-e/alt-m toggles | absolute paths (`path:line` in grep) |
| `keybindings` | zsh (every keymap; zle descriptions from zshzle(1), user widgets from the comment above their function), tmux (the tmux-env module's keys), fzf (yours, then fzf's defaults), keys (every key fzf knows, from `fzf --man`, kept per version, synonyms folded: what fzx, you and fzf bind it to, or free; toggle free (alt-u): only those; preview: also what takes it first and the modules that use it) | | ctrl-y copy | bindkey / bind-key lines, fzf keys |
| `logs` | files (newest first, a dot in the color of the age before each), units (restarts fzf: its preview pins the top of `systemctl status`, `FZX_LOGS_STATUS_LINES`), docker; the preview follows the log while the row has focus (`FZX_LOGS_PREVIEW_FOLLOW`; every `FZX_LOGS_FOLLOW_CHECK` seconds it asks fzf's socket for the focused row and stops once it is another or nothing answers, since fzf runs previews in a process group of their own and one left behind by a closed pane or popup kept following a quiet log forever), files and containers colored by `FZX_LOGS_COLORIZER` (builtin: modules/logs/colorize.awk, one awk pass in the `FZX_COLORS[logs_*]` colors; ccze -A or grcat instead), journals by systemd | | ctrl-l follow (ctrl-c returns) | path, unit or container id |
| `man` | commands (`FZX_MAN_SECTIONS`, 1 and 8), all, content (as you type: `man -K` over those sections for the query, a regular expression of `FZX_MAN_CONTENT_MIN` (3) characters or more, after a pause in the typing; the preview starts just above the first match), tldr (descriptions from tealdeer's pages), zsh (the zsh manual's entries: options from zshoptions, builtins from zshbuiltins, the parameters the shell sets and uses from zshparam, standard widgets and zle builtins from zshzle; read off man's layout, an entry at the 7-column indent with its text at 14, the summary its first sentence; a builtin that only points to zshzle gives way to the entry there; the index kept in `$FZX_CACHE_DIR/man` by the pages' files and times; the preview is the entry alone); cached a day | | enter opens in the pager (zsh: man into less at the entry, `+/^ {7}NAME\b`: no `$`, which less reads as the end of the option), content: less at the match; alt-v previews the man page, the tldr page or the cheat sheet (`FZX_MAN_CHEAT_URL/NAME?T`, cht.sh, kept for `FZX_MAN_CHEAT_TTL` in `$FZX_CACHE_DIR/man/cheat`; an old one when it cannot be reached), alt-V nvim (`:Man`, a zsh entry searched for at VimEnter, a tldr page's markdown), ctrl-y copy | (enter opens) |
| `pass` | entries (every `NAME.gpg` under `FZX_PASS_DIR`, pass's `PASSWORD_STORE_DIR`; `.git` and `.extensions` left out; the folder dimmed, how long ago it changed; sort name or recent) and fields (hidden; `--entry NAME`, ctrl-o: the entry decrypted once by the source into its lines' names only: line 1 the password, an `otpauth://` line otp, a `key: value` line its key, others `line N`, values masked; never persisted). Nothing decrypts to draw a row or a preview: the preview shows the file, when it changed, the nearest `.gpg-id`'s keys with their user ids and, in a git store, the last commit. A secret only passes through pipes and variables (`pass::value`), never an argument, a file, the log or the screen | fields: `--entry NAME` | enter copies the password, a field's value or an otpauth line's code (`pass::clip_secret`: through fzx::clip, the clipboard given back after `FZX_PASS_CLIP_TIME` unless something else was copied since; the timer outlives the popup, and a new copy ends it, giving the clipboard back first; never pass's own `--clip`, whose timer does neither), alt-c the one-time code, alt-t types it (become: xdotool `type --file -` after `FZX_PASS_TYPE_DELAY`, refused when the active window did not change, so it never types into the terminal that ran fzx; wtype on Wayland, without that check), ctrl-e `pass edit`, alt-N `pass generate` named by the query, the password copied the same way (an existing name refused), alt-R `pass mv` (asks), alt-x `pass rm`, ctrl-y the names | the entry names |
| `quick` | one list per `FZX_QUICK[NAME]` in config, as mode `quick:NAME` (components.tsv computes the modes, manifest.sh the menu entries): rows from `FZX_QUICK_SOURCE` run with bash; `FZX_QUICK_HEADER_LINES`, `FZX_QUICK_DELIM` (tab) and `FZX_QUICK_NEEDS` (commands that must be installed for the menu to offer it). Shipped: path, mounts, disks, usb. Preview: `FZX_QUICK_PREVIEW` with `{}` and `{N}` passed as arguments (nothing in a row is evaluated; bare or inside quotes, `\{` a literal brace) | | enter prints the row or `FZX_QUICK_ACCEPT`'s field, alt-enter runs `FZX_QUICK_RUN` on each selected row, ctrl-y copy | the rows, or the accepted field |
| `repl` | jq (default), yq, awk, sed, grep, sh: the query is the filter, run over the input (a FILE argument, else what was piped in: `cmd \| fzx -m repl:jq`) as it is typed. jq and yq list the document's paths (typing narrows them, tab puts the focused one in the query); the others list the input's lines and do not filter them (`--disabled`). awk runs as `gawk --sandbox` and sed with `--sandbox` (no commands run or files written by a half-typed filter); sh runs only on alt-e (alt-r is the soft reload), its output kept in the session for the preview. Both are bounded, by `FZX_REPL_TIMEOUT` (10 s; `FZX_REPL_RUN_TIMEOUT`, 60, for alt-e) and `FZX_REPL_MAX_KB` (2048). Each mode starts from `FZX_REPL_QUERY[mode]` and keeps its own `--history` (`history/repl-MODE`; alt-up and alt-down step through it). No menu entries: a repl needs its input. Preview: the filter's output, then its errors in red | `[FILE]` | enter prints the output (result, a print action, so it also works as a picker), alt-enter the command line (`jq '.a' FILE`, the query single-quoted; sh: the file given to the whole pipeline, `{ sort \| uniq -c; } < FILE`, as it ran; piped input: no file) | the output |
| `packages` | apt (installed; dependencies dim, held ones marked; toggle manual: the ones installed by hand), available (every package the archives offer, installed ones marked), upgradable (installed -> candidate), snap, snap-available (snapd's list of every snap name), flatpak (applications; toggle runtimes), flatpak-available (the remotes' appstream applications, cached per checkout), uv (`uv tool list`: version and apps), cargo (with the source each crate came from), pnpm (global), gem (user and system gem homes; apt's gems left out), go (`gup list --json`: what `go install` put in GOBIN; pin keeps one at its version), updates (when the `audit` CLI is on PATH: every manager's outdated packages from audit's saved scan, `audit packages list -u -T`, ids `update:MANAGER:NAME`, the mark and gap colored by level, `FZX_COLORS[packages_major|minor|patch|update]`; toggles major, minor, patch and system (a system manager's newer build) choose the levels audit is asked for (`-g`), all on; the manager is in the row, so typing it filters; without a saved scan audit's message is a row), search (crates.io, npm and rubygems.org as you type, and PyPI by exact name; toggles crates, npm, rubygems, pypi); a mode per manager on PATH; sort name (not search: the registries' relevance), size (apt). Preview: an apt package's fields, description and the commands it provides, snap info (an installed snap's kept per revision, shown from the cache and refreshed in the background past `FZX_PACKAGES_SNAP_TTL`), flatpak info or a catalog application's appstream entry, a uv tool's receipt (requirements, entrypoints, python) and its METADATA summary, an outdated package's `audit packages info`, a crate's install record (its description from the registry sources when still unpacked), a pnpm package.json, a gemspec; a package that is not installed from the network (snap info, cargo info, pnpm view, the rubygems.org and PyPI APIs), cached a day per package | | alt-i install (available, the catalogs, search; snaps that need it with --classic, flatpaks from the row's remote, gems into the user's gem home), alt-u upgrade (updates: one `audit packages update REF...` for every marked row; audit prints its plan, asks and rescans), alt-x remove (asks first; apt asks itself; updates: through the package's own manager, gems and flatpaks from the installation that has them; go, gh and bins packages are not handled); actions: purge (apt); apt and snap through sudo, flatpak's system installation through polkit, gems through sudo when their home is not writable | package names |
| `systemd` | user, system (loaded units and the enabled and disabled unit files not loaded; toggle files: static, masked, generated and alias ones too; templates left out), failed (units of every type, both managers), timers (next and last run), sockets (addresses); sort name/state | | alt-s start, ctrl-x stop, alt-R restart, alt-L reload (reload-or-restart), alt-e enable, alt-d disable, ctrl-l journal (a timer's or socket's: the unit it activates), ctrl-e edit, alt-u files toggle; actions: daemon-reload | unit names |
| `git` | grep (`git grep` as you type, `--rev` for a commit; a restart in and out, as files:grep), clean (what `git clean -d` would remove, alt-x asks and removes the chosen ones, needing no `FZX_GIT_DESTRUCTIVE`), status, log (the tree toggle, on by default, alt-T: `git log --graph`'s branched layout, the commit's hash still the id and a line that is only graph an empty one that the preview and the actions pass by; off: a flat list), diff (forgit's: the files `git diff` changes, as commit lists them: the work tree against the index, against `--rev A`, or two revisions with `--rev A..B` / `A...B`; preview the file's diff, alt-v its blame; ctrl-e edits), blame (forgit's: every tracked file, at `--rev` too, its blame in the preview with lines colored by age; ctrl-e edits), branches (`--remote NAME`: that remote's), tags, stash, reflog, worktrees, remotes (address without its password, branches here, last fetch, ahead and behind of the branch checked out; enter opens its branches, a picker prints the name; alt-F fetches the selected ones) (switch in place; the dates toggle, alt-d: off, ago-compact, ago, date); commit (hidden: a commit's files); templates (hidden, alt-t from status and clean: GitHub's .gitignore templates through gh, kept for `FZX_GIT_TEMPLATES_TTL`; enter appends the selected ones to .gitignore under `### NAME` headers, skipping those there, and goes back). `--dotfiles`: the dotbare repository (`FZX_GIT_DOTBARE_DIR`, a bare one, and its work tree `FZX_GIT_DOTBARE_TREE`; dotbare's `DOTBARE_DIR`/`DOTBARE_TREE` first, else ~/.cfg and ~) from any directory, its own menu entry where it exists; status lists tracked files only, clean is off (the work tree is ~), and the repository goes to git as `--git-dir`/`--work-tree` arguments, never GIT_DIR in the environment, which fzf would hand to every module reached from it. A merge, rebase, am, cherry-pick or revert in progress starts the header, and while it lasts the actions menu has continue, skip, abort (asks) and, for conflicts in status, ours and theirs (`git::operation`; the components table is made again at each start of the screen). A bare repository starts in log; the modes that need a work tree show git's message | `[--all] [--rev REV] [--remote NAME] [--dotfiles \| DIR]` | verbs shared across modes (f1 shows the current mode's meaning): alt-X reset the branch to a commit of the log or reflog (asks soft or mixed; hard only with `FZX_GIT_DESTRUCTIVE=1`), alt-D restore files as HEAD has them (status, asks; forgit's checkout_file), alt-N a branch named by the query at HEAD (branches; with no match too: a transform, which fzf runs with no item), alt-H the commits the branch has that HEAD lacks (branches: the log of HEAD..BRANCH, to pick from), alt-s stage, alt-u unstage, alt-P add -p, ctrl-e edit, alt-c switch / check out detached / restore files as of a commit, alt-k cherry-pick / stash apply, alt-R revert (both offer `-m 1` for merges), alt-B new branch there, alt-Z stash files / pop, alt-i ignore, alt-m commit, alt-M amend (refused once pushed unless `FZX_GIT_DESTRUCTIVE=1`), alt-F fetch, ctrl-y copy; with `FZX_GIT_DESTRUCTIVE=1` only, each confirmed: alt-x drop (discard changes / delete untracked, branches: local ones and remote ones through `git push REMOTE --delete`, a question for each kind; stashes), alt-U fixup, alt-Q squash, alt-W reword, alt-E rebase -i; ctrl-o: branch or tag to its log, commit/reflog/stash entry to its files, worktree to its status; alt-v diff/blame preview (status, commit, diff); diffs through delta when installed; gitmoji `:name:` notation in log, reflog, stash, branch and tag subjects drawn as emoji through `emojify` when it is installed (`FZX_GIT_EMOJI=0`: the text) | paths, hashes, ref names, tag names, stash names, work tree paths |
| `dirs` | all (fd over ~, the default; in a session the list kept under `$FZX_CACHE_DIR/dirs` from last time first, and a detached walk that reloads through `fzf.sock` when it found another, unless the kept one is younger than `FZX_DIRS_ALL_TTL` seconds; ctrl-r walks), bookmarks (alt-m, kept in `$FZX_STATE_DIR/dirs/bookmarks`, and `FZX_DIRS_BOOKMARKS` from config, where a name both have takes the file's), parents (every directory above `$PWD` or `--dir`'s, nearest first), stack (zsh's directory stack: `FZX_DIRSTACK`, which shell/fzx.zsh's widgets and `fzx` function set, else the file every cd writes, `$FZX_STATE_DIR/shell/dirstack`, for the tmux popup), named (zsh's `hash -d` names, from the shell module's dump) | `[--dir DIR] [WORDS...]`: the fzf query (all) or a filter of the rows, where a single match is printed without the picker | enter go (the shell's directory), ctrl-o browse in files | the directory |
| `recent` | files: nvim (telescope-frecency's `file_frecency.sqlite3`, scored by its count and recency weights), fasd; directories: zlua (z.lua, `FZX_RECENT_ZLUA`), dirs (zoxide), fasd-dirs, visited (fasd by last visit); whichever are installed | `[WORDS...]`: files, each in order in the path, ignoring case; directories, the tracker's keywords; with words a single match is printed (`--select-1 --exit-0`) | enter go (a file in $EDITOR, a directory as the shell's), ctrl-e edit, alt-x forget (fasd, zoxide, z.lua), ctrl-o browse in files | paths |
| `tmux` | sessions, windows, panes; buffers | `--pane %N`, `--prefix` | alt-s switch/attach, ctrl-o capture (the capture module on that pane), ctrl-x kill (confirm), alt-R rename, alt-m move, alt-v paste a buffer, ctrl-e edit buffers then paste; actions: link/swap/mark, next/prev session, theme, scratch | plain IDs/text; colored display and hidden metadata; see [tmux](tmux.md) |
| `tmux-env` | keys, options (toggle kind, alt-k: all with the hooks after them, or only styles, formats, status, hooks), variables, commands: how tmux is set up, by the tmux module's reference.py | `--pane %N`, `--table`, `--kind`, `--option-scope`, `--user-only`, `--builtin-only`, `--options-file`, `--data-file` | alt-enter run a key binding (keys); toggles: kind/changed/unassigned/empty/short; action: nvim | the row's text; see [tmux](tmux.md) |
| `capture` | lines, urls, paths, words, hashes, ips (IPv4 and IPv6), quoted (strings, without the quotes), commands (what follows `FZX_CAPTURE_PROMPT`, a regex for the prompt, on its line), emails, remotes (git's), fingers (what tmux-fingers 2.11.0 would hint, `tmux-fingers matches`: every occurrence, not just the nearest, with its lines up and its pattern; moving shows and selects the match in the pane, `tmux-fingers show-match`, through a job of the session's, `capture::follow`, which takes the pane out of copy mode again at the end; needing the pane in view, it opens itself in a split under it (`FZX_CAPTURE_SPLIT_SIZE`) unless fzx is in a split or float already; enter stays at the match), and a mode for each `FZX_CAPTURE_PATTERNS[name]=ERE` (components.tsv is computed for them, reading the config itself), out of a tmux pane: the screen first (newest first), then the scrollback nearest first, each row marked `vis`, `↑N` or `↓N`; toggle visible | `--pane %N` (the origin) | alt-. / alt-, the window's next/previous pane (header shows which), alt-s the pane, every pane of its window or of its session (each row with its pane, a value once, the pane fzf runs in left out; pasting stays with the origin), alt-V paste into the origin pane, ctrl-e edit in $EDITOR then paste (emptied: nothing), alt-O open URLs in the browser (urls), ctrl-y copy | the values |
| `audio` | sinks (outputs, the default marked; `--move N`: the output for stream N, its current one marked), sources (inputs; the outputs' monitors with the monitors toggle, PipeWire's device class or PulseAudio's monitor_of_sink, the default kept), streams (what plays, per application, with its output), players (MPRIS through playerctl: state, artist, title); `pactl -f json`, read on every load (`FZX_PERSIST=none`); long device names cut in the middle. Preview: a device's state, volume per channel, port, bus, codec and what plays there; a stream's process and output; a player's track | sinks: `--move INDEX` | enter: sinks and sources make it the default, streams pick a new output (a child sinks list; enter there moves it and goes back), players play or pause; alt-up and alt-down volume by `FZX_AUDIO_STEP` (up to `FZX_AUDIO_MAX`), alt-m mute (players: play or pause), alt-. and alt-, next and previous track, alt-1 monitors | sink and source names, stream indexes, player names |
| `music` | queue (the current song marked, playing or paused), songs (the whole library, by artist and album), artists (album artists, MPD's fallback to the artist included; toggle byartist: the artist tag), albums (by artist then year, with songs and minutes), playlists; drill-downs as child sessions: artist (an artist's albums by year), tracks (an album's songs in disc and track order, or a playlist's); all through mpc, read on every load (`FZX_PERSIST=none`), the whole library's reads (artists, albums, songs) kept under `FZX_CACHE_DIR/music/library` until MPD's "DB Updated" changes. With musicman 1.86+ and jq (smart.sh; its docs/09-contract.md; `FZX_MUSIC_MUSICMAN=off` leaves all of it out, components.tsv is computed): smart, musicman's smart playlists (`~/.config/musicman/smart.yml`, named search terms) with their song counts and how many have a Spotify id, from `musicman smart --list --format json`, which the source caches itself under `FZX_CACHE_DIR/music/smart`, keyed by the mtimes of smart.yml and the library database (from musicman's paths.json): the CLI takes seconds; toggles ordered (library order instead of shuffled) and mpd (the main list and adds go to MPD even when Spotify plays); the menu lists it without MPD. Side trips: the header shows the back point (`back: artist - title`) under the module's own, read from the file musicman publishes it to (`player back --peek --path`, asked once and kept a day) by a `load:+transform` after every load. Preview: a song's cover (`mpc albumart`, else the embedded picture; cached per directory, drawn by chafa), tags and musicman's fields (`FZX_MUSIC_TAGS`, `musicman view` cached per file until it changes; `FZX_MUSIC_MUSICMAN=off` leaves it out), the queue's with the player's state first; an album's cover and songs; an artist's albums; a playlist's songs; a smart playlist's terms, counts, ratings and first `FZX_MUSIC_SMART_SONGS` songs (`musicman smart show`, cached with the list, built in the background on first focus while the preview waits) | artist: `--artist A`; tracks: `--artist A --album B` or `--playlist P`; `--tag artist` | enter: queue and songs play the song, artists and albums and playlists open the next level, songs play their album or playlist from there; alt-enter play the selection (replacing the queue), alt-a add (with musicman: after the song playing, in MPD or Spotify), alt-i play next (without musicman; with it, add does that), alt-x remove from the queue, alt-X delete playlists (confirm), alt-c clear the queue (confirm), alt-s save the queue as a playlist (with musicman asking MPD, Spotify or both), alt-m play or pause, alt-. and alt-, next and previous, alt-* rate the selected songs (queue and songs; asks 0-5 in half steps, the first song's rating to edit) and alt-t their context, mood and picks (`FZX_MUSIC_EDIT_FIELDS`) in an fzf of the values in use (`musicman values`, 1.61+), each marked by how many of the songs have it, the ones every song has selected at the start: enter writes the difference (`musicman edit FILE field=+a,-b` per song; a value only some have stays unless selected), alt-enter also adds the query as `field:value`; both drop the songs' cached musicman answers, ctrl-y copy. With musicman: enter on songs and alt-enter in the library modes play a temporary playlist (`musicman player mpd play --files -`, with musicman 1.109+ going back to what played, Spotify too, when it ends; an older musicman keeps mpc's replace), alt-a adds after the song playing (`player add --files -`), alt-B goes back at once (`player back`), alt-M picks MPD's shuffle or repeat mode (`player mpd shuffle\|repeat`), alt-R adds songs like the selection (smart: like the preset's) to the Spotify playlist of recommendations (confirm; `musicman recommend --files`, 1.129+), alt-W picks the albums by the rows' artist that the library lacks, to download (`musicman discography ARTIST --fzf`); smart: enter plays the preset as a temporary playlist, alt-enter as the main list (`musicman smart NAME [--main]`, by name so its order and limit apply; `--main` forgets the back point; with the mpd toggle, and to add, the files `smart show` lists), alt-a adds its songs, alt-e edits its terms, alt-N and alt-E make one and change one step by step (`musicman smart new`, `smart edit`), alt-P brings its Spotify playlist up to date (confirm; `smart push`), alt-s saves the query as a new one (asks the name), alt-X deletes them (confirm) | files, artist and playlist names, "artist - album", smart playlists' terms |
| `clipboard` | history (clipd's entries, `clipd history --json`: age, source, times copied, lines, where from, the text on one line; toggles here, multiline, links; sort recent, used, lines, source), pastes (what fzx pasted into a pane, newest first: age, source, lines, the text; multiline, links and the sorts but used; this module's alt-v, capture's paste and edit and the tmux module's buffer paste and edit call `fzx::paste_record` (lib/snippets.sh) after a paste, one file `$FZX_STATE_DIR/snippets/history/<ns time>.<source>` each; the same text again moves to the newest, `FZX_SNIPPETS_HISTORY_MAX` (200) kept, `FZX_SNIPPETS_HISTORY=0` records nothing; listed without clipd too), now (the clipboard, the primary selection and tmux's newest buffer, `clipd watch --json`; `=` on those that hold the same text). clipd (~/.shell) records, routes and leaves secrets out; the module only calls it, never its database. Rows and previews drop control characters; `FZX_LOG_ARGS=0`, no list cached | - | enter: copy again (`clipd history --copy`; several, or a selection: joined through `clipd yank --source history`) and leave; ctrl-y the same and stay; alt-v paste into the origin pane, else print; alt-Y as one line; ctrl-e edit, then copy; alt-O open its web addresses; alt-s keep as a snippet; alt-x forget; clear | the text (alt-v outside tmux) |
| `colors` | 256 (a first row, always there, that adds what is typed as a color of yours, `FZX_COLORS_CUSTOM_FILE`: the list is read again on each keystroke, and with a query that is no color the cursor starts at the first match below it; your own, with a "-" for the number, a true-color gradient ending their preview, banded where the terminal maps it to 256; then the palette with its xterm names), 16 (the terminal's 30-37 and 90-97: normal, bold, faint, inverted; preview: the background twin, the 256 index, every attribute), term (the terminal's own settings: text, background, cursor, selection, the 16, the dim ones and extra palette entries; the values asked from the terminal before fzf opens (OSC 10-12 and 4, `FZX_COLORS_TERM_ASK`; not from a popup), else its config file's, which also gives the file and line of each: alacritty's with its imports and kitty's with its includes, of the terminal found above fzx or above the tmux client, or `FZX_COLORS_TERM_CONFIG`; enter picks a new value, written over the old one in that file at once (alacritty reloads by itself, kitty on SIGUSR1; a tmux whose `pane-colours` has the entry gets it too), alt-x puts back what it was before this session, ctrl-e opens the file there; term.sh), fzx (`FZX_COLORS` of every layer, by module), claude (Claude Code's theme colors: the theme of the Claude in this tmux session, else of a running one, else the settings', or `FZX_COLORS_CLAUDE_THEME`; each token's value and the built-in theme it is from, or the custom one, `~/.claude/themes`, that overrides it and what it replaces; the built-in values come from `claude-themes.tsv`, which claude-gen.py takes from 2.1.112, the last release in plain JavaScript, marking those the installed one no longer has; claude.sh), fzf (every color setting to change: fzf's `--color` keys, valued from the user's fzf options (`FZF_DEFAULT_OPTS_FILE`, `FZF_DEFAULT_OPTS`, read as fzf reads them) and `FZX_FZF_COLORS`, an unset one drawn as the key it falls back to, and fzx's `FZX_COLORS`; a swatch, the value, where it comes from (fzf, fzx, default, a module, theme, pending, reset); enter opens pick, a hidden child: a reset row and the 256 palette in the attributes its toggles have on (bold, dim, italic, underline, reverse, preset from the value; alt-1..5), or what is typed when nothing matches (#rrggbb, 0-255, fzf's syntax or SGR); the value waits in the colors session's `state/theme_pending` and the list is read again. Saving writes `~/.config/fzx/theme.sh`, a config layer after `config.sh` (`FZX_THEME_SKIP=1` leaves it out; the list reads the layers without it, the FZX_COLORS table once per session), as `FZX_THEME=`, `FZX_PALETTE[NAME]=`, `FZX_FZF_COLORS+=` and `FZX_COLORS[KEY]=` lines (the palette's rows come first, ids `pal:NAME`: a color or `@NAME`, never one that leads back to itself; an edit there redraws every key made of it; `pal:THEME`: enter picks the scheme in colors:presets `--key pal:THEME`), and restarts in them. fzf colors saved there reach fzx's fzf screens, not plain fzf. The sample is a real fzf in a tmux split (modules/colors/sample.sh: every section, border and label, a query, two selected lines) restarted with `respawn-pane -k` after each change, since fzf cannot change colors while it runs; it closes itself when fzx ends, and is refused in a popup, which would cover it); presets (hidden, alt-t from fzf): the 182 base16 schemes of `modules/colors/presets.tsv` (made from base16-fzf, MIT, by `just presets DIR`), each with its 16 colors; the preview draws a small fzf in one; enter sets 24 fzf keys from it (`COLORS_PRESET_MAP`: base16-fzf's 12 and the base16 styling guide's roles for the rest) as pending edits, replaces the pending fzf edits and resets the saved fzf keys it leaves out, leaving fzx's colors alone) | pick: `--key ID --value VALUE` | alt-h copy hex, alt-e copy escape sequences, ctrl-y copy; theme: alt-x reset, alt-Z revert all (confirm), alt-s save, alt-c copy the `--color` option, alt-S sample, alt-t presets | numbers, names or keys |
| `glyphs` | nerd (Nerd Font glyphs by `nf-` name from the module's `data/glyphnames.json`, Nerd Fonts 3.5.1, or the one the update action downloaded into `$FZX_STATE_DIR/glyphs`), unicode (UnicodeData.txt's named characters with their block; controls, surrogates, private use and the CJK and other ranges left out; a combining mark on ◌), blocks (Blocks.txt: each block's first visible character, range and named count; enter or ctrl-o opens it as `unicode --block NAME`), emoji (emoji-test.txt's fully-qualified ones, sequences whole, with group and subgroup), gitmoji (the module's `data/gitmojis.json`, gitmoji's table, or the one the update action downloaded: field 1 is the `:code:`, the emoji drawn from its code points, the group the description); the Unicode data from `FZX_GLYPHS_UNICODE_DIR` (unicode-data); each list built once into `$FZX_CACHE_DIR/glyphs`, again when its source is newer. Preview: the glyph in colors and on light and dark, its name, code points, `\u` escape, UTF-8 bytes and HTML reference, then the rows of 16 around it with it marked (code points the list does not name are dots) | unicode: `--block NAME` | enter prints the glyphs, ctrl-o a character's block, alt-c copy code points, alt-m names, alt-e escapes, alt-P them side by side in all 256 colors in the pager (`FZX_GLYPHS_PALETTE_CMD`, `colors.print -g`), ctrl-y the glyphs, alt-Y (gitmoji) the emoji itself, alt-U (nerd, gitmoji) download the latest glyph names or gitmoji table | the glyphs (gitmoji: the `:code:`) |
| `history` | global (default: every host, each row naming its host), host, directory, session (zsh-histdb); rows: age of the latest run, runs, failed icon, duration, host, the command colored by its parts (only the command is searched), a command over several lines over several lines, padded under the command column (up to `FZX_HISTORY_MAX_LINES`, 4, then "… +N lines"; `FZX_HISTORY_MULTILINE=0` joins them with ↵); an exit status in `FZX_HISTORY_INTERRUPTED` (130, 141) is interrupted, not failed: its own icon, not red, left out of the failed toggle and the success rate; toggles failed, succeeded, runs (every run); sort recent/frequent/frecent | `[WORDS...]`: the starting query | alt-enter run (exit status 10), alt-c `cd DIR && COMMAND` (the directory it last ran in), ctrl-y copy, alt-x forget (confirm), alt-e failed only, alt-s succeeded only, alt-a every run | the command (multi-line kept) |
| `repos` | all, mine, changed, unsynced, todos; sort recent/name | | enter go (the shell's directory; ctrl-] prints the path), ctrl-o git module, alt-d files, alt-t todos, alt-O tmux workspace, ctrl-e edit, alt-W browse, ctrl-r rescan (every repository, in the background; then a reload; one already running is waited for); actions: fetch, pull (`--ff-only`), links (every ghq repository linked into `FZX_REPOS_LINKS_DIR`) | the repository path |
| `claude` | all (your projects with a CLAUDE.md and every directory Claude has sessions for, from `claude-projects --tsv` in ~/.shell), own, active (uncommitted, unpushed, or a session in `FZX_CLAUDE_ACTIVE_DAYS`); sort recent (last session)/name; rows: name (`*`: sessions only), kind (git, dotbare, plain), version, branch, last session, sessions, changes, ahead/behind, open TODO items and P1s; preview: git status and commits, the top TODO items, the newest sessions' titles and last prompts | | enter goes to the Claude Code running in the project or starts one, then closes (become; in tmux `FZX_CLAUDE_WORKSPACE`'s `workspace claude DIR`: a pane running claude at the root or below, its terminal focused when another shows it, else a new window in the project's main-<name> session or a new session laid out for it; without it a window per project named after it; elsewhere in this terminal), alt-enter the same with `--continue` for a new one, ctrl-] prints the path (the zsh widget, a picker, cds there), ctrl-e edit, alt-i the full `claude-projects show` card in $PAGER, ctrl-o git module, alt-d files, alt-t todos (the project's TODO.md: `todos --dir PATH`); action rescan (the reload key, ctrl-r); zsh: `fzx-claude-widget` (unbound) | the project path |
| `cron` | all (your crontab and the system's), user (your crontab), system (the other users' crontabs in `FZX_CRON_SPOOL_DIR` when sudo is cached; `FZX_CRON_SYSTEM_FILES`: /etc/crontab and /etc/cron.d, names cron skips left out; then anacron's jobs); commented-out entries are listed as disabled (in system files only when their user exists, so the crontab's example line is not), and `CRON_TZ=` puts the entries after it in that zone where cron honors it (`FZX_CRON_HONORS_TZ`: cronie does, Debian's cron does not; the preview says so), scripts (the run-parts directories, each script with the next run of the job that runs its directory, anacron's before a crontab line; names run-parts skips and scripts that are not executable marked); rows: next run (in 15m, due, at boot, disabled, invalid, random (a `~` range of cronie's), never), schedule, user, command, file:line; sort next/file; read on every load (`FZX_PERSIST=none`). Preview: the command highlighted as sh, schedule, user and file, then the next `FZX_CRON_PREVIEW_RUNS` (5) runs; an anacron job's period, delay and last run; a script's file | | ctrl-e edit (your crontab: `crontab -e`; another user's: `sudo crontab -u`; system files and scripts: sudoedit at the line), alt-d disable or enable (comments the line out or in: another user's crontab through `crontab -u`, system files through `sudo -n sed -i`; scripts: `chmod -x` or `+x`, which run-parts honors; others than yours need a cached sudo, since the action runs in the background), alt-enter run now as cron would (as the entry's user, through sudo unless it is you, in its home, with only cron's environment: HOME, LOGNAME, SHELL=/bin/sh, PATH=/usr/bin:/bin, then the crontab's VAR= lines before the entry; `%` as cron takes it; anacron jobs through `anacron -d -f -n`; scripts as root from / with the first system file's variables; output stays until a key), ctrl-y copy | commands (scripts: paths) |
| `docker` | containers (running first), images, volumes, networks, compose; running ones; toggle all (alt-a): every state | | alt-s start/up, ctrl-x stop/down, alt-R restart, alt-x remove (confirm), alt-e exec a shell, alt-E run a typed command in each selected container (through its sh, else as words; readline with the history in `$FZX_STATE_DIR/docker/cmd_history` (`lib/ask.sh`), `FZX_DOCKER_CMD_HISTORY` kept; output stays until a key), ctrl-l follow logs, alt-i inspect; actions: kill, run (image; a typed command through its sh, `--entrypoint sh`), pull, prune, df (`docker system df` and `-v` in $PAGER, any mode) | ids (volume and project names) |
| `audit` | what the audit CLI (0.79 or newer) saved about this machine, each list from audit's own `--fzf` lines (ref, tab, colored row; the id is MODE:REF), previewed by audit's own descriptions: tasks (default; toggle closed), findings (every command's, read at once: `FZX_AUDIT_COMMANDS`, `FZX_AUDIT_SEVERITY`), repos, scripts, bins, runtimes (looks at the machine and saves a packages scan), configs (orphans), runs, fixes | - | ctrl-d done, alt-s in progress (won't do and open in the actions menu), ctrl-e edit the file, alt-u update (repos sync, packages update, runtimes update) and alt-x clean (configs clean), which show audit's plan and ask, ctrl-r rescan | the refs: task ids, finding keys, paths, names, run ids |
| `aws` | ec2 (running ones; toggle all (alt-a): every state, running first; sort state, name), logs (sort name, size), ecs, eks, cache, profiles (sort name), rds (available first; sort state, name); from the menu: volumes, vpcs, subnets, sgs, db-subnets, cache-subnets | | alt-O the console page, ctrl-l an instance's console output in the pager or follow log groups (several merged; ec2 and logs only), alt-i the JSON in the pager; ec2: alt-s start, ctrl-x stop, alt-R reboot (confirm); profiles: alt-u use, alt-L aws-vault login | id (instance id, a resource's name or id) |
| `kdeconnect` | devices (connected first; sort state, name), notifications, commands, sms (newest first; sort recent, name; enter: chat, one thread's messages with the query as the reply) | | devices: alt-I ping, alt-i ring, alt-v clipboard, alt-s share, alt-t text, alt-k keys, alt-m SMS, alt-l lock, alt-u unlock (both confirm), alt-P pair, alt-x unpair (confirm); notifications: alt-d dismiss; commands: alt-enter run (confirm); any: ctrl-r (the reload key) looks again | id (device; DEVICE/NOTIFICATION, DEVICE/COMMAND) |
| `bluetooth` | paired (default: paired or bonded devices), all (every device bluez knows, a scan's finds included; toggle scan keeps one running meanwhile: the source starts `scan.sh` detached when the toggle is on in this mode and stops it on any other load, and it ends by itself once fzf's socket stops answering; it keeps a `bluetoothctl --timeout FZX_BLUETOOTH_SCAN_RUN scan on` client running, 60s at a time, and reloads through `$FZF_SOCK` on its `[NEW]`/`[DEL] Device` lines, at most once a second, since `busctl monitor` needs root); connected first, then paired, then the rest by signal; a header row with the controller (name, power, scanning); rows: state, an icon by bluez's `Icon` property, name, connected/paired/blocked or the signal, trusted, battery (`Battery1`), the address (two devices often share a name); read on every load (`FZX_PERSIST=none`) from one D-Bus call (`busctl GetManagedObjects`, ~20ms, where `bluetoothctl info` takes ~80ms a device; busctl cannot write JSON for number-keyed dictionaries such as the ManufacturerData of devices a scan finds, so then its text form is turned into the same JSON, `bluetooth::text_json`). Preview: `bluetoothctl info` (the header row: `show`), services by name, vendor-specific UUIDs left out | | alt-c connect, alt-d disconnect, alt-i pair (then trust and connect), alt-t trust or untrust (each device flips), alt-x remove (confirm), alt-P power the controller on or off, ctrl-y copy | addresses |
| `displays` | outputs (xrandr's, on first, then connected and off; toggle all: the disconnected ones; each with displayd's name for its monitor, the mode, rate and position on screen, rotation, primary), modes (hidden, `--output NAME`, enter on an output: its modes and rates, each once since xrandr lists a rate again for another modeline, the one on screen and the preferred marked), profiles (with displayd, `FZX_DISPLAYS_DISPLAYD`: `displayd list`, the ones that fit dim the others, the default for what is connected marked); read on every load. Header: displayd's applied profile and whether its daemon runs. Preview: an output's monitor, fingerprint, state and first `FZX_DISPLAYS_PREVIEW_MODES` modes; a mode's xrandr command; a config profile's tables from config.toml, a saved one's layout from displayd's state.json (jq) | modes: `--output NAME` | outputs: enter (and ctrl-o) the output's modes, ctrl-alt-o on (preferred mode, right of an output that is on) or off (never the last one on: a dark screen cannot be put back from here), alt-P primary, alt-m place (asks right of, left of, above, below, same as, and next to which), alt-R rotate (asks); modes: enter sets the mode and rate; profiles: enter applies (`displayd apply`), alt-D makes it the default here; alt-s saves the layout on screen as a profile (asks a name and whether it is the default); actions: rescue (`displayd rescue`), daemon (stop or start) | output names, modes, profile names |
| `ssh` | hosts (default): `~/.ssh/config`'s Host names and its Include files' (patterns left out), known_hosts' unhashed names (`[host]:port` as `ssh://host:port`, addresses left out), and the ssh, scp, rsync, mosh and sftp commands zsh-histdb recorded (`FZX_SSH_HISTDB`: ssh, mosh and sftp's first word that is not an option or its value, with `-l USER`, and the port of `ssh -p` and `sftp -P`; scp and rsync's `HOST:PATH` words; a command's newlines read as blanks and a pipe ends it), merged by `[user@]host` with their sources, last use and count; sort recent (last used first, never used last) or name; a header row with the sorted column marked. Preview: `ssh -G`'s user, hostname, port, identity file and proxy (no connection), whether known_hosts has the host's key (`ssh-keygen -F`, hashed entries too), and the last `FZX_SSH_PREVIEW_COMMANDS` commands that named it. files (hidden, a child from ctrl-o): the files under a directory there, by fd, else find, from a script given to `ssh HOST sh -s` (BatchMode, so a host that asks for a password fails; `FZX_SSH_TIMEOUT`), kept for the session; the preview reads the file's first `FZX_SSH_PREVIEW_BYTES` (`FZX_SSH_PREVIEW_REMOTE=0`: off); one connection serves them all (ControlMaster, closed `FZX_SSH_CONTROL_PERSIST` seconds after) | files: `--host HOST [--dir DIR]` (default ~ there) | enter connects in a new tmux window named after the host (from the M-o popup after the origin pane's window; outside tmux in this terminal) and closes, alt-enter connects here, alt-s sends a local path there and alt-F fetches one (rsync -a with its progress, `FZX_SSH_RSYNC`, else scp -r; both ask the paths), alt-i ssh-copy-id, ctrl-e `~/.ssh/config` at the host's Host line (else its end), ctrl-y copy, ctrl-o the host's files (there alt-F fetches the selected ones into a directory it asks for) | targets (files: `HOST:PATH`) |
| `snippets` | saved (named snippets under `$FZX_STATE_DIR/snippets/saved/<sha1 of the name>/{name,value}`, by name: the name, the text's first line and how many follow). Preview: the name, then the text (`cat -v`) | | enter prints the texts (a print action, so a picker keeps it; from the M-o popup, `FZX_ORIGIN_PANE`, a bracketed paste into its pane instead: fzx-popup.sh would quote printed lines as shell words), ctrl-y copy the texts, ctrl-e edit in $EDITOR (emptied: left as it was), alt-N a new snippet (asks the name, then $EDITOR), alt-R rename, alt-x remove (confirm); zsh: `fzx-snippets-widget` (unbound) inserts the text as it is | the texts |
| `gpg` | keys (every public key), secret (the ones whose secret key is here; `gpg --list-secret-keys`); one row a primary key from `gpg --list-keys --with-colons`: owner trust mark (★ ultimate, ● full, ◐ marginal, ✗ expired, revoked or disabled, dim), the primary user id (other people's text: `fzx::glyphs_plain`), algorithm and size (an ECC key by its curve), created, expires (never, or the date), the secret mark; sort name (default) or created (newest first); a header row. Preview: `gpg --list-keys --keyid-format long` with the fingerprints, offline, and whether the secret key is here | | ctrl-y copy fingerprints, alt-Y the armored public keys to the clipboard (never a secret key), alt-t owner trust (`gpg --edit-key FPR trust quit`), ctrl-e `gpg --edit-key`, alt-x delete public keys (confirm; a key whose secret key is here is refused: `gpg --delete-secret-and-public-key` by hand); action refresh (`gpg --refresh-keys`) | fingerprints |
| `i3` | windows (every workspace's windows from `i3-msg -t get_tree` through jq, output by output: docks and the scratchpad left out; the workspace, output, class and title, ● focused, ◇ floating, ! urgent), workspaces (`get_workspaces`: output, ● focused, ○ visible, ! urgent, how many windows each holds), scratchpad (the `__i3_scratch` workspace's windows); read on every load. Preview: a window's title, class, instance, role, X window, size, floating, fullscreen, marks and urgency; a workspace's windows | | enter: windows focus, workspaces switch, scratchpad show (`[con_id=ID] scratchpad show`), then close; alt-m move windows to a workspace (asks), alt-s send them to the scratchpad, alt-t toggle floating, ctrl-x close them (confirm); workspaces: alt-O move to an output (asks; left, right or a name), alt-R rename (asks); names quoted for i3, and an error i3 reports fails the action with its message | con ids, workspace names |
| `firewall` | rules (ufw's numbered rules: number, to, action colored by kind, from, comment; with ufw off, which numbers nothing, the rules added from `ufw show added`, ids `added:SPEC`, marked not in effect and deleted by rule), apps (the application profiles in `FZX_FIREWALL_APPS_DIR`, every section of each file: name, the rule naming it, ports, title); a header row with ufw's state, default policies and logging. ufw answers only root, so both read it through `sudo -n`: without a cached sudo the header says so and takes the state from ufw.conf, the rules list is empty and apps lists the profiles without their rules; read on every load (`FZX_PERSIST=none`). Preview: the header row's `ufw status verbose`; a rule's fields and the profile it names; a profile's title, description, ports, file and rules | | alt-x delete rules (confirm; highest number first, since numbers shift), alt-N add a typed rule and alt-I insert one above the focused rule (`ufw insert N`; readline with the history in `$FZX_STATE_DIR/firewall/rule_history`, `lib/ask.sh`; allow, deny, reject or limit only, checked with `ufw --dry-run` first), alt-a and alt-D allow and deny profiles, alt-e enable (confirm; `--force`), alt-d disable (confirm); over ssh, deleting a rule that lets the session's port in, denying a profile that covers it, and enabling with no rule that does ask once more; all through sudo in the foreground so it can ask; ctrl-y copy | rules, profile names |
| `browser` | tabs (what is open, `tabs.py`, a window column; Firefox: `recovery.jsonlz4` while it runs, `sessionstore.jsonlz4` after, mozLz4 decoded in pure Python; the Chromium family: the newest `Sessions/Session_*`, SNSS, a command log with no published format, read for navigations, selected pages, and closed tabs and windows; a file it cannot read gets a row saying so, with no URL; enter opens a new tab, since only the debug port can switch to one); history (default: every profile's visits, newest first; `FZX_BROWSER_HISTORY_MAX`, 5000, a profile), bookmarks (by folder path); every Chromium-family profile (`FZX_BROWSER_CHROMIUM_DIRS`: Chrome, Chromium, Brave, Vivaldi; names from Local State) and Firefox profile (the profiles.ini of each of `FZX_BROWSER_FIREFOX_DIRS`: `~/.mozilla`, XDG, snap, flatpak; `FZX_BROWSER_FIREFOX_DIR` names a single one) merged, toggles chrome and firefox, sorts recent and visits; rows: profile, last visit or folder, title, URL. The databases are copied before sqlite3 reads them (a running browser locks them), Chrome's Bookmarks JSON read with jq; cached five minutes. Preview: title, URL, host and path, profile, visits and last visit or folder and date added | | enter opens in the row's own browser and profile (`--profile-directory` / Firefox `--profile`, Developer Edition's binary for dev-edition-* profiles; one call a profile, detached) and closes, ctrl-o opens and stays, alt-O xdg-open, ctrl-y copy URLs, alt-Y titles | URLs |
| `applications` | actions (hidden, `--file FILE`, alt-a: an entry's `[Desktop Action]` groups in `Actions=` order, enter runs the Exec line: gtk-launch and dex cannot; the spec's field codes removed or filled in, the entry's Path and Terminal honored); apps: desktop entries (Type=Application) from `$XDG_DATA_HOME` and `$XDG_DATA_DIRS` (or `FZX_APPLICATIONS_DIRS`), the first directory holding an ID wins; by name: name, main category, comment; toggle hidden (a TryExec not installed, OnlyShowIn and NotShowIn against `$XDG_CURRENT_DESKTOP`, NoDisplay and Hidden ones, dim). Preview: the icon (the theme from GTK's settings.ini or gsettings, the themes it inherits, hicolor, pixmaps; an SVG first, else the largest PNG; chafa), name, generic name, comment, ID, Exec, categories, keywords, the entry's own actions, the file | | enter launches (`gtk-launch ID`, else `dex FILE`, detached) and closes, so a window-manager binding of `fzx -m applications --popup` is a launcher; ctrl-o launches and stays, ctrl-e edit, ctrl-y copy IDs, alt-Y Exec lines | desktop IDs |
| `fonts` | families: fontconfig's (each font's first family name): name, mono marker, style count, formats; toggle mono (spacing mono, dual or charcell). Preview: a sample in the family's regular style, rendered by ImageMagick once per file and settings into `$FZX_CACHE_DIR/fonts` and drawn by chafa (`FZX_FONTS_SAMPLE*`; legible with `FZX_PREVIEW_IMAGE_FORMAT=kitty` or sixels, blocky with symbols), then spacing, formats and every style with its file | | ctrl-y copy names, alt-Y the font files, alt-O open the folder | family names |
| `network` | ports (listening, by port or process), connections (by remote or process), interfaces, routes, wifi (nmcli; strongest first or by name), services (mDNS through avahi, cached `FZX_NETWORK_SERVICES_TTL`), files (hidden: lsof of a process); toggle root (ss and lsof through `sudo -n`) | files: `--pid PID` | ctrl-x SIGTERM to the port's process, each of them when several share it (confirm; sudo when not yours, `sudo fuser -k` without a visible process), ctrl-o the process's open files, alt-c connect (a saved connection, else nmcli asks for the password), alt-d disconnect (confirm), alt-s rescan wifi / browse services again, alt-O open web services, alt-u root, ctrl-y copy | addresses, interface names, SSIDs, file names |
| `github` | repos, code (GitHub search through gh; enter runs the query, GitHub qualifiers in it, a code query of qualifiers alone asks for words; an empty query lists the mode's recent searches; ctrl-t filters the results with fzf instead, and back), mine (yours, or `--owner NAME`'s), starred (both filtered by fzf: switching to or from them turns fzf's search on or off in place, `github::refresh`), tree (hidden: a repository's files at a commit), repo (hidden: a repository's hub, ctrl-o on a repository row: files, open issues, open pull requests and workflow runs with their counts and the last run's state, each row opening its list as a child session on enter or ctrl-o; preview: the README, the first issues or pull requests, the latest runs), runs (hidden: a repository's workflow runs, latest first: state, workflow, title, branch, event, age and duration; preview: the run and its jobs, a failed job's failed steps, cached by the run's last update), issues and prs (the repository here, from its origin remote, or `--repo`'s; with no GitHub repository here or the everywhere toggle (in place: the refresh hook rewrites the header naming the scope), the ones involving you anywhere through the search API; open ones, closed and merged too with the closed toggle; state icon, labels in their GitHub colors, author and age, a pull request's size and review; preview: the state's icon in its color, details, labels as chips, a pull request's branches, review (icon) and checks; the body and its reactions, then the comments and a pull request's reviews oldest first, as markdown, each under a header line fzx draws over a marker after rendering (author, association, verdict and date, a rule to the preview's width; `FZX_COLORS[github_author]`), and its reactions; then a pull request's review threads (GraphQL `reviewThreads`: REST has no resolved state) by file and line, each under a `path:line · outdated · resolved` header line with the last `FZX_GITHUB_HUNK_LINES` (4) lines of its diff and its comments, a resolved one as its header alone (cached with the view; a failed read leaves them out and is tried again); cached by the last update), notifications (unread, the latest 50; the read toggle adds read ones; each row links to its subject's page, so an issue's or pull request's preview and actions work on it); toggles private, public, sources, forks (every repository list; both of a pair or neither: all) and missing (not cloned here; cloned ones are marked); searches and lists cached for `FZX_GITHUB_CACHE_TTL`, issue, pull request, notification and run lists and the hub's counts for `FZX_GITHUB_ISSUES_TTL` (2m; dropped by their actions), trees and file contents by sha; GitHub's emoji shortcodes shown as characters; f2 lists every rate limit | `[--query Q]`; mine: `--owner NAME`; tree: `--repo OWNER/REPO [--ref REF]`; issues, prs, repo, runs: `--repo OWNER/REPO` | alt-O browser, alt-c clone (ghq; yours over ssh) and link, alt-d fetch (files, directories; a repository is cloned), ctrl-e a read-only copy in $EDITOR, alt-s star (starred: unstar), alt-F fork (confirm), alt-e settings page, alt-W the search on github.com, ctrl-y copy, ctrl-o the repository's hub (a code hit: its files), alt-H code search in the repository (code: narrow the search to it), alt-1..8 toggles; issues, prs and notifications (an issue's or a pull request's): alt-k checkout (a pull request, or a branch for an issue, in the repository here or its ghq clone), alt-m comment ($EDITOR), alt-x close and alt-X reopen (confirm); runs: alt-l the log in $PAGER (failed jobs of a failed run; a running one is watched), alt-enter rerun (a failed run's failed jobs), alt-x cancel (confirm); notifications: alt-u mark read; zsh: `ghs`, `ghsc`, `ghfetch URL [--dest DIR]` | github.com URLs |
| `tasks` | selected (this repository's tasks, read now, and the ones picked with ctrl-t), repos (every task of the projects chosen), all, projects (the repositories with tasks; enter or ctrl-t chooses); make targets (`##` docs), just recipes, package.json scripts (pnpm, yarn or bun by lockfile, else npm), Taskfile tasks (go-task; a `task` that is taskwarrior is left alone), cargo aliases, pdm/poe/hatch scripts; every repository scanned in parallel into `$FZX_CACHE_DIR/tasks/index`, served stale and scanned again in the background after `FZX_TASKS_TTL`; picks and projects in `$FZX_STATE_DIR/tasks`; the preview highlights the definition in its file's language (npm JSON, make Makefile, Taskfile YAML, TOML; just recipes and the command line as bash) | `[--paste PANE]` | enter runs the task in its repository (then waits for a key), alt-enter with arguments, ctrl-t pick, ctrl-e the definition in $EDITOR, ctrl-r (the reload key) scans again, ctrl-y copy; with `--paste PANE` (fzx's `--to PANE`, so `--loop` and `--submit` work too) enter pastes the command line (`cd DIR && CMD` for another repository; the `line` action) into the pane and alt-x runs it in place | `project:task` (projects: directories); a colored icon per runner (`FZX_COLORS[tasks_kind_<runner>]`) with Nerd Font icons |
| `shell` | commands (the first of each name on PATH, then zsh's builtins and reserved words), aliases (regular, global, suffix), functions (completion functions with the completion toggle), params (the zsh dump's parameters, with the exported ones' values from the environment fzx started with, saved in the session; exported toggle: those only), completions (zsh-complete's bindings, ~/.shell's completion manager: one row per command with its source, how many sources have a completion for it, and file, by name or by source, the commands you have (PATH, aliases, functions) unless toggle all; `zsh-complete list --tsv` takes 15s or more, so the mode keeps its list in `$FZX_CACHE_DIR/shell/completions.tsv` for `FZX_SHELL_COMPLETIONS_TTL` (a day) while the module stays `FZX_PERSIST=none`; the preview shows each binding's source, function, file, upstream, revision, lines and when the function changed (the upstream commit zsh-complete records for a fetched file, its last commit, else the file's date; unknown for a generated copy, whose date is only when it was made), how many subcommands and switches the file names (read from its text; a file that asks the program itself says so), how often zsh-complete's lookups.db has it used and its average time (a lookup made at a high load per CPU weighs less, one above `FZX_SHELL_LOAD_MAX` is left out), the other sources that have one, a line each with its last upstream change and the same counts (kept per file in `$FZX_CACHE_DIR/shell/facts`), then the comments the file begins with; ctrl-r (the reload key) asks again, alt-i runs `zsh-complete status` in the pager, ctrl-e edits the file, a downloaded one through `zsh-complete overrides --edit`; the PROB column counts the rows of problems), problems (`zsh-complete lint --report --tsv`, asked each time, since it reads only saved results, and kept in `$FZX_CACHE_DIR/shell/problems.tsv` for the previews; the kind field `problem:RULE:LINE:WORD` tells a command's rows apart, and the actions get name and kind; the rows of the preview come from zsh-complete's lint.db; choose runs `zsh-complete compare` and picks in an fzf of its own), zstyles (each style, the context pattern it is set for and its value, in the order zsh tries the patterns; sort: style (the default) or pattern; toggle compsys: `:completion:` contexts only; the row's id is the whole `zstyle` command, which enter inserts as it is. `zstyles.tsv` is a dump of its own, written at the shell's second prompt and whenever fzx starts from the shell, since plugins loaded after the first prompt set most of them; it is used at any age. ctrl-e searches `FZX_SHELL_ZSTYLE_PATHS` for the line that sets it, as zsh does not record it). Aliases, functions and parameters come from `modules/shell/dump.zsh`, written by shell/fzx.zsh at the first prompt and by its shell widget (alt-s) before it opens the module, used for `FZX_SHELL_DUMP_TTL`, else an interactive `zsh -ic`. Values of names matching `FZX_SHELL_SECRETS`, or with a password or a token in a URL, are masked (in aliases and functions only the secret itself, by `fzx-shell-redact`) and never written to the dump; the reveal toggle shows exported ones. Preview: a command's locations, whatis and tldr (else man) page, a builtin's zshbuiltins entry, an alias's definition and what its first word is, a function's definition (else its file), a parameter's whole value, a zstyle's command, the style's other patterns and its zshcompsys entry ; matches (hidden: every completion of the shell's command line with what completes it and how long it took, from ~/.shell's completion-view, which opens it) | | ctrl-e a function's file at its definition or a command's script in $EDITOR; completions and problems: alt-l recheck, alt-c compare, alt-u choose another source, alt-O the source's issues, alt-a allow a problem from now on, alt-h the tldr or man page in the pager, alt-Y copy parameter or zstyle values, ctrl-y copy names; alt-1..5 toggles completion, exported, reveal, all, compsys | names (zstyles: the commands) |
| `tests` | test runs test-progress keeps (`FZX_TESTS_CMD`, ~/.shell's `test-progress`): `list --tsv` (`FZX_TESTS_RUNS`, 400) read on every load; runs (active first, then newest), projects (each one's latest run), failures (the failing tests of each project's latest run with failures, from its `events.jsonl`: the first message line that is not bats' location, `tests::failures`), flaky (the tests that passed in some of a project's last `FZX_TESTS_FLAKY_RUNS` runs and failed in others, with the counts and the mean load of each), timeline (newest first, the day on each day's first run); toggles active, failed (or aborted), here (runs whose start record's root is this repository's top, from the first line of each `events.jsonl` only). A row's id is the run directory (a failure: `\x1f` and its test number), with `--id-nth=1`. While a run is going the source keeps a watcher (`tests::watch`, `state/bg_pgid`) that posts `track-current+reload-sync` every `FZX_TESTS_INTERVAL` seconds; the load that finds none running stops it, so an idle list costs nothing. Preview: `test-progress show`; a failure's name, file and messages | - | enter: an active run in tmux switches to its pane (the start record's `tmux.pane`, while that pane exists and the run's pid lives), else `test-progress watch -r bar --hold` in place; ctrl-e (go) a failing test's file at its line (bats' `(in test file F, line N)`, else the line naming it) or a run's root; alt-enter reruns (`test-progress -C ROOT` in a new tmux window, once per project: detection mode, not the recorded command, whose formatter flags test-progress added), alt-l the log in $PAGER, ctrl-x stop (confirm; SIGINT to the start record's pid), alt-D `test-progress dashboard`, ctrl-l `watch --follow PROJECT` in a split, ctrl-y copy | `PROJECT/ID` (a failure: with `#N name: telling line`) |
| `notifications` | history (`notifyd ctl history --json`; updates of one notification share notifyd's id, so a row's id is ID@TIME), open (on screen, waiting, held back, snoozed, hidden: `ctl list`, and `--hidden`); sort recent, app; markup and control characters dropped; `FZX_LOG_ARGS=0`, nothing cached | - | enter: show again (`ctl pop`, the newest version only), open: its default action; ctrl-y title and text; alt-O open its links; alt-h hide its program for a time asked; unhide; alt-m pause or resume; alt-x forget, open: close; alt-u undo; clear | the id |
| `nvim` | buffers (every running nvim's listed ones, last used first; sort name; toggles unsaved (alt-u), headless), instances (the nvims in tmux's order: directory, buffers, unsaved), oldfiles (nvim's shada list, read by an `nvim -u NONE` that does not write it back, then the running ones' `v:oldfiles`; existing files) | | enter goes to the buffer in its nvim's pane (oldfiles: the go built-in), alt-s save, ctrl-x close / quit (asks when unsaved); ctrl-y copies the path | the path |
| `todos` | here (the nearest TODO.md in the format from here, or from `--dir`'s directory, up through the parents to ~ (outside ~, to /; todo-status stops at the project's top); a launch that names no mode and no `--dir` starts in all when there is none: `todos::start_mode`), all (every repository's: ghq's, `FZX_TODOS_ROOTS`, the git repositories directly under ~ such as ~/.shell (`FZX_TODOS_HOME_REPOS`), the TODO.md files the dotbare repository tracks such as ~/.config/tmux's (`FZX_TODOS_DOTBARE_DIR`, `git ls-files`, ~20ms), and `FZX_TODOS_FILES`; read on every load, so ctrl-r rescans); toggle done (the done items, those finished since the system booted first and bright: their `(done YYYY-MM-DD HH:MM)` tag, else git blame of their checkbox line; `todos::since`, `FZX_TODOS_SINCE`), dates (alt-t: the column between the section and the title: when an open item was added, a finished one done; in the updated sort the change it goes by; `ago`, `ago-min`, `date`, off, as git's: `fzx::date_style`); sort urgency/updated/file (updated: open, then finished since boot, then done, each by its last change: git blame over the item's lines, `-w -M` and through a textconv that drops `(added YYYY-MM-DD)` tags, cached per file under `$FZX_CACHE_DIR/todos/updated` by mtime and size, `todos::updated`) ; toggle icons (alt-i, on by default: a category's icon in place of its name) | `[--dir DIR] [--paste PANE] [QUERY...]` | enter go (the item's file at its line), ctrl-d done (tagged `(done YYYY-MM-DD HH:MM)`), alt-s being worked on (`- [~]`, shown `FZX_TODOS_WIP_ICON` ◐; toggles back to open; `FZX_TODOS_STALE_ICON` ◌ when the Claude Code session that claimed it is gone, from ~/.shell's `todo-claims list`, the preview naming the session; its state is at the right end of the preview's first line, as `▶ in-progress (session abcdef, 3.5 hours ago)`), ctrl-e edit at the line, ctrl-y copy titles, alt-y copy lines | `TODO.md:LINE ☐  (Pn) [category] Title` per item (with `--paste` or `--to`, or in tmux without them the window's Claude Code pane (`FZX_OUTPUT_CLAUDE`), pasted into the pane through the send action; the list stays open by default, `FZX_OUTPUT_LOOP`; submitted to Claude Code, ~/.shell's submit hook marks them `- [~]` and claims them for the session; a left-behind item's line reads `◌`, which the hook takes over) |
| `transcript` | log (your prompts, Claude's replies and recaps, compactions), prompts, all (every entry: tool calls, notices, turn ends), sessions (recent Claude Code sessions, `●` the running ones); toggles notices, tools, turns add those kinds in log and prompts. Rows from ~/.shell's `claude-log` (`FZX_TRANSCRIPT_CMD`), newest first, id the entry's place in the transcript (`--id-nth=1`). The first load resolves the args to a transcript and pins it in `state/transcript_path`, so a newer session starting in the directory does not take the list over. A watcher (`transcript::watch`, `state/bg_pgid`; inotifywait on the file, else its size every `FZX_TRANSCRIPT_WATCH_POLL` seconds; `FZX_TRANSCRIPT_WATCH=0` none) reloads as the session writes: with the cursor on the newest entry and no query it posts `reload-sync(...)+first` (fzf's `--listen` GET gives the position), else `track-current+reload-sync(...)`, so reading an older entry is never interrupted. Preview: `claude-log --show ID` (a prompt with its turn: length, tool calls, files changed, last reply; a reply with the tool calls after it and their output; a tool call's input and result); a session its path and conversation | `--session ID` (a prefix), `--pane PANE` (the Claude in that tmux pane), `--file PATH`; none: the newest session of the directory's project, or the newest anywhere, named in the header | enter reads the entry in $PAGER (alt-v the selection), in sessions opens the session as a child screen; alt-t goes to the session's tmux pane while it runs, alt-Y copies the entries' text | the ids |
| `torrents` | all (Transmission's queue order; sort added, name, size, ratio), active (downloading or seeding), done | | enter pauses or resumes, alt-N add (a magnet link, URL or .torrent file, asked), alt-s resume, ctrl-x pause, alt-Y copy the magnet link, alt-v verify, alt-x remove (asks), ctrl-o browse the download; menu: announce, delete (asks; the files too); ctrl-y copies the name | the hash |
| `trash` | all (`trash-list -a --json`, ~/.shell's: every volume's items; the id is the `.trashinfo` file); toggle here (deleted under this directory); sort recent, size, path; preview: the contents, as files draws them | - | enter: put back (`trash-restore --id`, which asks when something is there now); restore-here; ctrl-y the path; alt-x delete for good (only an item trash-list has, at files/NAME beside its info/NAME.trashinfo); empty (`trash-empty`) | the .trashinfo file |
| `sandbox` | options (fzf's long options from `fzf --man`'s OPTIONS, by section, with their argument; the set ones marked with their value, the ones fzf changes while running tagged live: `SANDBOX_LIVE`, an option, its change- or toggle- action, checked against the man page by test/sandbox.bats), actions (AVAILABLE ACTIONS with their note or default keys), events (the target's log, newest first: each event with the target's query, match count and position, and what the sandbox sent), changes (fzf's changelog, from the installed version back: a row per entry, `VERSION#N`, and one per fenced example in it, `VERSION#N.M`; fetched once per fzf version, from its tag, into `$FZX_CACHE_DIR/sandbox/changes-VERSION`, control characters left out; enter on an example prints it in full and runs it in the split, in the target's place, when enter alone follows: it is code from the network); toggles set, live, examples. The tables are read once per fzf version into `$FZX_CACHE_DIR/sandbox`. Under fzx in tmux the source keeps a target: `$FZX_SESSION_DIR/sandbox/target.sh`, the input (a built-in sample: tab-separated fields, ANSI colors, long lines, multi-line items under --read0; or files, ps, a typed command) piped into `fzf --listen` with a bind per event that logs it (chained before the user's own --bind on that event) and the options set, in a split beside the pane (`FZX_SANDBOX_WIDTH`). The session's background job (`sandbox::watch`) reloads the events list as the log grows and closes the split when it is stopped (the session's end, leaving the screen; the pane id kept in memory, since the session directory goes first) or fzx is gone. The target keeps the user's FZF_DEFAULT_OPTS(_FILE) unless alt-D starts it from fzf's own defaults | - | enter: an option set (a flag on or off, else its value asked with the current one filled in) live through its action when fzf has one (a toggle only from unset to its bare flag), else the target relaunches (respawn-pane) with every option set, its typed query and cursor kept (GET on its socket; the cursor back on its first load); an action sent, its argument asked; alt-x unset, alt-X reset all, alt-l relaunch (the split made again when closed), alt-i input, alt-D defaults, alt-e copy the options as an fzf command line, alt-d empty the log | the names |
| `fzx` | stats: per module runs, accepted, aborted, actions, navigation, last use; preview: how its runs ended, the modes shown, toggles turned on, sorts chosen, actions (and failures), the screens it was reached from and went on to, placements, the hours its runs start (bars); enter opens the module. times: per module from stats.tsv (see Statistics), a header row; preview: the figures beside their rank and median, advice, the fields explained; enter opens the module. history: one entry per session tree that ended, newest first (see History): the module's icon, module:mode, age, directory, how many were selected, the query and the line under the cursor; read on every load (`FZX_PERSIST=none`). Preview: module and mode, arguments, directory, when it was left, query, toggles, sort, scope, layout, placement, the module's own view state, the cursor's line and the selection | | enter opens the entry again as a screen of this list, cursor and selection put back; alt-x deletes entries (confirm), ctrl-y copies their names (`fzx --resume NAME`) | entry names |
| `sessions` | every session tree but its own, newest first, each root followed by its screens depth first: state (kept: `--keep`, its owner gone; live: its owner runs, in another terminal; dead: not swept yet), module:mode (the screen on display bold), age, directory, arguments, query; read on every load (`FZX_PERSIST=none`). Preview: the path from the root, what enter does, module, mode, args, query, toggles, sort, directory, age, owner, placement and the cached views | | enter: a kept tree's session resumes here (`become(fzx --resume SID)`: this list's fzf is replaced, and its owner cleans up only its own tree). The list's owner adopts the tree: it copies its pid and start time into the tree's root, so other terminals see the tree live while it runs here, and records it in its own root's `state/adopt`, so its relaunch loop also relaunches the tree's `state/current` when a placement change into or out of a pane asks for it there; once the owner exits the tree is kept again, its owner gone, and the owner removes the resize hook its launches set; any other opens as a copy, a screen of this list (`nav goto` with the session's module, mode and arguments, then its query, toggles and sort copied over, so back returns to the list), since two fzfs on one session would share its socket and state and the live owner would delete it on exit; alt-x deletes kept trees (confirm; any of their screens names the tree; live ones refused), ctrl-y copy | session ids |
| `workspaces` | tmux workspaces (`FZX_WORKSPACE_CMD`, `~/.config/tmux/scripts/workspace`, tmux 0.36.0+): `workspace list`, the family's open sessions first, then the predefined sessions that are not open, then recent directories newest first, each with an open or closed mark, its name without the family prefix (`@send_session_family`), its type with an icon (`FZX_WORKSPACES_ICONS`, `FZX_COLORS[workspaces_TYPE]`) and its root under ~; modes all, open, recent (closed directories) and predefined; toggles (mode all, off) claude (directories with Claude Code sessions, the last used first, from the claude module's cache; one at least `FZX_CLAUDE_TTL` old is renewed behind the list) and repos (the repos module's list) add, marked new, the directories whose path is no listed workspace's root (nor, known from sessions only, below a claude or git workspace's); read on every load. Preview: `workspace type KEY`; an open session's windows and panes with their commands and directories; a closed one's layout file and its header comment (`workspace predefined NAME`, else `layouts/NN-TYPE.sh`); for claude and git types the branch and changes, for claude the open TODO.md items. `workspace pick` (in i3's $mod+p popup, `workspace popup`, tmux 0.48.0; tmux 0.43.0 for `--main` and the client) runs this module once `fzx -m workspaces --dry-run` succeeds | - | enter opens it in the main terminal (`workspace open --main`: a terminal showing it gets the focus, else the session's family's most recent one, as `workspace claude` does), alt-enter here (`workspace open`), several marked all created (`workspace open --detach`, tmux 0.64.0) and the first shown, both on `WORKSPACE_CLIENT` when set (`workspace pick` passes its client), ctrl-] prints the KEY (`workspace pick` opens it here), alt-X resets the open sessions (confirm; rebuilt from their layout), ctrl-x kills them (confirm; through `family-stay.sh kill`, so their clients stay in the family), alt-d forgets recent directories. repos and dirs get alt-O, open the row as a workspace, where the command is | the keys |
| `youtube` | search (YouTube through yt-dlp, `FZX_YOUTUBE_RESULTS` (30) a search; enter runs the query, an empty query lists the recent searches, `FZX_YOUTUBE_HISTORY_MAX`; searches cached `FZX_YOUTUBE_CACHE_TTL`), formats (hidden: a video's formats, `--url URL`, a child session from ctrl-o). Preview: the thumbnail (chafa, `FZX_YOUTUBE_THUMBS`, fetched once with curl) above the details and description | `[--query Q]`; formats: `--url URL` | alt-enter play in mpv (detached, `FZX_YOUTUBE_PLAYER`), alt-a the audio in this terminal, alt-O browser, alt-m save as mp3 (`FZX_YOUTUBE_AUDIO_DIR`, needs ffmpeg), alt-d download (formats: also enter; the selected ones, a video-only one merged with the best audio; `FZX_YOUTUBE_VIDEO_DIR`), alt-L library (`FZX_YOUTUBE_LIBRARY_CMD` with the urls, e.g. `(musicman youtube)`; enter on the marked videos with `FZX_YOUTUBE_ENTER=library`, not in a picker), ctrl-o formats; tab marks several | video URLs |
| `menu` | list (module order), groups (most used first, then by group) | | enter opens the entry (on a group header: moves down) | entry id |
| `actions` | | groups of `names args... --fzx--` (built by the actions key) | enter runs the action, then back | |
| `stdin` | main: lines piped into fzx that no module recognises (see Piping), as they came; the preview (hidden) the whole line | | enter prints the lines picked (always a picker); ctrl-y copies them | the line |
| `fzftab` | colors, the first mode: the group patterns, shown as `group:*command*` (`group-color-map`'s patterns from `FZX_FZFTAB_COLORS_FILE`, ~/.shell's fzf-tab-colors.tsv, each with its style, the group names it colors, and `*` on patterns something else depends on: the preview's groups, the group order, the source map), then the cycle as `group:1`, `group:2`, ... (the colors groups take by place when no pattern colors them; patterns and cycle colors take a second color, for the words after the first of a multi-word name), then the global color roles (from `fzf-tab-preview --roles`, six built in), settings (fzf-tab's zstyles, from fzf-tab's own spec, zstyles.tsv in its data/ or lib/ (`FZX_FZFTAB_SPEC`, else where fzf-tab is installed): kind, allowed values, default, a setting without a row in the file shows what the shell sets, `set in zsh`, from the shell module's zstyle dump; the editable kinds only (no styles, maps, commands and paths, nor fzf-flags and fzf-bindings, whose words hold spaces), a fork's own tagged fork; enter opens the values child, fzftab:values, whose enter sends the query or the marked values back), seen (every group name fzf-tab's `group-log` has recorded, with the commands it came from and the pattern that colors it), sources (`FZX_FZFTAB_SOURCES_FILE`: the command and group patterns whose rows an fzx module formats); seen and sources have a header row; edits go to a working copy (● marks what differs from the file) until saved; rows of kinds fzx does not know are kept as written, and no row is written with an empty column between filled ones | | enter color (colors:pick) or value (settings), alt-e second color, alt-E clear it, alt-N new group pattern from the query, a cycle color without one, alt-x remove, alt-up/alt-down order, alt-Z revert, alt-s save (comment lines kept) | ids |

`files` uses `FZX_PERSIST=cache:5m`; its base directory is resolved physically (`pwd -P`) because fd and rg
report resolved paths. `logs` reads `FZX_LOGS_FILES` (name to path) and `FZX_LOGS_GLOBS` from config.
`git` uses one line format (`id<TAB>display`) in every mode, so preview, actions and ctrl-o dispatch on the
current mode and switching never restarts fzf; an action that does not apply to the mode does nothing.
Its callbacks take the module args explicitly (`<verb> [module args] -- <ids>`), so a session opened on
another directory acts on that repository, standalone too. Failed actions wait for a key so the error stays
visible. Menu entries apply only inside a work tree (stash only when stashes exist); summaries report
changes, commits ahead/behind the upstream (no fetch), branch counts and stashes. `FZX_GIT_DIFF_FILTER`
(e.g. `delta --paging=never`) is applied to preview diffs. There is no discard/restore key on purpose.
`files` (files and dirs modes) and `dirs` decorate their display column with prettypath icons and colors
when `FZX_PRETTY` is `auto` (the default; on when `prettypath` 0.2.0 or later is installed) or `1`
(lib/pretty.sh): paths go in absolute, unstatted (prettypath stats only for
size and date tokens, and the display format has none), and `--base` cuts the base directory from the shown
one; dirs, recent and github add prettypath's display as a column beside their own (`fzx::pretty_field`, one
`--field` pass over a copy of the path column). `fzx::pretty_level` reads the installed prettypath's
`--version` (`prettypath X.Y.Z`; read with stdin closed, since builds without `--version` read it) once per
binary (path and mtime, cached in `$FZX_CACHE_DIR/prettypath/`): anything older than 0.2.0, or a dev build,
is `legacy`, which `fzx::pretty_on` treats as no prettypath (plain displays, and one warning in the log).
Directories keep fd's trailing `/` into prettypath, which marks them as directories (folder icon) and drops
it from `%path%`; `--dirs` marks every path as one for lists without the slash (zoxide). The display is
streamed; prettypath's `make bench` measures its cost per path (a few µs under luajit, its launcher's
default). The contract is prettypath's `docs/contract.md`: the calls fzx makes and what it counts on (a line
out per line in, `%path%` exact as the row id, `--field=-1` leaving the other fields alone), checked there by
its specs and here by test/pretty.bats's "real prettypath" cases, which CI runs against the version in
`PRETTYPATH_VERSION` (.github/workflows/ci.yml): raise it with each prettypath release. 0.10.0 changes
nothing fzx calls; its displays show control characters in a name as `?` (the id stays exact, but for a CR at
the end of a line, which is dropped), folder icons differ by directory name (`.git`, `src`), and the user's
`PRETTYPATH_COLORS` recolors them.
`files` lists in path order (component by component, so `a/` comes before `a-b/`) or newest first, and
leaves `FZX_FILES_EXCLUDES` (tool caches such as `.ruff_cache`) out of every mode. With follow off,
symbolic links are listed by their target's kind but not entered: fd's `--type f`/`--type d` skip links, so
a second `--type l` pass sorts them into files or dirs and drops broken ones. grep mode uses ripgrep, else
`grep -E` (smart case emulated, binary files skipped, no ignore files); it runs from inside the base with
`--exclude-dir='.?*'`, since GNU grep matches `--exclude-dir='.*'` against a `.` or dot-named base itself
and searches nothing. ctrl-t (`FZX_KEYS[files.filter]`, sessions only) switches grep mode between grepping
(the query is the term, a reload per change) and fzf filtering the matches (`unbind(change)+enable-search`;
the term is frozen in `state/files_grep_term`, the source greps it on reloads and toggles, and the header
shows it, through `meta/header` in the header position); again restores the term as the query and greps.
Entering the mode starts grepping. The preview starts with one line: the path under ~ and the size (a directory's
entry count, a link's target); images go through chafa (`FZX_FILES_IMAGE_FORMAT`, symbols by default).
`shell/fzx.zsh` also defines `fzf`: with no options and a terminal on stdin it runs `fzx -m files`,
otherwise the real fzf (`FZX_ZSH_NO_FZF=1` before sourcing leaves fzf alone).
`history` reads `FZX_HISTDB_FILE` (default `$HISTDB_FILE`, else `~/.histdb/zsh-history.db`) read-only, one row
per command: the id is the latest run's `history.id` (sqlite takes bare columns from the row holding
`max()`), and insert/run look the text up by id, since commands span lines. Directory mode matches the
logical `$PWD` (what histdb stores) and the resolved path, `LIKE` escaped with `!`. Session mode uses
`FZX_HISTDB_SESSION`, which the zsh widget sets from the shell's `HISTDB_SESSION` (outside the widget: this
host's latest session). The widget (ctrl-r, `FZX_ZSH_KEYS[history]`) starts in `FZX_ZSH_HISTORY_MODE`
(global by default; alt-0/alt-9 step through the modes), replaces the line with the result and accepts it
when fzx exits 10 (the run action). Delete removes every run and the command row, as histdb's `--forget`
does, and drops the cache. `FZX_PERSIST=none`: the module keeps its own cache instead. host and global by
recency, the slow ones (105k commands, 340k runs: 0.55s in sqlite before the first row), keep their raw rows in
`$FZX_CACHE_DIR/history/<mode>.v2.rows` (newlines as `\x1e`) with the last run's id; a run queries only the commands run from that
id on (histdb fills a run's status and duration when it ends, so the last cached one is read again), prints
them first and then the cached rows of the other commands. A database whose last id is below the cache's is
read whole. Rows are formatted on every run (ages stay current), through mawk when installed (about twice
as fast as gawk); `tee -p` writes the cache whole when fzf stops reading early.
`repos` lists `ghq list -p` plus repositories under `FZX_REPOS_ROOTS` (resolved, so `~/git` links into ghq
collapse) and joins them with `$FZX_CACHE_DIR/repos/status` (`path, branch, changed, ahead, behind, last commit,
open TODO items`). The list itself takes ~40ms; `git status` over 300 repositories takes ~15s even in
parallel (a few large checkouts dominate), so the scan is `start:+bg-transform(fzx _cb transform refresh)`:
at most once per `FZX_REPOS_TTL`, `FZX_REPOS_JOBS` at a time under `nice`, each status limited to
`FZX_REPOS_TIMEOUT`, one scan at a time (a lock directory), and a reload only when the cache changed. fetch
and pull rescan just their repositories. The mine mode's owners default to git's `github.user`, `ghq.user`,
then gh's `hosts.yml` (no network). The zsh widget (alt-r, `FZX_ZSH_KEYS[repos]`) cds into the result.
`claude` keeps `claude-projects --tsv` (a few seconds: git state, todo-status and the session store for ~50 projects) in `$FZX_CACHE_DIR/claude/projects` and formats it on every open, so ages stay current; the first open ever waits for the scan, later ones refresh it in the background as repos does (`FZX_CLAUDE_TTL`, a lock, a reload only when the rows changed; a failed or empty scan keeps the cache). The preview does not run `claude-projects show` (~2s, most of it test totals): it reads the cached row, git, TODO.md and the newest transcripts in `${CLAUDE_CONFIG_DIR:-~/.claude}/projects/<path with non-alphanumerics as ->` (their `custom-title` and `last-prompt` records, through jq), so sessions started only in subdirectories show as such; the full card is the card action.
`cron` turns each schedule into systemd OnCalendar expressions (fields expanded to lists, month and day
names, 7 as Sunday, the @ shortcuts; @weekly is Sunday, as cron has it, not systemd's Monday) and computes
every next run with one `systemd-analyze calendar` call, which prints a block per expression in order; when
it fails (it rejects one expression and the order no longer holds) each expression is asked on its own.
cron runs an entry whose day of month and day of week are both restricted (neither starts with `*`) on
either, where systemd needs both, so such an entry is two expressions and the earlier run wins. anacron
jobs come due PERIOD local days after their last run, the mtime of `FZX_CRON_ANACRON_SPOOL/JOB` (the
files themselves are root's); a job never run is due. Your crontab is changed through `crontab -l` and
`crontab -`; system entries are only edited (sudoedit), not disabled or run, since they run as root with
cron's environment.
`nvim` finds the servers and their panes through lib/nvim.sh (the go built-in's lookup) and asks all of them at once, each
for `FZX_NVIM_TIMEOUT` (2) seconds at most with `--remote-expr` (rows.py): one suspended is never asked, as it would not
answer, and one at a prompt is a row that says so. Actions look the server up again by its pid, so a stale list reaches
no other nvim. An unsaved buffer's preview is its text from nvim, in a file of its name. An nvim in no pane of this tmux
(a popup's, another terminal's) is listed, but there is nowhere to go to.
`torrents` speaks Transmission's web API (`FZX_TORRENTS_URL`, curl and jq; no transmission-remote) in the form every
version up to 4.1 takes: the first request of a call is refused with the session id to send (409), so each is two. An
empty list of ids means every torrent there, so an action without a selection sends nothing. The password
(`FZX_TORRENTS_AUTH`) goes to curl through a descriptor. The menu lists it where something answers at the URL.
`docker` actions check the mode they run in and refuse the ones that do not apply (exec on an image) rather
than guess; compose projects are addressed by name (`docker compose -p`). Image previews read config fields
through `index` and lists through `range`: docker 28 returns maps and `[]interface {}` there, where a missing
key is an error and `join` fails. exec tries `FZX_DOCKER_SHELLS` in order. The menu shows docker entries
only when the daemon answers within 2 seconds.
`aws` changes nothing but an EC2 instance's power state, confirmed first; nothing terminates or deletes, and a test
keeps it so. It uses what the CLI resolves (credentials and Region, env variables first), or the profile chosen in
its profiles mode (`$FZX_STATE_DIR/aws/profile`, passed as `--profile`, which unlike `AWS_PROFILE` wins over keys in
the environment; choosing one drops what the session read as the other), and checks neither for the menu, where a request would be slow:
the entries show wherever `aws` is installed, and a list that cannot be read is a row saying why, not cached. Every
request runs with no pager and bounded waits (`FZX_AWS_TIMEOUT`, `FZX_AWS_ATTEMPTS`). An instance's details are a
hidden 0x1f-separated field of its row, so moving the cursor asks nothing (and shows what the last read saw, until
ctrl-r). Lists use `--output text --query`, so the module needs no jq; a value AWS did not send is the CLI's `None`.
What a preview does ask for (log events, ECS services, EKS node groups) is kept in `aws_preview/` in the session for
`FZX_AWS_PREVIEW_TTL` seconds, written whole through a temporary file since fzf kills a preview when the cursor moves;
a failure is not kept, and a read of the list removes the directory, so ctrl-r refreshes both. EKS has no call that
describes several clusters, so its list makes one request per cluster, `FZX_AWS_JOBS` at a time.
The plain lists (`resources.sh`) are one table row per mode: the fields, the columns, the preview's labels. They are
hidden modes, opened from the menu, so the footer keeps the services. Console output and log events pass through
`aws::clean`: colors stay, what moves the cursor or clears the screen goes.
`kdeconnect` asks the daemon on the bus (`busctl --json`, read with jq) for state and notifications, and `kdeconnect-cli`
for what goes to a device. The menu asks with `busctl status`, which does not start the daemon as the CLI would.
Notifications use `FZX_PERSIST=none` and their previews read the bus again, so their text stays off disk and a dismissed
one says so. Text from a device passes through a filter for escape sequences and control characters. Actions check
the device is connected and has the plugin (`loadedPlugins`) first, since the CLI's own failures say little. Typed
text uses `fzx::tty_read` and not `lib/ask.sh`, whose history would keep messages, and reaches the CLI as `--opt=VALUE`, so a
leading dash is not an option. An SMS goes through `fzx::confirm` showing the number and the message.
The sms mode reads threads from `activeConversations` after asking the phone for them (`requestAllConversationThreads`;
answered in the daemon, so the first load waits for the count to settle). A thread's messages only come as signals after
`requestConversation`, so the preview starts `busctl monitor` first, keeps the lines in a variable until that thread's
`conversationLoaded` (some phones never send it: then until as many as asked for came, or a second passed without another), and
kills the monitor, also when fzf ends the preview; the monitor does not say when it is ready, hence a short pause and one more
request if nothing answers. Enter on a thread opens `kdeconnect:chat --thread DEVICE/THREAD`, a hidden mode in a child session:
its first row (`--header-lines=1`) names the thread, so the names stay off fzf's command line; the query is the reply
(`--disabled`); enter puts the question in the header and keeps a checksum of the text in the session state, and enter again
on the same text sends it with `replyToConversation` (groups included) through python's dbus module, the text on stdin. The
source starts a watcher (`busctl monitor` in a process group of its own, `state/bg_pgid`, ended by `fzx::bg_stop` on leaving)
that reloads through `fzf.sock` when a message newer than any seen comes in or goes out: every load's request makes the phone
announce the thread's messages again, and those, older, must not set off the next load. Numbers become names through the vCards the contacts plugin syncs
(`kpeoplevcard/kdeconnect-ID`), matched on the last 10 digits and passed to jq through a descriptor, since a command line is
visible to every user. `FZX_LOG_ARGS=0` in the module's config keeps callbacks' arguments out of the log (its session's `meta/private` says so to the callbacks that read no config, and to the screens opened from it): alt-y and the actions
menu hand over whole rows. The actions menu's are in its session's `meta/args` until the session ends, in the runtime directory.
`todos` parses the TODO.md format itself (todo-status's rules: bold lead as the title, `(pN)` with p2 the
default, the first known `[category]`, extended by a `Categories:` line, `(due YYYY-MM-DD)`, continuation
lines, fenced blocks skipped) and matches `todo-status -l` on open items. Its id is `file\x1fline\x1ftitle`:
done (ctrl-d) checks the box only while that line still holds the open item with that title (todo-fzf
keeps a file snapshot for the same purpose), rewriting through a temporary file with the mode kept.
The list follows its files while it is open (`FZX_TODOS_WATCH`, on by default): the source starts a watcher
(`todos::watch`, a process group of its own in `state/bg_pgid`, ended by `fzx::bg_stop` on leaving) with the
files it read, kept while a reload reads the same files and replaced when they differ (a mode switch). It runs
inotifywait on their directories, since editors rename a temporary file over the original, and collapses a
save's burst of events into one `track-current+reload` through `fzf.sock`; without inotifywait it compares
size, inode and mtime every `FZX_TODOS_WATCH_POLL` seconds. `FZX_ID_NTH=4,5,6` (title, file, and which item of that title; the last fields)
keeps the focused item across that reload as lines shift; one-off `track-current` rather than `--track`, so
typing a query still moves the cursor to the best match.
The here mode picks the nearest TODO.md in that format (a `## ` heading and a checkbox item) from the
current directory up to the repository's top, or the current directory only outside a repository, as
todo-status does; `--dir DIR` starts that search from DIR instead (the claude module's alt-t, a child session
per project, since module args are what `nav goto` passes on). `--paste PANE` is fzx's `--to PANE` (see Actions, "Output"); it hands the paste to the tmux server 0.3s after fzf exits (`run-shell -b -d`):
in tmux 3.9 a popup is a pane of its own, and the target's shell or /todo-pop's hook may not be ready yet.
/todo-pop, the `todo.pop` alias and tmux Alt-i open `fzx -m todos`, with todo-fzf kept as the fallback.
`packages` reads apt without apt-cache, which takes over a second per call on a full archive: installed
packages from `dpkg-query`, manual ones from `/var/lib/apt/extended_states`, a preview of one that is not
installed from the lists' Packages files (the highest version for this architecture, the long description
from Translation-en). Only the available (`apt-cache search`) and upgradable (`apt list --upgradable`)
lists come from apt, ~2s each, kept raw in `$FZX_CACHE_DIR/packages` and rebuilt when `/var/lib/apt/lists`
(and for upgradable `/var/lib/dpkg/status`) changes; rows are formatted on every load so the installed
marks stay current, in the C locale (half the time on 75k packages). Row ids name the manager
(`apt:NAME`, `flatpak:system:APP`, `gem:user:NAME`), so preview and actions dispatch on the id, and actions
group the selection into one command per manager. cargo upgrades reinstall from the crate's recorded
source (git repository with its branch, tag or rev; path). System pip is left out: PEP 668 makes it apt's.
Finding packages to install: snap and flatpak have local catalogs, so their -available modes are lists fzf
filters. snapd keeps every store name in `/var/cache/snapd/names` (no summaries: the preview fetches `snap
info`). Each flatpak remote's appstream XML (ostree checks it out with mtime 0, so the cache is stamped with
the active checkout's path) is read once into `$FZX_CACHE_DIR/packages/flatpak-<installation>-<remote>`, one
line per application with the details the preview shows; `flatpak search` takes 6-13s a call. crates.io, npm
and rubygems.org (its API: `gem search -r` takes over 20s) have no local catalog, so the search mode is
`--disabled` with a 0.3s debounced `change:reload`, asking every registry whose toggle is on in parallel and
keeping their order; PyPI has no search API, so a query that is a valid name is looked up as one. Previews of
packages that are not installed come from the network once a day per package (`FZX_PACKAGES_INFO_TTL`) in
`$FZX_CACHE_DIR/packages/info/<manager>/<name>`. Catalog flatpak ids carry their remote (`APP@REMOTE`) for
install.
`systemd` runs actions on system units through sudo when not root, bound with `execute` so sudo can
prompt; list parsing forces `SYSTEMD_COLORS=0` because users commonly export it. `list-units` only knows
loaded units, so the user and system lists merge `list-unit-files`: a unit file that is not loaded gets a
dim row with its file state (and no description, which only a loaded unit has). Timers and sockets come
from `list-timers`/`list-sockets -o json` (flat objects, read with awk), both managers in one list.

## Debugging

- `fzx --dry-run -m ps` prints the fully resolved fzf command, one option per line.
- Log: `$XDG_STATE_HOME/fzx/fzx.log`, one line per event tagged with session id and pid. Every callback
  logs its verb, arguments, exit code and duration. Stderr of sources, transforms and silent actions goes to the log.
  Kept outside the session dir so it survives cleanup. Level via `FZX_LOG_LEVEL` (debug|info|warn|error).
  Once it passes `FZX_LOG_MAX_KB` (1024) its last `FZX_LOG_MAX_KB` are kept as `fzx.log.1` and it is emptied in place
  (a rename would leave the sources and actions that have it open filling the old file): at launch, by `fzx gc`, and
  every `FZX_LOG_CHECK` (15) seconds by a background process of each running fzx (`fzx::log_guard_start`).
  An action that has the terminal (`foreground`, `become`) keeps its stderr there instead.
- Callbacks that answer with fzf actions (`transform`, `mode`, `nav`) log what they print at debug level
  (`actions: become:...`), so what fzf was told to do is visible in `fzx debug tail`.
- `FZX_TRACE=start,load,resize` (or `all`; also settable in the environment for one run) logs fzf events
  at info level: `event resize query='..' pos=3 matches=2/9 selected=0 size=80x24 key= action=`. Each is a
  `bg-transform(fzx _cb trace EVENT)` prepended to the event's own binding (fzf keeps one per event, and a
  colon-form action such as `start:reload:...` must stay last). `focus` and `change` start a process per
  cursor move or keystroke, so tracing is off by default.
- The cursor restore after `become()` binds `result-final:pos(N)+unbind(result-final)`, not `load`:
  `result-final` fires once the reloaded list is complete (not for the empty stdin before `start`), and
  `load` stays free for the prompt, which needs it on every reload.
- `fzx debug ls` lists sessions with module:mode, parent, owner and whether the owner is alive;
  `fzx debug tail [sid]` follows the log (all, or one session).
- Each session listens on `fzf.sock`. `fzx debug attach [SID]` is an interactive prompt against it (curl
  over the unix socket): `state [N]` summarises query, position, counts, selection, current item and the
  first N matches (jq when installed), `raw [N]` prints the JSON, any other line is sent as an fzf action.
  `fzx debug state [SID] [N]` and `fzx debug send ACTION [SID]` are the one-shot forms. Without a SID the
  newest session whose fzf answers is used: the one on screen, since sessions navigated away from no
  longer listen. Chosen over wrapping fzfg's Go `fzf-repl`: no build step, same API.
- The debug key (f2, `FZX_KEYS[debug]`) shows in the preview: session id, path in the tree, owner and
  whether it is alive, every `meta/` and `state/` key, the cached `data/` per mode (lines, age), the
  persistent cache entry for `cache:` modules, the module's own section (`<module>::debug` in its
  preview.sh, when it defines one; github lists every API rate limit), every `FZF_*` variable fzf exported to the preview, every
  `FZX_*` parameter with the module's config loaded (arrays one row per element, `FZX_KEYS[help]`), and
  the focused line raw (tabs shown as ⇥). Standalone runs show the `FZX_*`/`FZF_*` variables only.
  `fzx::bind` logs a warning when one key is bound twice (the later binding wins in fzf).

## History

One entry per session tree, of the last screen left in it that is not a menu (`FZX_SNAPSHOT_SKIP`: menu, actions,
fzx, sessions), so leaving a list through the actions menu records the list. While fzf runs, every key that leaves
a screen (enter, escape, print, the action keys, the actions-menu and menu keys) first runs an `execute-silent` in
fzf's own shell, no fzx process: it copies the selection (`{+f}`), the line under the cursor (`{f}`), the query,
`FZF_SELECT_COUNT` and the time into the screen's `snap/` (`fzx::snap_binds`, put in front of the bindings once
they are all made; escape's `untrack-current` stays first). When the owner exits (`fzx::_owner_exit`),
`fzx::snap_save` copies the newest such screen of the tree to `$FZX_STATE_DIR/snapshots/<root sid>/`: its module,
directory, arguments and id fields, and its state less what only a running screen needs (background jobs, pending
flags, the cursor position, watchers); the root's placement and popup geometry. A private module's entry
(`FZX_LOG_ARGS=0`: clipboard, notifications, kdeconnect) has a `private` marker and no rows or query, and saving one takes
them out of the module's older entries. `FZX_SNAPSHOT_MAX` (200) newest stay;
`FZX_SNAPSHOTS=0` keeps none.

The same copy keeps a screen's marked rows while its tree goes on: a screen left for a menu or another one, or started
again in another placement, notes in `state/marks` the mode they are of (`fzx::snap_marks`, only when this key press made
the copy), and back in that mode its first load marks them again, as below. Not after an action's restart, not for items
that span lines, and with `FZX_SNAPSHOTS=0` there is no copy to mark from.

`fzx -m fzx:history` lists them; enter opens one as a screen of the list (back returns to it), in its directory, and
`fzx --resume` with no session (no SID, `FZX_SESSION` unset) opens the newest as a new tree in its placement, `fzx
--resume NAME` a named one. Either way the screen gets the entry's state (`fzx::snap_apply`) and `state/restore`,
which binds `load:+transform(fzx _cb snapshot restore {*f})`: the first load gets every matched line, and the
callback answers `pos(N)+select` for each saved selected item and `pos(N)` for the cursor's, matched by the module's
id fields (`FZX_ID_NTH`, tab-delimited) or the whole line, colors stripped; items gone are counted in a footer note.
Later loads find no restore pending and answer nothing.

A screen opened from an entry is marked with it (`fzx::snap_mark`: meta `history_entry`, and `history_pos`, its place
as fzx:history lists it when it opened, `3/15` with 1 the newest). Its header starts with that place, dim
(`FZX_COLORS[history_pos]`), and `FZX_KEYS[history_older]` / `[history_newer]` (alt-< / alt->, bound on such screens
only) open the next older or newer entry as a new screen under the same parent (`fzx _cb snapshot step`), so back
still returns to the list; a bell at either end. When the tree ends, such a screen writes back into its own entry,
keeping the entry's time, so stepping through the history neither adds entries nor reorders them; the tree's own
entry comes from its newest screen that was not opened from one. `FZX_KEYS[history]` (alt-H) opens fzx:history
from any screen but fzx's own.

## Statistics

Append-only `$XDG_STATE_HOME/fzx/stats.tsv`, one row per event:
`ts_ms root sid module mode event duration_ms count detail`.

| Event | Recorded by | count | detail |
|---|---|---|---|
| `start` | owner, first launch | - | module and args |
| `exit` | owner, when the tree ends, also from its EXIT trap when the terminal hangs up or it is killed (not SIGKILL); duration is the whole run; sid/module/mode are where the user ended (`state/current` on the root) | - | `rc:<n> accept\|nomatch\|error\|abort\|hangup\|term\|rc` (hangup and term count as aborts in `fzx stats`) |
| `source` | load miss or hard reload | lines (`persist=none` streams to fzf through `tee`, a copy counted by `wc -l`) | `miss`, `reload`, `fail:<rc>` |
| `search` | a live search's reload (`fzx::cb search` in a `change:reload` bind: once per keystroke), kept out of the source stats | lines | `-`, `fail:<rc>` |
| `cache` | load served from cache | lines | `session`, `persistent` |
| `action` | module action | items | `<action>:<rc>` |
| `mode` | mode switch; mode column is the mode switched from | - | `<from>><to>[:restart]` |
| `nav` | navigation | - | `goto:<target>`, `back`, `back:none`, `abort` (Escape at the root), `resume`, `restart`, `placement:<placement>\|none` |
| `placement` | owner, after start | - | where the tree opened: `inline`, `popup...`, `split:...`, `fit`, `float...` |
| `ready` | a screen's first load (`state/ready` marks it done); duration from the screen's start to its first rows | - | `first` |
| `preview` | the dispatcher: every preview of `FZX_STATS_PREVIEW_SLOW_MS` (300) or more, and one in `FZX_STATS_PREVIEW_SAMPLE` (5) of the others | - | `slow`, `sample` |

Previews run on every focus change: most are not recorded, and the stats lib is loaded only for the ones that are
(and when a handler sets `_FZX_STAT`). Percentiles of previews come from the samples alone; `slow` counts them all. The dispatcher writes the row with the duration it already measures, and resolves the
current mode itself: `FZX_MODE` inherited from fzf's environment goes stale after an in-place switch.
Recording is on unless `FZX_STATS=0` (env or config); `FZX_STATS` and `FZX_STATS_FILE` are exported at
launch because callbacks do not load config. Standalone runs are not recorded.

`fzx stats [--since 90s|5m|2h|7d] [--module NAME] [--raw]` prints, per module: runs, last use, run
duration median/95th percentile, source runs the same (and failures), how many took `FZX_STATS_SLOW_MS` or more, average items, cache hit rate (hits / (hits +
misses); hard reloads are not misses), accept/abort, actions and navigation counts. Runs, durations and
outcomes are credited to the module a tree started in; source, cache, action and nav rows to the module
where they happened. `--raw` prints the matching rows with a header. Needs an awk with `strftime` (gawk,
or mawk 1.3.4+).

`fzx::stats_modules [cutoff]` gives the same per module as tab-separated fields with a header row
(`FZX_STATS_MODULE_FIELDS`), previews and first rows included; `fzx -m fzx:times` lists it (icon, module, runs, last
use, slow loads, source p50/p95, most runs first) and its preview sets each figure beside the module's rank and the
median of the modules that have it, with advice from rules over them: slow loads with no cache or a cold one, a p95
far above the p50, failures, slow previews, slow first rows, large lists, runs mostly aborted. `fzx -m fzx:stats` lists
the same modules by use, its preview read from the rows of the module itself.

`fzx gc` keeps the file bounded: once it passes 1 MiB it drops rows older than `FZX_STATS_MAX_AGE_DAYS`
(default 90). The file is renamed aside and filtered; rows appended meanwhile land in a new file, which is
appended to the filtered rows before they are put back with `ln` (it never replaces a file, so a newer one is
taken and the install retried).

### Benchmarks

`fzx bench [--runs N] [MODULE[:MODE]...]` (`just bench`) times modules apart from real use, into
`$FZX_STATE_DIR/bench.tsv` (`ts_ms run_id version load1 target kind ms rc count`, kind `rows` or `preview`): each
target's rows listed cold, `fzx rows TARGET` as a new process (config, source, parsing) with an empty cache of its
own (`FZX_CACHE_DIR`; the real one is neither read nor written), N times (3), then the
preview of one of its first three rows that draws (`fzx preview-item`), N times; each run under
`FZX_BENCH_TIMEOUT` seconds (20). With no target it times every module's menu entries that apply in the
directory, less `FZX_BENCH_NAMED_ONLY` (modules on the network, behind a password or a privileged command, with
side effects, and fzx's own screens), which are timed only when named. Modules that cannot list rows this way
(`--disabled`, `--read0`) fail with their rc; a name that is no module stops it (2). `fzx bench --report` and fzx:times's preview show each target's
latest run (medians); `fzx gc` keeps the latest `FZX_BENCH_KEEP` (5) runs of each once the file passes 512 KiB.

## Menu

`fzx` with no arguments runs `modules/menu` as the root session.

**Entries** come from each module's optional `manifest.sh` (first module of a name on `FZX_MODULE_PATH`
wins; the menu itself is excluded):

```bash
ps::manifest() {
  fzx::entry ps "Your processes, busiest first"
  fzx::entry ps:all "All processes, busiest first"
  fzx::entry ps:tree "Process tree"
}
ps::applicable() { ... }   # optional: <target> [args]; fast exit-code check, run on every menu open
ps::summary() { ... }      # optional: <target> [args]; one short line, may be slow
```

`fzx::entry <module[:mode]> <description> [args...]` stores args `%q`-quoted. An entry's id is
`<module>#<target> [args]`, what the entry opens and not its place, so a manifest that changes under an open menu never opens another entry.
Each module is read in a subshell, so a broken manifest drops only that module (logged as a warning).
All modules are read at once, each into its own file, printed in module order; a module whose manifest
and `applicable` checks take longer than `FZX_APPLICABLE_TIMEOUT` (default 2s) is left out of that
listing (a warning; each module's time is logged at the debug level). A check that costs a request
(docker's daemon, gh's keyring token, git's work tree) is made once per module and kept in a variable
for its other entries.

**Order** follows the mode. `menu:list` (the default) keeps module order. `menu:groups` ranks entries by
use from the stats file (`fzx::menu_scores`): every launch (`start`, keyed by its module; the menu's own
are left out) and navigation (`nav goto:<target>`) adds `0.5^(age / FZX_MENU_HALF_LIFE_DAYS)` (7) to its
target, over the last `FZX_MENU_STATS_DAYS` (90). The `FZX_MENU_RECENT` (5) highest come first under a
"recent" header, then every other entry under its module's `FZX_MENU_GROUP` (no group: `other`), the
groups in `FZX_MENU_GROUPS` order and any others by name, each most used first and otherwise in module
order. A line is `id<TAB>display<TAB>header<TAB>target` (ctrl-y copies the target), shown with `--with-nth=2,3` and searched with `--nth=1`,
so a header (id `@<group>`, `FZX_COLORS[menu_group]`) shows but never matches a query: typing hides them.
The display is the name, then the description: `--tiebreak=begin,chunk` ranks a match in the name over an equal
one in the description and, among names, the shortest matching word first (`git`, then `git --dotfiles`, its modes,
then the entries whose description says git).
fzf has no unselectable rows, so the grouped menu starts on the second row (`result-final:pos(2)` unless
a saved position or query is restored), enter on a header returns `down`, and its preview is empty.

**Opening** an entry is `enter:transform:fzx _cb nav entry {1}`: the callback re-reads that module's
manifest, then goes to the entry as a child of the menu (`nav goto`), so `alt-left` comes back to the
menu. Entries with the same module and args share one child session, so `ps` and `ps:tree` reuse one
session and its per-mode cache.

**Summaries** are cached per directory in `$XDG_CACHE_HOME/fzx/summary/<hash(cwd)>/<id>`, or in
`summary/global/<id>` for an entry its module's `<module>::summary_global <target>` calls the same everywhere
(most modules whole, github, todos and history per entry: a new directory reuses those instead of running
them again; files, git, tasks and sessions stay per directory), and shown
immediately. `load:+bg-transform:fzx _cb transform refresh` then computes the stale ones (older than
`FZX_SUMMARY_TTL`, default 300s) and answers with a single `reload` when anything changed. It is bound to
`load`, not `start`: started beside the listing, its summaries starved the listing's applicable checks, and
on a busy machine whole modules fell out of the menu over `FZX_APPLICABLE_TIMEOUT`. Which entries apply
comes from that listing (it writes their ids to `state/menu_applicable` with its directory before its lines
go out), so the refresh checks nothing again; with no listing from this directory it runs the checks
itself. At most `FZX_SUMMARY_JOBS` summaries run at once (default `nproc`; slots are bytes in a pipe every
summary shares), each cut off `FZX_SUMMARY_TIMEOUT` (default 3s) after it starts. The reload it asks for
only redraws: it sets `state/menu_relist`, and the listing that consumes it (within 30s) takes its entries
from `state/menu_applicable` without their applicable checks, so a busy moment cannot drop modules already
on screen; ctrl-r, a mode and reopening check again. That reload fires `load` again, and the refresh finds
nothing stale; a refresh still running (`fzx::bg_alive`) makes another return at once. A failing or timed-out summary keeps its last value and is made fresh again, so it is not
retried until the TTL passes; one that never succeeded is cached empty. The timeout watcher
must not hold the callback's stdout: fzf waits for every writer of a `bg-transform` to close it.
The refresh runs under `setsid` (`refresh-run`): a session and process group of its own, no controlling
terminal and stdin from /dev/null, so no summary can change the terminal's modes under fzf. The group is
recorded in `state/bg_pgid`; any navigation away from the menu (`fzx::nav`, all but relayout) and session
cleanup stop it (`fzx::bg_stop`, only while its leader still carries the session in its environment), so a
refresh cut short does not keep running beside the next screen. Leaving the menu while it ran used to cost
seconds in a split pane (blank, keys echoed) before the screen behind it came back.
A summary describes what the entry would open from here (counts, the state of a server or repository)
and stays well under the timeout: one that would need an interactive shell or a walk of `~` (the zsh
key bindings without a saved dump, `dirs`) prints nothing instead. A summary that depends on more than the
directory has its manifest define `<module>::summary_key`, a fast command whose output joins the cache
key of every entry of the module (it is asked once per module and listing): git prints HEAD's commit and the times the index, HEAD, refs, fetches and stashes changed (so a
commit, stage, switch, fetch or stash shows at once; edits not yet staged wait for the TTL), capture the
active pane with its history size and cursor line (its entries count the lines, URLs, paths and the rest
there). Entries under old keys are left to `fzx gc` (`FZX_CACHE_MAX_AGE_DAYS`).

A session's first listing is the one kept from the last menu in that directory (`$FZX_CACHE_DIR/menu/<hash>`), drawn at once
(0.2s instead of the 1 to 7s the checks take); the refresh behind it checks every module (`fzx::_menu_recheck`,
`state/menu_kept`) and reloads when something changed, summaries after that. A module over the time limit then keeps the
entries it had. ctrl-r, a mode switch and later listings of the session check as before.

**Preview** (`modules/menu/preview.sh`) shows the entry as the menu line does (icon, target), its
description and summary; the module's modes (the entry's marked), toggles, sort orders and actions with
their keys (actions described for the entry's mode, the built-in ones left out); how often the module was
open (its sessions in `stats.tsv`), how runs ended there and its average source time; then the command
and the module directory.
Running `modules/menu/module.sh` directly lists entries but cannot open them.

## Shell integration

`shell/fzx.zsh` (source it from the zshrc) defines zle widgets that run a module and put the result on the
command line: `fzx-insert [fzx args]` inserts the output at the cursor as shell-quoted words, with paths
under the current directory made relative (against both `$PWD` and its resolved form, since modules print
resolved paths). Default keys, bound in viins, vicmd and emacs unless `FZX_ZSH_NO_BIND=1`; set
`FZX_ZSH_KEYS[<name>]` before sourcing to change one, or to empty to leave it unbound:

| Key | Widget | Does |
|---|---|---|
| alt-f | `fzx-files-widget` | insert file paths |
| alt-d | `fzx-dirs-widget` | `cd` into a directory below the current one, through accept-line so it is in history |
| alt-j | `fzx-jump-widget` | `cd` into a frecent directory (`fzx jump`: the recent module's directory mode, as `g` picks it) |
| alt-g | `fzx-git-widget` | insert git paths, a hash or a branch |
| alt-r | `fzx-repos-widget` | `cd` into a git repository (the repos module) |
| ctrl-r | `fzx-history-widget` | histdb's history (the history module, starting in `FZX_ZSH_HISTORY_MODE`): replace the line; alt-enter runs it |
| alt-s | `fzx-shell-widget` | insert a command, alias, function or parameter name (the shell module) |
| alt-p | `fzx-ps-widget` | insert pids |
| alt-m | `fzx-menu-widget` | open the menu, insert what it returns |
| (none) | `fzx-claude-widget` | `cd` into a Claude Code project (the claude module) |
| (none) | `fzx-snippets-widget` | insert a saved snippet's text as it is, not quoted (the snippets module) |
| (none) | `fzx-menu-popup-widget` | the same in a tmux or Zellij popup (`fzx --popup`; inline elsewhere): fzf's popup hands the selection back to the calling terminal |

Settings, set before sourcing (in the zshrc, above the `source` line):

| Setting | Default | Does |
|---|---|---|
| `FZX_ZSH_BIN` | `fzx` | the fzx command the widgets and functions run (a checkout's `bin/fzx`) |
| `FZX_ZSH_KEYS[name]` | as above | a widget's key; empty: unbound |
| `FZX_ZSH_NO_BIND=1` | | binds no widget keys |
| `FZX_ZSH_HISTORY_MODE` | `global` | the history widget's first mode: global, host, directory or session |
| `FZX_ZSH_COMPLETE` | kill ssh docker systemctl git | the commands whose `**<TAB>` opens a module |
| `FZX_ZSH_COMPLETE_WRAPPERS` | sudo doas env command nohup nice exec | commands whose `**<TAB>` completes for the command they run |
| `FZX_ZSH_NO_COMPLETE=1` | | leaves `**<TAB>` to fzf |
| `FZX_ZSH_NO_FZF=1` | | a plain `fzf` stays fzf (else, with no options and nothing piped in, the files module) |
| `FZX_ZSH_NO_JUMP=1` | | no `g`, `gg` or `v` |
| `FZX_ZSH_NO_GO=1` | | no `fzx` function (go: cd where fzx's go leaves) |
| `FZX_ZSH_GO_KEY` | `\e[9271~` | the key the tmux popup's go sends to run `fzx-go-widget` |
| `FZX_ZSH_NO_GITHUB=1` | | no `ghs`, `ghsc` or `ghfetch` |
| `FZX_ZSH_NO_REPOS=1` | | no `clone` or `repos` |
| `FZX_ZSH_NO_KEYS_DUMP=1` | | the key bindings are not dumped for the keybindings module |
| `FZX_ZSH_NO_SHELL_DUMP=1` | | aliases, functions and parameters are not dumped for the shell module |

`g` and `gg` are functions, not widgets (they cd the shell they run in), over `fzx jump` (lib/jump.sh),
which prints the directory; `FZX_ZSH_NO_JUMP=1` leaves them undefined:

- `g WORDS`: the best frecent match (`FZX_RECENT_DIRS_JUMP_MODE`: a directory mode of recent, or
  `MODULE:MODE` such as `dirs:bookmarks`; default recent's zlua, else dirs (zoxide), else fasd-dirs). Run again from inside a match, it goes to the match after it, wrapping, so repeating `g foo`
  steps through the matches with no saved state. A single word that is a directory is taken as is.
- `gg [WORDS]`: one match cds, several open the picker over them (`--select-1 --exit-0`); no words reuse
  the last ones (`_FZX_JUMP_LAST`, per shell). `fzx-cd` is the same function.
- No words (`g`): the picker over every frecent directory. No match: the picker over every directory under
  ~ (`dirs:all`) with the words as its query.
- After the cd the destination is shown through prettypath when installed.
- `v [WORDS]` (`fzx jump --files`, the recent module): opens every match in `$EDITOR` up to
  `FZX_RECENT_JUMP_MAX` (10), listing them first; more open the picker over them; no words, the picker over
  every recent file; no match, the files picker on `$PWD` with the words as its query (`fzx --query`). A
  path given as is opens straight away.

Go (lib/go.sh, see Actions), unless `FZX_ZSH_NO_GO=1`: `fzx` is a function that, at a terminal, runs fzx
with `FZX_GO_FILE` and cds into the directory written there (in a command substitution it runs fzx as is,
which prints the directory). `FZX_ZSH_GO_KEY` (default `\e[9271~`, no key sends it) is bound in every map
to `fzx-go-widget`, which runs the pane's `@fzx_go` through push-line and accept-line; in tmux the pane's
`@fzx_zsh` option holds that key in hex, for the `M-o` popup's go to send.

They replace `g_func`/`gg_func`/`v_func` (~/.fzf/functions.sh, now removed), `fgo` and `_fzf_dirs`. Their fallback walked all of
~ (430k directories, 43s here); `dirs:all` stops at `FZX_DIRS_ALL_DEPTH` (6) and skips
`FZX_DIRS_ALL_EXCLUDES` (VCS, cache and package directories) and streams into fzf with the query already
typed. fzf's own ctrl-t and alt-c are left alone; ctrl-r is fzx's history widget (`FZX_ZSH_KEYS[history]=""` gives it back). `just install` symlinks `bin/fzx` into
`~/.local/bin` (or `$XDG_BIN_HOME`) and refuses to replace anything that is not a symlink.

Repositories and GitHub (they replace ~/.shell's repoman and gitman):

- `ghs [QUERY]`, `ghsc [QUERY]`: the github module's repository and code searches; `ghfetch URL...
  [--dest DIR]` downloads a file, or a directory under its own name, and clones a repository's URL
  (`FZX_ZSH_NO_GITHUB=1` leaves them out).
- `clone REPO...`: ghq get (OWNER/REPO, a URL, or anything ghq takes such as `git@bitbucket.org:o/r.git`;
  GitHub repositories of yours over ssh, `FZX_GITHUB_CLONE_SSH`), then the repository's link.
- `repos [--dry-run] [--clone-missing]`: link every ghq repository into `FZX_REPOS_LINKS_DIR` and remove
  the dead links there; with `--clone-missing` (`-u`) first clone your GitHub repositories that are not
  here yet (`FZX_ZSH_NO_REPOS=1` leaves both out).

`**<TAB>` completion, unless `FZX_ZSH_NO_COMPLETE=1`: fzf's completion.zsh runs `_fzf_complete_CMD LBUF`
(with `$prefix`, the word before the trigger) when such a function exists. fzx.zsh defines one for each
command in `FZX_ZSH_COMPLETE` (kill, ssh, docker, systemctl, git): `fzx-complete-target` (shell/complete-target.sh,
shared with fzx.bash and `fzx _complete target CMD WORDS...`: sourced, so no process per completion) maps the command
and its subcommand to a mode (kill: ps:user; ssh: ssh:hosts; systemctl: systemd:user with `--user`, else
systemd:system; docker exec/logs/stop/...: containers, rmi/image rm: images, volume rm: volumes, network
rm/connect: networks; git add/restore/diff: status, checkout/switch/merge/rebase: branches, push/pull/fetch
after the remote: branches, show/cherry-pick/revert/reset and commit --fixup/--squash/-c/-C: log, tag: tags, stash apply/pop/drop: stash, worktree remove: worktrees),
runs it as a picker with the prefix as the query, and puts the picks in place of the word, shell-quoted
(fzx-format). A subcommand with no mode keeps fzf's path completion. fzf picks the function by the line's
first word, so `sudo kill **` would ask for sudo's: each command in `FZX_ZSH_COMPLETE_WRAPPERS` (sudo, doas, env,
command, nohup, nice, exec) without a completion of its own gets `fzx-complete-wrapped`, which finds the command
it runs past its switches and assignments (`fzx-complete-inner`) and completes for that one. fzf defines its own kill and ssh
functions when it loads, often after fzx.zsh (a plugin manager's deferred load), so a precmd hook puts
fzx's back at each prompt until fzf's `fzf-completion` widget exists, then removes itself; a line-pre-redraw
hook does the same while a line is typed, for fzf loaded after the first prompt (zsh-defer).

`shell/fzx.bash` (source it from bashrc, after `eval "$(fzf --bash)"`) is the bash counterpart: the same keys
(`FZX_BASH_KEYS`, readline notation) bound with `bind -x` in emacs and both vi keymaps for files, git, ps, the
menu and history (ctrl-r replaces the line; enter runs it), and alt-d, alt-j and alt-r cd through a macro, as
fzf's alt-c does (the line is set aside, `builtin cd -- DIR` typed and run, so it is in history and the prompt
redrawn, and the line put back); `g`, `gg` and `v`; and `**<TAB>` for `FZX_BASH_COMPLETE`, registered through
fzf's own `__fzf_defc` so the command's original completion still runs without the trigger (a command with no
target gets fzf's path completion). sudo and the like need nothing: bash-completion's `_command_offset` hands
the line to the command's completion. fzf's completion loaded after fzx.bash is picked up at the next prompt
(a PROMPT_COMMAND hook that removes itself). Sourcing it runs no process. Its settings:

| Setting | Default | Does |
|---|---|---|
| `FZX_BASH_BIN` | `fzx` | the fzx command the widgets and functions run |
| `FZX_BASH_KEYS[name]` | as in zsh | a widget's key (files, dirs, jump, git, ps, menu, history, repos); empty: unbound |
| `FZX_BASH_NO_BIND=1` | | binds no widget keys |
| `FZX_BASH_HISTORY_MODE` | `global` | the history widget's first mode: global, host, directory or session |
| `FZX_BASH_COMPLETE` | kill ssh docker systemctl git | the commands whose `**<TAB>` opens a module |
| `FZX_BASH_NO_COMPLETE=1` | | leaves `**<TAB>` to fzf |
| `FZX_BASH_NO_JUMP=1` | | no `g`, `gg` or `v` |

The links (lib/links.sh): `FZX_REPOS_LINKS_DIR` (default `~/git` when it exists, else none) holds one
link per ghq repository named after it (`~/git/fzx -> ~/ghq/github.com/njhoffman/fzx`). A name two
repositories share keeps the link it has, and the other is reported as taken. Every clone fzx makes (the
github module's alt-c and fetch, `clone`, `--clone-missing`) adds its link; the repos module's `links`
action (in the actions menu) and `repos` bring the whole directory up to date.

Completion: `fzx completion zsh` prints a zsh completion function (`#compdef fzx`, lib/complete.sh) for
the commands, options and `-m module[:mode]` (with each module's and mode's description; hidden modes
left out) and session ids. It asks `fzx _complete targets|modules|sessions` while completing, so a new
module or mode needs no new script. Install it into a directory on `fpath` before compinit
(`fzx completion zsh > "${fpath[1]}/_fzx"`), or as a generated provider of ~/.shell's zsh-complete.

Completion rows (lib/rows.sh): `fzx rows MODULE[:MODE]` and `fzx preview-item MODULE[:MODE] WORD` give a shell
completion list (fzf-tab) a module's rows and previews. The module runs as it does standalone (no session or
fzf; stdin /dev/null; FZX_SORT, FZX_TOGGLES and NO_COLOR honored) for at most `FZX_ROWS_TIMEOUT` seconds (5;
stopped with what it started, and no rows given). A module whose lists persist (`FZX_PERSIST=cache:TTL`:
browser, files, man) is served from the entry a session kept while it is fresh, and a run keeps one; dirs:all
serves its kept walk of ~ and walks again behind it once that is older than `FZX_DIRS_ALL_TTL`. Its built fzf options say
how to read the rows, so a module needs no code for it: WORD is the `--accept-nth` field (what enter prints),
or `FZX_WORD_NTHS[mode]` / `FZX_WORD_NTH` where a completion inserts another field (docker's and tmux's
names, where enter prints ids); the row is the `--with-nth` fields with their colors, tabs made spaces; the
first `--header-lines` row is the column titles, printed first as `<TAB>TITLES`. Fields follow fzf: a tab
delimiter, or fzf's whitespace fields read with the colors left out (ps pads its pid inside its color).
A row whose text without colors repeats an earlier one is left out (fzf-tab maps a pick back by it), and so
is one with an empty word or `-` (a message row), and one whose `FZX_ROWS_KIND_NTH` field is `error` (github's
failed listings). A mode whose rows follow the query (`--disabled`), NUL-separated rows, another delimiter or no
word fails with nothing printed: the completion keeps its own rows; so does a mode whose word is `none`, a list
of things no shell takes as a word (todos, cron, sandbox, fzftab, capture, tmux's key bindings). `preview-item` finds the
row whose word is WORD and runs the module's `--preview` command as fzf would: its placeholders (`{}`, `{N}`,
`{-N}`, `{N..M}`, `{+N}`, `{q}` empty, `{n}`) filled from that row, quoted for the shell. fzf-tab runs it on every
cursor move, so it has the help's budget (300 ms): a module whose list is slow to build defines
`MODULE::item_row MODE WORD VAR` in its source.sh, which sets VAR to the one row without listing the others and
returns 0, 1 for no such item (no listing either), or 2 for a mode it does not look up (the rows are listed then).
man's looks up a bare page name (`ls`: the first section man finds it in) and a bare zsh name (`autocd`:
zshoptions:AUTO_CD, as zsh reads option names), with the pages' files remembered and each zsh page rendered once
per width under `$FZX_CACHE_DIR/man`.

## Piping

`cmd | fzx` (lib/stdin.sh): when stdin is a pipe or a non-empty file (not a terminal, and not the /dev/null a
launcher gives), `bin/fzx` copies it into a spool under `FZX_RUNTIME_DIR` with a background `cat` (fzf
restarts through `become()`, so the lines are read more than once, and a stream that never ends, `tail -f`,
keeps coming) and waits for its first `FZX_STDIN_DETECT_LINES` lines, its end, or `FZX_STDIN_WAIT_MS`. With no
module given, each module's `<module>::detect` (in manifest.sh, read the lines on stdin, print the mode to run in
or fail) is asked in `FZX_STDIN_DETECT` order (git docker ps files), then every other module with the hook by
name; the first that recognises the lines runs, none: the `stdin` module. A module given (`-m files`) takes the
lines in its own mode. The owner moves the spool into the session (`stdin`, `meta/stdin`, the reader's pid in
`meta/stdin_pid`) and stops the reader when it ends.

Items that end with NUL (`find -print0`, one in the first 64 KB) are read as lines (`fzx::stdin_lines`, `fzx::stdin_cat`),
a line break inside one a `?`; the spool stays as it came.

The module runs in the mode it named and that mode alone (as a hidden mode does), and its source is replaced:
`fzx::_cb_rows` reads the spool (followed with `tail --pid` while the reader is still going) through
`<module>::stdin_rows` (in source.sh), a filter that puts the module's id fields before each line, tab-separated,
then the line as it came and last the line as shown (its tabs as spaces; `IDS\tLINE\tSHOWN`): ps the PID column's value (the column a `PID` header names, else
the first word), git by its mode (log: the hash after a graph's marks, the long form's `commit HASH` carried onto
the lines under it; status: the absolute path, a rename's old one third; branches: the branch, remotes/ dropped),
docker the `CONTAINER ID` / `IMAGE ID` column (or a compose list's NAME) and the name third, files the absolute
path and a grep hit's line, systemd `manager:unit` and the unit (the user manager's
when it knows the unit), ssh the target and host of a `user@host` line, logs `ident` and a journal line's
identifier (the preview follows `journalctl -t IDENT`). A line without an id gets empty ones, the same number.
After the module's options `fzx::stdin_opts` makes fzf show the last field (`--delimiter=\t --with-nth=-1`),
drops the module's `--nth`, `--header-lines`, `--keep-right` and `--freeze-left`, turns a first line without an
id into the header (`ps aux`'s), and in a picker prints the lines as they came, tabs kept (`--accept-nth=K..-2`,
LINE's fields: K from the fields the module gives a line without a tab). Its preview and actions
read the ids as on the module's own rows; files previews and opens a grep hit at its line (`edit` gets
`paths -- lines`). The data is not kept (`persist none`): a stream is read as it comes.

Detection is cheap and conservative: three quarters of the non-empty first lines must fit (a heading or summary
line may not), git only in a repository and only when the first hash is a commit there (pids of seven digits
look like abbreviated hashes), docker by its table header, files only for paths that exist. `git log` in its
long form is not recognised (one line in five holds the hash): `--oneline` is.

Where the lines open: `FZX_STDIN_PLACEMENT` (`fit`, a popup sized to them; `inline`), unless a placement flag
says; where the placement cannot run (outside tmux and Zellij), in the terminal. With its output not a terminal
(`cmd | fzx | xargs ...`) fzx is a picker (`FZX_PRINT=1`) and prints the lines picked; to a terminal, enter does
what the module's enter does (files opens the file), and the `stdin` module always prints. `FZX_STDIN_OFF=1`
leaves stdin alone (a script whose stdin is a pipe for other reasons).

## Order of work

1. Session, callback dispatch, log, `--dry-run`, `ps` module; soft and hard reload.
2. `become` navigation (session tree, back, query/pos restore); modes (`ps`: user, all, tree; `ctrl-o`
   drills into a process's children).
3. Popout/popin; persist policies with a persistent cache; dead-session sweep (`fzx gc`).
4. Stats: event rows from callbacks and the owner; `fzx stats`; pruning in `fzx gc`.
5. Menu: manifests, `applicable`, cached per-directory summaries refreshed in the background, entries
   opened as children of the menu.
6. Config: module defaults before user config, module keys, `FZX_FZF_COLORS`, per-module history,
   `fzx config`; ported `files`, `logs`, `systemd`.

Tests (bats) at each step: module scripts are tested directly, libs are unit-tested, `bin/fzx` is tested
against a stub fzf.
