# fzx

An fzf module manager in bash. Each module is a list (processes, git refs, files, GitHub issues, tmux panes,
packages, ...) with its own modes, toggles, sort orders, previews and actions, and `fzx` runs them all with
one interface: the same keys, help, placements (inline, split, tmux popup or float) and navigation between
lists, which keeps each screen's query and position when you go back.

Modules are directories of small scripts. Each script also runs on its own (`modules/ps/source.sh` prints
the list, `modules/ps/module.sh` opens it in plain fzf), so a module can be tested without the interface.

## Requirements

- bash 5.1 and a recent fzf (0.77 or newer; fzx uses `--popup`, `--footer`, `--listen`, `--preview2` and `--spinner`)
- tmux for popups, floats and the tmux and capture modules; floats and picking `--to`'s pane while fzf runs
  (alt-G) need tmux 3.9 (`new-pane`, `display-panes -P`)
- the tools a module wraps: fd and ripgrep (files), git, gh and jq (github), docker, mpc (music), yt-dlp
  (youtube), zsh-histdb (history), and so on. The menu lists a module's entries only where they apply (the
  github ones once gh is installed and logged in, for example).

## Install

```sh
just install                          # symlinks bin/fzx into ~/.local/bin (or $XDG_BIN_HOME), man/fzx.1 into
                                      # ~/.local/share/man/man1 (or $XDG_DATA_HOME/man/man1)
source /path/to/fzx/shell/fzx.zsh     # in your zshrc: the widgets below
source /path/to/fzx/shell/fzx.bash    # or in your bashrc, after eval "$(fzf --bash)"
fzx completion zsh > "${fpath[1]}/_fzx"
mkdir -p ~/.local/share/bash-completion/completions &&
  fzx completion bash > ~/.local/share/bash-completion/completions/fzx   # bash-completion loads it on demand
```

Both completions take their lists from `fzx _complete` as you type, so they stay current; regenerate the files
after an update that adds commands or switches. Without bash-completion, `source <(fzx completion bash)` in your
bashrc does the same.

`shell/fzx.zsh` binds alt-f (files), alt-d (dirs), alt-j (jump), alt-g (git), alt-p (ps), alt-m (the menu),
alt-r (repos), alt-s (shell) and ctrl-r (history), each putting its result on the command line. It also
adds `g`/`gg` (cd to a frecent directory) and `v` (open a frecent file), and makes `fzx` a function so
that enter on a directory changes the shell's directory. With fzf's completion loaded, `**<TAB>` after
`kill`, `ssh`, `docker`, `systemctl` and `git` opens the module for what the command takes (`git checkout
**`: branches, `docker rmi **`: images) instead of a plain fzf list. The top of the file lists the
settings that change or turn off each part (`FZX_ZSH_KEYS`, `FZX_ZSH_NO_BIND`, ...). `shell/fzx.bash` does the
same for bash (alt-f, alt-d, alt-j, alt-g, alt-p, alt-m, alt-r, ctrl-r, `g`/`gg`/`v` and `**<TAB>`; settings
`FZX_BASH_*`), with the same `**<TAB>` mapping (`shell/complete-target.sh`).

Shell completion lists can look like fzx's: `fzx rows MODULE[:MODE]` prints a module's rows as
`WORD<TAB>ROW` (WORD is what the completion inserts: a pid, a unit, a container or session name), and
`fzx preview-item MODULE[:MODE] WORD` that item's preview. Neither needs fzf or a terminal; fzf-tab (the
njhoffman fork) uses them for `kill`, `systemctl` and the like.

## Use

```sh
fzx                            # the menu of every module's entries
fzx git                        # a module (fzx -m git is the same)
fzx git:branches               # a module in one of its modes
fzx -m files --popup -- ~/src  # in a tmux popup, with the module's own arguments
fzx -m ps --dry-run            # print the fzf command instead of running it
fzx -m todos --to left --loop  # stay open; enter pastes the picks into the pane on the left
fzx config -m git              # the resolved config: layers, keys, colors, settings
ps aux | grep zsh | fzx        # piped lines: the module that knows them (ps), its preview and keys
rg -n TODO | fzx | cut -d: -f1 # the lines you pick go on, as with fzf
```

`fzx --help` (and `fzx COMMAND --help`, `fzx MODULE --help`; `just readme` writes this block):

<!-- fzx-help:start -->
```
fzx - Run fzf modules: lists with their own modes, previews and actions

Usage:
  fzx [MODULE[:MODE]] [switches] [-- ARGS...]
  fzx -m MODULE[:MODE] [switches] [-- ARGS...]
  fzx --resume[=SID] [-m :MODE]
  fzx COMMAND [ARGS...]

Description:
  Each module is a list (processes, git refs, files, GitHub issues, tmux panes, packages, ...) with
  its own modes, toggles, sort orders, previews and actions, and fzx runs them all with one
  interface: the same keys, help (f1), placements and navigation between lists. Without a module it
  opens the menu of modules; arguments fzx does not recognise are passed to the module. Piped lines
  open in the module that recognises them.

Commands:
  gc            Remove dead sessions, orphaned children and stale cache entries
  stats         Show how each module is used: its runs and loads, and how fast
  bench         Time modules' rows and previews cold
  config        Show a module's resolved config: layers, keys, colors, settings
  jump          Print the directory g and gg cd into, or the files v opens
  keys          Show the keys in use and the free ones, or the ones taken first
  builtin       Run a built-in action on lines, as its key does
  preview       Show a file as previews draw it, by its type
  rows          Print a module's rows for a shell completion list (fzf-tab)
  preview-item  Show the module's preview of a completion's item (fzf-tab)
  debug         Inspect and drive sessions, and follow the log
  completion    Print a shell completion script
  doctor        Check fzf, tmux and the tools fzx uses, and its installed files
  help          Show the help of fzx, one of its commands or a module

Switches:
  -m, --mode=MODULE[:MODE]  Run MODULE (searched in $FZX_MODULE_PATH), in MODE; with --resume, only
                            :MODE
  --resume[=SID]            Restart a session, reusing its cached data (default: $FZX_SESSION, else
                            the newest history entry)
  --popup[=OPTS]            Start in a tmux or Zellij popup (fzf --popup syntax; default: from
                            FZX_POPUP_LAYOUTS)
  --fit                     Start in a popup sized to its rows (FZX_POPUP_MIN and the window bound
                            it)
  --float[=OPTS]            Start in a floating tmux pane (--popup syntax; default: from
                            FZX_POPUP_LAYOUTS)
  --split[=DIR,SIZE]        Start in a tmux split pane, DIR of this one, SIZE of it (default:
                            down,40%)
  --query=QUERY             Start with QUERY typed in
  --print                   A picker: enter prints the selection instead of running a default action
                            (FZX_PRINT=1)
  --to=PANE                 A picker: enter pastes the selection into a tmux pane (%N, a tmux
                            target, or left, right, up, down of this one)
  --submit                  With --to: press Enter in the pane after the paste
  --loop                    A picker that stays open: enter prints (or pastes) the selection and
                            reloads; ctrl-] does it and closes
  --dry-run                 Print the resolved fzf command instead of running it
  --keep                    Keep the session directory after exit (until fzx gc --all)
  -h, --help                Show this help (fzx COMMAND --help, fzx MODULE --help: theirs)
  -V, --version             Print the version

Environment:
  FZX_MODULE_PATH    Directories searched for modules, colon-separated (default:
                     $FZX_CONFIG_DIR/modules, then the repository's modules)
  FZX_CONFIG_DIR     Where fzx reads its configuration (default: $XDG_CONFIG_HOME/fzx)
  FZX_STATE_DIR      Where it keeps history and statistics (default: $XDG_STATE_HOME/fzx)
  FZX_CACHE_DIR      Where it keeps caches (default: $XDG_CACHE_HOME/fzx)
  FZX_RUNTIME_DIR    Where it keeps sessions (default: $XDG_RUNTIME_DIR/fzx)
  FZX_LOG_LEVEL      debug: log every callback, its duration and the fzf actions it returns (fzx
                     debug tail)
  FZX_PREVIEW_DEBUG  1: previews start with a line saying how the file was detected and rendered
  FZX_PRINT          1: the same as --print
  NO_COLOR           Set: the help is printed without colors (CLICOLOR_FORCE=1: with them, into a
                     pipe)

Files:
  <repository>/config/defaults.sh
                           fzx's defaults
  <module>/config.sh       A module's own defaults: its keys, colors and caching
  ~/.config/fzx/config.sh  Your settings, for every module
  ~/.config/fzx/theme.sh   The colors colors:fzf saves
  ~/.config/fzx/modules/MODULE/config.sh
                           Your settings for one module; modules of your own go in
                           ~/.config/fzx/modules too

Examples:
  fzx
      The menu of every module's entries
  fzx git:branches
      The git module in its branches mode
  fzx -m files --popup -- ~/src
      Files under ~/src, in a tmux popup
  fzx -m todos --to left --loop
      Stay open; enter pastes the picks into the pane on the left
  fzx -m ps --dry-run
      Print the fzf command the ps module would run

See also:
  fzf(1), tmux(1)

Run fzx COMMAND --help or fzx MODULE --help for details.
```
<!-- fzx-help:end -->

Piped into, fzx asks the modules whether they know the lines: `ps`/`pgrep -a` output goes to ps, `git log`,
`git status -s` and `git branch` to git, `docker ps`/`images` and `docker compose ps`/`ls` to docker, `systemctl
list-units` to systemd, `journalctl` lines to logs, `user@host` lists to ssh, paths and `rg -n` hits to files;
anything else is a plain list. fzf
shows the lines as they came, with the module's preview and actions; when the output is piped on, enter prints
the picked lines. In tmux they open in a popup sized to them (`FZX_STDIN_PLACEMENT`).

Inside any module, f1 shows every key, mode, toggle and action. The common ones:

| Key | Does |
|---|---|
| f1 | help: the keys in use, the module's components |
| enter / ctrl-] | the module's default action (open, launch, run; on paths: go there, a file in the nvim running in the tmux window (`FZX_GO_NVIM`) or else `$EDITOR`, a directory as the shell's), else print the selection / always print it and close; `--print` (`FZX_PRINT=1`, the zsh widgets) makes enter print too; `--to PANE` pastes it into a tmux pane instead (`--submit`: and presses Enter); `--loop` keeps the list open after enter, reloaded; with either, alt-G picks another pane (tmux's pane numbers) and alt-A turns the loop on or off |
| ctrl-\ | the actions menu |
| ctrl-o / alt-left | into the row where a module has a level below (a branch's log, a directory) / back |
| alt-9 / alt-0 | previous / next mode |
| alt-1 .. alt-8 | the toggles the footer shows, in its order (also alt-! .. alt-*, the shifted digits: Ctrl+Shift+N where the terminal sends that as Alt+symbol, and Ctrl+N where the terminal sends that as alt-N: tmux bindings never reach a popup, so the terminal has to) |
| f11 / f12 | previous / next sort order |
| alt-q | next search scope: the columns the query matches (history, git log, ps) |
| alt-o | the main menu, from anywhere (`FZX_KEYS[menu]`) |
| ctrl-y / alt-y | copy the selection's value (what the module calls it) / the whole line as it shows |
| ctrl-w / alt-w | wrap the list's rows / the preview (ctrl-shift-w in alacritty sends alt-w) |
| alt-; | the second preview: a file's commits (git, files) |
| ctrl-^ | next placement: inline, split, popup, popup sized to its rows (fit), float |
| alt-^ | a popup or the plain terminal, nothing else |
| alt-z | zoom to the whole window (inline: the whole terminal), and back |

## Modules

| Module | Lists |
|---|---|
| actions | the actions menu of the screen it was opened from |
| applications | desktop entries with their icons: launch one (a launcher for a window-manager popup) |
| audit | what the audit CLI saved about this machine: tasks, findings, repositories, scripts, binaries, runtimes, orphaned configs, runs, fixes |
| aws | EC2 instances, log groups, ECS, EKS and ElastiCache clusters, RDS instances and their network: details, recent events, following a group, the console; start, stop and reboot instances; pick a profile |
| audio | outputs, inputs, playing streams and media players |
| bluetooth | paired and nearby devices: connect, pair, trust, remove |
| browser | Chrome, Chromium, Brave, Vivaldi and Firefox history and bookmarks, opened in their own profile |
| claude | Claude Code projects: git state, version, open TODOs and sessions; enter goes to Claude there (or starts it), alt-enter resumes |
| capture | URLs, paths, words, hashes, IPs, quoted strings, commands, emails, git remotes or lines out of a tmux pane, its window or session |
| clipboard | the clipboard history clipd keeps: copy again, paste into the pane, edit, join, keep as a snippet; what each selection holds now |
| colors | the 256-color palette with your own colors, the terminal's 16 colors, fzx's own and Claude Code's theme; a theme selector for fzf's and fzx's colors, with a live sample and base16 presets |
| cron | crontab and system cron entries with their next runs, anacron jobs and cron scripts |
| dirs | directories under ~, bookmarks, the directories above this one, zsh's directory stack and named directories |
| displays | xrandr outputs and modes: on, off, primary, place, rotate; displayd's profiles |
| docker | containers, images, volumes, networks and compose projects |
| files | files and directories, or a grep of their contents: move, copy, rename, make, trash |
| firewall | ufw rules and application profiles |
| fonts | font families with a sample drawn in each |
| fzftab | fzf-tab's colors (group patterns, the cycle, global roles) and settings, every group name met, and the commands fzx formats |
| fzx | fzx's own records: history, the screens left, to open again with their cursor and selection (`fzx --resume` opens the newest); times, how fast each module is, with advice; stats, how each is used (`fzx bench` times them cold) |
| git | status, log (a branch tree or a flat list), diff (between revisions or against the work tree), blame, branches, tags, stash, reflog and work trees |
| github | repository and code search, your repositories and stars, issues, pull requests, runs, notifications |
| glyphs | Nerd Font glyphs, Unicode characters and blocks, emoji, gitmoji |
| gpg | the keys in your keyring: copy fingerprints, export, trust, edit, delete |
| history | zsh-histdb commands |
| i3 | windows, workspaces and the scratchpad: focus, switch, move, float, close |
| kdeconnect | KDE Connect devices and their battery: ping, ring, share, SMS, lock; their notifications, commands and SMS conversations |
| keybindings | zsh and tmux key bindings, and fzf's own |
| logs | log files, systemd journals and docker container logs |
| man | man pages (by name or by a search of their text), tldr pages, cheat sheets and the zsh manual's options, builtins, parameters and widgets |
| menu | every module's entries (what `fzx` opens) |
| music | MPD's queue, songs, artists, albums and playlists |
| network | ports, connections, interfaces, routes, wifi and mDNS services |
| notifications | what notifyd showed and what is open: search, show again, copy, hide a program for a while, pause, forget |
| nvim | the buffers of every running nvim, the nvims themselves, and nvim's recent files: go to, save, close, quit |
| pass | password-store entries: copy the password, a field or the one-time code, type it, edit, generate |
| packages | apt, snap, flatpak, uv, cargo, pnpm, gem and go packages; every manager's updates (from audit); registry search |
| ps | processes: user, all, top and tree |
| quick | one-off lists defined in config (FZX_QUICK): the shipped path, mounts, disks and usb, and your own |
| repl | a jq, yq, awk, sed, grep or shell filter typed as the query over a file or piped input, its output live in the preview |
| recent | frecent files and directories |
| repos | git repositories with their branch, changes, ahead/behind and open TODOs |
| sandbox | try fzf's options and actions on a live fzf in a split beside it, and watch the events it fires |
| sessions | fzx's own session trees: resume kept ones, open a copy of live ones |
| shell | commands on PATH, zsh builtins, aliases, functions, parameters, completions (zsh-complete), their problems and zstyles |
| stdin | lines piped into fzx that no module recognises (`cmd \| fzx`): pick some, they are printed |
| ssh | hosts from your ssh config, known_hosts and shell history: connect, send, fetch, list the files there |
| snippets | named snippets you keep, and the history of what fzx pasted |
| systemd | user and system units, failed ones, timers and sockets |
| tasks | project scripts: make, just, npm, Taskfile, cargo aliases, pdm/poe/hatch |
| tests | test runs test-progress keeps, across projects: active ones, each project's latest, failing tests, by day |
| tmux | sessions, windows, panes and buffers |
| tmux-env | tmux's key bindings, options (styles, formats and hooks too), format variables and commands, with the manual's text |
| todos | open items of TODO.md files |
| torrents | Transmission's torrents: add, pause, resume, verify, remove; files, trackers and speeds in the preview |
| trash | deleted files of every volume: look inside, put back, delete for good |
| transcript | the messages of a Claude Code session: search, read and copy them |
| workspaces | tmux workspaces: the family's open sessions, predefined sessions and recent directories, and with the claude and repos toggles directories that are not workspaces yet; enter opens the marked ones, the first in the main terminal, alt-enter here |
| youtube | YouTube search: play, open, save as mp3, or hand to a music library's import command |

Your own modules go in `~/.config/fzx/modules/<name>/` (`FZX_MODULE_PATH`). Configuration layers from
`config/defaults.sh` through the module's `config.sh` to `~/.config/fzx/config.sh` and
`~/.config/fzx/modules/<name>/config.sh`.

## Docs

- `docs/design.md`: the design, the process model, the module contract and the new-module checklist, every
  setting, and each module's modes, keys and actions
- `docs/settings.md`: every setting, each with its default and what it does (`just settings` makes it from the
  config files)
- `docs/tmux.md`: the tmux module in detail; `docs/components.md`: the components table's design
- `CHANGELOG.md`: what changed in each version; `TODO.md`: the roadmap and known issues
- `docs/brief.md`: the brief the project started from

## Development

```sh
just test         # the bats suite (in parallel with GNU parallel)
just lint         # shellcheck over every bash file
FZX_LOG_LEVEL=debug fzx -m git; fzx debug tail   # callbacks, their durations and the actions they return
```
