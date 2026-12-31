> Pane capture (lines, URLs, paths, words, hashes, IPs) moved to its own module, `capture` (0.15.0):
> `fzx -m capture:urls`; the `--scope` option and `FZX_TMUX_LINES`/`FZX_TMUX_SCOPE` are gone.

# The tmux and tmux-env modules

`tmux` has what you act on (sessions, windows, panes, buffers), `tmux-env` how tmux is set up (keys, options, variables,
commands). The modes tmux had until 0.242.0 (`tmux:keys`, `tmux:styles`, ...) open the ones in `tmux-env`.

`fzx -m tmux` lists sessions. Enter prints the selected ID or text, as in the other modules.
`alt-s` switches to a session, window or pane; outside tmux it attaches instead.

```sh
fzx -m tmux:panes
fzx -m capture:urls
fzx -m capture:paths --pane %3
fzx -m tmux:buffers
fzx -m tmux-env --table prefix,root
fzx -m tmux-env:options --option-scope session --user-only
fzx -m tmux-env:options --kind formats
```

tmux: sessions, windows, panes, buffers. tmux-env: keys, options, variables, commands. `alt-0` / `alt-9` cycle modes.
Lists use aligned columns, colored scopes/names/values, syntax highlights and full descriptions in
the preview. Reference rows are returned as text and never executed, with one explicit exception:
`alt-enter` in keys mode runs the binding under the cursor (below).

Keys show their table, key, note, command and `*` changed / `+` repeat markers. Their preview compares
the current binding with the installed tmux defaults. `alt-enter` runs a binding as if its key were pressed: fzx exits, and
0.3s later (`FZX_TMUX_RUN_DELAY`, so a popup is gone first) the key is sent to the session's most recently
active client with `send-keys -K`, after `switch-client -T TABLE` for a table other than root. tmux parses
and targets the command as it would from the keyboard. Copy-mode tables and unassigned keys are refused; a
command that kills something (`kill-` anywhere in it) asks first, unless tmux's `confirm-before` wraps it. `--table` accepts comma-separated tables
(`prefix`, `root`, `copy-mode`, `copy-mode-vi`, custom tables), or `all` (the default).

In options, `alt-k` goes through the kinds: every option with the hooks after them, then only styles, formats, the status
line's (`status-left`, `status-right`) or hooks; `--kind` starts at one.

Options and hooks show server, global session/window and local session/window/pane scopes; hooks list
only the hooks that are set (`alt-e` includes the unset ones), as `tmux.options -H` does. Local
overrides carry a `*`; the preview includes the parent value. `--option-scope` selects `server`,
`global-session`, `global-window`, `session`, `window`, `pane`, or `all`. `--user-only` / `--builtin-only`
filter user options. The `changed` toggle shows local differences and additions.

Variables show their format expression, short alias, current value and description, with full values
in the preview. One `display-message -a` call supplies live values. Styles display actual foreground,
background and attributes, with color swatches; formats and status show expanded templates with their
embedded styles. `--options-file FILE` accepts `name value` or `name=value` assignments, while
`--data-file FILE` supplies variable assignments for offline style/format samples (simple `#{name}`
and `#S`/`#W`-style substitutions). Using both avoids querying the live server for those samples.

| Key | Action |
|---|---|
| Enter | Return the selection |
| alt-s | Switch/attach to a session, window or pane |
| ctrl-o | Open captured lines from the selected session's active pane, window or pane |
| ctrl-x | Confirm, then kill selected objects or delete selected buffers |
| alt-n | Rename the first selected session/window or set its pane title |
| alt-m | Move the first selected window or pane; prompt for the destination ID |
| alt-p | Paste selected captured text or buffers into the invoking pane, without Enter |
| ctrl-e | Buffers: edit the selected buffers in `$EDITOR`, then paste the result (emptied or `:cq`: nothing) |
| alt-enter | Keys: run the binding under the cursor (see above) |
| alt-v | Toggle capture of only the visible viewport (also in copy mode) |
| alt-k | Options: the next kind (all, styles, formats, status, hooks) |
| alt-d | Keys/options: show only changes |
| alt-u | Keys: show unassigned keys in the selected table (prefix when all tables are selected) |
| alt-e | Variables: include empty values; options: the hooks nothing is set for |
| alt-c | Commands: switch between full signatures and short names/aliases |
| ctrl-\ | Actions menu, including link/swap/mark, next/previous session, themes, scratch popup, nvim layout and nvim (the whole reference list in nvim) |
| ctrl-r | Refresh from tmux |

Actions apply to their corresponding modes. Switch, rename, move, swap, link and mark use the first
selection; kill and paste use all selections. Destination prompts accept IDs shown by Enter (`$N`
for sessions, `@N` or `$N:@N` for windows, `%N` for panes); moving a window also accepts `$N:INDEX`.
Blank input cancels. Move/link never overwrite an occupied window slot.

Capture defaults to the invoking pane and up to 2,000 scrollback lines, with wrapped lines joined.
`--pane %N` chooses another pane. `--scope pane|window|session|all` broadens capture. Every capture
result shows its source pane; duplicate values keep their first occurrence. Paths are text candidates,
including relative names and `path:line`, rather than files verified on the local filesystem. Quoted
paths containing spaces can be selected intact in lines mode. The originating pane remains the paste
destination when using a popup or split, unless `--pane` explicitly chooses another destination.

The module defaults to `FZX_PERSIST=none` so returning to a screen refreshes the live tmux state. The standalone
entry point is `FZX_MODE=windows modules/tmux/module.sh --pane %3`.

Reference formatting uses Python 3's standard library. Descriptions come from the installed tmux
manual (rendered 400 columns wide so signatures stay on one line, with hyphenation breaks joined), cached
by its path and modification time. Options and hooks for every scope come from one tmux client call.
Formats and status expand each template with its own `display-message`, which also runs the
template's `#(...)` jobs on the server, so these two screens are the slowest. Key defaults come from a private server with an
empty config, cached by binary/version. Colors can be overridden in user config through
the `FZX_COLORS` roles `tmux_name`, `tmux_value`, `tmux_scope`, `tmux_key`, `tmux_changed`,
`tmux_dim`, `tmux_title` and `tmux_flag`. For example, `FZX_COLORS[tmux_name]='38;5;81'`.

## Floating panes

tmux next-3.9 adds floating panes, made by `new-pane` (alias `newp`), and no longer documents
`display-popup` (it still runs) or the `popup-*` options. fzx's `float` placement (`--float[=OPTS]`, ctrl-^)
runs fzf in one; see docs/design.md "Placement". A floating pane is a real pane of its window, not an
overlay of one client: it is listed in panes mode, counts in `#{window_panes}`, is seen by every client on
the window and stays when the client switches windows.

```
new-pane [-AbCDdEfhIkKLMOPvWZ] [-B border-lines] [-c start-directory] [-e environment] [-F format]
         [-l size] [-m message] [-p percentage] [-s style] [-S active-border-style]
         [-R inactive-border-style] [-T title] [-x width] [-y height] [-X x-position] [-Y y-position]
         [-t target-pane] [shell-command [argument ...]]
```

| Flag | Meaning |
|---|---|
| `-x` / `-y` | Width / height in cells or `N%` of the window (default half the width, a quarter of the height) |
| `-X` / `-Y` | Top-left corner in cells or `N%`; there is no `C` (center): use `(100-W)/2%`. Default: cascaded from the top-left |
| `-B LINES` | Border lines, as `pane-border-lines` (`single`, `double`, `heavy`, `rounded`, `simple`, `number`, `spaces`, `none`) |
| `-s` / `-S` / `-R` | Pane style / active border style / inactive border style |
| `-T TITLE` | Pane title |
| `-O` | Modal: the pane stays active and the window's other panes take no input; one modal pane per window |
| `-K` / `-C` / `-D` | With `-O`: every key goes to the pane, prefix included / close on a click outside / close on Escape or C-c |
| `-A` | Stays above a zoomed pane, which stays zoomed |
| `-W` | Waits for the command and returns its exit status |
| `-k` / `-m MSG` | Keep the pane after the command exits until a key is pressed |
| `-E` | An empty pane with no command (in `display-popup`, `-E` means close on exit; a pane closes by itself) |
| `-I` | An empty pane fed from stdin |
| `-L` | Behave like `split-window` |

`-c`, `-e`, `-d`, `-P -F` and `-t` work as in `split-window`. Formats: `#{pane_floating_flag}`,
`#{pane_modal_flag}`, `#{window_modal_pane}`. From `display-popup`: `-w`/`-h` become `-x`/`-y`, `-b` becomes
`-B`, `-d DIR` becomes `-c DIR`, `-S` becomes `-S` and `-R`, and `-c CLIENT` has no equivalent (target a pane
with `-t`). For example, a centered modal shell over a possibly zoomed window:

```sh
tmux new-pane -O -A -x50% -y50% -X25% -Y25% -B rounded -T ' zsh ' zsh
```

The tmux config's notes and a prototype of its shell popups as floats are in
`~/.shell/docs/reference/tmux/floating-panes.md`.

Modules use them too. The panes a module opens beside fzx (sandbox's target, tests' watch, colors' sample)
are splits, or with `FZX_SIDE_PANE=float` floats over the same right-hand side, full height
(`fzx::side_pane`, lib/sidepane.sh: `new-pane -A`, a split where tmux has no `new-pane`). The tmux module's
scratch action attaches the `float-scratch` session in a centered float (90% by 85%, not modal: it is a shell
to work in), falling back to popup-shell.sh's popup, and its panes mode marks floating and modal panes.
`-O` stays for one-shot tools: a window holds one modal pane, and fzx's own float may be it.

## Alias functionality

| Shell helper | Module equivalent |
|---|---|
| `tmux.keys` | keys mode, table filter, notes, modified/default comparison, free keys |
| `tmux.* --nvim` | nvim action: the current reference list as plain text in nvim (`ft=tmux`, `FZX_TMUX_NVIM`) |
| `tmux.commands` | commands mode, full/short toggle, documented preview |
| `tmux.options` | options mode (its kinds), scopes, user-only filtering and parent comparisons |
| `tmux.variables` | variables mode with aliases, descriptions and empty-value toggle |
| `tmux.styles` | options mode, kinds styles, formats and status, including file-backed samples |
| `tmux.n` / `tmux.p` | next-session / prev-session actions, wrapping within a session prefix |
| `tmux.theme-main` / `tmux.theme-float` | theme-main / theme-float actions |
| `tmux.pop` | scratch action |
| `tmux.nvim` | nvim-layout action |
| `tmux.fzf` | fzx's existing `--popup` and placement cycle |

`--prefix TEXT` filters the sessions list and next/previous actions. The actions also honor
`TMUX_PREFIX` when no explicit prefix is supplied; `FZX_TMUX_SESSION_PREFIX` sets a module default.
Theme actions use the selected object's session, or the invoking pane's session in buffers.
The theme, scratch and nvim actions call the installed alias helpers under `FZX_TMUX_HELPERS`
(default `$XDG_CONFIG_HOME/tmux/scripts`, or `~/.config/tmux/scripts`), reporting an error if absent.
They run only when explicitly chosen.

## Sources and follow-ups

The implementation draws on these local references:

| Reference | Functionality used |
|---|---|
| `~/.shell/aliases/user.sh`: `tmux.keys`, `.commands`, `.options`, `.variables`, `.styles` | Reference browsers |
| `~/.shell/functions/t` | Switch inside tmux, attach outside |
| `resources/fzfmenu/proto-widgets/tmux/{ftsess,ftwind,ftpane}` | Session/window/pane navigation |
| `resources/fzfmenu/widgets/tmux/fzf.tmux-capture*` | Capture scopes, visible viewport, source pane labels |
| `resources/fzfmenu/proto-widgets/tmux/{tmux-butler,quetty,quetty-fzf,filters/*}` | Extraction modes, deduplication and explicit pasting |
| `resources/fzfmenu/proto-widgets/tmux/manage-window` | Move/link/swap windows |
| `resources/fzfmenu/proto-widgets/tmux/jump-marked` | Mark selected panes |

Potential follow-ups from the same references: persistent snippet/paste history, command-line and
quoted-string filters, marked-pane round trips, and tmuxp/resurrect session definitions. (Editing before
pasting, IPv6 extraction and opening URLs landed in the capture module and buffers mode.)
