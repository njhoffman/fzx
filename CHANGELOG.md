# Changelog

All notable changes to fzx are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.252.1] - 2027-01-01

### Fixed

- tmux-env, keybindings:tmux: with a tmux that has no `list-keys -F` (3.4), keys tmux writes quoted or escaped (`M-;`, `M-{`, `\`) show
  by their name and run; they kept their quotes, or had no name.

## [0.252.0] - 2027-01-01

### Added

- clipboard: the `pastes` mode (`fzx -m clipboard:pastes`, and in the menu once something was pasted) lists what fzx pasted into a
  pane, newest first, with the keys of the copy history: copy, paste again, as one line, edit, open links, keep as a snippet,
  forget. The clipboard module's own paste (alt-v) is recorded too, beside capture's and the tmux module's.

### Changed

- The paste history is recorded without starting a process for each paste kept.

### Removed

- snippets: the `history` mode and its alt-s; the same history is `clipboard:pastes` now, which reads what was recorded before.
  `FZX_SNIPPETS_HISTORY` and `FZX_SNIPPETS_HISTORY_MAX` keep their names.

## [0.251.1] - 2027-01-01

### Changed

- The name color is no longer bold (`FZX_PALETTE[name]="1;@indigo"` brings that back).

## [0.251.0] - 2027-01-01

### Changed

- One color for the column that names a row, the soft blue repos has (the palette's `name`): the menu, tasks, packages, network, man,
  shell, github, tmux, keybindings, actions, snippets, pass, ssh and tests in place of their own, and systemd, displays, audio,
  bluetooth, applications, workspaces, fonts, firewall, cron scripts, i3 and sessions, which had none. `FZX_PALETTE[name]` changes them
  all. A state (running, connected, focused) colors its mark or its own column, not the name.

## [0.250.1] - 2027-01-01

### Fixed

- shell: secrets in aliases and function definitions are masked too, only the secret itself: what a URL has before its `@`, and the
  value given to a name that `FZX_SHELL_SECRETS` matches (`MY_TOKEN=(masked)`). `https://TOKEN@host`, without a password, counts as
  one everywhere. New shells write the dumps this way; older ones keep their text until then.
- notifications, trash: control characters in a text or a name no longer reach the list; notifications: an address keeps a closing
  bracket that was opened in it.
- browser: a backslash in a Chrome bookmark's title is no longer doubled.
- Previews find a file whose name ends in a blank.
- fonts, firewall, docker networks: a wide name (Chinese, Japanese, emoji) no longer shifts the columns after it.
- `stdin` with nothing piped in, and `dirs:all` in a home without directories, say so instead of showing nothing.
- glyphs: the escape action's description shows an escape.

## [0.250.0] - 2027-01-01

### Added

- Marked rows stay marked through the menus (the actions menu left with escape, the main menu) and a move to a popup, a split or
  back, in the same mode.
- `find -print0 | fzx`: piped items that end with NUL are detected and listed one a row.
- git: a merge, rebase, cherry-pick or revert in progress is named in the header, with how far it is, and the actions menu has
  continue, skip, abort (asks) and, for files in conflict, ours and theirs.
- git: picking or reverting a merge offers `-m 1`.
- git:remotes: each remote's address (without its password), branches, last fetch, and how far this branch is ahead and behind;
  enter opens its branches (`git:branches --remote NAME`), alt-F fetches the selected ones. `git push **<TAB>` and the like complete
  from it.
- git works in a bare repository: log, branches, tags, reflog, worktrees and remotes.

### Changed

- tests: the lists take 0.4 s instead of 2.6 s with test-progress 2.4.1.

### Fixed

- git: a repository git refuses (one of another user) says so in git's words; the menu no longer lists modes that cannot run in a
  bare repository.

## [0.249.0] - 2027-01-01

### Added

- tasks: the recipes of just's modules, in modules too, as `MODULE::RECIPE`.
- applications: names, comments and keywords in your language (`LANGUAGE`, `LC_ALL`, `LC_MESSAGES`, `LANG`). An entry's keywords and
  generic name stand dimmed at the end of its row, so that it is found by them.

### Changed

- trash, displays: a preview reads what the list has read, not every volume or `displayd monitors` again on each move.
- colors:claude: the custom themes are read by one process, not two for each.

### Fixed

- repos, claude: the previews no longer show the user, password or token in a remote's address.

## [0.248.0] - 2027-01-01

### Added

- Settings for previews are in config/defaults.sh and docs/settings.md, and apply to `fzx preview` from config.sh: `FZX_PREVIEW_TEXT`,
  `FZX_PREVIEW_VIEWERS`, `FZX_PREVIEW_IMAGE_FORMAT`, `FZX_PREVIEW_BAT_STYLE`, `FZX_PREVIEW_NVCAT_MAX_LINES`, `FZX_PREVIEW_NVCAT_CACHE`,
  `FZX_PREVIEW_DEBUG`; and `FZX_RESIZE_SETTLE_MS` for popups.

### Changed

- `fzx bench` times every run with an empty cache of its own, so a module that keeps its rows is no longer timed from them: its
  figures are higher than before. A name that is no module stops it (exit 2).
- Wrong names and extra words are refused with exit 2: `fzx stats --module NAME`, `fzx debug tail SESSION`, `fzx help --SWITCH`,
  `fzx config MODULE WORD`. `fzx config` takes `MODULE:MODE`.

### Fixed

- config: a whole number with a unit (`FZX_LOG_MAX_KB=1M`) is named and gets its default, instead of a bash error.
  `FZX_CACHE_MAX_AGE_DAYS=0` removes every cached file.
- `FZX_STATS=0` for one module no longer silences the screens opened from it; `--resume=SID --query Q` keeps Q; quoted and separate
  values of `--border` in fzf's options are read; popup sizes may have decimals.
- help: module summaries are no longer cut in the middle of a word; completion after `fzx help debug` offers debug's own commands.
- zsh and bash: a file named like a switch (`-n`) is inserted as `./-n`, and ghs takes a query that starts with a dash.
- shell: two dumps at once do not collide, and one that is stopped leaves no file; `fzx gc` removes those left before.
- fzx:history: an entry without a date no longer breaks the list.
- previews: MP3s without tags, scanned PDFs, pipes, devices, `/proc` files and gzip files without an extension are no longer blank,
  "empty" or hex; `foo.tar.gz.sha256` is text. `FZX_PREVIEW_DEBUG=1` no longer takes a minute on a long line.
- trash, gpg, notifications: a copy that fails or finds nothing leaves the clipboard as it is and says so.
- ps, network: user names over 8 characters are whole. ps: kthreadd's children are listed without the kernel toggle.
- network: blackhole, unreachable, local and multi-hop routes show their destination; service names that are not ASCII are readable; a
  saved wifi network is joined through the access point picked; a rescan that fails says why.
- pass: linked entries, and those of linked folders, are listed and counted.
- ssh: IPv6 addresses in known_hosts are no longer hosts; a local name with a colon is not taken for a host; a window whose ssh fails
  stays open until a key.
- systemd, cron: an overdue timer is "due"; cronie's random ranges (`0~30`) are valid, their next run "random".
- tmux, tmux-env: a new name is taken as typed, so no format or `#(command)` in it runs; a binding on `;` can be run.
- nvim: terminals and untouched new buffers are not previewed as "unsaved changes"; one without a name is `[No Name]`.
- sessions, claude, transcript: a line break in arguments or a query no longer splits a row; a copy of a live session has the query on
  its screen; a session without a title shows its prompt cut; completion offers no entry numbers; the header says when the session
  shown is another project's.
- capture, clipboard: a URL keeps a closing bracket that opened in it (`.../Foo_(bar)`).
- tasks: make's `::=` assignments and the text of a `define` are no targets; included makefiles, `a b &:` and `\:` names are read; a
  file that does not parse is named in the list, instead of its tasks missing.
- applications: desktop files with CRLF line ends or blanks around `=` launch, preview and copy like the others.
- clipboard: an action on an entry that is gone fails before it does anything; control characters are cleaned from rows.
- snippets: files in the history directory that are not fzx's are left out. fonts: a file with many faces is copied once, and a sample
  set in the environment is drawn as it is. colors: a color cannot be named `+`, `-` or a number. browser: a tab in a folder's name
  no longer splits the row. man: an invalid regular expression is said. torrents: a torrent's error is shown.
- todos: a TODO.md with CRLF line ends is read and edited, and keeps them; one without a `## ` heading is accepted.
- repos, github: remote URLs with a port, a user or a token, and ssh.github.com, open the right page, in both.
- `~` stands only for the home directory and what is in it, no longer for `/home/me2`.
- keybindings, `fzx keys`: an i3 variable whose name starts another's no longer cuts into it; alacritty's single-quoted strings are
  read; "bound to" is there for a macro with a backslash.
- shell: names with `API_KEY` or `PASSPHRASE` or ending in `PAT`, and values with a password in a URL, are masked and never written to
  the dumps (one written before keeps them until the next new shell); a function with a lone `}` in a heredoc is shown whole.
- Lists: a mode with nothing to show says why, under its header row (`stdin` with nothing piped in is still blank). A command that fails
  is reported, not shown as an empty list. Columns line up with names in wide characters (CJK, emoji) in gpg, i3, logs, ssh, git,
  displays, audio, kdeconnect and bluetooth.
- git: `log.showSignature`, `grep.column`, a branch and a tag of one name, and untracked names with a tab or a line break no longer break
  lists and previews.
- files: replace changes a file once when several of its names (hard links, a symlink and its target) are matched.
- pass, clipboard, notifications, trash: a click on AGE or PROGRAM sorts by it. Newest first points up there, as it does elsewhere.
- completion: a name that ends in a blank keeps it.

## [0.247.0] - 2026-12-31

### Added

- repl: a filter that does not end is stopped after `FZX_REPL_TIMEOUT` (10) seconds, the pipeline alt-e runs after
  `FZX_REPL_RUN_TIMEOUT` (60), and the output shown ends at `FZX_REPL_MAX_KB` (2048). fzf kept all of it in memory.
- browser: Firefox from a snap, a flatpak or under `~/.config/mozilla` is found too (`FZX_BROWSER_FIREFOX_DIRS`), and a snap's
  Chromium. `FZX_BROWSER_FIREFOX_DIR` still names a single directory.
- `fzx keys KEY...` shows only these keys, and refuses a key or a switch it does not know.
- `fzx doctor` says when neither bsdtar nor 7z is there for archive previews.
- firewall: over ssh, deleting a rule that lets your session in, or turning ufw on with no rule that does, asks once more.

### Changed

- "copied" in the footer names the row, not its number, in clipboard, history, notifications, snippets, transcript and trash.
- Silent actions say in the footer what they did, or why they failed: opening a page (capture, github, network, repos, youtube),
  done and wip (audit, todos), `use` (aws), `kill` (ps), `clear` (sandbox), `mark` (tmux), `pick` and `rescan` (tasks, network).
- Private lists (clipboard, notifications, kdeconnect) keep neither rows nor query in `fzx:history`. What older versions kept of one is
  removed the next time you leave that list.
- repl:sh: alt-enter prints the command as it ran, the file given to the whole pipeline: `{ sort | uniq -c; } < FILE`.

### Fixed

- git: a list with nothing in it says so instead of showing a blank row; previews and scans take no `index.lock`; squash and reword
  work with `rebase.abbreviateCommands`; a stash's untracked files are in its preview and its list of files.
- files, git:status: a name with a tab or a line break no longer gives a row that acts on another file. files leaves such names
  out; git shows them, without letting an action take them.
- todos: done and add read a code block that holds a shorter fence to its end.
- repl:yq: a query that starts with a dash is no longer taken as a switch of yq.
- previews: private keys in DER and compressed ones are named, never drawn; tar archives are listed without bsdtar and 7z.
- config: a config.sh whose last line is false (`[[ ... ]] && X=Y`) no longer stops fzx, and one that does not parse is shown with its
  error.
- sandbox: option values keep their backslashes.
- capture: the preview of another pane marks the right line when wrapped lines are above it.
- snippets: the preview shows text that is not ASCII as it is.
- browser:tabs: a title cut inside an emoji no longer hides the tabs after it.
- github: files with `#`, `?`, `%` or blanks in their name are fetched; fetched files keep their mode (they were readable by you
  alone), and symbolic links that stay inside the directory are links.
- ssh: hosts from `Host=name`, quoted names, lines with comments and nested Includes; from commands with combined options
  (`ssh -fNL 8080:localhost:80 host`).
- network: kill on a port several processes share signals each of them.
- docker: run with a command works with images that have an ENTRYPOINT.
- tests: failures reads a run whose last event was cut short.
- tasks: a pick in a repository the scan does not know is listed, one of this repository is marked, and the note row cannot be picked.
- `fzx keys` lists fzx's own keys as taken.

## [0.246.1] - 2026-12-31

### Fixed

- zsh: running `fzx`, or alt-s, no longer leaves the shell with `umask 077`, which made every file created there afterwards
  readable by you alone. In a shell that has it, `umask 022` puts the usual one back, and a new shell has the fix.
- keybindings: the tmux mode's previews show the binding again; each one failed with "tmux: Expecting value" since 0.242.0.

## [0.246.0] - 2026-12-31

### Changed

- alt-1 .. alt-8 (and alt-! .. alt-*) count the toggles the footer shows: those the current mode has, in its order. They went by the
  module's whole table, so a toggle of another mode took a number: in git:log `dates` was alt-3 and is now alt-2.
- A toggle that is on is drawn in teal (#00d7af, color 43) in every module; it was green (`FZX_COLORS[toggle_on]`).
- git: alt-d takes the dates through `ago`, `ago-min` (2d; it was `ago-compact`), `date` and off, and the footer shows the value
  alone, or a dim `dates` when they are off. A `dates` row of your own in `~/.config/fzx/modules/git/components.tsv` has to
  name `ago-min`.

### Added

- todos: a date between the section and the title, when an item was added, or done once it is (in the updated sort, when it
  last changed). alt-t takes it through `ago`, `ago-min`, `date` and off.
- Components: the toggle flag `bare` has the footer name a toggle's value without the toggle's name.

## [0.245.3] - 2026-12-31

### Fixed

- Outside popups, the line under the footer is always there: it was the top border of a preview below the list, and went
  away with the preview hidden or beside the list. A full border now keeps its bottom line as well as its top one.

## [0.245.2] - 2026-12-31

### Fixed

- The test that lists every mode no longer leaves processes of the sources it cut off running.

## [0.245.1] - 2026-12-31

### Fixed

- shell:completions, shell:problems and shell:matches: edit opens the completion in your editor on a machine where zsh-complete
  has downloaded nothing yet; it ran `zsh-complete overrides` there, whatever the file.

## [0.245.0] - 2026-12-31

### Added

- shell:problems lists the zsh completions that are broken or badly formatted, from `zsh-complete lint` (0.17.0 of it): the rule, where, the
  source and an example, by rule, command or source. The preview has the file at the line and what the completion offers, the
  faulty rows marked. Actions: edit, check again, compare with the program and the other sources, choose another source, accept
  with a reason, and open the source's issue page.
- shell:completions counts each completion's problems (PROB) and sorts by them, and has the same actions; the preview lists them, and so
  does shell:matches'.

### Changed

- edit on a downloaded completion opens it through `zsh-complete overrides --edit`, which keeps the change as a patch; an edit of
  the file itself was lost at the next fetch.

## [0.244.0] - 2026-12-31

### Added

- fzftab:settings shows the value your shell sets (fzf-tab.zsh's `help-key`, `switch-group`, `placements` and the like) for a
  setting that is not in fzf-tab-colors.tsv, marked `set in zsh`; it showed fzf-tab's default. The preview and the values
  list start from it too.

### Changed

- shell:zstyles no longer masks fzf-tab's `help-key`, `debug-key` and other `-key` styles: they name keys to press. Shells
  opened before this version still mask them.

## [0.243.0] - 2026-12-31

### Added

- fzftab:settings edits fzf-tab's keys and lists too: `help-key`, `debug-key`, `prefix-mode-key`, `prefix-edit-key`,
  `switch-group`, `preview-disabled-tags`, `placements` and the like. `fzf-flags` and `fzf-bindings` stay in fzf-tab.zsh:
  their words hold spaces, which a saved setting is split at.

### Changed

- fzftab's previews color a list as fzf-tab 1.3.0+nj.127 does: a pattern takes its color out of the cycle only in lists with a
  group it matches, bold or not, and the group line starts with `all`, unless `group-all` is no.
- `FZX_FZFTAB_ORDER` ends with `*example*`, as fzf-tab's own group order does.

### Fixed

- fzftab: a setting with no value and no default shows `(none)` in its values list; a number's offered `-` as its value.

## [0.242.1] - 2026-12-31

### Fixed

- clipboard: opening an entry's web addresses (alt-O) works with jq 1.7 too; it said "no web address in it".

## [0.242.0] - 2026-12-31

### Added

- `fzx -m tmux-env`: tmux's key bindings, options, format variables and commands, out of the tmux module. In options, alt-k
  goes through all of them, only styles, formats, the status line's, and hooks; `--kind styles` starts at one.
- A module's `moved.tsv` keeps the names of modes that went elsewhere working.

### Changed

- The tmux module has four modes: sessions, windows, panes and buffers. The old names (`tmux:keys`, `tmux:styles`, ...) open
  the new places, with their arguments. Overrides in `~/.config/fzx/modules/tmux/` for those modes go in `modules/tmux-env/`.
- The options list has the hooks that are set too, and shows each style's sample.

## [0.241.0] - 2026-12-31

### Added

- git: a header row and sort orders (f11/f12, or a click on a column) in every mode with a column worth sorting by: status,
  diff and commit by path or state, log by date or author, branches by date, name or upstream, tags by date or version, stash
  by date or branch, reflog by date or action, worktrees by path or branch.
- git: alt-d changes how dates show in log, branches, tags, stash and reflog: `2 days` (the default), `2026-12-31`, off, `2d`.
- Components: a toggle can have several values (`values=A+B+C`, and `on=B` for the one it starts at); its key goes through them.

### Changed

- git: dates show as an age in words. For the day, or another default, set the `dates` row in
  `~/.config/fzx/modules/git/components.tsv` (`toggle  dates  =  =  values=ago-compact+ago+date,on=date`).

### Fixed

- git:reflog: the time is when HEAD moved, not the commit's own.
- git:tags: tags made in the same second are listed highest version first.

## [0.240.0] - 2026-12-31

### Added

- `fzx -m notifications`: what notifyd showed, and in `notifications:open` what is open now. Enter shows a closed one again
  (open: does what clicking it does), ctrl-y copies its text, alt-O opens its links, alt-h hides its program's for a while,
  alt-m pauses them all or resumes, alt-x forgets or closes, alt-u puts back what was forgotten.
- `fzx -m trash`: the deleted files of every volume, with their contents in the preview. Enter puts one back where it was,
  alt-x deletes it for good; a toggle for what was deleted under this directory. Needs ~/.shell's trash-list.
- `packages:go`: the programs `go install` put in GOBIN, through gup: update, remove, and pin (or unpin) one at its version.
  A go program in `packages:updates` can be removed there too.

## [0.239.1] - 2026-12-31

### Changed

- The menu opens at once with the list it had last time in the directory, checks every module behind it and redraws when
  something changed (it took 1 to 7 seconds before the first row). ctrl-r still checks before it lists.
- A module that takes too long in that check keeps its menu entries instead of dropping out.

### Fixed

- A background refresh stopped because its list was left is no longer logged as an error.

## [0.239.0] - 2026-12-31

### Added

- `fzx -m clipboard`: the clipboard history clipd keeps, with where each copy came from. Enter copies an entry again and
  leaves, ctrl-y stays, alt-v pastes into the pane fzx was opened from, alt-Y copies as one line, ctrl-e edits first, alt-O
  opens its web addresses, alt-s keeps it as a snippet, alt-x forgets it; several marked are joined. Toggles for this
  project's copies, those of several lines and those with links; sorts by age, times copied, lines and source.
- `clipboard:now`: what the clipboard, the primary selection and tmux's newest buffer hold.

## [0.238.0] - 2026-12-31

### Added

- sandbox: `sandbox:changes`, fzf's changelog from the installed version back, with its examples as rows. Enter shows an
  example in full and, on a second enter, runs it in the split; alt-e copies it; the examples toggle leaves only them.
  Fetched from GitHub once per fzf version.

### Fixed

- A list could come up cut short or empty, with "source failed", on a busy machine: the tee of uutils (Ubuntu's coreutils)
  aborts when your pipes are near the kernel's limit. fzx uses GNU's (`gnutee`) where it is installed.

## [0.237.0] - 2026-12-31

### Added

- keybindings: `keybindings:keys`, every key fzf knows with what fzx, your fzf options and fzf bind it to, or free; alt-u
  leaves the free ones. The preview says what takes the key before fzf sees it, and the modules that use it.
- colors:fzf: the palette's colors are its first rows. Changing one (to a color, or `@NAME` for another of them) recolors
  everything made of it; the palette scheme row takes them from a base16 scheme or the terminal's colors. Saved into
  `theme.sh` with the rest.

## [0.236.1] - 2026-12-31

### Fixed

- The menu: a row opens the entry it shows, also when the module's entries changed while the menu was open.
- youtube: downloading a recent search does nothing, instead of running yt-dlp on the word "search".
- browser: links from a Firefox profile kept outside `~/.mozilla/firefox` open in that profile.
- man: the content search lists its pages where `man -k` knows none (no database).
- tests: the failures and flaky lists take more than 128 KB of failures, and show a backslash in a name as it is.
- colors: the picker's preview of a color of yours has its name, rgb and nearest palette color.
- network: a saved wifi with a colon in its name connects without asking.
- The docs name the keys as they are (youtube's formats, browser's and applications' copy, snippets' new), and the README
  names `docs/settings.md`.

## [0.236.0] - 2026-12-31

### Added

- todos: the done toggle also lists the items that `todo-status --rotate` moved to a `TODO.done.md` beside the file, as
  done. The done and wip actions leave them alone, and add goes to the `TODO.md`.

### Fixed

- A directory name with `#(command)` in it no longer runs that command in tmux when fzx opens a window or pane there
  (go, splits and floats, claude, tests, tmux, capture).

## [0.235.0] - 2026-12-31

### Added

- systemd: a `reset-failed` action in the actions menu clears a unit's failed state.

### Changed

- A question before an action names what the row shows (a tmux session, a window's title, a container's name) and not its
  id, several items on a line each; actions that ignore the selection (docker's prune, ufw on and off) name nothing.
- The menu lists its summaries sooner: their cache's names no longer take a process per entry.

### Fixed

- systemd: the failed mode lists failed units of every type, as its count in the menu has them.
- git: restore takes a staged rename back to the original name, whose history the second preview shows; in grep mode the
  editor opens each file once, the first at its match.
- workspaces, recent: the preview gives up on a `git status` that takes over 2 seconds.
- todos: a `TODO.md` under a directory with a name that is not ASCII is found.
- capture, keybindings: the preview finds values and keys with a backslash.
- capture, packages: an empty list counts 0 in the menu, not its note as 1.
- `NO_COLOR` applies to `fzx preview` and `fzx keys`.
- `fzx rows` and `fzx preview-item` print no error for files and git.

## [0.234.0] - 2026-12-31

### Added

- glyphs: alt-P shows the marked glyphs side by side in all 256 colors, with the colors' numbers (`colors.print -g`;
  another program with `FZX_GLYPHS_PALETTE_CMD`).
- shell:completions, in the preview: how many subcommands and switches a completion has, how often it was used and its
  average time, in which a busy computer's count for less (`FZX_SHELL_LOAD_MAX`; from zsh-complete's lookups).

### Changed

- shell:completions: the preview is in color, and the other sources of a completion are a line each, with their last
  upstream change and what they complete.

### Fixed

- f1: the line of actions leaves out those of other modes, as the list of keys and the actions menu do.

## [0.233.0] - 2026-12-31

### Added

- shell: `shell:matches`, every completion of the command line being typed, with its group and tag; the preview has the
  counts and times, the completion function and its source, and earlier lookups. ~/.shell's `completion-view` (Ctrl+X
  Ctrl+N) opens it. It is not in the mode cycle.

## [0.232.6] - 2026-12-31

### Changed

- workspaces: the open sessions come first, then the predefined sessions that are not open, then recent directories.

### Fixed

- alt-z uses fzf's own zoom when a split or float could not be made and fzx runs inline; it asked tmux to zoom.
- bluetooth: a device name that is not ASCII no longer empties the list where busctl has no JSON output.
- kdeconnect chat: "sent to X" stays on screen after sending, and typing on after the question takes the question back, so
  the next enter asks again.
- sandbox: `--bind` on a key such as ctrl-a, enter or tab reaches the target; it was dropped as an event.

## [0.232.5] - 2026-12-31

### Changed

- applications ctrl-o, browser ctrl-o and alt-O, youtube alt-enter: the footer says what was opened, or why it was not.

### Fixed

- applications, browser, fonts, youtube and `fzx go`: a launch that fails says so (a program that is not there, or one
  that ends with an error at once) instead of nothing.
- ps, docker, logs, systemd: when following fails (strace, docker logs, journalctl), its message waits for a key instead
  of flashing by. aws: ctrl-c in a log tail is no longer reported as a failure.
- todos, and the repos and claude previews: a title with a `*` in it (`click.*`) is read as the title; the whole line
  showed.

## [0.232.4] - 2026-12-31

### Fixed

- Lists kept between runs were shared by colored and `NO_COLOR` runs, so one showed the other's rows.
- git: in diff, a range ending in a name with a dot (`v1.0..v1.1`) broke the blame view and the history preview.
- todos: finished items that are not pushed stayed hidden in a file committed for the first time after the list had read it.

## [0.232.3] - 2026-12-31

### Fixed

- The typed query was lost on a restart (alt-r, another placement) in repl, and in history, todos and files opened with a
  query of their own; `--query` was ignored there too.
- network: ctrl-x on a process that had ended ran `sudo kill` on its id. It says so now, and a process with several rows
  selected gets one signal.
- firewall: forwarded (`route`) rules could not be deleted while ufw is off, nor added.
- packages: upgradable listed another architecture's package under its plain name, so upgrade and remove acted on this
  system's.
- repl: piped lines with tabs were cut at the first one.
- quick: with tab-separated fields, an empty one shifted those after it.

## [0.232.2] - 2026-12-31

### Fixed

- files: moving two files of one name into a directory left the second behind and said nothing. It is named now, for copies
  too.
- files: renaming to `~/name` made a directory called `~`.
- i3: with `workspace_auto_back_and_forth` on, switching to, moving a window to or moving the focused workspace acted on the
  previous one.
- glyphs: the tables alt-U downloads were deleted by the cleanup after 7 days. They are kept in the state directory now:
  download them again once.
- Opening a hidden mode (git:templates from the menu) took over the module's own screen, which then opened in that mode.
- pass: alt-N without a display made the entry and then failed. It copies through tmux now, or says what was made.

## [0.232.1] - 2026-12-31

### Fixed

- pass: a copied secret stayed on the clipboard when the popup or pane closed before its time was up.
- pass: copying a second secret put the first one back on the clipboard for good.
- A screen reopened from the history sent its output to the `--to` pane it had back then, which could be gone or another
  one by now.

### Changed

- pass: passwords, codes and generated passwords are copied by fzx itself, no longer by pass's `--clip`, and cleared after
  `FZX_PASS_CLIP_TIME`.

## [0.232.0] - 2026-12-30

### Added

- A palette: fzx's colors take their defaults from about 30 named ones, hues (`green`, `steel`) and roles (`ok`, `bad`,
  `label`, `accent`) that name a hue. `FZX_PALETTE[ok]=...` in `~/.config/fzx/config.sh` changes one in every module; a value
  is 0-255, `#rrggbb`, `@NAME` or SGR parameters, and `FZX_COLORS` takes `@NAME` too (`"1;@ok"`).
- `FZX_THEME` fills the palette from the terminal's own 16 colors (`terminal`) or a base16 scheme (`nord`).
- colors:fzx shows the palette color each key uses, and `fzx config` the palette.

### Changed

- About 95 colors that were a shade off a common one now use it. man's page colors and the todos' states keep their own.
- fzx needs bash 5.1.

### Fixed

- Saving in colors:fzf kept only the colors whose key has no hyphen.
- The f1 and f2 pages ignored `FZX_COLORS` set in the config.

## [0.231.0] - 2026-12-30

### Added

- colors sorts by its columns: f11 and f12, or a click on a column's heading. 256, 16 and the picker by number, name or hue;
  term, fzf and Claude Code's colors in their own order, by where each is set, by name or hue; fzx's by module, name or hue;
  the presets by name or author. By hue goes from red to magenta, each dark to light, then the grays: settings that share a
  color are together. The rows to add a color and to reset one stay first.

## [0.230.0] - 2026-12-30

### Changed

- todos: the modes for the TODO.md files below the project are listed only when the directory is in a git repository
  (not the dotbare one), or has a TODO.md, CLAUDE.md or VERSION itself; from `~` or `~/.config` there are none.

## [0.229.0] - 2026-12-30

### Added

- colors:claude: the colors of Claude Code's theme here (the Claude of this tmux session, else another running one, else
  the settings'; `FZX_COLORS_CLAUDE_THEME` names one): each with its value and the theme it is from, or the custom theme
  that overrides it and what it replaces; the preview has its value in every theme. The built-in themes' values are those of
  Claude Code 2.1.112, the last release they can be read from; the ones changed since are marked.
- colors:256 adds colors of your own: its first row, always there, saves a typed color (#rrggbb, r,g,b or r g b, then a name),
  and yours follow it, before the palette. alt-x deletes them.

### Changed

- colors:theme, the selector for fzf's and fzx's colors, is now colors:fzf.

### Removed

- colors:names (the X11 names) and its `FZX_COLORS_RGB_TXT`; colors:custom, now part of colors:256.

### Fixed

- colors:term opened by a mode switch had no enter to change a color.

## [0.228.0] - 2026-12-30

### Added

- git and files have a second preview, a file's commits: alt-; (`FZX_KEYS[preview2]`) shows it under the first, or beside
  it when the preview is below the list, and hides it. It is hidden at each launch; `FZX_PREVIEW2_WINDOW` is its size.
- Modules can have one with a `--preview2` in their opts hook and a `<name>::preview2` in preview.sh.

## [0.227.0] - 2026-12-30

### Added

- alt-z (`FZX_KEYS[zoom]`) zooms in every placement and back: an inline list to the whole terminal, a popup, split or float
  to the whole window. fzf's own zoom did nothing in the splits and floats fzx opens.

### Changed

- colors:theme's and fzftab's revert, and git's stash, move from alt-z to alt-Z.

## [0.226.1] - 2026-12-30

### Fixed

- Switching to a mode whose list is cached no longer shows the old rows filtered by the new mode's search columns, or draws
  their preview, for a moment first.

## [0.226.0] - 2026-12-30

### Added

- `FZX_SPINNER`: the spinner while a list is read: `fzf` (its own), `none`, or the characters to show one after another. Left
  empty, it is fzf's own, and there is none in ps:top and transcript, which read their list again every few seconds.

## [0.225.1] - 2026-12-30

### Fixed

- The tests of the zsh completion no longer cut a listing short on a busy machine; CI's Lua actions run on Node 24.

## [0.225.0] - 2026-12-30

### Added

- colors: a preset's preview draws the match backgrounds your fzf options or fzx's config set, and the sample has a second
  preview, so that every color of fzf's shows in it.

## [0.224.0] - 2026-12-30

### Changed

- fzx needs fzf 0.77 or newer (it was 0.75); `fzx doctor` says so. It fixes keys dropped while a list reloads, among
  other things, and has what the next changes use.

## [0.223.0] - 2026-12-30

### Changed

- todos: the preview says how long ago an incomplete item last changed beside its state, "☐ incomplete (23 minutes ago)",
  in place of "updated ..." on the second line. After an edit the preview reads the times again by itself, not only the
  updated sort.

## [0.222.1] - 2026-12-30

### Fixed

- colors:term: a color changed there also goes to a tmux that has a palette of its own (`pane-colours`), which would
  keep showing the old one.

## [0.222.0] - 2026-12-30

### Changed

- todos: the preview has an item's state at the right end of its first line, shorter for a claimed one: "▶ in-progress
  (session abcdef, 3.5 hours ago)", or "◐ queued (...)" behind the session's current item. Under it when the two do not
  fit.
- todos: in the preview, the completed and incomplete boxes are brighter, and so are the words of the state. Colors:
  `FZX_COLORS[todos_completed]`, `[todos_incomplete]`, `[todos_status]`.

## [0.221.0] - 2026-12-30

### Added

- colors:term: the terminal's own color settings (text, background, cursor, selection, the 16 colors, the dim ones and
  extra palette entries), their values asked from the terminal, with the file and line of its config that sets each
  (alacritty with its imports, kitty with its includes).
- enter there changes a color in place: a palette color, one of yours or a typed #rrggbb, written over the old value in
  that file. alt-x puts back the value from before the session, ctrl-e opens the file at the line, alt-h and ctrl-y copy
  the hex value.
- `FZX_COLORS_TERM_ASK=0` reads only the config file; `FZX_COLORS_TERM_CONFIG=NAME:FILE` names it.

## [0.220.0] - 2026-12-30

### Added

- shell:completions counts the sources that have a completion for each command, the one in use among them (SRCS); the
  preview names the others. Needs zsh-complete 0.6.
- Its preview shows when a fetched completion function last changed upstream, in place of "unknown (a fetched copy)".

### Fixed

- Two listings of shell:completions close together no longer start two refreshes, nor two of network:services two
  browses.
- Four tests no longer fail on a busy machine.

## [0.219.0] - 2026-12-30

### Added

- shell:completions sorts by name (the default) or by source, and has a header row.
- Its preview shows how many lines a completion function's file has and when the function last changed, with its age. A
  fetched or generated copy says that is unknown: its date is only when the copy was made.

### Changed

- shell:completions lists name, source and file; the function's name is in the preview. The preview shows the comments
  the file begins with, not its code (ctrl-e opens the file).

## [0.218.0] - 2026-12-30

### Added

- fzftab: header rows in the seen (group, colored by, commands) and sources (command, group, module, description)
  modes, their columns as wide as their longest value.

### Changed

- fzftab:settings finds fzf-tab's zstyle spec in its `data/` directory, else in `lib/`, where it has been.

## [0.217.0] - 2026-12-30

### Changed

- fzftab: one colors mode, the first, in place of groups, cycle and colors: the group patterns as `group:*command*`,
  `group:*argument*`, ..., then the cycle's colors as `group:1`, `group:2`, ..., then the global roles. The preview and
  the color picker's header use the same names. The colors file is unchanged.
- fzftab: alt-N with nothing typed adds a cycle color (with a query it adds a group pattern, as before).

### Removed

- `fzftab:groups` and `fzftab:cycle`: open `fzftab` (or `fzftab:colors`).

## [0.216.0] - 2026-12-30

### Added

- shell:zstyles sorts by style (the default) or by context pattern: f11 / f12, or a click on the column's name in its
  new header row.

## [0.215.0] - 2026-12-30

### Added

- shell:zstyles: the shell's zstyles, each style with its context pattern and value, in the order zsh tries them. The
  preview shows the command, the other patterns the style is set for and its entry in `man zshcompsys`. Enter inserts
  the whole `zstyle` command, alt-Y copies the value, alt-5 keeps `:completion:` contexts only, and ctrl-e opens the
  line that sets it, searched for in `FZX_SHELL_ZSTYLE_PATHS` (your .zshrc by default). Values of styles whose names
  match `FZX_SHELL_SECRETS` are masked. The list is current whenever fzx starts from the shell, and is saved for
  other places (a tmux popup) from the second prompt after `shell/fzx.zsh` loads. A shell already open needs that
  file sourced again.

## [0.214.0] - 2026-12-30

### Added

- colors:theme lists fzf 0.77's new color keys: `hl-bg`, `hl-bg+` and `selected-hl-bg` (the background of matches)
  and `preview2-*` (the second preview). fzf before 0.77 refuses them.

### Changed

- Developed and tested against fzf 0.77; 0.75 is still the oldest that works.
- `fzx keys` and the f1 page know alt-z, fzf's zoom key since 0.76.

## [0.213.1] - 2026-12-30

### Fixed

- The test suite passes on bash 5.2 and older, whose `bind -X` prints a colon after the key; shell/fzx.bash
  itself bound its keys there all along.

## [0.213.0] - 2026-12-30

### Added

- A screen opened from the history (`fzx --resume`, `--resume=ENTRY`, enter in fzx:history) starts its header
  with its place in the history, dim: `3/15`, 1 being the newest. alt-< and alt-> (`FZX_KEYS[history_older]`,
  `[history_newer]`) open the next older and newer entry in its place, on such screens only; alt-H
  (`FZX_KEYS[history]`) opens fzx:history from any screen.

### Changed

- A screen opened from a history entry saves back into that entry when it ends, keeping its place, instead
  of adding a new entry each time it is opened again.

### Fixed

- Opening two history entries of one module and arguments from fzx:history no longer reuses the first one's
  screen (and its directory) for the second.

## [0.212.0] - 2026-12-30

### Added

- colors:custom, colors of your own, kept in `~/.config/fzx/colors.tsv` (`FZX_COLORS_CUSTOM_FILE`). Type
  `#00ffff`, `00ffff`, `(95,175,175)`, `95,175,175` or `95 175 175` (a leading `:` is fine), optionally followed
  by a name: a `+ add` row previews it and enter saves it (without a name: CustomColor1, 2, ...; a name that
  exists is replaced). alt-x deletes. They are also listed first in the names mode and offered in the theme's
  value picker.
- colors: the preview shows black and white text on the color, a row of icons in it, and an opacity table
  (0.9 to 0.1) with the blended color over pure black and pure white: a swatch, sample text and the hex of
  each (the white half on its own line in a narrow preview). The 16 get the text and icons only.

## [0.211.0] - 2026-12-30

### Added

- bash integration, `shell/fzx.bash` (source it from bashrc after fzf's): alt-f, alt-g, alt-p, alt-m and ctrl-r
  insert what the module picks; alt-d, alt-j and alt-r cd into a directory (run as a command, so it is in
  history, and the typed line put back); `g`, `gg` and `v`; and `**<TAB>` after kill, ssh, docker, systemctl
  and git opening the same modules as in zsh, the command's own completion kept without the trigger. Settings
  `FZX_BASH_*` (docs/design.md). The `**<TAB>` mapping is one file both shells source
  (`shell/complete-target.sh`, no process per completion), also `fzx _complete target CMD WORDS...`.

## [0.210.0] - 2026-12-30

### Added

- CHANGELOG.md links every version to its comparison on GitHub (`just changelog-links` writes them from the
  headings; a test fails when they fall behind). design.md has a table of every `FZX_ZSH_*` setting
  shell/fzx.zsh reads, kept complete by a test; TODO.md's status line lists every module (tested).

### Changed

- Empty lists say why in a note row in every module that showed a blank list: no sound server or media
  player, no browser profile, nothing captured or not in tmux, no bookmarks or directory stack, no keys, no
  windows, an empty locate or GitHub or YouTube query (what to type), no containers, no installed or
  upgradable packages, nothing recorded by nvim, fasd, z.lua or zoxide, no repositories in a mode, no
  sandbox events, no Claude sessions, no ended fzx sessions. No pactl server and no running i3 fail with
  the reason in the footer instead.
- Tests: the last fixed sleeps wait on what they mean (the followed tail running, the monitor gone, a
  listing gone quiet), and the checks that something did not happen anchor on a later event that would have
  come after it, rather than passing whenever the machine is slow.
- todos: priorities, due dates, the project column, an open item's box and the preview's completed line take
  their colors from `FZX_COLORS` (`todos_p1`, `todos_p2`, `todos_overdue`, `todos_due`, `todos_project`,
  `todos_open`, `todos_completed`), so themes reach them; the preview shows the category in its list color.
  repl's error line is `FZX_COLORS[repl_error]`.
- Previews know more code and build files by name (.cjs, .scss, .php, .kt, .swift, .hs, .ex, .jsonc, .mk,
  .lock, Makefile, Dockerfile, justfile and more), skipping a file(1) call per focus; .ts stays with file(1),
  since MPEG transport streams share it.

### Fixed

- tmux: an exported `FZX_TMUX_HELPERS` is kept when the module's actions run on their own (the config
  set it outright).
- A module action run on its own with a log file it cannot open (its directory gone, or no `mkdir` on the
  PATH) no longer prints the shell's redirect error on stderr.
- zsh `**<TAB>`: `git push`, `pull` and `fetch` open branches only after the remote (the first operand is a
  remote), and `git commit` opens the log only after `--fixup`, `--squash`, `-c` or `-C` (else paths). fzf loaded
  while the first line is typed (zsh-defer, zinit wait) gets fzx's completion on that line, not the next.
- Every module script run on its own (`modules/git/preview.sh ...`) loads the config, as callbacks do, so your
  settings apply there too; a test keeps new ones doing it.
- packages: a stale snap's background refresh runs one at a time per snap, so moving over it again does not
  start another `snap info`.
- The stderr of an action run in the background, and of a notify action, goes into the log capped as a
  source's is (`FZX_LOG_STDERR_KB`), rather than whole. Two footer notes at once each get an id of their own,
  so neither one's timer clears the other early.
- `--query` with no value of its own (`--query --dry-run`) is an error rather than a query of `--dry-run`;
  `fzx stats --since` and `--module` need their value. `FZX_STDIN_PLACEMENT` in the environment sets where piped
  input opens for that run. `fzx preview` outside fzx (a plain fzf's preview) spools into fzx's temp
  directory, which gc sweeps, rather than leaving killed previews' files in /tmp.
- `fzx --help`'s preview-item example uses ps:all (process 1 is not yours); a test runs the examples of the
  commands that only read. gc, rows, preview-item and debug send answer a bad switch or a missing operand
  with an error and their help page, like stats, rather than an old `usage:` line.

## [0.209.0] - 2026-12-30

### Changed

- Tests: 197 assertion lines joining checks with && (where only the last part could fail the test) end in
  `|| false`; `just lint` checks for new ones (test/lint-and.py). Three tests they hid were out of date
  (claude without claude-projects, man's short content query, a locale-dependent sort in files' grep).
- Borderless previews, piped-input rows and docker's followed logs write line by line through
  `stdbuf -oL sed` rather than `sed -u`, which read a byte at a time: a 223 KB preview takes 10 ms, 52 ms before.

### Fixed

- zsh `**<TAB>` after sudo, doas, env, command, nohup, nice or exec completes for the command they run
  (`sudo kill **`, `sudo -u root systemctl restart **`), which fzf handed to path completion
  (`FZX_ZSH_COMPLETE_WRAPPERS`).
- network:services completes: the mDNS browse runs detached (one at a time), a stale list is shown at once while
  it runs, and a browse cut off by a completion's time limit finishes for the next completion; an empty first
  list says the network is still being browsed.
- The count, error and cache files of a search or reload fzf killed (with live search, one per keystroke) are
  removed by the next one, rather than left in the session until it ends.
- Completion lists your own components.tsv overrides: modes you add complete, modes you turn off do not
  (the man page still lists only the shipped modes), and the kept list is redone when an override changes.
- quick: the usb preview shows the focused device (bus and device, not vendor:product, which alike devices
  share); mounts lists raw paths, so a mount point with a blank is one field; path's preview fits its columns
  to the width. `FZX_QUICK_ID[NAME]` names the fields unique to a row (default the accepted field), keeping the
  cursor on it.
- quick: `{N}` and `{}` are passed to the command as arguments rather than pasted in quoted, so a placeholder
  works bare or inside "..." and '...' alike; `\{` is a literal brace (`[0-9]\{2}`), and braces that are no
  placeholder (`{print}`, `${x}`) stay as written.
- repl: jq and yq paths quote keys that are not identifiers (`.["my-key"]`, `.["a.b"]`), so each one runs as a
  filter, and are listed in linear time (20,000 keys in 0.1 s, 9 s before).
- repl: sh's run key is alt-e (alt-r is fzx's soft reload, which it took over); a mode's past filters step on
  alt-up and alt-down (ctrl-p and ctrl-n are fzx's reserved keys, so the history never moved); the yq mode is
  left out where yq is not installed.
- logs: the builtin colorizer scans each space-separated piece of a line on its own, so a line costs its length
  rather than its length squared: 200 JSON lines of 4.7 KB in 0.15 s (0.9 s before), one 24 KB line in 35 ms
  (12 s before).

## [0.208.0] - 2026-12-30

### Added

- A `repl` module: a filter typed as the query and run over a file (`fzx repl:jq FILE`) or piped input
  (`cmd | fzx -m repl:awk`) as you type, its output in the preview. Modes jq and yq (the document's paths in the
  list, tab puts one in the query), awk, sed and grep (the input's lines), and sh (a pipeline, run only on alt-r).
  enter prints the output, alt-enter the command line; each mode keeps its own history (ctrl-p, ctrl-n). awk and
  sed run sandboxed, so a half-typed filter cannot run commands or write files.

## [0.207.0] - 2026-12-30

### Added

- `**<TAB>` completion backed by fzx modules (shell/fzx.zsh, with fzf's completion.zsh): after `kill` the ps
  module, `ssh` its hosts, and `docker`, `systemctl` and `git` the mode their subcommand takes (`git checkout
  **` branches, `git add **` changed files, `docker rmi **` images, `systemctl --user restart **` user units),
  the word typed so far as the query. `FZX_ZSH_COMPLETE` lists the commands; `FZX_ZSH_NO_COMPLETE=1` leaves
  fzf's own.

### Changed

- Faster rows for long lists: `cell_pad` (every column padded to a width) takes plain ASCII text the short way
  (browser's rows format in 0.19 s instead of 0.24 to 0.5), and glyphs' unicode and blocks lists format bytes,
  not characters (11% faster).
- packages: an installed snap's `snap info` (it asks the store, 0.25 to 0.75 s) is kept under the cache per name
  and revision, shown from there at once and refreshed in the background once older than `FZX_PACKAGES_SNAP_TTL`
  (now an hour); the snap preview went from 0.45-0.8 s to 0.14 s.
- logs: files and container logs are colored by a builtin awk colorizer (`FZX_LOGS_COLORIZER=(builtin)`, the
  new default; colors in `FZX_COLORS[logs_*]`): timestamps, syslog host, program and pid, level words, quoted
  text, keys, IP addresses, URLs and paths, about 60 ms for 200 lines where ccze took 0.4 to 1.4 s (the preview
  went from 0.7 s to 0.12 s). `FZX_LOGS_COLORIZER=(ccze -A)` brings ccze back.

### Fixed

- logs: `FZX_LOGS_LINES`, `FZX_LOGS_STATUS_LINES` and `FZX_LOGS_PREVIEW_FOLLOW` from the environment are kept,
  and the preview and actions scripts run on their own read the config.

## [0.206.0] - 2026-12-30

### Added

- A `quick` module: one-off lists defined in config, `FZX_QUICK[NAME]` with `FZX_QUICK_SOURCE`, `_PREVIEW`, `_RUN`,
  `_ACCEPT`, `_DELIM`, `_HEADER_LINES` and `_NEEDS`, each a mode `quick:NAME` with its menu entry, f1, stats and
  --to/--loop. `{}` and `{N}` in the preview and run commands are filled in shell-quoted. Shipped: path (the
  $PATH directories and their command counts), mounts, disks and usb.

## [0.205.1] - 2026-12-30

### Changed

- fzx rows: a large list is several times faster (dirs: 230,000 rows in 2.6s, was 19.5s): its awk runs in the C
  locale, splits each row once and reads tab fields directly, and the rows go through a file instead of a shell
  variable.

### Fixed

- fzx rows dirs and repos:changed/unsynced/todos with nothing cached: the walk or scan runs detached
  (`fzx::detach`), so it is kept even when the rows timeout stops the first call; before, dirs failed every time
  and repos' modes were empty until fzx itself was opened.

## [0.205.0] - 2026-12-30

### Added

- `fzx doctor`: checks bash and fzf (needed), tmux, jq, curl, python3 and prettypath (optional), that the fzx on
  PATH is this one, and that the installed man page and zsh and bash completions match what this fzx prints now
  (a stale `_fzx` is otherwise silent). Exits 1 when something is broken.
- todos: a mode per TODO.md below the project, between `here` and `all`, named for its directory (in ~/.shell,
  `test-progress`): git ls-files in a repository; outside one, fd's or find's walk `FZX_TODOS_TREE_DEPTH` deep.
- A module's computed components.tsv gets the module's arguments (`FZX_ARGS_Q`, shell-quoted).

### Changed

- Module footer notes are marked like the notify flag's: "✓ " in the ok color, "✗ " in the failure color
  (git's new branch, colors' picker, fzftab, snapshots, --to/--loop), through `fzx::note_ok` and `fzx::note_fail`.
- README: install names the man page `just install` links and where the bash completion goes.
- todos: done moves a section whose items are now all ticked to `## Completed`, as `### <heading> (completed
  DATE)` after the blocks there (made at the end when missing); add, focused on a completed item, adds to the
  first open section instead.
- Without XDG_RUNTIME_DIR, a runtime directory under /tmp that is already there and yours costs no process: mkdir
  and chmod run only for a missing, foreign or linked one (each callback, the preview on every move, loads it).
- todos: the preview's section, status and item lines follow each other without blank lines.
- ps: term (ctrl-x) and kill signal only your own processes; others are no longer signalled through a cached
  sudo without asking: sudo-term and sudo-kill ask for the password.
- todos: the item in progress and the queued ones come right after the finished-but-not-pushed items in every
  sort, whatever their priority.
- f1 cycles the keys list, the key grid and then the regular preview again; f2 pressed again also turns the debug
  page off.

### Fixed

- The text the edit actions open in $EDITOR (the edit built-in, tmux's reference in nvim, shell's function
  definitions) and files' replace output no longer stay in /tmp when the popup is killed mid-edit: they come
  from fzx::mktemp, which gc sweeps once their process is gone.
- A split pane closed by hand is an abort (130) even when its shell records fzf's hangup status (129) first.
- music: with musicman, insert goes through it like add (which already plays the selection next, in MPD or
  Spotify) in place of inserting into MPD's idle queue during Spotify; its row is no longer offered there.
- github: rerun skips a run still in progress and says which key watches it, in place of gh's raw error.
- docker: run's default mount works in a directory with spaces or quotes (the options split as the shell would,
  nothing evaluated); prune in volumes mode removes named unused volumes too, as its question says.
- An empty `FZX_KEYS[help]`, or a comma key (alt-,) in it, no longer stops every screen from starting.
- A preview wrapped in fzfrc (`--preview-window=wrap` in FZF_DEFAULT_OPTS_FILE) keeps its wrap toggle right
  across resizes.
- The f1 page no longer lists click-header and click-footer as module keys.
- `fzx config --mode=MODULE` works, as its help and completion say.
- `fzx bench --report` no longer shows an older run's preview rc beside a run that made no preview attempt.
- Hints in previews, notes and errors name the keys as bound (a key moved in FZX_KEYS or a module's rows shows its
  new name): pass, todos, cron, sandbox, tasks, github, files, firewall, docker, kdeconnect and fzftab wrote theirs
  into the text.
- help: a mode's page (`fzx help git:log`) gives its keys that mode's part of a scoped description and leaves out
  the keys of other modes.
- help: a word that names no command of a command with commands (`fzx help debug nosuch`, `fzx debug nosuch
  --help`) is an error, exit 2; `fzx debug`, `fzx stats` and `fzx bench` print the spec's page on a bad word
  instead of usage lines of their own.
- Leaving a screen is the only thing that stops its background job: back at the root, a placement with nowhere to
  go and other actions that stay on the screen leave the tests watcher, capture and the menu's summaries running.
- Modes whose rows follow the query (files:grep, files:locate, git:grep, man:content) keep no session copy: coming
  back to one no longer shows the old query's hits under the new one, and reloads fzf cuts short no longer leave
  partial files on tmpfs.
- zsh completion: a command's operands complete again (`fzx debug tail <TAB>` its sessions, `fzx config -m <TAB>`
  the modules, `fzx rows files:<TAB>` the modes, without an `_arguments` error), and bare `fzx <TAB>` lists the
  module:mode targets beside the commands as intended.
- zsh: the `fzf` override is a picker: `vim $(fzf)` gets the chosen paths instead of fzx opening them first.
- bash completion: words with `:` or `=` complete (`fzx git:br<TAB>`, `fzx --to=<TAB>` its panes, not the commands).

## [0.204.0] - 2026-12-29

### Added

- audit: a module for the audit CLI (0.79 or newer), with a mode per list: tasks, findings of every scan, repos,
  scripts, bins, runtimes, orphaned configs, runs and fixes, as audit prints them. Previews are audit's own
  descriptions. ctrl-d marks a task done, alt-s in progress; alt-u updates repositories, binaries or runtimes and
  alt-x trashes orphaned configs through audit, which shows its plan and asks; ctrl-e opens the file; the reload
  key rescans. Menu entries when `audit` is on PATH.
- music: while Spotify plays, the queue mode lists Spotify's queue (the song playing, then the songs ahead,
  through musicman), chosen as i3_music.sh chooses the player (Soloist, the app, spotifyd; a stalled app
  counts as not playing). Enter skips ahead to the song, the header says whose queue it is, and remove and
  clear are left out. New settings `FZX_MUSIC_SPOTIFY_PLAYERS`, `FZX_MUSIC_SPOTIFY_QUEUE`, `FZX_MUSIC_SKIP_WAIT`,
  `FZX_MUSIC_STALL_WAIT`.
- firewall: deny on an application profile asks first, and warns when the profile covers the port of the ssh
  session it runs in.

### Changed

- Outside popups, where only the border's top line is drawn, the prompt starts a column in and previews keep a
  column off each side (FZX_BORDERLESS); the list runs to the edges.
- todos: of a Claude Code session's `[~]` items, the one it works on now is in progress (▶,
  `FZX_TODOS_ACTIVE_ICON`, `FZX_COLORS[todos_active]`) and the others queued (◐), from todo-claims' new active
  column.
- todos: completed items under `## Completed` show their `###` section's topic, not "Completed".
- fzftab: previews and notes name the keys as they are bound (new alt-N, save alt-s), set through
  `FZX_KEYS[fzftab.new]` and `FZX_KEYS[fzftab.edit2]`.
- tests: a lint run is rerun as a lint (`test-progress lint`), and the projects and failures modes keep each
  project's newest lint apart from its newest test run; flaky leaves lint runs out.

### Fixed

- The man page and the completions list modules in the same order wherever fzx is checked out and in every locale
  (`git` and `github` could swap, which made `just man` rewrite the page).
- preview: private keys (id_rsa, server.key, PuTTY keys, any name) are named, never drawn; a DER certificate
  without openssl shows as binary.
- files: undo keeps the backup of files it left alone (changed since, or not written).
- github: `ghfetch` takes `--dest` anywhere (and `--dest=DIR`); `--dest` with no directory is refused instead
  of hanging.
- ssh: fetching selected files no longer asks for a remote path afterwards.
- pass: the password and one-time codes are copied through tmux when there is no display.
- aws: inspect shows AWS's own error and returns its status, colors only valid JSON, and keeps showing the
  other ids when one fails.

## [0.203.0] - 2026-12-29

### Added

- todos: an item ticked but not pushed yet (ticked in the file, or in a commit its upstream does not have) is
  listed first, with the open items whatever the done toggle, as a green circle (`FZX_TODOS_UNPUSHED_ICON`,
  `FZX_COLORS[todos_unpushed]`); the preview says "finished, not pushed". Once pushed it is done, and the list
  follows a push or fetch by itself (it watches the upstream's ref). Dotbare-tracked files go by dotbare's
  upstream; a file with no upstream keeps its ticked items done. The upstream's copy is read once per push (cached).
- The copy message in the footer has a clipboard icon and "copied" in bold color, then what was copied.

### Changed

- Outside popups (inline, splits, floats) a full border (rounded, sharp, ...) is cut to its top line, which
  keeps the label: no side or bottom border. Popups, fit popups and tmux popups around fzx keep the whole border.

### Fixed

- In a tmux popup a binding opens around fzx (display-popup -E "fzx ..."), fzf filled the popup but for an empty
  last row (an fzfrc `--height=-1`); it now asks for the whole popup.
- todos: alt-y (Ctrl+Shift+Y) failed with "todos: unknown action: copy-line": a components.tsv description with
  a run of two spaces split into the flags column. The last column is now always the flags.

## [0.202.0] - 2026-12-29

### Changed

- todos stays open after enter by default (`--loop`), in a popup too (tmux alt-i, /todo-pop), with a `--paste`
  target and with no Claude Code pane in the window (enter then prints). New setting `FZX_OUTPUT_LOOP` (todos' config:
  1); the loop key or `FZX_OUTPUT_LOOP=0` closes the list after a send again. `--print` alone stays a one-shot pick.
- Without `--to` or `--paste`, todos finds the window's Claude Code pane even when `--loop` is given; a native
  install's binary (named by its version, e.g. `2.1.300`) counts as Claude Code.

## [0.201.1] - 2026-12-29

### Changed

- README and design.md: Ctrl+N reaches the toggles (alt-N) where the terminal sends it as alt-N, popups
  included; tmux bindings never reach a popup (Alacritty and tmux configs changed to match).

## [0.201.0] - 2026-12-29

### Added

- todos: each category has its own color in the list, icon or name: bug red, feature green, refactor blue, docs
  beige, test magenta, chore grey, perf orange, module teal, any other cyan as before.
  `FZX_COLORS[todos_category_<category>]` sets one, `FZX_COLORS[todos_category]` the rest.

## [0.200.0] - 2026-12-29

### Added

- todos: an icons toggle (alt-i, on at start) draws the category column as Nerd Font icons: bug, feature
  (sparkles), refactor (recycle), docs (open book), test (test tube), chore (broom), perf (speedometer), module
  (puzzle) and a tag for any other category. `FZX_TODOS_CATEGORY_ICONS[CATEGORY]` sets one (`[*]`: the rest);
  the names come back with the toggle off or `FZX_ICONS` other than nerd. Copied lines and the preview keep the
  names; while the icons show, a query matches the icon rather than the category's name.

## [0.199.3] - 2026-12-29

### Fixed

- todos: the category and section columns are as wide as their longest entry in the list (a section still cut
  at 28), not a fixed 8 and 28, so short section names no longer leave a wide gap before the titles.

## [0.199.2] - 2026-12-29

### Changed

- `just lint` prints the shellcheck run before it starts (files, batch size, cores) and a closing line when
  nothing was found, so its output says what ran: test-progress names the step, and a clean lint is no longer an empty log.

## [0.199.1] - 2026-12-12

### Fixed

- man's zsh page cache writes its temporary files where fzx's gc finds them.

## [0.199.0] - 2026-12-12

### Changed

- fzftab's settings come from fzf-tab's own zstyle spec (lib/zstyles.tsv, FZX_FZFTAB_SPEC or where fzf-tab is installed) instead of a copy in fzx: every editable zstyle (29 with the fork), a bool picked as yes or no, the fork's own tagged "fork"; with no spec, a note row says how to point at it.

## [0.198.0] - 2026-12-12

### Added

- fzx preview-item man:commands takes a bare page name (ls: the first section man finds it in), and man:zsh a bare zsh name (setopt, accept-line, autocd or AUTO_CD or noautocd as zsh reads option names, PATH for path), both looked up directly: under 300 ms where they took up to 850 ms, a miss about 130 ms.
- man's zsh mode lists zshmisc's reserved words and precommand modifiers (if, for, while, case, select, repeat, function, time, [[, noglob, exec, ...).
- fzftab's sources read an optional 5th column KIND of fzf-tab-sources.tsv: preview marks a source fzf-tab uses for previews only, and its preview draws no list.

### Fixed

- man's tldr mode no longer lists tealdeer's advice (its config lines and docs URL) as pages when tealdeer has no page cache; it says to run tldr --update.

## [0.197.0] - 2026-12-12

### Changed

- Keys: alt-x removes everywhere and ctrl-x stops or kills: recent's forget and history's delete move to alt-x; i3's and workspaces' kill and tests' stop move to ctrl-x.
- nvim: ctrl-x on an instance with nothing unsaved asks before quitting it, as it does when something is unsaved.
- Keys: rename is alt-R (pass, tmux), edit ctrl-e (applications), run and rerun alt-enter (kdeconnect, tests, github), new alt-N (files, todos, git's new branch), follow ctrl-l (logs, tests), save alt-s (colors, fzftab, displays, snippets), reset alt-X (workspaces, sandbox); displays' power moves to ctrl-alt-o and colors' SGR copy has no key.
- alt-n and alt-p mark the item and move down or up on every screen, and no module may take them. Their actions moved: new, add and generate to alt-N (snippets, firewall, torrents, pass, fzftab), next and previous to alt-. and alt-, (audio, music), bluetooth pair alt-i, kdeconnect ping alt-I, tmux paste alt-v, capture paste alt-V, displays primary alt-P, git patch alt-P, transcript pane alt-t, github narrow alt-H, glyphs names alt-m, colors sample alt-S, man nvim alt-V, shell help alt-h.
- docker's containers and aws' EC2 instances open on the running ones, and alt-a widens to every state (as docker ps -a); nvim's unsaved-only toggle moves to alt-u. alt-a widens a list in every module.
- The reload key (ctrl-r) scans again in tasks, claude, shell's completions and kdeconnect, as it does in repos; the hints that name it follow your key style.
- ctrl-o drills into an item and alt-Y copies its second form everywhere: youtube's formats move to ctrl-o (play to alt-enter), claude's git to ctrl-o, ps's open files to alt-d, transcript's text, torrents' magnet link and gpg's export to alt-Y.
- The actions menu shows keys in your key style (FZX_KEY_STYLE short or glyph); packages and systemd no longer list their action keys in the header (f1 and the actions menu do).

## [0.196.0] - 2026-12-12

### Changed

- An empty list says why instead of showing nothing: no containers, no paste buffers, no hosts, no stashes, nothing to commit, no crontab, no TODO.md, no test runs and others; the grep modes say what to type, then which pattern matched nothing (`fzx::note_row`, `fzx::or_note`).
- Previews share one layout: a bold title with a dim note, then labels padded to the widest and values wrapped to the preview's width (`fzx::pv_title`, `fzx::pv_kv`). i3 windows, network interfaces, routes and wifi (no longer raw `ip` and `nmcli` output) and glyphs follow it now; ssh, packages, aws, sessions and music use the shared labels. Colors: `pv_title`, `pv_label`.
- Lists line up and read alike: docker's volumes, networks and compose have header rows and sort by name; fzx's times and stats headers match every other list's; git's branches, stash and reflog show short ages (5m, 3h, 12d, 4mo) as other lists do; names with wide characters or emoji no longer push the columns after them out in browser, applications, pass and workspaces.
- Every screen allows marking several items (tab), whatever your fzf defaults say, so actions on "the selected" items act on all of them in bluetooth, applications, browser, ps, repos, systemd, logs, dirs and docker too; screens that pick one keep a single selection.
- tmux's rename, move, swap and link prompts and tasks' arguments prompt remember earlier answers (up and down), as docker's, firewall's and ssh's do; tmux's prompts read as the others ("rename %3 to:").

### Fixed

- A copy (ctrl-y, and every module's copy actions) is no longer lost when fzx closes: the clipboard tool now runs apart from fzx, so the popup or terminal closing does not take the copied text with it.
- fzx's times and stats screens no longer offer alt-x (delete), which asked and then did nothing there.

## [0.195.0] - 2026-12-12

### Fixed

- Emoji selectors, joiners and skin tones no longer push a row's border out in files grep and replace, tests' names, applications, bluetooth names, ps command lines and systemd descriptions; they go from the shown text, as in other modules.
- NO_COLOR is honoured by every module: fzx takes the colors out of rows and previews itself, so modules that colored regardless (git, docker, youtube, claude, systemd, packages and others) are plain too, in fzx and in fzf-tab completions.

### Changed

- Dim text in every module and in the file previews takes `FZX_COLORS[dim]`, so one setting changes it everywhere (packages' own `packages_dim` and `packages_key` now default to it).

## [0.194.0] - 2026-12-12

### Fixed

- Lists and previews that fzf stops part way (moving on, closing) no longer leave temporary files beside their caches: every cache writer takes its temporary file from fzx's own directory, which `fzx gc` clears once the process is gone.
- logs: the preview follows the log only under fzf; `fzx preview-item` from a script, and `fzx bench`, get a snapshot instead of a preview that never ends.
- `fzx bench`: a preview's time is the preview's alone; it no longer includes listing the module's rows a second time to find the item (logs' preview read 1.7 s, of which 1.1 s was the list).

### Added

- github: notifications about an issue or a pull request take its actions: alt-k checkout, alt-m comment, alt-x close and alt-X reopen. Those actions on anything else (a release, a run) now say so instead of doing nothing.

### Changed

- `fzx rows` exits 3, not 1, for a mode a completion cannot list (its rows are no words, or NUL-separated); 1 stays for an empty list. `fzx bench` lists those as "not a completion list" (n/a in the report) instead of counting them as failures.
- music: artists, albums and songs read the whole library from MPD once, then keep it until MPD's database is updated, so loads and the reloads after play, add and insert no longer list every song again.

## [0.193.1] - 2026-12-12

### Changed

- claude: the preview keeps each session transcript's title and last prompt until the file changes, instead of reading the five newest transcripts (tens of MB) on every move.
- history: the preview asks sqlite3 once for the run, the median, the recent runs and the directories, instead of once each.
- shell: the builtins preview keeps the rendered zshbuiltins page per width; a parameter's preview looks up its own name instead of building the whole table, and runs zsh once fewer.
- capture, tmux: alt-p says in the footer that it pasted (or why it could not), since the pane it pastes into is hidden behind the list.
- music: an album's preview asks MPD for its songs once fewer, a song's preview works out its musicman cache path once, and a cover not found is looked for again after a day instead of never.

### Fixed

- history: with FZX_HISTORY_MULTILINE=0 rows reach the list as they are formatted (first rows in about 0.15s) instead of all at once at the end.
- A check whose command's output was piped into `grep -q` (wifi present, a saved network, kdeconnect plugins, displayd running, help names, and others) could fail on a match when grep exited first; they read the output whole now.

## [0.193.0] - 2026-12-12

### Fixed

- tmux: shell completion from the commands and options lists inserts the command or option name; key bindings, whole bind-key lines, offer no word.
- docker: a list the daemon cannot give (not running, no access) or that has nothing in it shows a dim message row instead of an empty list; long container and image names are cut with an ellipsis so the columns stay aligned.
- claude: the preview counts and lists TODO items being worked on (- [~]) as open, as repos and workspaces do.
- tasks: the all and projects modes say "no repository has tasks (alt-s scans again)" when the scan finds none, instead of all pointing at ctrl-t and projects showing nothing.
- history: the menu's directory count matches the list (subdirectories, a symlinked path and this host only), and the host count uses the list's condition too.
- dirs: a bookmark name longer than 7 characters widens the name column for every row (up to 24, then cut with an ellipsis) instead of pushing its own path far right.
- glyphs: --to and --loop work: enter on a glyph sends it to the pane (and stays open with --loop); in the blocks mode enter still opens the block.
- actions: the preview of an action whose description depends on the mode shows the current mode's text, as the list does, not every mode's.
- menu: the preview reads toggles by the entry's mode as it does actions (a toggle of other modes left out), and the sort and search scope headings show the keys FZX_KEYS binds (ctrl-_ included) instead of fixed ones.
- snippets: rows count a text's lines without a process per row, say "+1 line", and leave trailing blank lines out of the count.
- gpg: user ids gpg escapes (`\x3a` for a colon, accented letters as `\xNN` bytes) are shown decoded; rows no longer start a subshell each.
- audio: stream titles and player tracks with emoji or a tab no longer misalign or split rows; previews clean them the same way.
- glyphs: in a preview narrower than 54 columns the neighbour grid shows 8 code points to a row instead of being cut off.

### Changed

- systemd: the unit-file list is kept between loads until a unit directory, an enable link or a service file changes; a load (and fzf-tab's Tab) takes about 0.25s instead of 1-4s.
- git: piped `git status` output is read without two processes per line (realpath and dirname); a thousand-line status opens at once.
- git: the clean preview of a directory walks it once and stops past 10000 files (shown as "10000+"), so moving over node_modules no longer stalls.
- workspaces: the preview takes the type, root and state from the row instead of running `workspace type` on every move (about 0.25s each); piped rows still ask.
- torrents: Transmission's session id is kept between calls, so each list load and preview is one request instead of two.
- applications: the preview reads the desktop file once and looks the icon up only when it draws it (about 50ms a move instead of 0.4s); with no icon drawn the icon row shows the Icon= name alone.

### Added

- browser: history rows show a VISITS column (the visit count), which the visits sort marks, descending.

## [0.192.0] - 2026-12-12

### Fixed

- todos: a title without a bold lead no longer repeats its category tag ([bug]), which the row shows in its own column.
- ssh: the preview's last commands are the ones naming the host as a word (host, user@host, host:path), not any containing its name; ctrl-e opens the Included file that defines the host, through fzx's editor choice; the menu reads the shell history only when the config and known_hosts name no host.
- displays: the displayd line at the top is redrawn by every reload, so it shows the profile an action just applied.
- network: connections sorted by remote go by address (10.0.0.9 before 10.0.0.10, IPv4 before IPv6), not as text.

### Added

- todos: launched in tmux with no --to, --loop, --print or --paste, enter sends the picks to the window's Claude Code pane and the list stays open; in a popup (fzx's, or tmux display-popup) it sends and closes. With several Claude panes, the one in the same git project; FZX_OUTPUT_CLAUDE=0 in the todos config turns it off.

### Changed

- firewall: previews read the ufw status the list's load kept, instead of running sudo and ufw on every move; each reload starts afresh.

## [0.191.0] - 2026-12-12

### Fixed

- Piped input is no longer left in the runtime directory when fzx stops before its session starts (an unknown module, --submit without --to); fzx gc removes spools whose fzx died.
- actions: its preview run on its own says it needs an fzx screen instead of failing on a missing function; a test runs every module's preview and actions on their own.
- fzx: history rows color a module's icon right when its color is written in single quotes (tmux's was), or with no quotes or a comment after it.
- git: a staged rename's status preview diffs against the path it came from, not as a whole new file.
- Snapshots: an escape, print, actions or menu key set as a comma list (esc,ctrl-g) copies the screen on each of its keys.
- fzx: history rows cut a long item by characters, never mid-character, and pad names and directories by characters, so wide text keeps the columns; no fork per row.
- sandbox: enter applies every marked option or action in turn, asking for each one's value; tasks: run, args and edit act on every marked task in turn (a failed run stops the rest, and one key press ends it).

### Added

- git: menu entries for the diff and blame modes, with the changed and tracked file counts.

### Changed

- github: the searches left in the search and error previews are asked once in FZX_GITHUB_LIMITS_TTL (20s), not on every move; packages: an installed snap's preview is kept FZX_PACKAGES_SNAP_TTL (60s) in the session.
- Launch: key lists split without a character walk, the bound-twice check is one match, and header cells need no forks (about 3% off a launch).

## [0.190.0] - 2026-12-12

### Fixed

- fzftab: a seen name made into a pattern has its glob characters escaped, so "a (b)" or "files [git]" colors that group.
- fzftab: the sources preview describes a mode from the module's resolved table, so executable tables (dirs, capture) and your own modules are found.
- fzftab: the preview no longer writes the working copy (it read and rewrote it several times per focus, racing a reload); temporary files are named per process.
- fzftab: alt-x and alt-E no longer flash the terminal.
- colors: alt-s and alt-e on preset rows say there is nothing to copy instead of reporting a copy; they are offered only in the modes whose rows have SGR.
- aws, fonts: the console, login and folder actions show their failures in the footer; fonts says when there is no font file to open the folder of.
- github: the mine and starred headers name the order the sort gives (most stars first, by name).

### Changed

- cron: alt-enter (run) asks first, naming the entries.
- cron: the list and the preview read every next run with one `date` (a preview's runs: 124 ms to 45 ms).
- colors: the theme and presets previews no longer name keys, which went stale when rebound; f1 lists them.
- aws: ec2 instances and RDS databases sort by name within each state.
- github: alt-k on an issue asks before gh makes its branch on GitHub.

## [0.189.0] - 2026-12-12

### Added

- `fzx COMMAND --help` (also `-h` and `fzx help COMMAND`) for every command and the ones under it (`fzx debug tail --help`), in the help-format v1 layout: Usage, Description, Commands, Arguments, Switches, Examples.
- `fzx MODULE --help` (or `fzx help MODULE[:MODE]`): a module's modes, keys and settings; for a mode, its own summary first.
- `fzx help left|right|up|down`: the directions `--to` and `--split` take, with zsh completion showing each one's summary.
- `fzx completion bash`.
- The README's usage block is `fzx --help`, written by `just readme`.

### Changed

- `fzx --help` follows help-format v1. It wraps to `FZF_PREVIEW_COLUMNS`, then `COLUMNS`, at most 100 columns, and is colored on a terminal or with `CLICOLOR_FORCE=1`.
- The help, the man page, the README block and both completions come from one spec (`lib/help.sh`). The man page gains each command's switches and the examples. The zsh completion's descriptions are each command's help summary.

### Fixed

- The help and completion now list `fzx gc --quiet`, `fzx jump --files` and `fzx builtin go`.

## [0.188.0] - 2026-12-12

### Added

- fzftab: `fzftab:colors` edits fzf-tab's global color roles (descriptions, their separator, help previews' parts) and `fzftab:settings` its settings, each with its allowed values and fzf-tab's default; enter picks a color or opens a setting's values list, alt-x returns a row to fzf-tab's default, and alt-k saves as before.
- fzftab: patterns and cycle colors take a second color for the words after the first of a multi-word group name (alt-e sets it, alt-E clears it); the list and the preview show both.

### Changed

- fzftab: the colors file's rows of every kind are kept in their order on save, unknown kinds as written; values with edge spaces are written quoted.

## [0.187.1] - 2026-12-12

### Fixed

- tests: the counts column is padded to the widest and durations are right-aligned, so durations and ages line up.
- github: the hub's counts start in one column (files and issues were one short).
- applications: the menu's summary counts the entries the list shows, not every desktop file.
- ps: an exported COLUMNS no longer cuts the command column (`ps -ww`).
- history: the session mode on a host with no history shows an empty list instead of an SQL error.
- music: without musicman, add and insert are offered only in the library modes, not in the queue, where they
  failed.
- recent: remove (ctrl-x) is offered only in the modes whose tool can forget an entry (not nvim), and reports
  what happened.
- aws: an instance's console output (ctrl-l in ec2) that fails reports the failure; it always succeeded.
- music: removing songs from the queue reports success or failure, as play, add and insert do.
- fonts and browser: the module comment names alt-Y for copying font files; the Firefox setting describes the
  `--profile DIR` it passes.
- packages, glyphs and transcript: their temp files come from fzx::mktemp, so a cache build, download or reload
  that fzf kills part way leaves nothing gc does not remove; transcript view and text no longer use a predictable
  name in /tmp, nor leave their file when no session is resolved.

## [0.187.0] - 2026-12-12

### Fixed

- keybindings: the keymap column is as wide as the widest keymap (histdb-isearch, menuselect), so the key and widget
  columns line up, and the preview no longer cuts those keys short.
- menu: a summary cut off by leaving the menu no longer leaves a temp file in the summary cache; gc removes it.
- audio: `--move` without a stream index is an error; the launch used to loop forever.
- repos and claude: a repository whose `git status` runs longer than the preview shows its first lines, instead of
  "(status took too long)" (the cut killed git, which read as a failure).
- Tests: the browser actions test's stubs write each call in one go; under load, two launched side by side could
  interleave their lines.

### Changed

- kdeconnect: the device list asks the daemon for the devices it knows, instead of `kdeconnect-cli -l`, which
  waits 2s on the network every time (loads, `fzx rows kdeconnect`, fzf-tab previews). alt-c still looks again.
- colors: colors:fzx, the first colors:theme load and the menu's summary read fzx's color table from the cache dir
  while no config layer has changed, instead of sourcing every module's config each time (1s idle, many under load).
- transcript: on long sessions, reloads while Claude works are paced (at least `FZX_TRANSCRIPT_WATCH_GAP`, 2s,
  apart, and twice as long as a load takes, with one more after the last write); an entry's preview is kept while the transcript keeps its size;
  the sessions preview reads a transcript's last 4 MB (`FZX_TRANSCRIPT_TAIL_BYTES`). On a 128 MB transcript the
  sessions preview went from 1.6s to 0.25s, and a cached entry from 1.4s to under 0.1s.

## [0.186.2] - 2026-12-12

### Fixed

- Tests: the capture glyphs test takes every expectation from the pane's own text, which differs between tmux
  versions (0.186.1 still assumed what CI's tmux 3.4 keeps of an emoji).

## [0.186.1] - 2026-12-12

### Fixed

- Tests: the capture glyphs test compares the copied value with the pane's own text, which older tmux (CI's 3.4)
  keeps without the emoji selector.

## [0.186.0] - 2026-12-12

### Changed

- shell: a completions list past FZX_SHELL_COMPLETIONS_TTL is shown at once and asked for again in the background
  (zsh-complete takes minutes), once at a time; the list reloads when it is done. alt-R (rescan) does the same
  instead of holding the terminal.

### Fixed

- keybindings: widgets zsh-syntax-highlighting (or fast-) wrapped show zle's description, not the wrapper
  function; a wrapped user widget says so. The rows are kept until the dump changes, and zle's docs no longer
  run man on each read: the preview is about twice as fast.

## [0.185.1] - 2026-12-12

### Fixed

- bluetooth: the menu kept its entry and summary only while busctl could write the objects as JSON; a device with
  ManufacturerData (found by a scan) dropped the module from the menu.
- displays: the preview reads xrandr once, without probing the monitors (`--current`), as does the menu's summary;
  the list still probes on each load.

## [0.185.0] - 2026-12-12

### Changed

- docker: ctrl-x on a compose project runs `compose stop`, as ctrl-x stops a container elsewhere; `compose down`
  moved to alt-x (remove), which asks first.
- tmux: move, swap and link take targets as the screen shows them (`main`, `main:2`, `main:2.1`), ids still;
  a session's name must match whole.
- transcript: ctrl-y copies the entries' text (sessions: the session ids), not their places in the transcript.

### Fixed

- kdeconnect: an SMS, shared text and typed keys go to kdeconnectd over D-Bus, their text on python's stdin; they
  were on kdeconnect-cli's command line, readable by any user in /proc.
- capture: emoji selectors and joiners no longer shift the list and the preview (fzx::glyphs_plain); the value
  copied or pasted is still the pane's.
- tmux: a list row with bytes that are not UTF-8 (a buffer's name or sample) no longer ends the list.

## [0.184.1] - 2026-12-12

### Fixed

- Piped lines kept their tabs out of a picker: `cut -f1,3 x.tsv | fzx` printed them with four spaces for each tab.
  Rows carry the line as it came beside the line as shown.
- files: grep read the user's ripgreprc, whose `--column`, `--heading` or `-o` broke the rows (`--no-config`).
- git, with --dotfiles: ctrl-o on a branch, tag or commit and alt-H opened a screen that failed ("not inside a git
  work tree"); they keep the dotbare repository.
- tests: flaky and failures keep each finished run's outcomes (flaky: 12 s cold, 2.5 s after), start no watcher,
  and the watcher waits for a reload to finish before the next interval instead of stacking them.

## [0.184.0] - 2026-12-12

### Added

- `fzx rows` stops a source after `FZX_ROWS_TIMEOUT` seconds (5) with everything it started, and gives no rows then.
- `fzx rows` serves a module whose lists persist (browser, files, man: `FZX_PERSIST=cache:TTL`) from the entry a
  session kept, and keeps one itself.
- `FZX_WORD_NTH=none` (or per mode): a list with no word a shell takes; `fzx rows` refuses it. `FZX_ROWS_KIND_NTH`
  names the field whose `error` marks a row that is no completion.

### Fixed

- `fzx rows dirs` walked all of ~ and never finished: it serves the kept list and walks again behind it.
- Shell completions no longer offer message rows (tasks' "no tasks here"), github's error rows ("HTTP 401: Bad
  credentials"), todo lines, cron commands, sandbox options, fzf-tab's own sources, pane text or tmux's command
  lines; network interfaces complete to their names, not an address; the menu completes module names, not
  "audio#1".

## [0.183.0] - 2026-12-12

### Added

- `fzx::pause [rc]` (lib/core.sh): one way for an action to wait for a key on the terminal ("(press a key)", or
  "failed (exit N), press a key" for a failure; nothing off a terminal). It replaces the modules' own copies (aws,
  bluetooth, claude, cron, docker, files, firewall, git, github, glyphs, kdeconnect, music, network, nvim,
  packages, repos, shell, ssh, tasks, youtube).

### Fixed

- A foreground action that failed (systemctl start, docker start, a workspaces reset, music's rate) flashed past:
  fzx now waits for a key before fzf draws over its output, unless the action paused itself.
- A list whose source failed was empty with "[Command failed: .../bin/fzx _cb load]" and no reason: the footer
  says "✗ MODE: " and the first line the source wrote to stderr (else its exit status). claude without
  claude-projects and logs:docker without docker or its daemon now fail, with the reason, instead of listing nothing.
- actions.sh and preview.sh run on their own load lib/core.sh (claude's actions failed at once, others on the
  first core function).

## [0.182.3] - 2026-12-11

### Fixed

- pass: the first entry was taken for the header row and could not be picked (a store of one entry listed nothing,
  so fzf-tab's `pass` completion got nothing): the source prints the NAME/AGE header row.
- packages: `fzx rows`, previews, bench and standalone runs lost each mode's first package and column titles (two
  functions shared the name `packages::header`); snap-available and flatpak-available no longer print a printf error.
- man: the preview styles a page as it arrives instead of after the whole page, and walks plain text in one step:
  bash(1) 774 to 200 ms, zshall(1) 2.9 to 0.8 s of styling (the output is unchanged).

### Added

- Tests: every module mode listed offline is checked for its header row when the view has one, and a module's
  scripts must not define a function twice.

## [0.182.2] - 2026-12-11

### Fixed

- Tests that failed on a loaded machine: the preview-stats test assumed previews are never recorded (they are
  sampled since 0.180.0, and a slow one always counts), and the bench test previewed ps's busiest rows, which are
  short-lived under a loaded suite (it times colors now). `FZX_STATS_PREVIEW_SAMPLE=0` records no sample.
- CI: test/rows.bats ran the installed `fzx` from PATH instead of the repository's, so it failed wherever fzx is
  not installed; the bench targets test no longer assumes the aws CLI.

## [0.182.1] - 2026-12-11

### Changed
- fzftab: the sources mode's preview shows the first rows `fzx rows` prints for the line's module,
  what fzf-tab shows for that group (cut off after 2 seconds, as fzf-tab cuts it off), in place of
  the note that fzx lacked `fzx rows`.

## [0.182.0] - 2026-12-11

### Added

- `fzx bench [--runs N] [--report] [MODULE[:MODE]...]` (`just bench`): times modules apart from real use, into
  `bench.tsv`: each target's rows listed cold (`fzx rows`, a new process each run) and the preview of one of its
  first rows (`fzx preview-item`). With no target, every menu entry that applies in the directory, less
  `FZX_BENCH_NAMED_ONLY` (the network, passwords, side effects, fzx's own screens). `--report` shows each target's
  latest run, and fzx:times's preview shows the module's. `fzx gc` keeps the latest `FZX_BENCH_KEEP` runs.

## [0.181.0] - 2026-12-11

### Added

- `fzx -m fzx:stats`: per module its runs, accepted and aborted, actions, navigation and last use; the preview shows
  how its runs ended, the modes shown, toggles turned on, sorts chosen, actions (and their failures), the screens
  it was reached from and went on to, its placements, and the hours its runs start. Enter opens the module.

## [0.180.0] - 2026-12-11

### Added

- `fzx -m fzx:times`: per module its icon, runs, last use, slow source loads and source p50/p95, most runs first;
  the preview sets every figure beside the module's rank and the median of the modules, explains the fields, and
  gives advice where the figures call for it (slow loads with no cache or a cold one, a p95 far above the p50,
  failures, slow previews, slow first rows, large lists, runs mostly aborted). Enter opens the module.
- More stats: previews (every one of `FZX_STATS_PREVIEW_SLOW_MS`=300 or more, and one in
  `FZX_STATS_PREVIEW_SAMPLE`=5 of the rest), the time from a screen's start to its first rows (`ready`), and the
  placement a run opened in.

## [0.179.0] - 2026-12-11

### Added

- History: when a session tree ends, the last screen of it that was not a menu is saved with its module, mode,
  arguments, directory, toggles, sort, query, layout, placement, the item under the cursor and the selection
  (`$XDG_STATE_HOME/fzx/snapshots/`, the newest `FZX_SNAPSHOT_MAX`=200; `FZX_SNAPSHOTS=0` saves none). Leaving a
  list through the actions menu records the list.
- `fzx -m fzx:history`, the new fzx module: the entries newest first; enter opens one again with its cursor and
  selection put back, alt-x deletes entries.
- `fzx --resume` with no session opens the newest history entry; `fzx --resume NAME` opens a named one.

### Changed

- The library's `fzx::preview` and `fzx::debug` are now `fzx::preview_path` and `fzx::debug_main`: names a module
  hooks into stay free for the fzx module.

## [0.178.0] - 2026-12-11

### Added

- git, from forgit: in branches, alt-N makes a branch named by the query at HEAD and switches to it (also when
  nothing matches), and alt-H opens the commits the branch has that HEAD lacks (`HEAD..BRANCH`), to cherry-pick
  from; in status, alt-D restores the selected files as HEAD has them, staged and unstaged changes undone, after
  a question naming them (no `FZX_GIT_DESTRUCTIVE` needed; untracked files are left alone).

## [0.177.1] - 2026-12-11

### Fixed

- The menu tests no longer drop entries on a loaded machine: their listings allow every module's applicable check
  10 seconds instead of 2.

## [0.177.0] - 2026-12-11

### Added

- git: the blame mode, forgit's blame: every tracked file (`--rev`: as of a commit), its blame in the preview with
  the lines colored by age; ctrl-e edits the selected files.

## [0.176.0] - 2026-12-11

### Added

- git: the diff mode, forgit's diff: the files `git diff` changes, as a commit's files are listed. With no `--rev`
  the unstaged changes, `--rev A` the work tree against A, `--rev A..B` or `A...B` two revisions; renames show
  where they came from. The preview is the file's diff (alt-v: its blame), ctrl-e edits the selected files.

## [0.175.0] - 2026-12-11

### Added

- git: the log draws `git log --graph`'s branch tree, as forgit's log does; alt-T switches between it and the
  flat list (the `tree` toggle, on by default). Lines that are only graph have no commit: their preview is empty
  and the actions pass them by.
- git: gitmoji's `:name:` notation in log, reflog, stash, branch and tag subjects is drawn as emoji when
  `emojify` is installed; `FZX_GIT_EMOJI=0` keeps the text.

## [0.174.0] - 2026-12-11

### Added

- `fzx rows MODULE[:MODE]` prints a module's rows for a shell completion list (fzf-tab): `WORD<TAB>ROW`, the
  column titles first as `<TAB>TITLES`. WORD is what the completion inserts (a pid, a unit, a container, image
  or tmux session name, a branch, a host, a package); ROW is the row as fzx draws it, colors kept. No fzf or
  terminal is needed, and FZX_SORT, FZX_TOGGLES and NO_COLOR apply.
- `fzx preview-item MODULE[:MODE] WORD` prints the module's preview of that item.
- `FZX_WORD_NTH` / `FZX_WORD_NTHS[mode]`: the field a completion inserts, where it is not the one enter prints
  (docker containers, images and networks: the name; tmux sessions, windows and panes: the name).

## [0.173.0] - 2026-12-11

### Added

- More piped output is recognised: `git status -s` (status, paths absolute), `git branch` (branches), the long
  `git log` (every line belongs to its commit), `systemctl list-units` (systemd, the user or system manager by
  the unit), `docker compose ps` (containers) and `docker compose ls` (compose), `user@host` lists (ssh hosts),
  and `journalctl` lines (logs, the preview following `journalctl -t` of the line's program).
- The f2 debug preview is colored: section headings, row names, and values by kind (numbers, paths, a live or
  dead owner, errors), from `FZX_COLORS[debug_*]`; NO_COLOR gives the same layout plain.

### Fixed

- Leaving the menu sometimes left its summary refresh running (with a large environment, under load): the check
  that the job is the session's failed on a pipe's SIGPIPE.
- Piped `docker ps` and `docker images` rows copy the container's name and the image's REPOSITORY:TAG, as the
  module's own rows do.

## [0.172.1] - 2026-12-11

### Changed

- fzftab previews draw real lists from fzf-tab's group log: the header of each list a group was met
  in (its real neighbours, in the group order and the colors fzf-tab gives them, the group bracketed
  and bold in the color being edited); a pattern shows the lists of the names it colors, a cycle
  color the lists whose group at its place takes it. A seen group shows when it was first met.

### Fixed

- The fzftab seen preview's enter hint read "its gname".

## [0.172.0] - 2026-12-11

### Added

- fzftab module: edit fzf-tab's group colors (the patterns and the cycle in ~/.shell's
  fzf-tab-colors.tsv) in a working copy, with a sample of each group's header and rows in the
  preview, then save; list every group name fzf-tab has met (its group-log) with the commands it
  came from and the color it gets, `*` on names something else depends on (previews, group order,
  sources), and the command patterns fzx modules will format.

### Changed

- colors:pick names fzf's color syntax in its header only for fzf colors; other callers get SGR.

## [0.171.0] - 2026-12-11

### Changed

- The man preview draws the page from man's own markup instead of bat's guess: commands, options and arguments
  are told apart (options cyan, arguments italic), section headings are ruled, subsections and `name(N)`
  references colored, the header and footer dimmed. The zsh entries and content mode's match view are drawn the
  same way. Colors: `FZX_COLORS[man_body]`, `man_bold`, `man_option`, `man_arg`, `man_heading`, `man_rule` (""
  for no rule), `man_sub`, `man_header`, `man_ref`, `man_match`.

## [0.170.1] - 2026-12-11

### Fixed

- A fit popup sizes itself from its first 100 rows (`FZX_POPUP_FIT_SAMPLE`), or from what has come when the rows
  pause for half a second (`FZX_POPUP_FIT_WAIT_MS`), instead of waiting for the whole list: a stream (`tail -f`) or a
  slow command now fits too.
- Piped lines show as they come: ps, git, docker and files no longer hold them until the input ends.
- Piped numbers (`seq`) are no longer taken for pids: ps recognises a pid only with its process's name on the line
  (`pgrep -a`, `ps`).

## [0.170.0] - 2026-12-11

### Added

- Piping: `cmd | fzx` shows the lines in the module that recognises them, as they came, with its preview and
  actions: `ps aux`/`pgrep -a` in ps, `git log --oneline` in git, `docker ps`/`docker images` in docker, paths and
  `rg -n` hits in files (ctrl-e opens a hit at its line); anything else in the new stdin module. `cmd | fzx | ...`
  prints the picked lines; in tmux the lines open in a popup sized to them (`FZX_STDIN_PLACEMENT`). A module given
  with `-m` takes the lines too; `FZX_STDIN_OFF=1` leaves stdin alone. Modules recognise their lines with a
  `<module>::detect` hook and map them with `<module>::stdin_rows`.

## [0.169.0] - 2026-12-11

### Added

- The f1 page says how long ago its version came out, next to it (`fzx 0.169.0 (5 minutes ago)`): from the version's
  tag, else its CHANGELOG section's date; colored by `FZX_COLORS[help_age]`.

## [0.168.0] - 2026-12-11

### Added

- A popup sized to its rows: the `fit` placement (`--fit`, and in ctrl-^'s cycle between popup and float) is as tall
  as the list and as wide as its widest row, plus fzf's chrome and the preview's share, and never smaller than
  `FZX_POPUP_MIN` (60 columns, 12 rows) nor larger than the window. The first launch of a screen opens at the
  plain popup's size and fits once its rows have loaded; the size is remembered for the next launch.
- The menu and the actions menu fit their plain popups to their rows (`FZX_POPUP_FIT=1`).

## [0.167.0] - 2026-12-11

### Added
- The `torrents` module: Transmission's torrents over its web API (`fzx -m torrents`, modes active and done). Enter pauses
  or resumes, alt-n adds a magnet link, URL or .torrent file, alt-x removes; the preview shows the files, trackers and
  speeds. Needs remote access turned on in Transmission.

## [0.166.0] - 2026-12-11

### Added
- The `nvim` module: the buffers of every running nvim (`fzx -m nvim`), the nvims themselves (`nvim:instances`) and
  nvim's recent files (`nvim:oldfiles`). Enter goes to the buffer in the pane its nvim is in; alt-s saves, ctrl-x closes
  or quits, asking when something is unsaved. Unsaved buffers are marked and previewed as nvim has them.

## [0.165.1] - 2026-12-11

### Fixed
- Files open in the nvim already running whatever its socket is called (`nvim --listen`): one under another name than
  `nvim.PID.N` was not found, and a second editor started.

## [0.165.0] - 2026-12-11

### Added
- capture: a `fingers` mode (in the alt-o menu: "tmux-fingers matches in this pane") lists everything tmux-fingers would
  hint in the pane and its whole scrollback, each with how many lines up it is and its pattern. It opens in a split, and
  moving in the list scrolls the pane to the match and selects it; enter stays there, escape goes back. Needs
  tmux-fingers 2.11.0.

### Fixed
- capture: from the alt-o popup in tmux 3.9, it reads the pane the popup was opened from, not the popup itself.

## [0.164.0] - 2026-12-11

### Changed
- todos: the border title names the project (`todos:fzx`, the directory its TODO.md is in) instead of `todos:here`.

## [0.163.0] - 2026-12-11

### Changed
- Previews draw a long file's first 300 lines (`FZX_PREVIEW_NVCAT_MAX_LINES`) with nvcat, and a dim last line counts
  the rest; such files went to bat. Files whose lines wrap into over 1000 rows are drawn too. `0` leaves all files to bat.
- With nvcat 0.37.0, previews draw most programming languages, YAML, HTML, Dockerfiles, diffs and more with nvcat.

## [0.162.0] - 2026-12-11

### Added
- workspaces: enter and alt-enter open every marked workspace and show the first (needs tmux config 0.64.0).
- workspaces: two toggles, off at the start, list directories that are not workspaces yet, to open as new ones:
  `claude` (alt-1; those with Claude Code sessions) and `repos` (alt-2; git repositories).

## [0.161.0] - 2026-12-10

### Added
- music: with musicman, `alt-R` adds songs like the selection (or a smart playlist's) to the Spotify playlist of
  recommendations (musicman 1.129 or later), and `alt-W` picks albums by the artist that the library lacks, to
  download.

## [0.160.0] - 2026-12-10

### Added
- tests: a `flaky` mode lists the tests that passed in some of a project's latest runs (`FZX_TESTS_FLAKY_RUNS`, 20)
  and failed in others, with the counts and the machine's load.

### Changed
- `fzx stats` shows the median and the 95th percentile instead of the mean and the maximum, and how many loads were
  slow (`FZX_STATS_SLOW_MS`, 1000).
- dirs: the list from last time shows at once, and is replaced when the walk behind it finds another.
- music: a song's own tags show before musicman answers, and its answer is kept when you move on.
- ssh: a host on another port is listed as one (`ssh://host:port` when printed) and reached there.
- youtube: downloaded files have the video's id in their names, so two videos with one title are both kept.
- An action that is not for the current mode says so instead of running.
- A launch takes a third fewer processes.

### Fixed
- menu: a summary or check that takes too long is ended with everything it started.
- firewall: an expired sudo asks for the password instead of reporting the rules as changed.
- git: unstage works before the first commit, ignore takes a name with `[`, `*` or `?` as it is, and a branch named
  as a tag can be switched to.
- network: an IPv6 service opens at the right address.
- todos: an item left behind by a Claude session is shown as such when its title has a backslash.
- repos and workspaces count the items being worked on as open.
- `$EDITOR` with arguments works everywhere; so does `$VISUAL`.
- preview: broken JSON is drawn once.

## [0.159.0] - 2026-12-10

### Added
- todos: alt-N adds an item to the focused one's section; it asks for the title, priority and category.
- `fzx keys --conflicts` lists the keys of fzx and its modules that tmux, i3 or the terminal take first.

### Changed
- `--to`/`--loop`: the keys that pick the target pane and turn the loop on or off are now alt-G and alt-A; tmux setups
  take alt-K and alt-J to resize panes. `FZX_KEYS[output_target]` and `FZX_KEYS[output_loop]` set others.
- ssh: a fetch asks before it replaces a local file, and refuses two files of one name.
- music: play and remove in the queue check that the song is still where the list shows it, and say so when not.
- capture: ctrl-r reads the pane again, unless fzf runs in that pane.
- A callback's error output goes into the log up to `FZX_LOG_STDERR_KB` (64).

### Fixed
- files: replace from the actions menu changes the selected matches only, not every one; UTF-16 files are left alone
  and a UTF-8 byte order mark stays; a directory and a file in it can be renamed together.
- Actions get a row's leading and trailing blanks: a file named `notes ` is no longer taken for `notes`, capture keeps
  indentation, and cron entries that end in a blank can be run and disabled.
- github: marking notifications read no longer freezes fzx when gh fails; a preview cannot show another issue after
  the list was fetched again elsewhere.
- go: a suspended nvim is passed over, and one that does not answer no longer hangs fzx.
- Private rows (kdeconnect's messages) stay out of the log in the actions menu and in copies too.
- todos: saving a big TODO.md reloads in a fraction of the time.
- ssh: ctrl-d at the directory question cancels instead of starting the copy.
- history: a command removed from histdb leaves the list.
- `--resume` runs in the session's own directory, and says when it is gone.
- gc leaves lock files alone; a source's output cut short (a full disk) is no longer cached.
- git: unstage and stash take both names of a renamed file; an untracked file's preview is highlighted and bounded, and
  a repository inside this one is listed.
- Previews and transforms read the mode in less time.

## [0.158.1] - 2026-12-10

### Fixed
- todos: the list no longer hangs loading (`+t*` beside a spinner that never stops, no key answering, a CPU core
  busy) after a reload that started its file watcher. The same trap is closed in every module that waits for
  background work.

## [0.158.0] - 2026-12-10

### Added
- capture: alt-s reads every pane of the window, then of the session; modes for quoted strings, commands typed at a
  prompt (`FZX_CAPTURE_PROMPT`), email addresses and git remotes; `FZX_CAPTURE_PATTERNS[name]=REGEX` adds modes of
  your own.
- man: a `content` mode searches the text of the pages as you type; alt-v previews the man page, the tldr page or the
  cheat sheet from cht.sh (`FZX_MAN_CHEAT_URL=""` leaves it out).
- `fzx debug attach`: `state` shows the search's progress (100: the matches belong to the query shown; fzf 0.74.4+).
- git: alt-t in status and clean adds GitHub's .gitignore templates to the repository's.

### Fixed
- Closing an fzx whose script was edited or updated while it was open no longer ends in a syntax error and exit
  status 2.
- menu: `modules/menu/actions.sh` runs on its own, like the other modules' scripts.

## [0.157.0] - 2026-12-10

### Added
- files: alt-M moves and alt-C copies the selected files or directories to one picked on a screen of its own; alt-R
  renames (one by its name, several as a list in $EDITOR); alt-N makes a file, or a directory for a name ending in /.
  Moves, copies and renames never overwrite anything.
- dirs: `parents` (every directory above this one, or `--dir`'s), `stack` (zsh's directory stack) and `named`
  (zsh's `hash -d` names) modes.
- ssh: ctrl-o lists the files on a host (`fzx -m ssh:files --host HOST [--dir DIR]`), with previews read from it;
  alt-F there fetches the selected files.

### Changed
- history: the preview's labels and their icons are in a color of their own (`FZX_COLORS[history_label]`), apart
  from the values.

## [0.156.0] - 2026-12-10

### Added
- music, smart playlists (musicman 1.117 or later): alt-N makes a new one step by step and alt-E changes one, with
  the songs it finds shown beside; alt-P brings the Spotify playlists of those kept there up to date.
- music, with musicman: alt-M picks MPD's shuffle or repeat mode (random albums, higher ratings sooner, played songs
  leaving the queue, back after this song), and alt-s can save the queue on Spotify as well as in MPD.

### Changed
- music: a smart playlist's row and preview show its order, its limit and whether it is kept on Spotify.

### Fixed
- music: playing or adding a smart playlist keeps to its order and limit. One with an order is no longer shuffled.
- music: alt-B (back) works in an empty list.

## [0.155.0] - 2026-12-09

### Added
- music: a `songs` mode, every song of the library; enter plays the one under the cursor.

### Changed
- music, with musicman 1.109 or later: enter on a song, alt-enter in the library modes and enter on a smart playlist
  play a temporary playlist, which pauses Spotify and goes back to what played when it ends (alt-B: at once).
  Alt-enter on a smart playlist plays it as the main list.
- music, with musicman: alt-a adds the songs after the one playing, in MPD or Spotify, rather than at the end
  of MPD's queue.

## [0.154.1] - 2026-12-09

### Fixed
- A float over a zoomed window leaves it zoomed, and its tmux pane is titled with the screen it opened on.
- git, github, youtube, music, logs, claude and todos: emoji with variation selectors, skin tones or joiners in a
  subject, title or name no longer push the row out of line.
- Previews and actions fzf stops midway leave no files behind in the session's directory.
- A launch no longer removes the session of another fzx that is just starting.

## [0.154.0] - 2026-12-09

### Added
- `fzx git` (or `fzx git:branches`) runs the module; a word that names no module, or an option fzx does not have, is an
  error that names the nearest module instead of opening the menu.
- A toggle, a sort and the reload key keep the marked items marked.
- A click on the footer's modes, toggles, sort or scope changes them.
- docs/settings.md: every setting with its default.

### Changed
- Switching to a mode with another header row (git's branches, docker's images) no longer restarts fzf.
- A launch is faster (ps: about a third), as are the todos preview (what it drew once is read back) and completing
  `fzx -m` (kept until a module changes).

### Fixed
- firewall: delete and insert, and cron: disable and run, refuse when the rule or line is another by now.
- docker: compose actions read the project's own files, not the ones of the directory you are in.
- Without XDG_RUNTIME_DIR, a runtime directory under /tmp that another user made is refused.
- kdeconnect: the text of a message is not logged at debug; switching to sms binds enter.
- The cursor stays on its row after a reload in git's reflog, among todos of one title and in tmux's panes.
- git: clean lists names with quotes and backslashes.
- The preview of a large compressed file is its text, not a hex dump.
- A preview that fits the list keeps the wrap you turned on, and fits at once when the window is resized.
- Temporary files of a source fzf killed (browser's copy of the history) are removed.
- tests: the timeline takes a third of the time.

## [0.153.4] - 2026-12-09

### Added
- repos: alt-t opens the repository's todos.

### Changed
- repos: alt-d opens the repository's files (as in claude); alt-O, which was bound twice, opens it as a tmux workspace.

### Fixed
- history takes a fraction of a second to load instead of 8 on a large one.
- A screen opened from another started with that one's toggles and sort (files from the menu hid dotfiles).
- git: the log and grep of a branch with the name of a file or directory.
- cron: next runs said "never" on a machine in UTC.
- systemd: timers and sockets with escaped names (`x\x2dy.timer`) can be acted on.
- pass: a store that is a link lists its entries. tasks: edit and preview under a path with spaces.
- todos: ticking an item in a linked TODO.md changes the file instead of replacing the link.
- snippets: naming one as another that exists asks before replacing it.
- tests: stop leaves a process alone that has the pid of a run that was killed.
- todos and transcript leave no inotifywait behind; aws' and docker's merged logs no follower.
- shell: the text of a `zsh -c` is not kept among the parameters, where it could hold a secret.
- colors: a preset whose author is only a link shows none.

## [0.153.3] - 2026-12-09

### Fixed
- The log could grow without limit while fzx stayed open (one reached 38 GB). It is now checked every
  `FZX_LOG_CHECK` (15) seconds while fzx runs and emptied past `FZX_LOG_MAX_KB`, its end kept as fzx.log.1.
- Actions that have the terminal show their errors there instead of only in the log; ps's strace shows its trace
  again, and what the traced process reads and writes no longer ends up in the log.
- git: stage, unstage, stash, drop and clean take file names as they are: dropping `[id].tsx` also discarded the
  changes of `i.tsx`, and removing a file named `*` in clean removed everything.
- git: pop, apply and drop act on the stash that was listed, wherever a newer one has moved it; drop names its subject.
- files and git grep: a match in a file with a colon in its name led to the wrong file.
- files: replace follows the flags its matches were found with (`-w`, `-F`, `-s`, ...).
- network: killing a connection without a visible process ended everything on its port, sshd included; it is refused.
- docker: removing an image's tag removed all its tags; pull takes the tag of the row.
- pass: alt-x on a field removed the whole entry; it is refused.

## [0.153.2] - 2026-12-09

### Fixed
- esc on a screen opened from another (or the root of a kept tree) did nothing while fzf waited to find the item
  under the cursor again after a reload; it goes back, as it does otherwise.
- The cursor could land on another row after a reload where two shared an id: an image's tags in docker, a song
  queued twice in music, a mode's refresh rates in displays.

## [0.153.1] - 2026-12-09

### Fixed
- The lint step in CI, whose older shellcheck flags a line 0.153.0 added, so its tests never ran.

## [0.153.0] - 2026-12-09

### Added
- The cursor stays on its item when the list loads again (a toggle, a sort, ctrl-r, an action that reloads,
  --loop's enter), in every module whose rows have an id, unless it is on the first row: that one stays the
  first. An item that is gone leaves the cursor on its row. fzf takes no typing until it has found the item
  again (esc cancels). `FZX_ID_NTH` (`FZX_ID_NTHS[mode]`) names the fields, "" turns it off.
- Search scopes: alt-q (`FZX_KEYS[scope]`) switches the columns the query matches, named at the end of the
  component line; the list and the query stay. history: the command (as before), the host or every column; git
  log: every column, the subject or the author; ps: every column, the command or the user. A module lists them
  as `scope` rows in `components.tsv`.
- Clicking a column of the header row sorts by it, where the module has a sort for that column. A sort row's
  `column=NAME` flag names its column when the sort is called something else.
- `~` at the end of an up or down `FZX_PREVIEW_LAYOUTS` entry (`0:down,50%~`): the preview takes the rows a short
  list leaves empty, as the matches change, and its own size again under a long one. On in the menu and todos.
  `FZX_PREVIEW_FIT_ROWS` (8) is what the window needs besides the list and the preview.

### Changed
- git log keeps the author on screen too when a row scrolls to a match, not the hash alone.

## [0.152.1] - 2026-12-08

### Fixed
- A tmux without floating panes (3.4, Ubuntu's) answers `list-commands new-pane` with nothing and success,
  so the float placement, `FZX_SIDE_PANE=float` and the tmux module's scratch took it for one that has
  `new-pane` and failed ("unknown command: new-pane"); `fzx::tmux_has_new_pane` reads new-pane's usage line
  instead. CI's tmux showed it in the scratch test.

## [0.152.0] - 2026-12-08

### Added
- `FZX_SIDE_PANE=float`: the panes sandbox, tests and colors open beside fzx (the target, the test watch,
  the theme sample) become floating panes over the same right-hand side, on a tmux with `new-pane`
  (next-3.9); elsewhere, and by default (`split`), they stay splits.
- tmux: panes mode marks floating and modal panes.

### Changed
- tmux: the scratch action opens the `float-scratch` session in a centered floating pane, where tmux has
  `new-pane`, instead of popup-shell.sh's `display-popup`; an older tmux still gets the popup.

## [0.151.0] - 2026-12-08

### Added
- go (enter on a screen of paths: files and grep, recent, dirs, repos, todos) opens files in the nvim already running in the
  tmux window fzx was started from, instead of starting a second editor: the first file at its line, the
  rest added as buffers, and that nvim's pane gets the focus. `FZX_GO_NVIM`: `window` (the default),
  `session` (any window of the session) or `off`. Run inside nvim's `:terminal`, fzx opens the file in that
  nvim's previous window. Without a running nvim, enter starts `$EDITOR` as before.

## [0.150.2] - 2026-12-08

### Added
- Tests for the `--to`/`--loop` runtime keys: alt-K refusing fzx's own pane inline, anything not a pane id
  and a session without tmux; alt-J turning the loop on and off (state, title mark, border label); a child
  screen starting with the tree's target and loop; and the owner printing what enter sent after the target
  was found gone.

## [0.150.1] - 2026-12-08

### Changed
- `--to`: picking a target pane (alt-K), or one found gone, redraws the info line's mark with fzf's
  `change-info-command` instead of toggling the selection twice; without a target the screen launches
  with no `--info-command` at all, so fzf no longer runs one on every info update for nothing.

## [0.150.0] - 2026-12-08

### Added
- youtube: alt-L hands the selected videos' urls to a music library's import command,
  `FZX_YOUTUBE_LIBRARY_CMD` (e.g. `(musicman youtube)`), in the terminal, and its output stays until a key
  is pressed; with `FZX_YOUTUBE_ENTER=library`, enter on a video does the same for the marked videos (a
  picker, `--print`, still prints them). Tab marks several videos: the module turns on fzf's `--multi`
  itself rather than relying on the user's fzf defaults.

## [0.149.0] - 2026-12-05

### Added
- The help page (f1) lists the keys taken before fzf sees them, in a section and color of their own: tmux's
  root table (inside tmux; a bind that sends the key on in some cases, such as to vim or fzf, is marked as
  passed on), i3's default-mode bindings without super, and alacritty's key bindings: an action takes the key,
  and `chars` typing another key is shown as a remap (ctrl-/ sends alt-/; `FZX_KEYS_REMAP_SHOW=target` lists
  it by the key fzf gets). Keys always taken leave the free keys, a key fzx or fzf binds that one of them takes
  says so, and the grid colors them. `FZX_KEYS_OUTSIDE` picks the sources ("" turns it off);
  `FZX_KEYS_I3_CONFIG` and `FZX_KEYS_ALACRITTY_CONFIG` name other config files.

### Changed
- The help page draws faster: rows are padded without a subshell each.

## [0.148.2] - 2026-12-05

### Fixed
- test/recent_dirs.bats: the recent module's "trackers that are installed" test no longer fails on a machine
  with fasd installed: it runs on a PATH without fasd (test_helper's new `path_without`), not on /usr/bin:/bin.

## [0.148.1] - 2026-12-05

### Fixed
- test/placement.bats: the split test that sometimes failed in CI (a pane closed by hand counts as an abort).
  Its stand-in for tmux's hangup signalled the pane's processes one at a time, so the pane's shell could record
  fzf's end before its own signal arrived; the processes are now stopped, signalled and continued together.

## [0.148.0] - 2026-12-05

### Changed
- todos: the preview says how long ago an item was added and last changed ("added 4 days ago", "updated
  3 hours ago"; added counts calendar days: today, yesterday) in place of the dates, each in its own muted color
  (`FZX_COLORS[todos_added]`, `FZX_COLORS[todos_updated]`).

## [0.147.1] - 2026-12-05

### Fixed
- The man page (`just man`, `fzx _man`) lists every module mode wherever it is built: modes that need a tool
  (displays:profiles, files:locate, music:smart, packages' snap, flatpak, uv, cargo, pnpm and gem, recent's
  sources) were left out on a machine without that tool, so CI's page never matched man/fzx.1. Completion still
  offers only the modes whose tools are installed.
- CI installs fzf 0.75.0, whose `change-info-command` the sandbox module uses.

## [0.147.0] - 2026-12-05

### Added
- transcript: a Claude Code session as its conversation, from ~/.shell's `claude-log` (`fzx -m transcript
  [--session ID | --pane PANE | --file PATH]`). The list is your prompts, Claude's replies and recaps, newest
  first; alt-1..3 add task notifications and messages, tool calls, and turn ends, and the all mode shows every
  entry. The preview has the detail: a prompt with its turn (how long it took, the tool calls, files changed,
  the last reply), a reply with the tool calls after it and their output, a tool call's input and result. The
  list follows the session as it writes: on the newest entry it moves to each new one, elsewhere it stays where
  you are. Enter reads an entry in the pager, alt-p goes to the session's tmux pane, alt-c copies; the sessions
  mode lists recent sessions and opens one.

## [0.146.0] - 2026-12-05

### Changed
- todos: a done item counts as recently finished when it was finished since the system booted, not since the
  list's session first read its file. Recent items are listed first among the done items and drawn in the bright
  box. The time comes from the item's `(done YYYY-MM-DD HH:MM)` tag. Without a tag it comes from when the
  checkbox line last changed (git blame, the same per-file cache as the updated sort). `FZX_TODOS_SINCE` sets
  another start time. The session snapshot (`state/todos_done_seen`) is gone.
- todos: the done action (ctrl-d) records when the item was finished: `(done YYYY-MM-DD HH:MM)` after its
  `(added ...)` tag. The preview card shows it, and plain titles leave it out.
- todos: the updated sort ignores done tags as well as added tags, so a commit that only adds tags (todo-status
  `--backfill-done`) doesn't count as a change.

## [0.145.0] - 2026-12-04

### Added
- todos: an `updated` sort. Open items come first, then those finished while the list has been open, then the
  rest of the done ones; within each group, the most recently changed item is first. An item's last change is
  the newest git blame time over its lines, continuation lines included. Whitespace edits, moved lines and
  `(added YYYY-MM-DD)` tags don't count as changes. Uncommitted lines and files outside git take the file's
  modification time. Blame results are cached per file and redone only when the file changes, so all mode
  pays about 2s once and then loads as fast as the urgency sort.
- todos: items' `(added YYYY-MM-DD)` day (~/.shell 0.192.0's TODO.md format) is shown in the preview card,
  with the item's last change while the updated sort has it; the tag no longer shows in plain titles.

### Fixed
- Lint: test/test_helper.bash's `export HISTFILE=` (SC1007) is `HISTFILE=''`.

## [0.144.5] - 2026-12-03

### Fixed
- Tests: the shells the tests start and type into no longer record into the user's shell history. The capture
  tests' `bash --norc` panes appended every `clear; ...; echo cap-done` line to `~/.zsh_history` whenever the
  runner's environment exported `HISTFILE` (Claude Code sessions started from a zsh older than ~/.shell 0.174.3
  do). `test/test_helper.bash` exports an empty `HISTFILE` and `SHELL_HISTORY=off` for every test, and a capture
  test checks a pane sees both.

## [0.144.4] - 2026-12-03

### Changed
- Splits and floats: while one is open, fzx waits on `tmux wait-for` (the pane signals when it ends, or is
  killed) instead of checking for it ten times a second, about 20 processes a second down to one check every
  `FZX_PANE_WATCH` seconds (default 2) for a pane gone without signalling.

## [0.144.3] - 2026-12-03

### Added
- docs/tmux.md: a "Floating panes" section on tmux next-3.9's `new-pane` (its flags, the formats that mark
  floating and modal panes, and how `display-popup`'s options map onto it), for the float placement and
  the modules that open tmux panes.

## [0.144.2] - 2026-12-03

### Changed
- Launches no longer take the nvcat stamp (a `find` over Neovim's config, ~25ms, plus loading the renderers):
  the first preview nvcat draws takes it, and the rest of the launch reuses it. Screens that never draw with
  nvcat (todos, most modules) skip it; a Neovim config change still shows from the next launch on.

## [0.144.1] - 2026-12-03

### Fixed
- todos: opens in a fraction of the time. All mode reads every TODO.md in one awk pass instead of several
  processes per file, and names each file's repository without running git (about 750ms to 190ms over 45
  files); in both modes most of the wait was ~/.shell's `todo-claims list`, fixed there (0.176.1: 3.6s to
  9ms). The menu's todos summary reads its files in one pass too.

## [0.144.0] - 2026-12-02

### Added
- todos: with the done toggle, items finished while the list has been open (not done when the session first
  read their file) come first among the done items in the urgency sort, with their title undimmed and a
  filled box (nf-md-checkbox_marked, cool green: `FZX_TODOS_FRESH_ICON`, `FZX_COLORS[todos_fresh]`); older
  done items get an outline box in dim green (nf-md-checkbox_marked_outline: `FZX_TODOS_DONE_ICON`,
  `FZX_COLORS[todos_done]`). Without Nerd Font icons both are ☑, told apart by color. Items Claude ticks
  after you paste them count, as do ctrl-d and edits by hand.

## [0.143.1] - 2026-12-02

### Fixed
- The `--to` target check no longer runs a callback on every cursor move when there is no target: it is
  unbound at start and bound again when alt-K picks a pane (left bound under `FZX_TRACE` with focus). It
  logs at debug, and drops the target only when tmux says it cannot find the pane: a busy or unreachable
  server no longer loses it for good.
- alt-K on a tmux without `display-panes -P` (before 3.9) says in the footer that picking a pane needs tmux
  3.9, instead of doing nothing. README's requirements name what needs tmux 3.9.
- `--to=` with an empty value fails with "--to requires a pane", as `--to ""` does, instead of being ignored.

### Changed
- design.md: fzf can change `--with-nth` while it runs; files:grep stays a restart for `--accept-nth`,
  `--scheme` and `--keep-right`, and its rows' extra field.

## [0.143.0] - 2026-12-02

### Added
- Toggles also flip with the digits' shifted symbols, alt-! .. alt-* (alt-shift-1 .. alt-shift-8 on a US layout),
  next to alt-1 .. alt-8, under the same `FZX_TOGGLE_DIGIT_KEYS` and skipped when taken (alt-^ stays the popup
  toggle; music's alt-* stays rate). fzf cannot bind ctrl-digits, so a terminal that sends Ctrl+Shift+N as
  Alt+symbol (this setup's Alacritty) gets Ctrl+Shift+N toggles, popups included; tmux 0.55.0 turns Ctrl+N into
  alt-N in an fzf pane.

## [0.142.0] - 2026-12-02

### Added
- todos: an item a Claude Code session claimed (~/.shell 0.168.0's todo-claims) and left `- [~]` when it was gone
  without giving it back shows `◌` (`FZX_TODOS_STALE_ICON`, `FZX_COLORS[todos_stale]`); the preview says which
  session has an item and since when, or that it was left behind. Its copied line reads `◌`, so pasting it into a
  new session takes it over. `FZX_TODOS_CLAIMS` names the claims command (`""`: none).

### Fixed
- A killed repos, claude or tasks scan could still hold its lock for up to `FZX_REPOS_TIMEOUT` (0.141.1's fix):
  `timeout` puts the git it runs in a process group of its own, which fzf's kill misses, and it kept the lock's
  fd. The scan's commands now run without that fd, so the lock goes with the scanning shell.

## [0.141.1] - 2026-12-02

### Fixed
- The todos list (and sandbox and bluetooth) no longer looks like it is loading forever: the file watcher its
  source leaves running held fzf's reload pipe open, so fzf never saw the list end and the prompt kept its
  loading form. Module sources now run without that pipe.
- A repos or claude scan cut short by fzf (enter or esc while the start-up refresh runs) no longer blocks every
  refresh for 10 minutes, nor makes ctrl-r wait that long: scans lock with flock, which the kernel releases with
  the killed process, and clear a killed scan's partial cache file. The tasks scan shares the same lock helper.
- A footer note (a copy, a notify action, a --to note) no longer throws away a refresh running in the background,
  which left the repos, claude or menu list stale until the next open: notes are numbered and only the latest
  one's timer puts the footer back, instead of cancelling every background action.
- pass: a value copied without a system clipboard (tmux's paste buffers, over ssh) no longer stays in tmux's
  buffer stack: its own buffer is deleted after `FZX_PASS_CLIP_TIME`, where before the "give back" pushed a new
  buffer on top and left the secret below it. prefix-] still pastes it until then.

### Changed
- claude: a sub-project (a directory inside a repository with its own CLAUDE.md and VERSION or CHANGELOG.md, as
  ~/.shell's claude-project -p finds it) is listed on its own, and its preview shows only its own changes and
  commits.

## [0.141.0] - 2026-12-02

### Added
- `--to` / `--loop` can change while fzf runs: alt-K (`FZX_KEYS[output_target]`) shows tmux's pane numbers and the
  pane you press becomes the target (esc keeps the old one); alt-J (`FZX_KEYS[output_loop]`) turns the loop on or
  off, the title's ∞ with it. Both hold for every screen of the session and are in the f1 help.
- The target pane is checked as the cursor moves: when it is gone the footer says so for a moment, the target is
  dropped and enter prints from then on (shown when fzf closes) until alt-K picks another. A send that finds the
  pane gone does the same.

### Changed
- `--to left|right|up|down` passes over panes marked with a `FZX_OUTPUT_SKIP_MARKS` pane option (default
  `@test_progress`), so the claude layout's todos list pastes into Claude, not the test-progress pane beside it.
- todos: pasting items no longer marks them as being worked on; submitting them to Claude does (~/.shell's
  claude-todo-submit-hook), so a paste edited away before Enter leaves the item open.

### Fixed
- An `I` or `O` in the query of an fzx started inline with focus reporting left on (the claude layout's todos list,
  started from a precmd hook): fzx turns it off on its terminal before fzf starts.

## [0.140.0] - 2026-12-02

### Added
- todos: items being worked on. `- [~]` in a TODO.md is an open item someone has started; the list shows it with
  ◐ in the first column (`FZX_TODOS_WIP_ICON`, colored `FZX_COLORS[todos_wip]`) and the card says "in progress".
  Pasting items into a pane (`--to`, `--paste`, /todo-pop, the claude layout's list) marks them `- [~]`; alt-s
  marks the focused items, or sets them back to open; ctrl-d ticks them as before.

## [0.139.0] - 2026-12-02

### Added
- sandbox module (`fzx -m sandbox`, in tmux): try fzf's options and actions on a live fzf. A target fzf runs in a
  split beside the list of fzf's options (from its man page, by section). Enter sets one: fzf changes about 25
  of them while it runs (prompt, header, preview window, nth, wrap...), and those apply at once; for the rest the
  target restarts with every option set so far, keeping what you typed in it and where its cursor was. The
  actions mode sends any of fzf's actions (asking for an argument where one is taken), and the events mode shows
  what the target fired as you use it (focus, change, result, load...) with its query and position. The target
  lists a sample made to show the options off (fields, colors, long lines, multi-line items), or files, processes
  or a command of yours (alt-i); it uses your FZF_DEFAULT_OPTS unless alt-D starts it from fzf's own defaults.
  alt-e copies the options as an fzf command line. The split closes with the sandbox.

## [0.138.0] - 2026-12-02

### Added
- pass module (`fzx -m pass`): the password-store's entries by name or most recently changed. Enter copies
  the password (pass clears it after PASSWORD_STORE_CLIP_TIME); ctrl-o opens the entry's fields (user, url,
  otp, any `key: value` line) with their values hidden, and enter there copies one, given back to what the
  clipboard held after 45 seconds (`FZX_PASS_CLIP_TIME`) unless you copied something else meanwhile. alt-c
  copies the one-time code (pass-otp), alt-t types the password or field into the window the focus returns to
  once fzx closes (refused on X11 when the focus stays on fzx's own terminal), ctrl-e edits, alt-n generates
  an entry named by the query, alt-m renames, alt-x removes, ctrl-y copies names. Nothing is decrypted to draw
  the list or the preview, which shows when the entry changed and who it is encrypted for.
- glyphs:gitmoji: gitmoji for commit messages, with their descriptions; enter prints the `:code:`, alt-Y copies
  the emoji itself, alt-U downloads the latest table.

## [0.137.0] - 2026-12-02

### Added
- tests module (`fzx -m tests`): the test runs test-progress keeps, across projects. Modes: every run (active
  ones first), each project's latest run, the failing tests of each project's latest run (with the line that
  tells why), and runs by day; toggles for active runs (alt-1), failed or aborted ones (alt-2) and this
  repository's (alt-3). Enter jumps to an active run's tmux pane, or replays a finished one; ctrl-e opens a
  failing test at its line, alt-R reruns the project's tests in a new tmux window, alt-l pages the output log,
  alt-x stops an active run, alt-D opens the dashboard, alt-F follows the project's runs in a split. While a
  run is going the list updates every 2 seconds and keeps the cursor on its run.
- The todos list follows its TODO.md files while it is open: when one changes (Claude Code ticking or adding
  an item, a save in an editor) the list reloads within a moment and keeps the item under the cursor, even as
  its line moves. It uses inotifywait when installed, else checks the files every 2 seconds
  (`FZX_TODOS_WATCH_POLL`); `FZX_TODOS_WATCH=0` turns it off. This keeps the tmux claude layout's picker pane
  current all session.
- An fzx(1) man page: `man fzx` after `just install`, which now also links `man/fzx.1` into
  ~/.local/share/man/man1. It is generated from the same table as `fzx --help`, plus every module and mode with
  its description, the environment and the configuration files; `just man` regenerates it, and a test fails
  when the committed page is out of date.
- Tests compare fzx's copies of fzf's tables with the installed fzf (`fzf --man`): the default binds `fzx keys`
  marks, the keys the f1 grid lists per modifier (each one bound in fzf), and the theme selector's --color keys
  with their fallbacks. The next fzf upgrade that changes one fails a test.

### Fixed
- `colors:theme` lists fzf's `alt-gutter` color (the gutter of striped lines), which it had been missing.

## [0.136.1] - 2026-12-02

### Fixed
- zsh completion: `-m` is offered again after `--resume` (`fzx --resume -m :MODE`, as the help documents),
  and `-mMODULE` written as one word is no longer completed, since fzx only takes `-m MODULE`.
- `fzx --help`: `fzx gc` says it also removes orphaned child sessions and stale cache entries.

### Changed
- Checked against fzf 0.75: its default binds, the keys it takes with each modifier and its color names are
  unchanged, so `fzx keys` and the theme selector stay as they were; the docs now name 0.75. shift-enter and
  ctrl-enter are still not bindable in 0.75.
- A test fails when an option or command in `fzx --help` is missing from the zsh completion.

## [0.136.0] - 2026-11-28

### Added
- Theme presets: alt-t in `colors:theme` lists the 182 base16 color schemes (from base16-fzf), each with
  its 16 colors and a preview of a small fzf drawn in it. Enter sets fzf's colors to the scheme as pending
  edits (see them in the alt-p sample, alt-k saves them to theme.sh); fzx's own colors stay as they are.
  `just presets DIR` regenerates the list from a base16-fzf checkout.

## [0.135.0] - 2026-11-28

### Changed
- nvcat previews (markdown, and the config files nvcat-dispatch claims) are cached in
  `$FZX_CACHE_DIR/preview/nvcat`: a file shown once shows at once the next time, until it changes or the
  preview's width does. A change to your Neovim config draws them again from the next fzx launch.
  `FZX_PREVIEW_NVCAT_CACHE=0` turns the cache off.

## [0.134.0] - 2026-11-28

### Added
- `colors:theme`, a theme selector: every color setting, fzf's `--color` keys (valued from your fzf options
  and `FZX_FZF_COLORS`; an unset key shows the one it falls back to) and fzx's `FZX_COLORS`, each with a
  swatch, its value and where it comes from. Enter picks a new value from the 256 palette with bold, dim,
  italic, underline and reverse toggles (alt-1..5), or takes what you type (#rrggbb, 0-255, fzf's syntax or
  SGR). Changes wait until alt-k saves them; alt-x resets a setting, alt-z drops every unsaved change, alt-c
  copies the resulting `--color` option, and alt-p opens a sample fzf in a tmux split that redraws in the
  pending colors after each change.
- `~/.config/fzx/theme.sh`, written by the theme selector's save: a config layer loaded after
  `config.sh`. fzf colors saved there apply to fzx's screens, not to fzf started on its own.

## [0.133.1] - 2026-11-28

### Changed
- `just test` runs bats through `~/.shell/scripts/test-progress run` when it is installed, which shows the
  run live and keeps it under `~/.local/state/test-progress` (`TEST_PROGRESS_MODE=pane|events|bar|plain`
  picks the view); without it, plain bats as before.

## [0.133.0] - 2026-11-27

### Added
- zsh completion for `--to` (left, right, up, down and, inside tmux, the window's panes with what runs in
  them and their size), `--loop` and `--submit`.
- `--to` or `--loop` on a module that binds enter itself says so in the footer when the list opens, since
  the flags do nothing there.

### Changed
- With `FZX_ICONS=unicode` the `--to` mark is ▸, matching the console icon, not ◎.

## [0.132.1] - 2026-11-27

### Changed
- The `--loop` mark is nf-md-infinity. The `--to` mark on the info line is nf-md-console_line, bold amber
  like the loop mark (`FZX_COLORS[output_target]`), and the pane id, subdued in the new
  `FZX_COLORS[output_pane]`; it no longer names the command running in the pane (`(gone)` still follows a
  pane that was closed).

## [0.132.0] - 2026-11-27

### Added
- With `--loop` the border title ends in an infinity sign (`FZX_COLORS[title_loop]`, bold amber); with
  `--to` the info line ends in a bullseye, the pane and the command running in it (`FZX_COLORS[output_target]`),
  `(gone)` once the pane is closed. With `FZX_ICONS=unicode` they are ∞ and ◎, with `none` the words loop and
  to.

### Changed
- tasks `--paste PANE` is fzx's `--to PANE`: `--loop` keeps the list open between pastes and `--submit`
  runs the command line in the pane. `fzx -m tasks --to left` pastes command lines too.

### Fixed
- `--to` noticed a closed pane only when tmux refused the paste: tmux answers a lookup of a missing pane
  without an error, so its answer is compared now.
- todos' all mode listed nothing with uutils coreutils (Ubuntu's default), whose realpath refuses an empty
  argument.

## [0.131.0] - 2026-11-27

### Added
- `--to PANE|DIR` makes enter paste the selection into a tmux pane: a pane id or any tmux target, or the
  pane `left`, `right`, `up` or `down` of the one fzx starts in. It is found once, at launch, so the text
  keeps going to that pane when panes are moved or swapped. A bracketed paste, so nothing runs; `--submit`
  presses Enter after it.
- `--loop` keeps the list open: enter prints the selection (or with `--to` pastes it), clears it and
  reloads, and the footer says what went out; ctrl-] does the same and closes. Piped, the lines come out
  as you pick them; on a terminal, when fzx closes.

### Changed
- todos `--paste PANE` is `--to PANE`, so it works with `--loop` and `--submit`. Every paste uses a tmux
  buffer of its own, so two quick ones no longer overwrite each other.

## [0.130.2] - 2026-11-27

### Fixed
- The menu ranks a query's match in an entry's name over an equal one in its description, and the shortest
  matching name first: `git` lists git, then git --dotfiles and git's modes, then the entries whose description
  says git (repos), instead of whichever came first in the menu.

## [0.130.1] - 2026-11-27

### Changed
- The workspaces module's docs name i3's `$mod+p` (tmux 0.48.0's `workspace popup`) as the key that opens it,
  in place of tmux's alt-w.

## [0.130.0] - 2026-11-27

### Added

- i3, a new module (`fzx -m i3[:workspaces|:scratchpad]`): every window with its workspace, output, class
  and title (the focused, floating and urgent ones marked), the workspaces with their output and window
  count, and the scratchpad's windows. Enter focuses a window, switches to a workspace or shows a scratchpad
  window, then closes; alt-m moves windows to a workspace, alt-s sends them to the scratchpad, alt-t toggles
  floating, alt-x closes them after asking; on workspaces alt-O moves one to another output and alt-R
  renames it.

## [0.129.0] - 2026-11-27

### Added

- gpg, a new module (`fzx -m gpg[:secret]`): the keys in your keyring with their owner trust, primary user
  id, algorithm, created and expiry dates, and a mark for the ones whose secret key is here; sort by name or
  newest first. The preview is gpg's listing of the key (offline). ctrl-y copies fingerprints, alt-e the
  armored public keys (never a secret key), alt-t sets the trust, ctrl-e runs `gpg --edit-key`, alt-x
  deletes public keys after asking (a key whose secret key is here is refused); refresh is in the actions
  menu.

## [0.128.0] - 2026-11-27

### Added

- snippets, a new module (`fzx -m snippets[:history]`): named snippets you keep, and the paste history, what
  capture's and the tmux module's paste actions sent, newest first (200 kept; `FZX_SNIPPETS_HISTORY=0`
  records nothing). Enter prints the text, so the zsh widget inserts it, and from tmux's M-o popup pastes it
  into the pane as it is; ctrl-y copies it, ctrl-e edits it, alt-n adds a snippet (its name, then $EDITOR),
  alt-S keeps a history entry as one, alt-R renames, alt-x removes. shell/fzx.zsh: `fzx-snippets-widget`
  (unbound: `FZX_ZSH_KEYS[snippets]`) inserts a snippet's text at the cursor unquoted.

## [0.127.0] - 2026-11-27

### Added

- ssh, a new module (`fzx -m ssh`): hosts from `~/.ssh/config` (its Include files too), the unhashed names
  in known_hosts, and the ssh, scp, rsync, mosh and sftp commands zsh-histdb recorded, one row a
  `[user@]host` with its sources, last use and count, last used first. The preview shows what ssh would use
  (`ssh -G`, no connection), whether known_hosts has the host's key, and the last commands that named it.
  Enter connects in a new tmux window named after the host (outside tmux, here), alt-enter here; alt-s sends
  a local path there and alt-F fetches one (rsync, else scp; both ask the paths), alt-i runs ssh-copy-id,
  ctrl-e opens `~/.ssh/config` at the host's entry.

## [0.126.0] - 2026-11-27

### Added

- displays, a new module (`fzx -m displays[:profiles]`): xrandr's outputs, on first, with displayd's monitor
  names, the mode, rate and position on screen. Enter lists an output's modes and enter there sets one;
  alt-s turns an output on (right of one that is on) or off (never the last one on), alt-p makes it
  primary, alt-m places it next to another (asks where), alt-R rotates it (asks which way), alt-a shows the
  disconnected ones. With displayd installed: a profiles mode (enter applies one, alt-D makes it the default
  for the connected monitors), alt-S saves the layout on screen as a profile, and rescue and the daemon's
  stop or start in the actions menu; the header shows the applied profile and whether the daemon runs.

## [0.125.0] - 2026-11-27

### Added

- man: a `zsh` mode (`fzx -m man:zsh`, its own menu entry): the zsh manual's options, builtins, parameters
  (set and used by the shell), standard widgets and zle builtins, about 600 entries read from the installed
  man pages, each with its kind and first sentence. The preview shows the entry alone; enter opens the page
  in less at the entry, alt-n in nvim's `:Man` at it. The index is built once (a couple of seconds) and kept
  under the cache directory until the pages change.

## [0.124.2] - 2026-11-27

### Changed

- files: the flags screen (alt-a) says why it refuses a flag. A flag left out on purpose says what it would
  break (rg's `--json`, `-l` and context lines change the rows fzx reads, `-e` would take the term as a path;
  fd's `-t` is the mode's, `-x` runs commands); one a toggle covers names the toggle and its key (`--hidden`:
  alt-h); an unknown one gets the nearest allowed name (`--fixd-strings`: `--fixed-strings`; a short one
  its other case, or the list of short ones); a missing value repeats what the flag takes.

## [0.124.1] - 2026-11-26

### Changed

- `shell/fzx.zsh`'s notes no longer list fzf-tab among the widgets whose fzf gets focus reporting turned off:
  fzf-tab runs the fzf binary past the `fzf` function, and since fzf-tab 1.3.0+nj.17 handles this itself.

## [0.124.0] - 2026-11-26

### Changed

- claude: enter goes to the Claude Code running in the project, or starts one (was ctrl-o), and alt-enter
  does the same with `--continue` (was alt-O). ctrl-] prints the path; the zsh widget, a picker, still cds
  into it on enter.
- workspaces: enter opens the workspace in the main terminal (`workspace open --main`, tmux 0.43.0), and
  alt-enter still opens it here. ctrl-] prints the key. tmux's alt-w (`workspace pick`) runs the module as
  it is, no longer a picker, with its client passed on, so these keys work there.

## [0.123.0] - 2026-11-26

### Added

- go, the default action (enter) in files, recent, dirs, repos and todos: a text file opens in `$EDITOR`
  (grep matches and todo items at their line; several files all at once), a directory becomes the shell's,
  anything else (a binary, an image) opens with `xdg-open`, detached. Files and directories wait until fzf
  has closed, so from a popup, a split or a float they open in the terminal fzx was started from.
- From the tmux `M-o` popup, go acts on the pane it was opened from: a zsh at its prompt runs the `cd` or
  the editor there (what was typed is set aside and comes back after); any other pane (claude, nvim) gets a
  new window after it. This needs `shell/fzx.zsh` in that zsh and tmux's fzx-popup.sh passing the pane
  (`FZX_ORIGIN_PANE`).
- shell/fzx.zsh: `fzx` is a function that cds where go sends it (`FZX_GO_FILE`), and `fzx-go-widget`, bound
  to a private key (`FZX_ZSH_GO_KEY`), runs what the popup's go hands the pane. `FZX_ZSH_NO_GO=1` leaves
  both out.

### Changed

- Enter in files, recent, dirs, repos and todos no longer prints the selection: ctrl-] does, and
  `--print` (the zsh widgets) keeps enter printing.

## [0.122.0] - 2026-11-26

### Added

- ctrl-] (`FZX_KEYS[print]`) prints the selection and closes on every module's screen, whatever enter does
  there, so a screen whose enter runs an action can still hand its selection back (in tmux's `M-o` popup:
  pasted into the pane). It is in `FZX_RESERVED_KEYS`, so no module can take it.
- `--print` (or `FZX_PRINT=1`): fzx as a picker. Enter prints the selection instead of running a module's
  default action; one that prints a value (history's insert) keeps enter. The zsh widgets run fzx this way,
  so they keep inserting and cd-ing into what was picked.

## [0.121.0] - 2026-11-26

### Added

- packages: a `uv` mode for uv tools (`uv tool list`: version and apps). The preview reads the tool's
  `uv-receipt.toml` (requirements with extras, entrypoints, python) and its package's summary and links;
  install, upgrade and remove run `uv tool install`, `uv tool upgrade` and `uv tool uninstall`.
- packages: an `updates` mode when the `audit` CLI is on PATH: every manager's outdated packages from
  audit's saved scan (`audit packages list -u -T`, no network), sorted by name, the mark and gap colored by
  level (major red, minor amber, patch cyan, a system manager's newer build dim amber). Toggles major,
  minor, patch and system pick the levels; typing a manager's name filters by it. The preview is
  `audit packages info`. alt-u hands every marked row to one `audit packages update` run (audit prints
  its plan and asks); alt-x removes through the package's own manager. Without a saved scan audit's
  message shows as a row. A menu entry, "Package updates (audit)", counts them.

### Changed

- packages: the search's PyPI rows install with uv (`uv:NAME`), and its pypi toggle needs uv instead of
  pipx.

### Removed

- packages: the pipx mode, its preview and actions; uv tools replace them.

## [0.120.0] - 2026-11-26

### Added

- `<module>::summary_global <target>`: a manifest hook for entries whose menu summary is the same in every
  directory. Those are cached once (`summary/global`) instead of per directory, so opening the menu
  somewhere new no longer runs them all again. 29 modules use it for every entry (aws, audio, docker,
  systemd, tmux, ...), and github, todos and history for the entries that do not depend on the directory;
  files, git, tasks, sessions and the directory's own github, todos and history entries stay per directory.

### Changed

- aws summaries refresh at most hourly and may take 15s: each starts the aws CLI (2-5s before its request),
  so under the global 3s they timed out in every cold refresh. Its `config.sh` sets `FZX_SUMMARY_TTL` and
  `FZX_SUMMARY_TIMEOUT` for the module; a module's own config.sh can set them for itself.

## [0.119.0] - 2026-11-26

### Added

- `FZX_SUMMARY_JOBS`: how many menu summaries run at once (default: one per CPU core). The rest wait their
  turn, and each one's `FZX_SUMMARY_TIMEOUT` starts when it runs.

### Changed

- The menu's summary refresh starts once the list is in, not beside it. Started together, the refresh's
  summaries (about 140 at once) starved the list's applicable checks: on a busy machine whole modules (aws,
  docker, git, github, tmux, ...) went over `FZX_APPLICABLE_TIMEOUT` and were missing from the menu.
- The refresh takes which entries apply from that list instead of running every applicable check again,
  and the reload it asks for redraws the same entries without checking them, so a busy moment no longer
  drops modules from a menu already on screen. ctrl-r, switching modes and reopening still check.
- A summary that fails or times out keeps its last value (and is not retried until `FZX_SUMMARY_TTL`
  passes) instead of being blanked for the TTL; one that never succeeded is still cached empty.

### Fixed

- A second refresh started while one was still running returns at once instead of doubling the work.

## [0.118.2] - 2026-11-26

### Fixed

- `just lint` without shellcheck installed says so and what to install (exit 2), instead of ending in
  "xargs: shellcheck: No such file or directory" with exit 127, which read like a lint failure.
- README's module table lists the workspaces module.

## [0.118.1] - 2026-11-26

### Fixed

- CI installs bats-core 1.13.0 from its release instead of Ubuntu 24.04's older bats, which could not run
  `test/reserved-keys.bats` (`bats_test_function --description`): the file ran as one broken test and the
  suite failed on every push since 0.117.1.

## [0.118.0] - 2026-11-26

### Changed

- claude: ctrl-o and alt-O close the picker once they run (they were foreground actions, so in a tmux
  popup fzf stayed open behind the new window and kept the terminal's input: the session looked frozen).
  In tmux they go through `workspace claude` (tmux config 0.40.0+, `FZX_CLAUDE_WORKSPACE`): the Claude
  Code already running in the project is shown, its alacritty window focused when another terminal has
  it, and only without one is a Claude started, in the project's `main-<name>` session (created and laid
  out when missing; alt-O starts it with `--continue`). Without the workspace script, or with
  `FZX_CLAUDE_WORKSPACE=""`, a new window per project as before.

## [0.117.1] - 2026-11-15

### Fixed

- Tests: the reserved-keys check is a test per module, so the parallel suite no longer stalls behind it for
  minutes, and it now checks every mode of the modules whose tables are computed (music, repos, dirs, files,
  git, packages, recent), not only their default one. The kdeconnect chat watcher test waits for its posts
  instead of a fixed three seconds, which lost some under load.

## [0.117.0] - 2026-11-15

### Added

- workspaces: tmux workspaces (`fzx -m workspaces`, `~/.config/tmux/scripts/workspace`, tmux 0.36.0+): the
  predefined sessions, the family's open sessions and the recent directories, with modes for each. The
  preview shows an open session's windows and panes, a closed one's layout, and for claude and git
  workspaces the branch, the changes and the open TODO items. Enter prints the key, so tmux's alt-w
  (`workspace pick`) now opens this picker instead of plain fzf; alt-enter opens one from here, alt-R
  resets an open session, alt-x kills one (its clients stay in the family) and alt-d forgets a recent
  directory. `FZX_WORKSPACE_CMD` names the command.
- repos, dirs: alt-O opens the row as a tmux workspace, where the workspace command is installed.

## [0.116.1] - 2026-11-15

### Fixed

- music: the rate and tags actions are listed in f1 and the actions menu only in the queue and in an
  album's or a playlist's songs, where they work (they were listed in every mode, smart included).
- A mode-scoped description with a "; " in its text (such as "(asks soft or mixed; hard with ...)") kept
  its scope: only a "; " followed by mode names and ": " starts the next mode's part. Before, f1, the
  actions menu and the footer listed such rows in every mode: git's reset, docker's run, the files grep
  multiline toggle and bluetooth's scan toggle.

### Changed

- bluetooth: remove is described as "unpair and forget the devices" (it read "remove: ...", like a mode).

## [0.116.0] - 2026-11-14

### Added

- music: a smart mode (`fzx -m music:smart`, and in the menu) over musicman's smart playlists, the named
  search terms in `~/.config/musicman/smart.yml` that the CLI and the rofi menu share. Rows show each one's
  song count and how many have a Spotify id; the preview lists its terms, how its songs are rated and the
  first of them (`FZX_MUSIC_SMART_SONGS`, 30). Enter plays it as the main list, alt-enter as a side trip,
  alt-a adds its songs, alt-e edits its terms, alt-s saves the query as a new one and alt-X deletes the
  selected ones. Toggles: alt-2 `ordered` plays in library order instead of shuffled, alt-3 `mpd` plays on
  MPD even when Spotify plays. Needs musicman 1.86+ and jq; it plays on Spotify too, so the menu lists it
  without MPD.
- music: side trips. With musicman 1.86+, alt-enter in artists, albums, playlists and an album's or a
  playlist's songs plays them through musicman, which remembers what played; alt-B goes back to it, and
  the header shows where back returns to. Without musicman, alt-enter replaces the queue through mpc as
  before.

### Fixed

- music: covers and musicman answers are cached under `FZX_CACHE_DIR` (they ignored it and always used
  `~/.cache/fzx`).

## [0.115.0] - 2026-11-14

### Added

- The actions menu says what enter does when it is not a default action: a first `enter` row names the module's
  own enter (todos `--paste`: paste into the pane) or what fzf's accept prints (repos: the repository's path,
  `FZX_ENTER_DESC`), and carries the ⏎ mark.
- An action flag `background`: the action runs in a bg-transform, so the list stays usable, and the footer says
  when it is done; with `reload` the list reloads then.
- An action row may take fzx's reload key with `reload` in its key column (`FZX_KEYS[reload_hard]`, ctrl-r): it
  replaces the plain reload on that screen, listed once in the help.
- A module hook `<module>::start_mode`: a launch that names no mode may start in another.

### Changed

- repos: ctrl-r rescans every repository in the background and reloads when the scan is done (it only re-read
  the last scan before); the rescan action is listed with its key. A rescan during the start's scan waits for it.
- todos: here mode finds the nearest TODO.md through every parent directory up to ~ (it stopped at the
  repository's top, and outside a repository looked in the current directory only), and `fzx -m todos` (alt-i)
  starts in all when there is none. `todos:here` and `--dir` stay in here mode.

## [0.114.4] - 2026-11-14

### Fixed

- Split and float panes fill the pane: fzx passes `--height=100%` there, so a `--height=-1` (or any other height) in
  `FZF_DEFAULT_OPTS_FILE` no longer leaves an empty row under fzf's bottom border. Inline launches keep the user's
  `--height`; popups were never affected.

## [0.114.3] - 2026-11-13

### Changed

- Live searches (files grep and locate, git grep, github, youtube, packages) record each keystroke's reload as a
  `search` stats event, so `fzx stats` and the menu's source times count real loads only.
- files: the rg/fd flags label (alt-a) leads the header, before the path, so a long path no longer hides it.

### Fixed

- files: alt-up and ctrl-o return to a session already above in the tree for that directory instead of opening a
  new one each time, so walking up and down no longer stacks sessions.

## [0.114.2] - 2026-11-13

### Changed

- The tmux formats and status screens expand every template in one tmux call instead of one call each (about
  240ms down to 160ms here).

### Fixed

- An empty `NO_COLOR` no longer turns color off: like no-color.org asks, only a non-empty one does, everywhere in
  fzx and for the tools it runs (`bin/fzx` unsets an empty one).
- firewall: with ufw off, the header says "rules added, not in effect" only when some are.
- `fzx gc` no longer loses stats rows written while it prunes the stats file.
- tmux formats: a template ending in `;` keeps it in the rendered sample (tmux read it as a command separator).

## [0.114.1] - 2026-11-13

### Changed

- docs/design.md says what the `off` flag does to the copy built-ins: the row leaves the help and the actions menu,
  while ctrl-y and alt-y stay bound in every session, so a yank key from FZF_DEFAULT_OPTS never reaches one.
- `just lint` runs shellcheck in parallel batches, one per core, instead of once over all 267 files (about two
  minutes on one core).
- `just test-live` also checks the fzf behaviour popups rely on: `become()` inside a `--popup` runs in the caller's
  terminal. Run it after every fzf upgrade.
- CI installs prettypath (pinned, `PRETTYPATH_VERSION`), so the tests against the real one run there too.

### Fixed

- The tests no longer fail on a loaded machine: the menu's applicability and summary timeouts are 20s in the tests
  (fixture modules dropped out of the list at 2s), and the elapsed-time checks have room while still well under
  the delays they guard against.
- test/tmux.bats ends its tmux servers by pid when `kill-server` leaves one running, and a run kills servers an
  interrupted earlier run left behind (their test directory gone).

## [0.114.0] - 2026-11-13

### Added

- kdeconnect: enter on an SMS conversation opens it as a chat. Its latest messages (`FZX_KDECONNECT_CHAT_MESSAGES`, 50)
  are listed newest first, next to the prompt, and what you type is the reply: enter shows "send to NAME: TEXT?" in the
  header, enter again sends it (group conversations too), typing again cancels. New messages, yours included, appear on
  their own while the chat is open (`FZX_KDECONNECT_CHAT_LIVE=0` turns that off; ctrl-r reloads). Esc returns to the list.
  The text goes to the phone without passing through a command line, a file or the log.

### Fixed

- A conversation's preview no longer takes 6 seconds with phones that never say a conversation is loaded: it ends once
  as many messages as asked for came, or a second after the last one.
- The tests no longer copy to the desktop's clipboard: a test that copied left xclip running, which kept the
  kdeconnect test file from ending until something else took the clipboard.

## [0.113.1] - 2026-11-13

### Fixed

- A list cut short (fzf quitting while it loads, or `head` in a pipe) no longer adds "Broken pipe" from the emoji
  filter to the output where SIGPIPE is ignored, as in CI: 0.113.0's history list failed its header-row test there.

## [0.113.0] - 2026-11-13

### Fixed

- Rows and previews with some emoji no longer push the border out of line. fzf and tmux (with
  `variation-selector-always-wide on`) count a heart with its emoji selector, a skin-toned or joined emoji and a
  keycap as different widths, so the row ran a cell or two long or short. kdeconnect (sms and notifications, lists
  and previews), browser (history, bookmarks and tabs; the title in the preview) and history drop those parts
  (`fzx::glyphs_plain`): the heart draws as text, skin tones go, a family shows its members. Ids, URLs and copied
  titles keep them. `FZX_GLYPHS_PLAIN=0` turns it off.

## [0.112.0] - 2026-11-13

### Changed

- Esc closes fzx about four times faster (about 200ms down to 35-50ms here). fzf waits after Esc for the rest of an alt
  key or arrow sequence: fzx now runs fzf with `ESCDELAY=25` instead of fzf's 100ms (`FZX_ESCDELAY`, new; an
  `ESCDELAY` you set is kept, and `FZX_ESCDELAY=""` leaves it alone). On the first screen of a session that is not
  kept, Esc quits directly instead of starting a callback that could only print `abort`.
- Every callback starts a little faster: bin/fzx no longer runs `readlink` and `dirname` when fzf calls it by its own
  path, and the stats row of a callback reads the mode without loading the module's components table.

## [0.111.0] - 2026-11-11

### Removed

- Support for prettypath older than 0.2.0. Such a prettypath now counts as not installed: the files, dirs,
  recent and github lists keep their plain displays, and the log says why once. fzx no longer adds the
  trailing slash, cuts the base directory or joins displays back by path itself; prettypath's `--dirs`,
  `--base` and `--field` do that.

### Changed

- The prettypath tests also run against the installed prettypath (when it is 0.2.0 or later), so a change in
  prettypath that breaks the displays shows up here. docs/design.md points at prettypath's `make bench` for
  its speed instead of a figure measured before 0.1.0.

## [0.110.3] - 2026-11-10

### Fixed

- The test suite passes where there is no display and no tmux server, as in CI: the copy test pins the display it
  stubs xclip for, and the key test gives the capture module a pane. CI installs just from its release (1.59.0):
  Ubuntu's 1.21 cannot read the `[doc]` attributes the tasks tests use, and those tests now skip on a just
  older than 1.37.

## [0.110.2] - 2026-11-10

### Removed

- `FZX_SPLIT_PANE`, which split panes exported but nothing read.

## [0.110.1] - 2026-11-10

### Fixed

- Leaving the menu while its summaries were still being computed (esc, back, a goto) took seconds in a tmux
  split, with the pane blank and keys echoed: the summary refresh kept running beside the next screen. It now
  runs in a process group of its own, without the terminal, and leaving the menu stops it.
- Menu entries without a mode of a module that gives its modes icons (music, github) logged "bad array
  subscript" and lost their icon.

## [0.110.0] - 2026-11-10

### Added

- files: alt-a in files, dirs and grep opens a screen for the fd or rg flags to add: type them (`-t py -w`,
  `-e md -d 2`), the preview checks each as you type and enter applies them, esc leaves them as they were.
  Only flags that keep the rows readable are allowed (the screen lists them). They last for the session,
  through into, up, alt-r and mode changes, and the header shows them.

### Changed

- The cache key of a view can carry a module's own part (`meta/view`), so rows cached under other settings
  are never served for it.

## [0.109.0] - 2026-11-10

### Added

- git: `fzx -m git --dotfiles` opens the dotbare repository (`FZX_GIT_DOTBARE_DIR`, default `$DOTBARE_DIR` or
  ~/.cfg, with its work tree `FZX_GIT_DOTBARE_TREE`, default `$DOTBARE_TREE` or ~) from any directory, in every
  mode; the menu lists it as "Dotfiles" wherever the repository exists. Status shows tracked files only, and
  clean is off there, since the work tree is the home directory.

## [0.108.6] - 2026-11-10

### Fixed

- Menu summaries say "1 buffer", "1 entry", "1 stash" and so on for a count of one, instead of "1 buffers"; the
  manifests share `fzx::plural` (and `plural()` for their awk summaries, from `FZX_AWK_PLURAL`).
- docs/design.md: the table under "Reloading and navigation" lost a stale header row that broke its rendering.

## [0.108.5] - 2026-11-10

### Fixed

- github: directories in a repository's file list get the folder icon and colors; they always showed the plain
  display, because their trailing "/" kept them from matching prettypath's output.

### Changed

- dirs, recent and github decorate their path column with prettypath in one pass (prettypath 0.2.0 and later:
  `--field`) instead of decorating the paths separately and joining the results back by path.

## [0.108.4] - 2026-11-10

### Changed

- With prettypath 0.2.0 or later, the files, dirs and recent displays let prettypath drop the base directory
  (`--base`) and mark zoxide's directories (`--dirs`) instead of fixing up its output with awk and sed. Older
  prettypath versions get the same displays as before.

## [0.108.3] - 2026-11-10

### Changed

- fzx tells whether the installed prettypath handles every path by its `--version` (0.1.0 or later) instead of
  running a test path through it. It is still checked once per prettypath binary; a build too old to have
  `--version`, or a dev build, counts as an old one, as before.

## [0.108.2] - 2026-11-10

### Changed

- The files, dirs and jump displays no longer pass `--stat_file=false` to prettypath: prettypath 0.1.0 stats a file
  only when the format shows its size or dates, which these displays do not. With an older prettypath installed, the
  lists build about three times slower; update it with `luarocks make` in its repo.

## [0.108.1] - 2026-11-05

### Fixed

- An I or O no longer lands in fzf's query when you switch tmux panes with fzf open from any zsh widget, such as
  fzf-tab's completion list. With `shell/fzx.zsh` sourced, the `fzf` function turns the shell's focus reporting off
  around fzf in a widget and back on after it, as fzx's own widgets already did. `FZX_ZSH_NO_FZF=1` opts out of this
  along with the rest of that function.

## [0.108.0] - 2026-11-03

### Added

- kdeconnect: `fzx -m kdeconnect:sms` lists your SMS conversations, newest first or by name, with contacts' names, an
  unread mark and the last message; the preview shows the latest messages, newest first. It only reads, messages are held
  in memory and kept nowhere, and the phone asked for its threads once per list. `FZX_KDECONNECT_SMS_MESSAGES`,
  `FZX_KDECONNECT_SMS_WAIT`.

### Fixed

- kdeconnect: notification titles and message text can no longer reach `fzx.log` through a callback's arguments (the new
  `FZX_LOG_ARGS`, off for this module).
- `fzx --help` now finds the terminal's width by itself, so descriptions really wrap under their column: 0.105.1 only did so
  with `COLUMNS` set. Its green is now a dimmer blue-green.

## [0.107.1] - 2026-11-03

### Fixed

- Prompts inside fzx now show, and what you type at them stays out of `fzx.log`: docker's typed commands and run
  options, firewall rules, dirs bookmarks, music's playlist name and tag edits, task arguments and git's questions
  drew their prompt and echoed typing into the log instead of on screen. Errors still go to the log.

## [0.107.0] - 2026-11-03

### Added

- kdeconnect module: `fzx -m kdeconnect` lists KDE Connect devices, connected first, with their battery; the preview
  adds the certificate's fingerprint and plugins. Ping, ring, send the clipboard, share a file, URL or text, send
  keystrokes, send an SMS (shown and confirmed first), lock and unlock (confirmed), pair and unpair, and look for
  devices again. `fzx -m kdeconnect:notifications` lists the notifications on connected devices, read fresh and kept
  nowhere, and dismisses them; `fzx -m kdeconnect:commands` runs the commands a device offers. A device that is away,
  or lacks the plugin an action needs, is named. What you type for an SMS, text or keys goes in no history file.

## [0.106.0] - 2026-11-03

### Added

- aws: ElastiCache clusters (`fzx -m aws:cache`), and from the menu EBS volumes, VPCs, subnets, security groups, and
  RDS and ElastiCache subnet groups (`aws:volumes`, `aws:vpcs`, `aws:subnets`, `aws:sgs`, `aws:db-subnets`,
  `aws:cache-subnets`), each with a preview, alt-i and alt-O.
- aws: a profile picker (`fzx -m aws:profiles`): the preview shows who a profile signs in as, and alt-u uses it for
  every list from then on, over any keys in the environment. aws-vault's profiles are listed when it is installed
  (`FZX_AWS_VAULT=off` hides them), run through `aws-vault exec`, and alt-L opens one in the console.
- aws: start (alt-s), stop (ctrl-x) and reboot (alt-R) EC2 instances, each confirmed first. These are the module's
  only changes to AWS: nothing terminates or deletes.

### Fixed

- aws: console output and log events no longer clear the screen or move the cursor: a boot's firmware output does.

## [0.105.1] - 2026-11-03

### Changed

- `fzx --help` is easier to read: sections in cool colors on a terminal (`NO_COLOR` turns them off), what to fill in
  marked, each section's descriptions in one column and every `fzx debug` subcommand on its own row. It fits the
  terminal, or `$COLUMNS`: descriptions wrap inside their column, and an entry too wide for it gets a line of its own.

## [0.105.0] - 2026-11-03

### Added

- aws: ECS clusters (`fzx -m aws:ecs`: counts, with the services in the preview), EKS clusters (`aws:eks`: version and
  endpoint, with the node groups in the preview) and RDS instances (`aws:rds`: available first or by name, the
  preview without a request). Read-only like the rest of the module; alt-O and alt-i work on all of them.

### Changed

- aws: moving back to a log group is immediate: what its preview asked AWS is kept in the session for
  `FZX_AWS_PREVIEW_TTL` seconds (60; 0 keeps nothing), as are ECS services and EKS node groups. ctrl-r clears it.

## [0.104.0] - 2026-11-03

### Added

- aws module, read-only, with whatever credentials and Region the AWS CLI resolves: `fzx -m aws` lists EC2
  instances (running first, toggle for running only, by state or name) and `fzx -m aws:logs` CloudWatch log groups
  (by name or stored size). An instance's preview comes from the row, with no request; a log group's shows the
  latest events of its newest stream. ctrl-l shows an instance's console output or follows log groups, several
  merged; alt-i the JSON; alt-O the console page. An empty list names the Region, and a failed read shows the
  error, with `aws login` when the credentials are what failed.

## [0.103.0] - 2026-11-03

### Added

- browser:tabs lists what is open in Firefox and the Chromium family, by window, read from the session files they
  keep on disk: no debug port, no dependency beyond python3. Enter opens the URL as a new tab, since nothing
  outside the browser can switch to a tab. Chrome's format is undocumented: if a browser update changes it, that
  profile shows a row saying so.

## [0.102.0] - 2026-11-03

### Added

- git:grep searches tracked files as you type with `git grep`, over the work tree or a commit (`--rev`); enter
  prints `path:line`.
- git:clean lists what `git clean -d` would remove, with a preview (toggle ignored adds ignored files); alt-x
  removes the selected ones after a question naming them.
- git log and reflog: alt-X resets the branch to the selected commit, asking soft or mixed; hard needs
  `FZX_GIT_DESTRUCTIVE=1` and a second answer.

## [0.101.0] - 2026-11-03

### Added

- dirs: alt-m bookmarks the selected directories, asking each a name, and alt-x removes bookmarks. They live in
  `$FZX_STATE_DIR/dirs/bookmarks`, alongside `FZX_DIRS_BOOKMARKS` from config, and the bookmarks mode is always
  offered.

## [0.100.0] - 2026-11-03

### Added

- applications: alt-a lists an entry's own actions (New Window, New Private Window, ...); enter runs the action's
  Exec line, with field codes removed or filled in, and alt-left comes back.

### Changed

- applications hides what the desktop entry spec hides: a TryExec that is not installed, and OnlyShowIn or
  NotShowIn against `$XDG_CURRENT_DESKTOP`. The hidden toggle lists them, dim.

## [0.99.2] - 2026-11-03

### Changed

- ctrl-y copies what a row is called instead of an internal id: a docker container's or network's name and an
  image's reference, a tmux session's name and a window's or pane's target (`main:1.0`), and the menu entry's
  target (`ps:all`) rather than its icon and label.

## [0.99.1] - 2026-11-03

### Fixed

- ctrl-y reports in the footer in every module: the built-in copy had no key, so in docker, files, ps, tmux and 11
  others it reached the ctrl-y in the user's fzfrc and its notify-send. The menu's ctrl-y and alt-y report there too.

## [0.99.0] - 2026-11-03

### Changed

- alt-y copies the whole line as it shows in every module (the built-in `copy-line`), without the hidden fields.
  What applications, browser, fonts and shell had on alt-y moves to alt-Y.

### Fixed

- An I or O no longer lands in the query when you switch tmux panes with fzx open from a zsh widget (ctrl-r, the
  menu, ...): the widgets turn the shell's focus reporting off while fzx runs, and back on after it.

## [0.98.0] - 2026-11-03

### Changed

- ctrl-w wraps the list's rows (`FZX_KEYS[wrap]`) and alt-w the preview (`FZX_KEYS[preview_wrap]`), everywhere in
  fzx. ctrl-w no longer deletes a word in the query inside fzx; alt-backspace still does.

### Fixed

- The sort keys (ctrl-\_, f11, f12) do nothing in a module or mode with nothing to switch to, instead of falling
  through to fzf's own binding, which wrapped the list.

## [0.97.0] - 2026-11-03

### Added

- `--freeze-left=1` by default in every module (`FZX_FREEZE_LEFT`; 0 for none): the name column stays on
  screen while a long row scrolls to a match. fzx splits each row's display where the frozen part ends
  (`FZX_FREEZE_COL`, `FZX_FREEZE_COLS[mode]`: `gap`, `gap2`, `word`, a column or `none`), with the rest as a
  new last field, so no field a binding reads moves. The menu freezes the icon and entry, files the icon.

### Changed

- files, dirs and recent keep the right end of a long path in view (`--keep-right`), so the name shows.

## [0.96.0] - 2026-11-03

### Changed

- shell:params shows a parameter's type as an icon before its name (`FZX_COLORS[shell_param_icon]`; the word
  with icons off), instead of a column after it.
- The shell:params preview lists the type, the attributes in words (exported, tied, special, readonly, hidden,
  unique, ...), what a tied parameter is tied to, the size and where the value came from, then the value as a
  zsh assignment, highlighted.

## [0.95.0] - 2026-11-03

### Changed

- The footer shows only the toggles the current mode has, by the mode names in each toggle's description; the
  key of any other does nothing there, and it no longer invalidates that mode's cache. files, github, ps,
  network and tmux toggles now name their modes.

## [0.94.0] - 2026-11-03

### Added

- Menu status for the entries that had none: every glyphs and colors entry, tmux's commands, options,
  variables, styles, formats, status and hooks, cron's default entry and systemd's failed units.

### Changed

- packages:available and packages:upgradable read apt's lists for their status when the cache is missing, and
  so fill the cache the modes open from, instead of staying blank until the mode was opened once.
- network:services starts a browse behind the menu when one is due, showing "browsing the network" until its
  count arrives at the next listing. The count leaves out records without a port, as the list does.

## [0.93.0] - 2026-11-03

### Added

- alt-o goes to the main menu from any module (`FZX_KEYS[menu]`): the menu in the path, however deep, or a new
  one under this screen, so alt-left comes back.
- The border title uses a Nerd Font arrow between screens (else `>`), in white where it came from and bold
  bright white on the current screen: `FZX_TITLE_COLOR` and `FZX_TITLE_CURRENT_COLOR`, or `FZX_COLORS[title]`
  and `[title_current]`.
- fonts has an icon.

### Changed

- alt-o moves to alt-O where modules had it: open in browser, capture, claude, fonts, github, network and
  youtube, the open files in ps, the files module in repos.
- The menu opens in its list mode; groups is the second mode.

### Fixed

- A long menu description no longer runs into the status column: it is cut to fit, and the two over the width
  (files:locate, sessions) are shorter.

## [0.92.0] - 2026-11-03

### Changed

- Header rows are the default (`FZX_SORTED_SHOW=header`): every sortable module names its columns, the
  sorted one marked with its arrow, and the rows are no longer underlined. `FZX_SORTED_SHOW=rows` brings
  back the underlined column.
- The header row's columns default to `#007e95` (`FZX_HEADER_COLUMN_COLOR`) rather than fzf's header
  color, and the sorted one to bold and underlined `#00d7ff` (`FZX_SORTED_HEADER_STYLE`).

## [0.91.0] - 2026-11-03

### Added

- `FZX_SORTED_SHOW=header` (or `both`): every module that sorts by a column (ps, network, docker, tmux,
  systemd, recent, dirs, logs, git, github, repos, history, claude, cron, browser, packages) shows a header
  row naming its columns, the sorted one marked with an arrow for its direction; with `header` the rows stay
  plain. `rows`, the default, keeps the marking in the rows as before.
- Header row settings: `FZX_HEADER_COLUMN_COLOR` (the other columns; empty keeps fzf's header color),
  `FZX_SORTED_HEADER_STYLE` (default bold) and `FZX_SORTED_HEADER_COLOR` (default `#00d7ff`) for the sorted
  column, `FZX_SORTED_ARROWS` (default `↑ ↓`, empty for none); `FZX_COLORS[header_column]` and
  `[header_sorted]` override them.
- Sort rows take a `desc` flag (the arrow points down); the built-in modules set it where they sort the
  largest or newest first.

### Changed

- ps's and network's header rows use fzf's header color instead of a fixed gray.
- Switching between a mode with a header row and one without restarts fzf.
- The git, network, packages, systemd and tmux sources read the config layers when run on their own, as the
  other modules' sources do.

## [0.90.0] - 2026-11-03

### Added

- shell:completions: every zsh completion binding from zsh-complete, one row per command you have (alt-4:
  all of them) with its provider, function and file; the preview shows where it came from (upstream,
  revision) and the completion code. The list is kept a day, since zsh-complete takes a while to make it:
  alt-R asks again, alt-i shows `zsh-complete status` for the command, ctrl-e edits the file.

## [0.89.0] - 2026-11-03

### Added

- todos: the all mode also lists the TODO.md files your dotbare repository tracks (~/.config/tmux,
  ~/.config/i3 ...) and those of git repositories directly under ~ such as ~/.shell, which ghq does not
  know (`FZX_TODOS_DOTBARE_DIR`, `FZX_TODOS_HOME_REPOS`). ctrl-r rescans, as before.

## [0.88.0] - 2026-11-03

### Added

- bluetooth: alt-s in the all mode is now a toggle that keeps a scan running, so devices show up in the
  list as they are found; it stops when you turn it off, leave the mode or close fzx.

### Fixed

- bluetooth: once a scan had found devices with manufacturer data (common for lamps, sensors and speakers),
  the list showed "no bluetooth controller", since busctl cannot write that data as JSON. Its text form is
  read instead.
- bluetooth: a device name with a tab in it no longer breaks the list's columns.

### Removed

- bluetooth: the blocking scan action and `FZX_BLUETOOTH_SCAN_SECONDS` (the scan toggle replaces them;
  `FZX_BLUETOOTH_SCAN_RUN` sets how long each scan client runs before the next starts).

## [0.87.0] - 2026-11-03

### Added

- cron: with a cached sudo, the all and system modes list every other user's crontab too; ctrl-e edits one
  with `sudo crontab -u`.
- cron: alt-d disables and enables system entries and anacron jobs (the line commented out) and run-parts
  scripts (made non-executable), through a cached sudo; disabled system entries stay listed.
- cron: alt-enter runs system entries, anacron jobs and scripts too, as their user through sudo.
- cron: `CRON_TZ=` lines put the next runs in that zone where the cron daemon honors it (cronie); on
  Debian's cron, which ignores it, the preview says so.

### Changed

- cron: run-now runs your own entries as cron would as well: in your home with only cron's environment
  (HOME, LOGNAME, SHELL, PATH=/usr/bin:/bin, then the crontab's variables), not your shell's.

## [0.86.0] - 2026-11-03

### Added

- firewall: alt-n adds a rule you type (`allow 8080/tcp from 192.168.1.0/24`, with readline and the earlier
  rules on up and down), checked with `ufw --dry-run` before it is applied; alt-I inserts one above the
  focused rule.

### Changed

- The prompt with a history behind docker's alt-E moved into fzx itself, so modules share it.

## [0.85.0] - 2026-11-03

### Added

- browser module: history and bookmarks of every Chrome, Chromium, Brave, Vivaldi and Firefox profile in one
  list (toggles per browser; history newest or most visited first). Enter opens the URLs in the browser and
  profile they came from and closes, ctrl-o opens them and stays, alt-o uses xdg-open. The databases are
  copied first, so a running browser does not get in the way.
- applications module: desktop entries by name with their icon in the preview; enter launches the selection
  detached (gtk-launch) and closes, so `fzx -m applications --popup` bound in the window manager works as a
  launcher. alt-h lists hidden entries too, alt-e edits the desktop file.
- fonts module: fontconfig's families with a sample drawn in each (ImageMagick and chafa), their styles and
  files; alt-m lists monospace families only.

## [0.84.0] - 2026-11-03

### Changed

- Previews no longer wrap long lines: no module asks for wrapping any more, so your fzf setting applies (off
  by default) and your `toggle-preview-wrap` key turns it on.
- alt-w is reserved for that toggle (`FZX_RESERVED_KEYS`): github's "open the search on github.com" and
  repos' "open the remote in the browser" moved from alt-w to alt-W.

## [0.83.1] - 2026-11-03

### Changed

- TODO.md keeps finished items ticked in their section until the whole section is done, then moves the
  section to a `## Completed` checklist at the end; only items dropped undone are deleted.

## [0.83.0] - 2026-11-03

### Added

- The module refresh hook can turn the reload-as-you-type binding on or off (`FZX_REFRESH_CHANGE`).

### Changed

- packages: switching to or from the registry search happens in place instead of restarting fzf; typing
  searches the registries there and filters the list elsewhere, and the header follows.

## [0.82.0] - 2026-11-03

### Added

- sessions: a kept session resumed from the list can move into or out of a split or float (ctrl-^) like any
  other: the list's process adopts it and relaunches it there. While it is open, other terminals see it as
  live and open a copy instead of resuming the same session; once you leave, it is kept again.

## [0.81.0] - 2026-11-03

### Added

- Floats follow the window as popups do: when the tmux window is resized, a float is resized and moved in
  place for the new size (and the `FZX_POPUP_LAYOUTS` entry it now falls in), without restarting fzf.

## [0.80.0] - 2026-11-03

### Added

- files: search and replace from grep mode. alt-s opens a replace screen for the grep term: what you type
  is the replacement (`$1` for a capture group), the rows show each matching line as it would become, and
  the preview shows the line before and after with its context. Enter replaces the selected matches, or
  every match when none are selected, after a question; only those lines change, the files keep their
  mode, and each changed file is backed up first. alt-u (in grep and the replace screen) puts back the
  files of the last replacement, leaving any edited since.

## [0.79.0] - 2026-11-03

### Added

- files: a locate mode, when plocate (or locate) is installed: as you type, the paths its database has
  that hold every word of the query, under the directory, or anywhere with the everywhere toggle (alt-e).
  Hidden and excluded paths follow the files mode's rules, paths deleted since the last `updatedb` are left
  out, and the header says how old the database is.

## [0.78.0] - 2026-11-03

### Added

- files: a multiline toggle (alt-m) for grep mode: matches may span lines (`\n` in the term, ripgrep's
  `-U --multiline-dotall`), each line of a match its own row. Without ripgrep it does nothing.

## [0.77.3] - 2026-11-03

### Fixed

- logs: a followed preview kept running after its pane or popup was closed under fzf (fzf runs previews in a
  process group of their own, so the hangup never reached them), following a quiet log forever. The
  preview now asks fzf's socket every `FZX_LOGS_FOLLOW_CHECK` seconds (2) whether its row still has focus
  and stops, tail and colorizer included, once it does not or fzf no longer answers. The follow action
  (alt-F) is left alone.

## [0.77.2] - 2026-11-03

### Changed

- docs/design.md lists the youtube module in its modules table and drops the stale note about modules
  missing preview layouts (every module has them). TODO.md reviewed: new items from resources/ and this
  week's work, the versions module dropped (asdf is no longer installed).

## [0.77.1] - 2026-11-02

### Fixed

- firewall: with ufw off, the rules mode was empty, since `ufw status` lists no rules then. It now lists the
  rules added (`ufw show added`), marked as not in effect, under a header that says so; delete removes them
  by rule, and the apps mode marks the profiles they name.

## [0.77.0] - 2026-11-02

### Added

- A module refresh hook: `<module>::refresh` in a module's module.sh sets the header and turns fzf's search
  on or off when a mode, toggle or sort changes in place, so modes that differ only in those no longer need
  a restart.

### Changed

- github: mine, starred, issues, pull requests and notifications, and the everywhere toggle, switch in place
  instead of restarting fzf: the header follows the view, and typing filters in the lists and is the query
  in the searches. A ctrl-t filter left on in repos or code is dropped on the way back, as the restart did.

## [0.76.0] - 2026-11-02

### Added

- sessions module: every other fzx session tree with its screens, newest first, marked kept (`--keep`,
  its terminal gone) or live (open in another terminal). Enter resumes a kept session in this terminal and
  opens a live one as a copy (same module, mode, arguments, query, toggles and sort; back returns to the
  list), so two terminals never share one session. alt-x deletes kept trees.

## [0.75.0] - 2026-11-02

### Added

- alt-^ (`FZX_KEYS[popup_toggle]`) moves between a popup and the plain terminal only: from a popup back
  inline, from anywhere else (inline, a split, a float) into the first popup of `FZX_PLACEMENTS`. ctrl-^
  keeps the whole cycle. An empty `FZX_KEYS[popup_toggle]` leaves the key unbound.

## [0.74.0] - 2026-11-02

### Added

- firewall module (ufw): the numbered rules and the application profiles, under a header row with ufw's
  state, default policies and logging. ufw answers only root, so the module reads it through a cached
  sudo; without one the header says to run `sudo -v`, and the profiles still list. alt-x deletes rules,
  alt-a and alt-D allow and deny profiles, alt-e and alt-d turn ufw on and off. Each change runs through
  sudo in the foreground, so it can ask for the password.

## [0.73.0] - 2026-11-02

### Added

- cron module: your crontab and the system's (/etc/crontab, /etc/cron.d, anacron's jobs) with each
  entry's next run, soonest first, and a scripts mode for cron.daily and the other run-parts
  directories. Next runs come from `systemd-analyze calendar`, with cron's rule that a restricted day of
  month or day of week is enough. The preview lists the next five runs. ctrl-e edits (sudoedit at the
  line for system files), alt-d comments an entry of your crontab out or back in, and alt-enter runs one
  now.

## [0.72.0] - 2026-11-02

### Added

- bluetooth module: paired devices (connected first) and every device bluez knows, under a header row with
  the controller's power. Rows show the device's kind, state, trust, battery and address. alt-c connects,
  alt-d disconnects, alt-p pairs (then trusts and connects), alt-t flips trust, alt-x removes, alt-s scans
  (the all mode) and alt-P powers the controller on or off. The preview shows `bluetoothctl info` with the
  services by name.

## [0.71.0] - 2026-11-02

### Added

- music: alt-* rates the selected songs (the queue and an album's or playlist's songs) through
  `musicman edit`, asking for 0 to 5 in half steps with the first song's rating to edit.
- music: alt-t edits the songs' context, mood and picks (`FZX_MUSIC_EDIT_FIELDS`) in an fzf of the values in
  use, from `musicman values` (musicman 1.61 or later). Each value is marked by how many of the songs have
  it, and the ones every song has start selected; enter writes the difference to every song, alt-enter also
  adds the query as a new `field:value`. Previews read the new values right away.

## [0.70.0] - 2026-11-02

### Added

- docker: alt-E runs a typed command in each selected container, under a header naming it, and keeps the
  output on screen. It goes through the container's sh when it has one (pipes and globs work), else runs as
  words. The prompt has readline editing and a history of earlier commands (up and down).
- docker: a df action (actions menu) shows `docker system df` and its per-item `-v` listing in the pager.

## [0.69.0] - 2026-11-02

### Added

- github: a pull request's preview shows its review threads after the timeline, by file and line: a header
  line per thread (`path:line`, outdated, resolved), the last lines of the diff it comments on
  (`FZX_GITHUB_HUNK_LINES`, 4) and its comments with their reactions. Resolved threads show as their header
  line alone. Read through GraphQL and cached with the pull request's last update.

### Removed

- TODO: the tmux marked-pane round trip moved to the tmux config's TODO.md (a tmux key, not an fzx action).

## [0.68.0] - 2026-11-02

### Added

- claude: alt-t opens the project's TODO.md items in the todos module (alt-left comes back).
- todos: `--dir DIR` makes the here mode read the nearest TODO.md from that directory instead of the
  current one (`fzx -m todos -- --dir ~/project`).

## [0.67.0] - 2026-11-02

### Added

- claude: a module for Claude Code projects, over `claude-projects --tsv` from ~/.shell: your projects with
  a CLAUDE.md and every directory Claude has run in, with kind (git, dotbare, plain), version, branch,
  changes, ahead/behind, open TODO items and P1s, the last session and the session count. Modes all, own
  and active (`FZX_CLAUDE_ACTIVE_DAYS`); sort by last session or name. The scan is cached and refreshed in
  the background (`FZX_CLAUDE_TTL`). Enter prints the path; ctrl-o starts Claude Code there (in tmux, a
  window per project named after it), alt-o continues the last session, alt-i shows the full
  `claude-projects show` card, alt-l and alt-d open the git and files modules on it. The preview shows git
  state, the top TODO items and the newest sessions' titles and prompts.
- zsh: `fzx-claude-widget` cds into a Claude Code project (unbound by default, `FZX_ZSH_KEYS[claude]`).

## [0.66.1] - 2026-11-02

### Added

- docs: a README: what fzx is, requirements, install, use, the modules, where the docs are.

### Changed

- docs: PLAN.md, the brief the project started from, moved to `docs/brief.md` as history.

### Fixed

- github: comment and review headers in issue and pull request previews are lines of their own (a rule
  with the author, association, verdict and date, `FZX_COLORS[github_author]`) instead of `###` headings, which
  a body's own headings looked like.
- actions menu: no enter mark on the default action when the module binds enter itself (`tasks --paste`,
  where enter pastes).
- tasks: a just recipe documented by several comment lines shows them all, not just the last one
  (a `[doc]` attribute still wins).
- stats: `fzx stats` works with an awk that has no `strftime` (mawk before 1.3.4): the dates come from
  date(1) then.

## [0.66.0] - 2026-11-02

### Added

- git: alt-x (drop) in branches deletes remote branches too, on their remote (`git push REMOTE --delete`,
  one push per remote). Local and remote ones are asked about separately, so a mixed selection never
  pushes a delete under the local question.
- Action rows take an `asks` flag: the action asks its own questions on the terminal (listed as asking
  first in f1 and the actions menu; fzx asks nothing). `fzx::confirm` reads `FZX_TTY` when set.

### Changed

- github: issue and pull request previews in the style of octo.nvim: the state as its icon and word in its
  color, labels as chips in their GitHub colors, the review decision with an icon (approved, changes
  requested, review required), reactions under the body and each comment, and the comments and a pull
  request's reviews in one timeline, each under a heading with its author, the author's association with
  the repository, the review's verdict and the date. Previews cached before this fetch again once.

### Fixed

- github: after alt-7 (everywhere) the issues and prs header kept naming the repository; the toggle now
  restarts fzf (query kept) and the header names the list's scope, with the key back to the repository.

## [0.65.0] - 2026-11-02

### Added

- youtube: the preview shows the video's thumbnail (chafa; fetched once with curl into the cache;
  `FZX_YOUTUBE_THUMBS=0` leaves it out).
- youtube: alt-F lists the formats of the video under the cursor (resolution, fps, codecs, size, bitrate),
  best first; enter or alt-d downloads the selected ones: a video and an audio format are merged, a
  video-only format alone gets the best audio, audio-only formats go to the audio directory. alt-d in the
  search results downloads the videos at their best (`FZX_YOUTUBE_VIDEO_DIR`, else the XDG videos
  directory).
- logs: a dot before each file in the color of its age (`FZX_LOGS_AGE_DOT`; "" leaves it out).
- logs: the preview follows the log while its row has focus (`FZX_LOGS_PREVIEW_FOLLOW=0` for a snapshot).
- logs: files and container logs are colored by `FZX_LOGS_COLORIZER` (ccze -A by default; grcat works too),
  in the preview and when following; journals keep systemd's colors. A unit's preview pins the top of its
  `systemctl status` above the journal (`FZX_LOGS_STATUS_LINES`, 8); entering or leaving units mode
  restarts fzf.
- ps: top mode, every process reloaded every `FZX_PS_TOP_INTERVAL` seconds (2 by default); the cursor and
  the selection stay on their pids as the rows reorder.

### Changed

- ps: PIDs are right-aligned like the other numeric columns.

## [0.64.0] - 2026-11-02

### Added

- capture: alt-o in urls mode opens the selected URLs in the browser.
- capture: ips mode also finds IPv6 addresses, with their zone (`%eth0`) and prefix length; code such as
  `fzx::cb`, MAC addresses and times are left out.
- capture and tmux buffers: ctrl-e edits the selection in `$EDITOR` before pasting it into the origin
  pane; emptying the text (or quitting with `:cq`) pastes nothing.
- tmux keys: alt-enter runs the binding under the cursor as if its key were pressed, after fzx (and its
  popup) has closed. Copy-mode bindings are refused, and bindings that kill something ask first unless
  they already use tmux's confirm-before.

## [0.63.0] - 2026-11-02

### Added

- music module: MPD's queue, artists, albums and playlists through mpc. Enter goes from an artist to their
  albums to an album's songs (and from a playlist to its songs), each a child session that back returns
  from; enter on a song plays its album or playlist from there. Play, add, play next, remove, delete
  playlists, clear and save the queue, and play/pause, next and previous. The preview shows the cover,
  the song's tags, musicman's rating, grouping, mood and context when musicman is installed, and the
  player's state in the queue.

## [0.62.0] - 2026-11-02

### Added

- packages: snap-available and flatpak-available list the snap store's names and the flatpak remotes'
  applications to install from; a search mode asks crates.io, npm and rubygems.org as you type (and PyPI
  for an exact name), with a toggle per registry. Packages that are not installed are previewed from the
  network, cached a day each. Install handles snaps that need --classic and installs flatpaks from their
  remote.

### Changed

- packages: remove asks first itself for every manager but apt, which lists what else it would remove and
  asks on its own (no more double prompt); purge leaves the asking to apt.

## [0.61.0] - 2026-11-02

### Added

- packages module: installed packages of apt, snap, flatpak, pipx, cargo, pnpm and gem (a mode for each
  manager on PATH), apt's available and upgradable packages (cached until apt's lists change), with
  install, upgrade, remove and purge (sudo where the manager needs it) and previews read locally.

## [0.60.1] - 2026-11-02

### Changed

- Actions menu: the reload mark sits a space after the run icon (Nerd Font glyphs drew over each other) in
  a dimmer teal, and the preview lists each flag on its own line with what it means.

## [0.60.0] - 2026-11-02

### Added

- tasks: `--paste PANE` makes enter paste the task's command line into a tmux pane without submitting it
  (`cd DIR && CMD` for another repository's task; several tasks joined with `&&`), and alt-x runs it in
  place. The tmux config binds alt-t to the tasks module in a popup with it.
- tasks: the preview highlights the definition in its file's language (package.json as JSON, Makefile,
  Taskfile YAML, cargo and pyproject TOML; just recipes as bash) and the command line as bash.
- The actions menu (ctrl-\) is drawn in color: an icon for how each action runs (in the terminal, in the
  background, in fzf's place, asking first) with a reload mark, names in bold and fzx's own built-ins
  dimmer, keys as keycaps, ⏎ on the default action; the preview colors the key, the flags and the
  arguments. Colors in `FZX_COLORS[actions_*]`, icons in lib/icons.sh (`action_*`).

### Changed

- A module whose opts hook binds enter itself keeps it: its default action no longer takes enter over.

## [0.59.0] - 2026-11-02

### Added

- ctrl-_ (what ctrl-shift-_ and ctrl-/ send) also selects the next sort, next to f12; it takes ctrl-/ from
  fzf's toggle-wrap-word.
- The sorted column's look is configurable: `FZX_SORTED_STYLE` takes decorations (bold, dim, italic,
  underline, blink, reverse, overline, underdouble, undercurl, underdotted, underdashed) and
  `FZX_SORTED_UNDERLINE_COLOR` the underline's color (#rrggbb or 0-255). Setting `FZX_COLORS[sorted]`
  directly still wins.

### Changed

- The sorted column is drawn with a dim gray (#6e6e6e) dashed underline instead of a plain underline.
- Markdown previews no longer use glow: the user's viewer, else nvcat, else bat.

### Fixed

- tmux lists and the keybindings preview strip SGR sequences with colons (`4:5`) too.

## [0.58.0] - 2026-11-01

### Changed

- The prompt shows the current mode's icon (`FZX_ICON_MODES`, for example files:grep and glyphs:emoji)
  instead of the module's, and follows in-place mode switches (alt-0 / alt-9).

## [0.57.0] - 2026-11-01

### Changed

- Preview layouts for colors, dirs, docker, git, keybindings, logs, man, network, ps, recent, shell,
  systemd, tasks, tmux and youtube, tuned to what each shows: long lines (logs, diffs, unit status, pane
  captures) keep the preview below until the terminal is wide, short details (colors, tasks, keybindings)
  move it to the right early, and logs keeps it below at every width. Checked at 80, 120 and 200 columns.
- logs, git, docker, systemd, tmux and man open in larger popups than the default (95% by 90% from 140
  columns, 90% by 85% from 220).

## [0.56.0] - 2026-11-01

### Added

- Popups follow the tmux window: when the window is resized, an open popup is reopened at the size its
  module's `FZX_POPUP_LAYOUTS` calls for at the new width (and for the new size, with percentages), keeping
  the query and position. A drag reopens it once, after the size has held for `FZX_RESIZE_SETTLE_MS` (300).
  Before, a popup stayed at its old size when the window grew and was clipped when it shrank.

## [0.55.0] - 2026-11-01

### Added

- Popup geometry per module: a plain popup or float is sized by `FZX_POPUP_LAYOUTS`, `MINCOLS:SPEC`
  entries (`--popup` syntax) picked by the width of the whole tmux window, not the calling pane, since the
  popup covers its splits. Modules can set their own in `config.sh`; the default is `center,100%` below
  140 columns, `center,90%,85%` to 220 and `center,80%` above. Moving to another module in a popup opens
  it at that module's size.

### Changed

- `FZX_POPUP_OPTS` and `FZX_FLOAT_OPTS` are empty by default. When set, they are one fixed size that wins
  over every module's layouts, so a size set in your config.sh keeps applying everywhere.

## [0.54.0] - 2026-11-01

### Added

- audio: a new module for outputs, inputs, playing streams and media players, through pactl (PulseAudio
  or PipeWire) and playerctl. Enter makes an output or input the default, plays or pauses a player, or on
  a stream opens the outputs to move it to. alt-up and alt-down change the volume (capped at
  `FZX_AUDIO_MAX`), alt-m mutes, alt-n and alt-p skip tracks. The preview shows a device's channels, port,
  bus and codec and what plays on it.

## [0.53.0] - 2026-11-01

### Added

- glyphs: a new module for picking characters. Nerd Font glyphs by name (Nerd Fonts 3.5.1, shipped with the
  module; alt-U downloads the latest names), named Unicode characters with their block, the Unicode blocks
  (enter opens one), and emoji by name with their group. Enter prints the glyph; alt-c, alt-n and alt-e
  copy its code points, name or `\u` escape. The preview shows the glyph, its codes, UTF-8 bytes and HTML
  reference, and a grid of its neighbours. Replaces ~/.shell's nerdfont-symbols, unicode-symbols and
  unicode-all; the Unicode modes read the unicode-data package's files.

## [0.52.0] - 2026-11-01

### Added

- colors: a 16 mode, the terminal's own colors (30-37 and 90-97) in normal, bold, faint and inverted, with
  the background twin, the 256-color index and every attribute in the preview (from ~/.shell's colorcodes).
- colors: the names preview ends in a true-color gradient: banding means the terminal or tmux maps true
  color to the 256 palette (from ~/.shell's termcolors_16).

## [0.51.0] - 2026-11-01

### Added

- github: a repository's hub (`github:repo --repo OWNER/REPO`, else the repository here), opened with ctrl-o
  on any repository row: its files, open issues, open pull requests and workflow runs, with their counts and
  the last run's state; enter or ctrl-o opens the row's list. The preview shows the README, the first issues
  or pull requests, or the latest runs.
- github: workflow runs (`github:runs`), latest first, with their state, workflow, branch, event, age and
  duration; the preview lists the run's jobs and a failed job's failed steps. alt-l shows the log (only the
  failed jobs' for a failed run; a running one is watched), alt-R reruns (a failed run's failed jobs), alt-x
  cancels (asks first).

### Changed

- github: ctrl-o on a repository opens its hub instead of its files (the hub's first row).

### Fixed

- Navigating to a hidden mode (a drill-down such as github's files) with the same arguments as another
  screen of that module opens a session of its own instead of reusing the other one, whose modes it lacks.

## [0.50.0] - 2026-11-01

### Added

- history: a command over several lines is drawn over several lines, under the command column, instead of
  joined by ↵: up to `FZX_HISTORY_MAX_LINES` (4) of them, then "… +N lines" (the preview has all of it).
  `FZX_HISTORY_MULTILINE=0` joins them again.
- `FZX_READ0=1` for modules whose items are NUL-terminated and may span lines: fzf reads them with
  `--read0 --highlight-line` and the callbacks count items by NUL.

### Changed

- history's cache moves to `$FZX_CACHE_DIR/history/*.v2.rows`; the old files are removed on the first run.

## [0.49.2] - 2026-11-01

### Fixed

- history: a run that exited 130 (ctrl-c, or esc in fzf and fzx) or 141 (a closed pipe) is interrupted, not
  failed: it gets an icon of its own instead of red, the failed toggle leaves it out, and the preview counts
  it apart and leaves it out of the success rate. `FZX_HISTORY_INTERRUPTED` sets the codes.

## [0.49.1] - 2026-11-01

### Changed

- logs and systemd have test files of their own (test/logs.bats, test/systemd.bats), covering their
  previews, every action, the menu entries and summaries, and the bindings under fzx.

## [0.49.0] - 2026-11-01

### Added

- history: rows show how long ago the latest run was (fading with age), its duration (yellow over a minute,
  red over five), the host in global mode (other hosts colored), and the command colored by its parts
  (command words, options, quoted text, variables, operators). Only the command is searched.
- history: the succeeded toggle (alt-s), the runs toggle (alt-a: every run, not one row per command) and
  the frecent sort (runs weighted by how recent they are).
- history: alt-c puts `cd DIR && COMMAND` on the command line, the directory it last ran in; ctrl-y copies.
- history preview: the success rate, the median duration and the last 8 runs (when, status, duration, host,
  directory).
- history: host and global keep their rows in `$FZX_CACHE_DIR/history` and read only the runs added since,
  so the list starts showing at once.
- zsh: `FZX_ZSH_HISTORY_MODE` picks the history widget's first mode.

### Changed

- history: global (every host) is the default mode, of `fzx -m history` and of the zsh widget, which no
  longer follows `SHELL_HISTORY_SCOPE`. The menu lists every host's history and this machine's.

## [0.48.0] - 2026-11-01

### Added

- files: a trash action (alt-x, confirmed) for files and directories, through trash-put or else gio trash;
  in grep mode it trashes the files of the selected matches. Offered only when one of the two is installed.

## [0.47.0] - 2026-11-01

### Added

- ps: trace (alt-t, strace of every call) and trace-errors (alt-T, failing calls only) follow the process and
  its threads until ctrl-c; through sudo unless ptrace allows tracing it directly.
- ps: alt-o opens the process's open files (the network module's files mode).
- ps: sudo-term and sudo-kill (from the actions menu) signal other users' processes, asking sudo for the
  password.

### Changed

- ps: term and kill retry a process that is not yours through `sudo -n` (a cached sudo); when that fails
  too, term says why in the footer.

## [0.46.0] - 2026-11-01

### Added

- systemd: timers and sockets modes, both managers in one list: a timer's next and last run and the unit it
  activates, a socket's addresses. The journal action on a timer or socket follows the unit it activates.
- systemd: a reload action (alt-L, reload-or-restart) and daemon-reload (from the actions menu, once per
  manager of the selection).
- systemd: the files toggle (alt-u) lists static, masked, generated and alias unit files as well.

### Fixed

- systemd lists unit files that are not loaded (disabled, or enabled but never started), so they can be
  started and enabled from fzx; they sort last by state. Template units are left out.

## [0.45.1] - 2026-11-01

### Added

- `just test-live` (test/live.bats, opt-in with `FZX_TEST_LIVE=1`): the docker module's containers, volumes,
  networks and previews and the systemd module's user-unit actions run against the real daemon and user
  manager, with throwaway fzx-live-* objects removed afterwards. Nothing is pulled.

## [0.45.0] - 2026-11-01

### Added

- The menu has two modes. `groups` (the default) lists the five most used entries first under "recent"
  (from the usage stats, recent use weighing most), then the rest under group headers (files, shell,
  development, system, terminal, other), most used first. `list` is the old flat list in module order:
  `fzx -m menu:list`, or alt-0 / alt-9 in the menu. Headers vanish while typing a query; enter on one moves
  down. Settings: `FZX_MENU_RECENT`, `FZX_MENU_GROUPS`, `FZX_MENU_HALF_LIFE_DAYS`, `FZX_MENU_STATS_DAYS`,
  a module's `FZX_MENU_GROUP`, `FZX_COLORS[menu_group]`.

## [0.44.0] - 2026-11-01

### Added

- zsh: `fzx-menu-popup-widget` opens the menu in a tmux or Zellij popup (inline elsewhere) and inserts what it
  returns, like the menu widget. Unbound by default; bind it with `FZX_ZSH_KEYS[menu-popup]`.

## [0.43.1] - 2026-11-01

### Added

- docs/design.md: a new-module checklist (components, previews and their layouts, icon and menu color,
  menu entries and summaries within their timeouts, tests, docs), with the modules still missing parts.

## [0.43.0] - 2026-11-01

### Added

- Copying says so in the footer: under fzx, the copy and copy-line actions show "copied ITEM" (or "copied
  N items") for `FZX_NOTIFY_SECONDS` (2), then the component line comes back. A failure shows its first
  error line instead (no clipboard tool, say).
- The action flag `notify` does the same for a module's own actions ("✓" and the action's description);
  history's copy, shell's value copy (alt-y) and the colors module's hex, SGR and escape copies use it.
- `FZX_COLORS[notify_ok]` and `[notify_fail]` color those messages.

## [0.42.1] - 2026-11-01

### Changed

- Colors move off bright yellow toward white, aqua and turquoise: the dirs, tasks and logs icons, files'
  dirs mode, tasks' python runners and tmux option values. The network module's middling signal and
  github's pending checks are a muted tan. GitHub stars stay gold.
- Highlighted backgrounds are dark tints now: selected items in the `round` and `triangle` component
  styles (`FZX_COLORS[pill_on]` 24, text 195 instead of a bright blue fill) and github's code matches
  (dark teal instead of yellow).

## [0.42.0] - 2026-11-01

### Added

- `FZX_COMPONENT_STYLE=icon`: the component line with on/off markers on the toggles; `FZX_TOGGLE_ICONS`
  picks them, `switch` (the icon set's) or `dot` (● / ○).

### Changed

- The component line's style setting is `FZX_COMPONENT_STYLE` now, and `bubble` is called `round`; the old
  `FZX_HEADER_STYLE` and `bubble` still work.
- `minimal`, the default, draws toggles without markers (their color shows the state), and so do `round`
  and `triangle`; the sort keeps its icon in every style.

### Fixed

- With `FZX_ICONS=none` the sort read `↓name`; it has its space now.

## [0.41.0] - 2026-11-01

### Added

- Toggles flip with alt-1 .. alt-8 as well, numbered by their order in `components.tsv` (alt-9 and alt-0 stay
  the mode keys). A number that another component row or an `FZX_KEYS` entry already has is skipped;
  `FZX_TOGGLE_DIGIT_KEYS=0` turns the numbers off.

## [0.40.0] - 2026-10-31

### Added

- `files` grep mode: ctrl-t (`FZX_KEYS[files.filter]`) switches from grepping as you type to filtering the
  matches with fzf, the grep term frozen and shown in the header (reloads and toggles keep grepping it);
  ctrl-t again puts the term back in the query and greps.

## [0.39.0] - 2026-10-31

### Changed

- Markdown previews use nvcat instead of mdpreview (then glow, then bat), in the files module, `fzx preview`
  and the github and todos previews alike.
- Files that `nvcat-dispatch --print` claims (kitty, tmux, systemd units, justfiles, *.conf and the other
  formats bat has no syntax for) preview through nvcat with their filetype; a grep hit's line stays on bat,
  which highlights it.
- Files over `FZX_PREVIEW_NVCAT_MAX_LINES` source lines (300) skip nvcat and preview with bat: nvcat stops
  at 1000 screen rows and failing there took seconds.
- Every module preview (github, history, logs, man, shell, todos) renders through one set of renderers
  (lib/render.sh): `FZX_PREVIEW_VIEWERS` applies to their markdown, and `NO_COLOR` turns bat's colors off
  everywhere.

### Removed

- `FZX_GITHUB_MARKDOWN`: set a markdown viewer in `FZX_PREVIEW_VIEWERS` instead (`markdown=glow`).

## [0.38.2] - 2026-10-31

### Fixed

- The free keys on the f1 page include every key fzf can bind: ctrl-space, ctrl-\, ctrl-], ctrl-^,
  ctrl-/, ctrl-alt-a..z, alt- with punctuation (- _ = . , / ; ' ]) and ctrl/alt/shift with the
  navigation keys (arrows, home, end, page-up, page-down, delete). The grid shows the punctuation keys too.
- A key bound under one of fzf's synonyms (ctrl-_, ctrl-6, ctrl-backspace, alt-backspace) counts as taken
  under its other name.
- Free key rows in the glyph style wrap at the preview's width instead of early.

## [0.38.1] - 2026-10-28

### Fixed

- A run ended by a closed terminal (SIGHUP) or SIGTERM records its `exit` row (`hangup`, `term`; counted
  as aborts in `fzx stats`); before, only the cleanup ran.
- `persist=none` sources record their line count in stats (a copy of the stream is counted).
- A float is the size a popup is for the same options: the spec sizes the inside, the border is added.
- Previews of a line that is not a path try its first field (`path  size  date` listings); with
  ~/.config/fzf/fzfrc passing the whole line, paths with spaces preview in plain fzf.

### Added

- `fzx gc` rotates the log to `fzx.log.1` once it passes `FZX_LOG_MAX_KB` (1024).

## [0.38.0] - 2026-10-28

### Added

- File previews by type (lib/preview.sh), shared by the files module and plain fzf: `fzx preview PATH`
  (~/.shell/scripts/fzf-preview runs it). Besides code (bat) and images (chafa, now with a size line):
  markdown through mdpreview, mp3 tags (named, in a fixed order, cover summarised, under the duration and
  bitrate), audio and video through mediainfo, PDFs (first pages as text), archives and .deb listings,
  compressed files (decompressed and highlighted), JSON through jq, SQLite tables and schema, certificates
  through openssl (private keys are named, never shown), office documents and epub through pandoc, and a
  hex dump for other binaries.
- Grep hits (`path:line:col:text`) preview the file at that line, also from plain fzf.
- `FZX_PREVIEW_VIEWERS` picks the command per type or file-name glob (`markdown=glow -s dark;*.log=lnav`),
  `FZX_PREVIEW_TEXT` the text viewer.
- `FZX_PREVIEW_DEBUG=1` starts each file preview with how the file was detected, what drew it and how long
  it took; the same goes to the log at debug level.
- `fzx preview` in the zsh completion.

### Changed

- The files module's directory tree, images and text come from the shared previewer; directories show
  hidden entries two levels deep as before.

## [0.37.0] - 2026-10-28

### Added

- The `shell` module (menu: `shell`, `shell:aliases`, `shell:functions`, `shell:params`): commands on PATH
  and zsh's builtins and reserved words, aliases, functions and parameters. The preview shows a command's
  locations and its tldr or man page (a builtin's zshbuiltins entry), an alias's definition and what it
  runs, a function's definition, and a parameter's whole value (arrays and associations an element a line,
  `*PATH` values a directory a line).
- Values of parameters whose names look secret (`FZX_SHELL_SECRETS`: TOKEN, SECRET, PASSWORD, `_KEY`, ...)
  are masked and never written to disk; the `reveal` toggle (alt-3) shows exported ones.
- Actions: ctrl-e opens a function's file at its definition (or a command's script) in $EDITOR, alt-n the
  tldr or man page in the pager, alt-y copies parameter values.
- zsh: `fzx-shell-widget` (alt-s) dumps the shell, so its current aliases, functions and parameters show,
  and inserts the picked names; shell/fzx.zsh also dumps the shell at the first prompt
  (`FZX_ZSH_NO_SHELL_DUMP=1` turns both off).

## [0.36.0] - 2026-10-28

### Added

- github: a `notifications` mode (menu: `github:notifications`) with your unread notifications, the latest
  50; the `read` toggle (alt-8) adds read ones. Each row shows an unread mark, the subject's type, the
  repository, the title, why you got it and its age, and links to the subject's page: an issue's or pull
  request's preview and actions (checkout, comment, close, reopen) work on it.
- github action alt-u: mark the selected notifications read.

## [0.35.1] - 2026-10-28

### Fixed

- github issues and prs involving you: repository names longer than the column (32) are cut with "…", so
  the rest of their row lines up with the others.
- github previews rendered with glow (READMEs, issues, pull requests) no longer hang when the preview's
  stdin is an open pipe: glow 3 reads stdin even when given a file.

## [0.35.0] - 2026-10-28

### Added

- github: `issues` and `prs` modes (menu: `github:issues`, `github:prs`). They list the repository you are
  in (from its origin remote), or `--repo OWNER/REPO`'s; outside a GitHub repository, or with the
  `everywhere` toggle (alt-7), the ones involving you anywhere. Open ones by default; the `closed` toggle
  (alt-6) adds closed and merged ones. Rows show a state icon, the labels in their GitHub colors, the
  author and age, and for a repository's pull requests their size and review decision.
- github preview of an issue or pull request: its details, a pull request's branches, size, review and
  checks, then the body and comments rendered as markdown (cached until the item changes).
- github actions on issues and pull requests: alt-k checkout (`gh pr checkout`, or a branch for an issue,
  in the repository here or its ghq clone), alt-m comment in $EDITOR, alt-x close and alt-X reopen (both
  ask first).
- `FZX_GITHUB_ISSUES_TTL` (2m): how long issue and pull request lists are kept; their actions drop them.

## [0.34.1] - 2026-10-27

### Changed

- tasks: the menu's three tasks entries have colored icons of their own (here, chosen projects, every
  repository) and the prompt shows the tasks icon; colors are `FZX_COLORS[tasks_icon]`,
  `[tasks_icon_repos]` and `[tasks_icon_all]`.

## [0.34.0] - 2026-10-27

### Added

- tasks: each row shows its runner (make, just, npm, go-task, cargo, pdm/poe/hatch) as a colored Nerd Font
  icon before the runner's name, and the projects mode counts tasks by icon. Colors are
  `FZX_COLORS[tasks_kind_<runner>]`; with `FZX_ICONS=unicode` or `none` the rows are as before.

## [0.33.1] - 2026-10-27

### Fixed

- tmux 3.4 (no `list-keys -F`): the keys mode shows the bindings' notes again (`list-keys -N`).
- CI passes: it installs fzf (0.74.5), tmux and sqlite3, and the tests no longer depend on where
  ripgrep is installed or on SIGPIPE being delivered.

## [0.33.0] - 2026-10-27

### Added

- The tasks module (`fzx -m tasks`): make targets, just recipes, package.json scripts, Taskfile tasks,
  cargo aliases and pdm, poe and hatch scripts of every repository, named `project:task`. Enter runs the
  task in its repository, alt-enter asks for arguments first, ctrl-t picks tasks into the default view
  (which also lists the tasks of the repository you are in), and the projects mode chooses the
  repositories the repos mode lists. The scan is cached for `FZX_TASKS_TTL` (1h) and refreshed in the
  background.

### Changed

- `just test` runs the test files in parallel (`bats --jobs`, one per CPU) when GNU parallel is
  installed; `FZX_TEST_JOBS=1` runs them one after another.

## [0.32.0] - 2026-10-27

### Added

- The network module (`fzx -m network`): listening ports and established connections with their
  processes, interfaces, routes, wifi networks and mDNS services. ctrl-x stops the process on a port
  (through sudo when it is not yours), ctrl-o lists its open files, alt-c and alt-d connect and disconnect
  wifi, alt-s scans again, alt-o opens web services; alt-u runs ss and lsof as root when sudo is cached.

## [0.31.0] - 2026-10-27

### Added

- `FZX_APPLICABLE_TIMEOUT` (default 2s): a module whose menu entries take longer than this to check is
  left out of that menu listing and logged, so one slow check (a hung docker daemon) cannot hold up the
  menu. Each module's listing time is logged at the debug level.

### Changed

- The menu lists every module at once instead of one after another, and checks that cost a request
  (docker's daemon, gh's keyring token, git's work tree, git's and capture's summary keys) run once per
  module instead of once per entry: opening the menu takes about half the time it did.
- `<module>::summary_key` takes no target: it is asked once per module and listing.

## [0.30.0] - 2026-10-27

### Added

- The capture menu entries have summaries: how many lines, URLs, paths, words, hashes and addresses the
  active pane holds.
- A module's manifest can define `<module>::summary_key`: more state to key its menu summaries on than
  the directory.

### Fixed

- git's menu summaries no longer stay stale for up to five minutes after a commit, stage, branch switch,
  fetch or stash: they are keyed on HEAD and on when the index and refs changed. (Edits not yet staged
  still wait for `FZX_SUMMARY_TTL`.)

## [0.29.0] - 2026-10-27

### Added

- Several keys for one action: `FZX_KEYS` values and component row keys take a comma list
  (`FZX_KEYS[back]="alt-left,ctrl-bspace"`); each key shows in f1 and is checked on its own.
- f1 pressed again shows the keys as a grid: a row per modifier (ctrl, alt, alt-shift, shift, ctrl-alt,
  ctrl-shift and none), every key fzf accepts with it, colored by who binds it (this screen, fzx, your
  options, fzf) and dim when free. A third press brings the list back. (fzf has no shift-f1.)
- `FZX_KEY_STYLE`: keys shown as `full` (fzf's names, the default), `short` (`^X`, `M-left`) or `glyph`
  (`⌃X`, `⌥←`) in f1, the grid and the menu preview.
- f2 lists every `FZX_*` parameter with the module's config loaded, arrays one element per row.

### Changed

- f1 opens with the components (modes, toggles, sort orders, actions), then the keys.
- In the actions menu, its own key (`ctrl-\`) goes back to the screen it was opened from.

## [0.28.0] - 2026-10-27

### Added

- Sort orders (f11/f12) in more modules: docker containers (state, name) and images (created, size, name);
  tmux sessions, windows and panes (tmux's order, last active, name); systemd (name, or failed and running
  first); recent (the tool's ranking, or path); dirs bookmarks (name, path); logs files (newest, largest,
  name); git branches (last commit, name); github mine and starred (as listed, most stars, name).
- The column a list is sorted by is underlined (`FZX_COLORS[sorted]`, added to the column's own color),
  header included: ps, docker, tmux, systemd, recent, dirs, logs, git branches, github, repos and history.
  The query still matches the whole line.
- tmux sessions, windows and panes show how long ago they were last active; logs files show their size.
- A sort row's description can be scoped by mode, as actions are (`branches: last commit first`): the
  order then exists only in those modes, and a mode without one has no sort.

### Changed

- ps's tree mode has no sort orders: f11/f12 do nothing there and the footer shows none.

## [0.27.0] - 2026-10-27

### Added

- `fzx --version` (`-V`) prints the version; the f1 help page shows it in its first line.
- The menu's preview is styled: the entry's icon and target, its description and summary, the module's
  modes (the entry's marked), toggles, sort orders and actions with their keys (actions described for
  the entry's mode), how often the module was opened and how its runs ended, then the command it runs.
- A mode row in components.tsv can be flagged `nopersist`: under a `FZX_PERSIST=cache:<ttl>` module its
  data stays with the session.

### Fixed

- `files:grep` no longer opens with the previous search's hits under an empty prompt: its rows follow the
  query, so the mode is flagged `nopersist` and is no longer written to the 5-minute files cache.
- `fzx --version` used to fall through to fzf and fail.

## [0.26.0] - 2026-10-27

### Added

- zsh completion: `fzx completion zsh` prints a `#compdef fzx` function for the commands, the options,
  `-m module[:mode]` with each module's and mode's description, and session ids. It asks the new
  `fzx _complete targets|modules|sessions` while completing, so new modules need no new script.
- Repository links (lib/links.sh): `FZX_REPOS_LINKS_DIR` (default `~/git` when it exists) holds a link per
  ghq repository named after it. The repos module's new `links` action and the shell's
  `repos [--dry-run]` bring it up to date (dead links removed, shared names reported); every clone fzx
  makes adds its link.
- zsh (`shell/fzx.zsh`): `clone REPO...` clones with ghq (anything ghq takes; your GitHub repositories over
  ssh, `FZX_GITHUB_CLONE_SSH`) and links; `repos --clone-missing` first clones your GitHub repositories
  that are not here yet. `FZX_ZSH_NO_REPOS=1` leaves both out. These replace ~/.shell's repoman.
- github: repository rows mark the ones cloned here; the `missing` toggle (alt-5) keeps the others.
  alt-c clones your own repositories over ssh and links every clone.

## [0.25.0] - 2026-10-27

### Added

- github: `mine` (your repositories, or `--owner NAME`'s, last pushed first) and `starred` modes, which fzf
  filters as you type. Toggles keep private or public repositories, sources or forks only, in every
  repository list (alt-1 to alt-4).
- github actions: alt-s stars the selected repositories (unstars them in `starred`), alt-F forks one to
  your account (asks first), alt-e opens a repository's settings page.
- github: alt-p searches the code of the repository under the cursor (in code mode it narrows the current
  search to that repository); ctrl-t filters a search's results with fzf instead of searching, and back.
- github: GitHub's emoji shortcodes in descriptions show as the emoji.
- The menu's github entries: GitHub's status when it is not fine, this repository's open PRs and issues,
  unread notifications and the searches left; how many repositories and stars you have.
- The debug view (f2) shows a module's own section when its preview.sh defines `<module>::debug`; github
  lists every API rate limit there.

### Changed

- github: a code query of qualifiers alone (such as alt-p's `repo:o/r`) asks for words to look for instead
  of spending one of the ten code searches a minute on a list of arbitrary files.

### Fixed

- github: GitHub's search sometimes answers an empty list for a query that has results; an empty answer
  is no longer kept for an hour.

## [0.24.0] - 2026-10-27

### Added

- github module (`fzx -m github[:code]`), through gh: repository and code search, where enter runs the
  query (GitHub qualifiers such as `language:go stars:>100` work) and an empty query lists the mode's recent
  searches. Previews show a repository's details and README (glow when installed), a code hit's matching
  fragments with the matches highlighted and then the whole file. ctrl-o browses a repository's files
  (`github:tree`, at the commit a code hit came from). Actions: open in the browser, clone with ghq,
  fetch files and directories, open a read-only copy in $EDITOR, open the search on github.com, copy.
  Searches are cached per query for an hour, trees and file contents by their sha. In the menu: the
  searches left this minute.
- zsh (`shell/fzx.zsh`): `ghs [query]` and `ghsc [query]` open the repository and code searches;
  `ghfetch URL... [--dest DIR]` downloads a file, or a directory under its own name, from a github.com or
  raw.githubusercontent.com URL (a branch with slashes works), and clones a repository's URL with ghq.
  `FZX_ZSH_NO_GITHUB=1` leaves them out. This replaces ~/.shell's gitman.
- Icons for stars, forks, issues, archived and repositories (lib/icons.sh).

## [0.23.0] - 2026-10-27

### Added

- Every module has an icon in the menu, each in its own color (`FZX_COLORS[<module>_icon]`). A mode that
  opens a different list can have its own icon and color (`FZX_ICON_MODES[mode]`,
  `FZX_COLORS[<module>_icon_<mode>]`): files, files:dirs and files:grep now differ.
- Menu summaries for tmux (sessions and how many are attached, windows across sessions, panes across
  windows, buffers, key bindings across tables), keybindings (zsh from the saved dump, tmux, fzf yours and
  the defaults), recent (every mode), man (commands, pages, tldr pages), todos (open, urgent and overdue
  items, across files in todos:all), logs (log files), files:grep (the files a search reads and their
  size) and dirs:bookmarks.

### Fixed

- The todos menu entry finds TODO.md the way the module does (the nearest one up to the repository's top),
  not only at the top.

## [0.22.0] - 2026-10-27

### Changed

- Sorting is on in every module: actions, capture, colors, dirs, docker, git, logs, recent (g, v), repos,
  tmux, todos and youtube turned it off to keep their order (frecency, recency, priority, the screen).
  They now sort with `--tiebreak=index`, so the best matches rise to the top and equal matches keep that
  order; with no query the list shows as before. Only ps's tree mode keeps sorting off.

## [0.21.0] - 2026-10-27

### Added

- keybindings module (`fzx -m keybindings[:tmux|:fzf]`): zsh bindings in every keymap with readable keys
  (`ctrl-x ctrl-e`, `alt-f`, `up`), zle's description of each standard widget (from zshzle(1), cached)
  and, for your own widgets, the comment above their function; tmux bindings through the tmux module;
  fzf bindings, yours first. The zsh preview lists every key bound to the widget and what the same key
  does in each keymap. Enter prints `bindkey -M` lines, ready for a zshrc.
- shell/fzx.zsh dumps the shell's bindings for it (`fzx-keys-dump-file`) at the first prompt and whenever
  an fzx widget runs, in the background; `FZX_ZSH_NO_KEYS_DUMP=1` turns that off. Without a dump younger
  than `FZX_KEYBINDINGS_ZSH_TTL` (a day) the module asks an interactive zsh (`zsh -ic`, about a second).

## [0.20.1] - 2026-10-27

### Fixed

- The menu tests found the fixture's entries by position, which every real module named before "counter"
  (colors) broke; they find them by id now.

## [0.20.0] - 2026-10-27

### Added

- colors module (`fzx -m colors[:names|:fzx]`): the 256-color palette with xterm names, hex and rgb; X11
  color names in true color with the nearest 256 color; fzx's own `FZX_COLORS` from every config layer,
  by module. The preview shows a swatch, sample text on the terminal's, a dark and a light background,
  and the codes. alt-h copies hex values, alt-s SGR parameters (as `FZX_COLORS` takes them), alt-e
  escape sequences.

## [0.19.0] - 2026-10-27

### Added

- man module (`fzx -m man[:all|:tldr]`): man pages of commands (sections in `FZX_MAN_SECTIONS`, 1 and 8 by
  default), every man page, or tldr pages with descriptions from tealdeer's pages (common, then
  `FZX_MAN_TLDR_PLATFORMS`). The preview renders the page at its width through bat; enter opens it in
  the pager, alt-n in nvim. Shorter names are listed first, so the exact name ranks first. Lists are
  cached for a day.

## [0.18.0] - 2026-10-27

### Added

- git destructive verbs, bound only with `FZX_GIT_DESTRUCTIVE=1` (environment or fzx config) and confirmed
  every time: alt-x drop (status: discard unstaged changes, staged ones kept, and delete untracked files;
  branches: force-delete local branches, remote ones are left alone; stash: drop, highest index first);
  alt-U fixup (fold what is staged into the selected commit); alt-Q squash into its parent; alt-W reword;
  alt-E `rebase -i` of the commits after the selected one. History rewrites refuse commits outside HEAD's
  history or followed by merges, and stash local changes around the rebase.

### Changed

- The confirm prompt shows the current mode's part of a mode-scoped description, and only the selection
  (not the module's arguments).

## [0.17.0] - 2026-10-27

### Added

- git write actions, as verbs shared across modes: alt-p `add -p` (status); alt-c also checks out a
  log, reflog or tag entry detached, and in a commit's file list restores the selected files as of that
  commit (files with local changes are skipped); alt-k cherry-picks commits oldest first, or applies a
  stash; alt-R reverts commits newest first, without an editor; alt-B creates a branch at the selection
  and switches to it; alt-z stashes the selected files (untracked included), or pops a stash; alt-i
  appends paths to .gitignore; alt-m commits; alt-M amends, refused once HEAD is on a remote branch
  unless `FZX_GIT_DESTRUCTIVE=1`; alt-F fetches every remote with pruning. ctrl-e also edits a commit's
  files.
- Mode-scoped action descriptions (`MODE[, MODE]: text` parts separated by "; "): the f1 help and the
  actions menu show the current mode's meaning of each key and leave out actions idle in that mode.

## [0.16.0] - 2026-10-27

### Added

- git: tags, reflog (`--rev REF` for a ref's) and worktrees modes, each with a menu entry (tags and
  worktrees only when there are any).
- git: ctrl-o on a log, reflog or stash entry lists the files that commit changed (`git:commit --rev REV`),
  each previewing its own diff, renames against their original name; on a tag it opens the tag's log, on
  a work tree that tree's status.
- git: alt-v switches the status and commit previews between the diff and the blame (colored by age).
- git: ctrl-y copies the selection (paths, hashes, names).
- Mode rows flagged `hidden`: left out of the mode cycle and the footer, opened only by name; a session
  opened in one has that mode alone.

### Changed

- git: `FZX_GIT_DIFF_FILTER` defaults to `auto`, delta at the preview's width when it is installed; set
  it to "" for git's own colors.

## [0.15.0] - 2026-10-27

### Added

- capture module (`fzx -m capture[:urls|paths|words|hashes|ips]`): text out of a tmux pane, the visible
  screen first and newest first, then the whole scrollback nearest first; each row says where it was
  (`vis`, `↑N` lines above the screen, `↓N` below a copy-mode view) and the header the pane and its line
  counts. alt-. / alt-, read the window's next/previous pane; the preview shows the lines around a hit.
  Under fzx the origin pane is read once before fzf starts, so an inline fzf never captures itself.

### Removed

- The tmux module's capture modes, its visible toggle, `--scope` and `FZX_TMUX_LINES`/`FZX_TMUX_SCOPE`;
  its ctrl-o now opens `capture:lines` on the pane under the cursor.

## [0.14.0] - 2026-10-26

### Added

- Icons in the footer: each toggle shows whether it is on or off, the sort its own icon.
- Icons before the labels of the ps preview (pid, parent, user, state, threads, start, elapsed, cpu, mem,
  children), the history preview (last run, status as succeeded or failed, duration, directory, host,
  runs, directories) and the repos preview (path, remote, TODO). `FZX_COLORS[preview_icon]` colors them.

### Changed

- git: tags, commit hashes in `git show` and the parentheses around decorations are no longer yellow
  (`FZX_GIT_COLOR_CONFIG` sets git's colors for the module; the repos preview uses the same).

## [0.13.0] - 2026-10-26

### Added

- Icons in rows (`FZX_ICONS`: `nerd`, the default; `unicode` for terminals without a Nerd Font; `none`):
  the menu shows each module's icon; git status rows an icon for the change (added, modified, deleted,
  renamed, untracked, conflict); repos the branch and the changed/ahead/behind/todo flags; docker
  containers and logs the state (running, paused, stopped, created) and kind (file, unit); history a
  failed icon on commands whose last run failed.
- docker, history, recent and repos have prompt icons like the other modules.

### Fixed

- The menu loads each module's config before its manifest, so entries that depend on settings show:
  `recent:fasd` (next to telescope-frecency's files) never did.

## [0.12.0] - 2026-10-26

### Added

- ps: colored rows, after grc's conf.ps in cool colors: the pid bold purple, the parent pid dim, your user
  blue, other users cyan, root red; %cpu and %mem by load (dim, green, white, red); rss as K/M/G; the state
  by kind (running green, disk wait red, zombie on red); the tty cyan; the command's name bold white after
  its dim directory, options blue, paths light grey, kernel threads cyan, the tree's branches dim.
  `NO_COLOR` turns it off.
- ps: the preview is a labelled summary (pid, parent and its name, user, state spelled out, threads, start
  time, elapsed, cpu, mem, rss, vsz), then the colored command line and the children.

## [0.11.1] - 2026-10-26

### Changed

- Cool colors over warm ones: yellow, wheat and tan become shades of white (todos P2 and due dates, git and
  repos hashes, stash names, long history durations, repos' changed count, docker's paused state, tmux keys
  and scopes, the f1 keycaps); orange and pink become pale cyan and lavender (tmux's changed options,
  docker's merged-log palette). Red stays for errors, failures, overdue items and P1.

## [0.11.0] - 2026-10-26

### Changed

- The frecent and recently visited directories moved from the dirs module to the recent module, beside
  the recent files: `recent:zlua`, `recent:dirs` (zoxide), `recent:fasd-dirs` and `recent:visited` (fasd).
  The menu lists them under recent. The dirs module keeps `dirs:all` (every directory under ~, now its
  default) and `dirs:bookmarks`.
- `g`, `gg` and alt-j go through the recent module's directory modes (z.lua, else zoxide, else fasd), with
  the same behavior. Settings renamed: `FZX_DIRS_ZLUA` and `FZX_DIRS_ZLUA_LUA` are now `FZX_RECENT_ZLUA` and
  `FZX_RECENT_ZLUA_LUA`; `FZX_DIRS_JUMP_MODE` is now `FZX_RECENT_DIRS_JUMP_MODE`, which also takes
  `MODULE:MODE` (`dirs:bookmarks`).
- recent: ctrl-x forgets the selected entries in fasd, zoxide or z.lua; the dirs preview (git branch, then
  the listing) is shared by both modules and gained the path header.
- `v` uses recent's file modes only, whatever the default mode is.

### Fixed

- Menu summaries are cached by what the entry opens instead of its position in the module's manifest, and a
  module without a summary no longer shows an old cached one: after this change `dirs` showed zoxide's
  "known directories" count from its former first entry.

## [0.10.0] - 2026-10-26

### Added

- files: toggles for hidden files (alt-h, on at start), ignored files (alt-i) and following symbolic links
  (alt-l); sorts by path (default) and newest first (f11/f12).
- files: the preview starts with the path and size (a directory's entry count, a link's target), and shows
  images through chafa (`FZX_FILES_IMAGE_FORMAT`: symbols, sixels or kitty).
- files: grep mode falls back to `grep -E` when ripgrep is not installed.
- files: `FZX_FILES_EXCLUDES` leaves tool caches (`.ruff_cache`, `__pycache__`, ...) out of every mode.

### Changed

- files: symbolic links are no longer followed by default. Links are still listed (a link to a directory in
  dirs, to a file in files) and ctrl-o enters a linked directory; alt-l follows them all.
- files: lists come in path order instead of fd's walk order.
- files: the preview goes to the right from 130 columns, and takes 40% under the list below that.
- Directories show prettypath's folder icon and colors (files, dirs and zoxide lists).

### Fixed

- The repository's own `/todo-pop` command still ran todo-fzf to open the editor; it now matches the global
  one (`fzx -m todos --paste`).

## [0.9.2] - 2026-10-26

### Changed

- todos: the here mode uses the nearest TODO.md in the todo format, from the current directory up to the
  repository's top (outside a repository, the current directory only); a TODO.md in another format is
  passed over. This matches todo-status, so /todo and the picker show the same list.
- /todo-pop, the `todo.pop` alias and tmux Alt-i now open `fzx -m todos` (todo-fzf stays as the fallback
  when fzx is not installed).

### Fixed

- todos `--paste`: the tmux server pastes 0.3s after the picker exits, so the lines arrive once the popup
  has closed. Under tmux 3.9 the paste could land before the target pane was ready.

## [0.9.1] - 2026-10-26

### Changed

- docker: ctrl-l on several containers follows their logs together, each line prefixed with the
  container's name in its own color. The run action asks for the run options (default: interactive,
  removed on exit, this directory mounted at /work) and a command (default: a shell).

## [0.9.0] - 2026-10-26

### Added

- todos module: the open items of TODO.md files (the format Claude Code keeps), from this repository or
  from every repository, sorted by urgency (overdue, priority, due date) or file order, with the item's
  card (priority, category, due date and details rendered as markdown) in the preview. ctrl-d marks an
  item done (refused if the file changed under it), ctrl-e opens it in your editor at its line, ctrl-y
  copies titles, alt-y the lines, alt-d shows completed items too. Enter prints
  `TODO.md:LINE ☐  (Pn) [category] Title` lines; `--paste PANE` pastes them into a tmux pane instead,
  as todo-fzf does for /todo-pop.

## [0.8.0] - 2026-10-26

### Added

- docker module: containers (running first, state colored), images (dangling ones dim), volumes (unused
  ones dim), networks and compose projects. alt-s starts (compose: up -d), ctrl-x stops (compose: down),
  alt-R restarts, alt-x removes, alt-e opens a shell in the container (the first of zsh, bash, ash, sh),
  ctrl-l follows the logs, alt-i shows docker inspect; kill, run (an image), pull and prune are in the
  actions menu. The preview shows a container's state, ports, mounts, networks and latest logs, an
  image's details, users and layers, a volume's or network's containers, a project's services.

## [0.7.0] - 2026-10-26

### Added

- repos module: your git repositories (ghq's, and any under `FZX_REPOS_ROOTS`) with branch, uncommitted
  changes, commits ahead/behind, open TODO.md items and the age of the last commit. The list opens at
  once from the last scan, and a background scan refreshes it. Modes: all, mine, changed, unsynced
  (ahead or behind), todos; sort by last commit or name. The preview shows status, recent commits and
  the open TODO items by priority. ctrl-o opens the git module on the repository, alt-o its files,
  ctrl-e your editor, alt-w the remote in the browser; fetch and pull work on several at once. alt-r in
  zsh cds into the chosen repository.

## [0.6.0] - 2026-10-26

### Added

- history module: your zsh-histdb history, one row per command with when it last ran, how often, and
  failed runs in red. Modes: this shell session, this directory (and below), this machine, every machine;
  alt-e shows only failed commands, f11/f12 sort by recency or frequency. The preview shows the whole
  command, its last run (status, duration, directory, host) and the directories it ran in. Enter puts the
  command on the line, alt-enter runs it, ctrl-x forgets it. The zsh integration binds it to ctrl-r,
  starting in your `SHELL_HISTORY_SCOPE` with what you typed as the query.

## [0.5.0] - 2026-10-26

### Added

- tmux: an `nvim` action (actions menu) opens the current reference list (keys, commands, options,
  variables, styles, formats, status, hooks) as plain text in nvim with tmux syntax, like the
  `tmux.*` helpers' `--nvim`.

### Changed

- tmux hooks lists only the hooks that are set; `alt-e` (the empty toggle) includes the unset ones.
- tmux options, styles and hooks load faster: every scope comes from one tmux call.

### Fixed

- tmux formats no longer lists `extended-keys-format`, which is a keyword option, not a template.
- tmux command and option references no longer start with a leftover piece of the signature or the
  `(alias: ...)` line, and words the manual hyphenated across lines are joined again.
- tmux formats and status expanded every template twice.

## [0.4.0] - 2026-10-26

### Added

- Responsive preview: `FZX_PREVIEW_LAYOUTS` picks the preview window from the terminal width, at start and
  on every resize. Entries are `MINCOLS:SPEC` in `--preview-window` syntax; an empty SPEC is the module's
  own layout and `hidden` hides the preview. The default puts the preview under the list below 120
  columns; the menu keeps it under the list until 180 columns, then beside it. A preview you hid by hand
  stays hidden when the layout changes (toggling it back shows the new layout), also across mode changes
  and restarts. Set per module in its config.sh; `FZX_PREVIEW_LAYOUTS=()` turns it off.

### Changed

- The menu's preview is now shown from the start (it used to follow a `hidden` default from your fzf
  options).

### Fixed

- `FZX_TRACE=start` no longer replaces an event binding a module appends to (it dropped the menu's
  initial load); trace callbacks are now appended to the event's bindings.

## [0.3.0] - 2026-10-24

### Added

- `float` placement: fzx runs in a floating tmux pane (`tmux new-pane`, which needs a tmux that has it).
  Start there with `--float[=OPTS]`; OPTS use fzf's `--popup` syntax, and the default is
  `FZX_FLOAT_OPTS` (`center,80%`).
- `FZF_TMUX` / `FZF_TMUX_OPTS` (the variables fzf's shell integration reads) now choose where a new
  fzx run starts inside tmux: `-p` gives a popup, `-d` / `-u` / `-l` / `-r` a split, and anything else
  a popup. A `--popup`, `--split` or `--float` flag overrides them.

### Changed

- The placement key is now ctrl-^ (it was ctrl-space). The default cycle is inline, split, popup,
  float.

## [0.2.0] - 2026-10-24

### Added

- `FZX_RESERVED_KEYS`: keys that modules may not bind. The default list is the scrolling and
  query-editing keys from your fzf options (ctrl-f, ctrl-b, ctrl-u, ctrl-w, ctrl-g, alt-g, ctrl-p,
  ctrl-n, up, down, alt-b, alt-f and the scroll events). A module binding on one of these is skipped,
  and a warning is written to the log.

### Changed

- logs: follow moved from ctrl-f to alt-F, so ctrl-f half-page scrolling works in the logs module.

## [0.1.0] - 2026-10-24

First versioned release, covering everything built so far.

### Added

- Core: `fzx -m <module>` runs fzf with a module's source, preview and actions. A session tree keeps the
  query and cursor of each screen. Modes switch with alt-0 / alt-9, and alt-left goes back to the previous
  screen.
- Esc goes back to the previous screen and quits only at the root (`FZX_KEYS[escape]`). Ctrl-C still aborts.
- Placements: ctrl-space cycles between inline, tmux popup and tmux split.
- Components declared in each module's `components.tsv`: modes, toggles, sort orders (f11 / f12) and
  actions, plus an actions menu (ctrl-\\). The header line comes in minimal, bubble or triangle style.
- The menu: lists modules from their manifests, hides the ones that don't apply here, and shows cached
  summaries.
- Modules: `ps`, `files` (with grep mode), `logs`, `systemd`, `git` (status, log, branches, stash),
  `dirs` (zlua, zoxide, fasd, recent, bookmarks), `recent` (frecent files), `tmux` (sessions, windows,
  panes, pane capture of urls/paths/words/hashes/ips, buffers, and browsers for keys, options, formats,
  styles and hooks) and `youtube` (yt-dlp search with recent searches; play, audio, browser and mp3).
- Layered config: fzx defaults, then the module's `config.sh`, then `~/.config/fzx/config.sh`, then
  per-module user config. `fzx config` shows the resolved result.
- Help and debugging: f1 lists every binding, the free keys and the component rows. f2 shows session
  state. `fzx debug tail`, `attach`, `state` and `send` work over the session's fzf socket.
  `FZX_TRACE` logs fzf events.
- Persist policies, session garbage collection (`fzx gc`), usage statistics (`fzx stats`) and a prompt
  icon with a loading state.
- prettypath icons and colors on file and directory lists (`FZX_PRETTY`).
- Shell integration: zsh widgets (`shell/fzx.zsh`), `g` / `gg` / `v` through `fzx jump`, and
  `just install`.
- shellcheck linting (`just lint`) and a CI workflow.

[Unreleased]: https://github.com/njhoffman/fzx/compare/v0.252.1...HEAD
[0.252.1]: https://github.com/njhoffman/fzx/compare/v0.252.0...v0.252.1
[0.252.0]: https://github.com/njhoffman/fzx/compare/v0.251.1...v0.252.0
[0.251.1]: https://github.com/njhoffman/fzx/compare/v0.251.0...v0.251.1
[0.251.0]: https://github.com/njhoffman/fzx/compare/v0.250.1...v0.251.0
[0.250.1]: https://github.com/njhoffman/fzx/compare/v0.250.0...v0.250.1
[0.250.0]: https://github.com/njhoffman/fzx/compare/v0.249.0...v0.250.0
[0.249.0]: https://github.com/njhoffman/fzx/compare/v0.248.0...v0.249.0
[0.248.0]: https://github.com/njhoffman/fzx/compare/v0.247.0...v0.248.0
[0.247.0]: https://github.com/njhoffman/fzx/compare/v0.246.1...v0.247.0
[0.246.1]: https://github.com/njhoffman/fzx/compare/v0.246.0...v0.246.1
[0.246.0]: https://github.com/njhoffman/fzx/compare/v0.245.3...v0.246.0
[0.245.3]: https://github.com/njhoffman/fzx/compare/v0.245.2...v0.245.3
[0.245.2]: https://github.com/njhoffman/fzx/compare/v0.245.1...v0.245.2
[0.245.1]: https://github.com/njhoffman/fzx/compare/v0.245.0...v0.245.1
[0.245.0]: https://github.com/njhoffman/fzx/compare/v0.244.0...v0.245.0
[0.244.0]: https://github.com/njhoffman/fzx/compare/v0.243.0...v0.244.0
[0.243.0]: https://github.com/njhoffman/fzx/compare/v0.242.1...v0.243.0
[0.242.1]: https://github.com/njhoffman/fzx/compare/v0.242.0...v0.242.1
[0.242.0]: https://github.com/njhoffman/fzx/compare/v0.241.0...v0.242.0
[0.241.0]: https://github.com/njhoffman/fzx/compare/v0.240.0...v0.241.0
[0.240.0]: https://github.com/njhoffman/fzx/compare/v0.239.1...v0.240.0
[0.239.1]: https://github.com/njhoffman/fzx/compare/v0.239.0...v0.239.1
[0.239.0]: https://github.com/njhoffman/fzx/compare/v0.238.0...v0.239.0
[0.238.0]: https://github.com/njhoffman/fzx/compare/v0.237.0...v0.238.0
[0.237.0]: https://github.com/njhoffman/fzx/compare/v0.236.1...v0.237.0
[0.236.1]: https://github.com/njhoffman/fzx/compare/v0.236.0...v0.236.1
[0.236.0]: https://github.com/njhoffman/fzx/compare/v0.235.0...v0.236.0
[0.235.0]: https://github.com/njhoffman/fzx/compare/v0.234.0...v0.235.0
[0.234.0]: https://github.com/njhoffman/fzx/compare/v0.233.0...v0.234.0
[0.233.0]: https://github.com/njhoffman/fzx/compare/v0.232.6...v0.233.0
[0.232.6]: https://github.com/njhoffman/fzx/compare/v0.232.5...v0.232.6
[0.232.5]: https://github.com/njhoffman/fzx/compare/v0.232.4...v0.232.5
[0.232.4]: https://github.com/njhoffman/fzx/compare/v0.232.3...v0.232.4
[0.232.3]: https://github.com/njhoffman/fzx/compare/v0.232.2...v0.232.3
[0.232.2]: https://github.com/njhoffman/fzx/compare/v0.232.1...v0.232.2
[0.232.1]: https://github.com/njhoffman/fzx/compare/v0.232.0...v0.232.1
[0.232.0]: https://github.com/njhoffman/fzx/compare/v0.231.0...v0.232.0
[0.231.0]: https://github.com/njhoffman/fzx/compare/v0.230.0...v0.231.0
[0.230.0]: https://github.com/njhoffman/fzx/compare/v0.229.0...v0.230.0
[0.229.0]: https://github.com/njhoffman/fzx/compare/v0.228.0...v0.229.0
[0.228.0]: https://github.com/njhoffman/fzx/compare/v0.227.0...v0.228.0
[0.227.0]: https://github.com/njhoffman/fzx/compare/v0.226.1...v0.227.0
[0.226.1]: https://github.com/njhoffman/fzx/compare/v0.226.0...v0.226.1
[0.226.0]: https://github.com/njhoffman/fzx/compare/v0.225.1...v0.226.0
[0.225.1]: https://github.com/njhoffman/fzx/compare/v0.225.0...v0.225.1
[0.225.0]: https://github.com/njhoffman/fzx/compare/v0.224.0...v0.225.0
[0.224.0]: https://github.com/njhoffman/fzx/compare/v0.223.0...v0.224.0
[0.223.0]: https://github.com/njhoffman/fzx/compare/v0.222.1...v0.223.0
[0.222.1]: https://github.com/njhoffman/fzx/compare/v0.222.0...v0.222.1
[0.222.0]: https://github.com/njhoffman/fzx/compare/v0.221.0...v0.222.0
[0.221.0]: https://github.com/njhoffman/fzx/compare/v0.220.0...v0.221.0
[0.220.0]: https://github.com/njhoffman/fzx/compare/v0.219.0...v0.220.0
[0.219.0]: https://github.com/njhoffman/fzx/compare/v0.218.0...v0.219.0
[0.218.0]: https://github.com/njhoffman/fzx/compare/v0.217.0...v0.218.0
[0.217.0]: https://github.com/njhoffman/fzx/compare/v0.216.0...v0.217.0
[0.216.0]: https://github.com/njhoffman/fzx/compare/v0.215.0...v0.216.0
[0.215.0]: https://github.com/njhoffman/fzx/compare/v0.214.0...v0.215.0
[0.214.0]: https://github.com/njhoffman/fzx/compare/v0.213.1...v0.214.0
[0.213.1]: https://github.com/njhoffman/fzx/compare/v0.213.0...v0.213.1
[0.213.0]: https://github.com/njhoffman/fzx/compare/v0.212.0...v0.213.0
[0.212.0]: https://github.com/njhoffman/fzx/compare/v0.211.0...v0.212.0
[0.211.0]: https://github.com/njhoffman/fzx/compare/v0.210.0...v0.211.0
[0.210.0]: https://github.com/njhoffman/fzx/compare/v0.209.0...v0.210.0
[0.209.0]: https://github.com/njhoffman/fzx/compare/v0.208.0...v0.209.0
[0.208.0]: https://github.com/njhoffman/fzx/compare/v0.207.0...v0.208.0
[0.207.0]: https://github.com/njhoffman/fzx/compare/v0.206.0...v0.207.0
[0.206.0]: https://github.com/njhoffman/fzx/compare/v0.205.1...v0.206.0
[0.205.1]: https://github.com/njhoffman/fzx/compare/v0.205.0...v0.205.1
[0.205.0]: https://github.com/njhoffman/fzx/compare/v0.204.0...v0.205.0
[0.204.0]: https://github.com/njhoffman/fzx/compare/v0.203.0...v0.204.0
[0.203.0]: https://github.com/njhoffman/fzx/compare/v0.202.0...v0.203.0
[0.202.0]: https://github.com/njhoffman/fzx/compare/v0.201.1...v0.202.0
[0.201.1]: https://github.com/njhoffman/fzx/compare/v0.201.0...v0.201.1
[0.201.0]: https://github.com/njhoffman/fzx/compare/v0.200.0...v0.201.0
[0.200.0]: https://github.com/njhoffman/fzx/compare/v0.199.3...v0.200.0
[0.199.3]: https://github.com/njhoffman/fzx/compare/v0.199.2...v0.199.3
[0.199.2]: https://github.com/njhoffman/fzx/compare/v0.199.1...v0.199.2
[0.199.1]: https://github.com/njhoffman/fzx/compare/v0.199.0...v0.199.1
[0.199.0]: https://github.com/njhoffman/fzx/compare/v0.198.0...v0.199.0
[0.198.0]: https://github.com/njhoffman/fzx/compare/v0.197.0...v0.198.0
[0.197.0]: https://github.com/njhoffman/fzx/compare/v0.196.0...v0.197.0
[0.196.0]: https://github.com/njhoffman/fzx/compare/v0.195.0...v0.196.0
[0.195.0]: https://github.com/njhoffman/fzx/compare/v0.194.0...v0.195.0
[0.194.0]: https://github.com/njhoffman/fzx/compare/v0.193.1...v0.194.0
[0.193.1]: https://github.com/njhoffman/fzx/compare/v0.193.0...v0.193.1
[0.193.0]: https://github.com/njhoffman/fzx/compare/v0.192.0...v0.193.0
[0.192.0]: https://github.com/njhoffman/fzx/compare/v0.191.0...v0.192.0
[0.191.0]: https://github.com/njhoffman/fzx/compare/v0.190.0...v0.191.0
[0.190.0]: https://github.com/njhoffman/fzx/compare/v0.189.0...v0.190.0
[0.189.0]: https://github.com/njhoffman/fzx/compare/v0.188.0...v0.189.0
[0.188.0]: https://github.com/njhoffman/fzx/compare/v0.187.1...v0.188.0
[0.187.1]: https://github.com/njhoffman/fzx/compare/v0.187.0...v0.187.1
[0.187.0]: https://github.com/njhoffman/fzx/compare/v0.186.2...v0.187.0
[0.186.2]: https://github.com/njhoffman/fzx/compare/v0.186.1...v0.186.2
[0.186.1]: https://github.com/njhoffman/fzx/compare/v0.186.0...v0.186.1
[0.186.0]: https://github.com/njhoffman/fzx/compare/v0.185.1...v0.186.0
[0.185.1]: https://github.com/njhoffman/fzx/compare/v0.185.0...v0.185.1
[0.185.0]: https://github.com/njhoffman/fzx/compare/v0.184.1...v0.185.0
[0.184.1]: https://github.com/njhoffman/fzx/compare/v0.184.0...v0.184.1
[0.184.0]: https://github.com/njhoffman/fzx/compare/v0.183.0...v0.184.0
[0.183.0]: https://github.com/njhoffman/fzx/compare/v0.182.3...v0.183.0
[0.182.3]: https://github.com/njhoffman/fzx/compare/v0.182.2...v0.182.3
[0.182.2]: https://github.com/njhoffman/fzx/compare/v0.182.1...v0.182.2
[0.182.1]: https://github.com/njhoffman/fzx/compare/v0.182.0...v0.182.1
[0.182.0]: https://github.com/njhoffman/fzx/compare/v0.181.0...v0.182.0
[0.181.0]: https://github.com/njhoffman/fzx/compare/v0.180.0...v0.181.0
[0.180.0]: https://github.com/njhoffman/fzx/compare/v0.179.0...v0.180.0
[0.179.0]: https://github.com/njhoffman/fzx/compare/v0.178.0...v0.179.0
[0.178.0]: https://github.com/njhoffman/fzx/compare/v0.177.1...v0.178.0
[0.177.1]: https://github.com/njhoffman/fzx/compare/v0.177.0...v0.177.1
[0.177.0]: https://github.com/njhoffman/fzx/compare/v0.176.0...v0.177.0
[0.176.0]: https://github.com/njhoffman/fzx/compare/v0.175.0...v0.176.0
[0.175.0]: https://github.com/njhoffman/fzx/compare/v0.174.0...v0.175.0
[0.174.0]: https://github.com/njhoffman/fzx/compare/v0.173.0...v0.174.0
[0.173.0]: https://github.com/njhoffman/fzx/compare/v0.172.1...v0.173.0
[0.172.1]: https://github.com/njhoffman/fzx/compare/v0.172.0...v0.172.1
[0.172.0]: https://github.com/njhoffman/fzx/compare/v0.171.0...v0.172.0
[0.171.0]: https://github.com/njhoffman/fzx/compare/v0.170.1...v0.171.0
[0.170.1]: https://github.com/njhoffman/fzx/compare/v0.170.0...v0.170.1
[0.170.0]: https://github.com/njhoffman/fzx/compare/v0.169.0...v0.170.0
[0.169.0]: https://github.com/njhoffman/fzx/compare/v0.168.0...v0.169.0
[0.168.0]: https://github.com/njhoffman/fzx/compare/v0.167.0...v0.168.0
[0.167.0]: https://github.com/njhoffman/fzx/compare/v0.166.0...v0.167.0
[0.166.0]: https://github.com/njhoffman/fzx/compare/v0.165.1...v0.166.0
[0.165.1]: https://github.com/njhoffman/fzx/compare/v0.165.0...v0.165.1
[0.165.0]: https://github.com/njhoffman/fzx/compare/v0.164.0...v0.165.0
[0.164.0]: https://github.com/njhoffman/fzx/compare/v0.163.0...v0.164.0
[0.163.0]: https://github.com/njhoffman/fzx/compare/v0.162.0...v0.163.0
[0.162.0]: https://github.com/njhoffman/fzx/compare/v0.161.0...v0.162.0
[0.161.0]: https://github.com/njhoffman/fzx/compare/v0.160.0...v0.161.0
[0.160.0]: https://github.com/njhoffman/fzx/compare/v0.159.0...v0.160.0
[0.159.0]: https://github.com/njhoffman/fzx/compare/v0.158.1...v0.159.0
[0.158.1]: https://github.com/njhoffman/fzx/compare/v0.158.0...v0.158.1
[0.158.0]: https://github.com/njhoffman/fzx/compare/v0.157.0...v0.158.0
[0.157.0]: https://github.com/njhoffman/fzx/compare/v0.156.0...v0.157.0
[0.156.0]: https://github.com/njhoffman/fzx/compare/v0.155.0...v0.156.0
[0.155.0]: https://github.com/njhoffman/fzx/compare/v0.154.1...v0.155.0
[0.154.1]: https://github.com/njhoffman/fzx/compare/v0.154.0...v0.154.1
[0.154.0]: https://github.com/njhoffman/fzx/compare/v0.153.4...v0.154.0
[0.153.4]: https://github.com/njhoffman/fzx/compare/v0.153.3...v0.153.4
[0.153.3]: https://github.com/njhoffman/fzx/compare/v0.153.2...v0.153.3
[0.153.2]: https://github.com/njhoffman/fzx/compare/v0.153.1...v0.153.2
[0.153.1]: https://github.com/njhoffman/fzx/compare/v0.153.0...v0.153.1
[0.153.0]: https://github.com/njhoffman/fzx/compare/v0.152.1...v0.153.0
[0.152.1]: https://github.com/njhoffman/fzx/compare/v0.152.0...v0.152.1
[0.152.0]: https://github.com/njhoffman/fzx/compare/v0.151.0...v0.152.0
[0.151.0]: https://github.com/njhoffman/fzx/compare/v0.150.2...v0.151.0
[0.150.2]: https://github.com/njhoffman/fzx/compare/v0.150.1...v0.150.2
[0.150.1]: https://github.com/njhoffman/fzx/compare/v0.150.0...v0.150.1
[0.150.0]: https://github.com/njhoffman/fzx/compare/v0.149.0...v0.150.0
[0.149.0]: https://github.com/njhoffman/fzx/compare/v0.148.2...v0.149.0
[0.148.2]: https://github.com/njhoffman/fzx/compare/v0.148.1...v0.148.2
[0.148.1]: https://github.com/njhoffman/fzx/compare/v0.148.0...v0.148.1
[0.148.0]: https://github.com/njhoffman/fzx/compare/v0.147.1...v0.148.0
[0.147.1]: https://github.com/njhoffman/fzx/compare/v0.147.0...v0.147.1
[0.147.0]: https://github.com/njhoffman/fzx/compare/v0.146.0...v0.147.0
[0.146.0]: https://github.com/njhoffman/fzx/compare/v0.145.0...v0.146.0
[0.145.0]: https://github.com/njhoffman/fzx/compare/v0.144.5...v0.145.0
[0.144.5]: https://github.com/njhoffman/fzx/compare/v0.144.4...v0.144.5
[0.144.4]: https://github.com/njhoffman/fzx/compare/v0.144.3...v0.144.4
[0.144.3]: https://github.com/njhoffman/fzx/compare/v0.144.2...v0.144.3
[0.144.2]: https://github.com/njhoffman/fzx/compare/v0.144.1...v0.144.2
[0.144.1]: https://github.com/njhoffman/fzx/compare/v0.144.0...v0.144.1
[0.144.0]: https://github.com/njhoffman/fzx/compare/v0.143.1...v0.144.0
[0.143.1]: https://github.com/njhoffman/fzx/compare/v0.143.0...v0.143.1
[0.143.0]: https://github.com/njhoffman/fzx/compare/v0.142.0...v0.143.0
[0.142.0]: https://github.com/njhoffman/fzx/compare/v0.141.1...v0.142.0
[0.141.1]: https://github.com/njhoffman/fzx/compare/v0.141.0...v0.141.1
[0.141.0]: https://github.com/njhoffman/fzx/compare/v0.140.0...v0.141.0
[0.140.0]: https://github.com/njhoffman/fzx/compare/v0.139.0...v0.140.0
[0.139.0]: https://github.com/njhoffman/fzx/compare/v0.138.0...v0.139.0
[0.138.0]: https://github.com/njhoffman/fzx/compare/v0.137.0...v0.138.0
[0.137.0]: https://github.com/njhoffman/fzx/compare/v0.136.1...v0.137.0
[0.136.1]: https://github.com/njhoffman/fzx/compare/v0.136.0...v0.136.1
[0.136.0]: https://github.com/njhoffman/fzx/compare/v0.135.0...v0.136.0
[0.135.0]: https://github.com/njhoffman/fzx/compare/v0.134.0...v0.135.0
[0.134.0]: https://github.com/njhoffman/fzx/compare/v0.133.1...v0.134.0
[0.133.1]: https://github.com/njhoffman/fzx/compare/v0.133.0...v0.133.1
[0.133.0]: https://github.com/njhoffman/fzx/compare/v0.132.1...v0.133.0
[0.132.1]: https://github.com/njhoffman/fzx/compare/v0.132.0...v0.132.1
[0.132.0]: https://github.com/njhoffman/fzx/compare/v0.131.0...v0.132.0
[0.131.0]: https://github.com/njhoffman/fzx/compare/v0.130.2...v0.131.0
[0.130.2]: https://github.com/njhoffman/fzx/compare/v0.130.1...v0.130.2
[0.130.1]: https://github.com/njhoffman/fzx/compare/v0.130.0...v0.130.1
[0.130.0]: https://github.com/njhoffman/fzx/compare/v0.129.0...v0.130.0
[0.129.0]: https://github.com/njhoffman/fzx/compare/v0.128.0...v0.129.0
[0.128.0]: https://github.com/njhoffman/fzx/compare/v0.127.0...v0.128.0
[0.127.0]: https://github.com/njhoffman/fzx/compare/v0.126.0...v0.127.0
[0.126.0]: https://github.com/njhoffman/fzx/compare/v0.125.0...v0.126.0
[0.125.0]: https://github.com/njhoffman/fzx/compare/v0.124.2...v0.125.0
[0.124.2]: https://github.com/njhoffman/fzx/compare/v0.124.1...v0.124.2
[0.124.1]: https://github.com/njhoffman/fzx/compare/v0.124.0...v0.124.1
[0.124.0]: https://github.com/njhoffman/fzx/compare/v0.123.0...v0.124.0
[0.123.0]: https://github.com/njhoffman/fzx/compare/v0.122.0...v0.123.0
[0.122.0]: https://github.com/njhoffman/fzx/compare/v0.121.0...v0.122.0
[0.121.0]: https://github.com/njhoffman/fzx/compare/v0.120.0...v0.121.0
[0.120.0]: https://github.com/njhoffman/fzx/compare/v0.119.0...v0.120.0
[0.119.0]: https://github.com/njhoffman/fzx/compare/v0.118.2...v0.119.0
[0.118.2]: https://github.com/njhoffman/fzx/compare/v0.118.1...v0.118.2
[0.118.1]: https://github.com/njhoffman/fzx/compare/v0.118.0...v0.118.1
[0.118.0]: https://github.com/njhoffman/fzx/compare/v0.117.1...v0.118.0
[0.117.1]: https://github.com/njhoffman/fzx/compare/v0.117.0...v0.117.1
[0.117.0]: https://github.com/njhoffman/fzx/compare/v0.116.1...v0.117.0
[0.116.1]: https://github.com/njhoffman/fzx/compare/v0.116.0...v0.116.1
[0.116.0]: https://github.com/njhoffman/fzx/compare/v0.115.0...v0.116.0
[0.115.0]: https://github.com/njhoffman/fzx/compare/v0.114.4...v0.115.0
[0.114.4]: https://github.com/njhoffman/fzx/compare/v0.114.3...v0.114.4
[0.114.3]: https://github.com/njhoffman/fzx/compare/v0.114.2...v0.114.3
[0.114.2]: https://github.com/njhoffman/fzx/compare/v0.114.1...v0.114.2
[0.114.1]: https://github.com/njhoffman/fzx/compare/v0.114.0...v0.114.1
[0.114.0]: https://github.com/njhoffman/fzx/compare/v0.113.1...v0.114.0
[0.113.1]: https://github.com/njhoffman/fzx/compare/v0.113.0...v0.113.1
[0.113.0]: https://github.com/njhoffman/fzx/compare/v0.112.0...v0.113.0
[0.112.0]: https://github.com/njhoffman/fzx/compare/v0.111.0...v0.112.0
[0.111.0]: https://github.com/njhoffman/fzx/compare/v0.110.3...v0.111.0
[0.110.3]: https://github.com/njhoffman/fzx/compare/v0.110.2...v0.110.3
[0.110.2]: https://github.com/njhoffman/fzx/compare/v0.110.1...v0.110.2
[0.110.1]: https://github.com/njhoffman/fzx/compare/v0.110.0...v0.110.1
[0.110.0]: https://github.com/njhoffman/fzx/compare/v0.109.0...v0.110.0
[0.109.0]: https://github.com/njhoffman/fzx/compare/v0.108.6...v0.109.0
[0.108.6]: https://github.com/njhoffman/fzx/compare/v0.108.5...v0.108.6
[0.108.5]: https://github.com/njhoffman/fzx/compare/v0.108.4...v0.108.5
[0.108.4]: https://github.com/njhoffman/fzx/compare/v0.108.3...v0.108.4
[0.108.3]: https://github.com/njhoffman/fzx/compare/v0.108.2...v0.108.3
[0.108.2]: https://github.com/njhoffman/fzx/compare/v0.108.1...v0.108.2
[0.108.1]: https://github.com/njhoffman/fzx/compare/v0.108.0...v0.108.1
[0.108.0]: https://github.com/njhoffman/fzx/compare/v0.107.1...v0.108.0
[0.107.1]: https://github.com/njhoffman/fzx/compare/v0.107.0...v0.107.1
[0.107.0]: https://github.com/njhoffman/fzx/compare/v0.106.0...v0.107.0
[0.106.0]: https://github.com/njhoffman/fzx/compare/v0.105.1...v0.106.0
[0.105.1]: https://github.com/njhoffman/fzx/compare/v0.105.0...v0.105.1
[0.105.0]: https://github.com/njhoffman/fzx/compare/v0.104.0...v0.105.0
[0.104.0]: https://github.com/njhoffman/fzx/compare/v0.103.0...v0.104.0
[0.103.0]: https://github.com/njhoffman/fzx/compare/v0.102.0...v0.103.0
[0.102.0]: https://github.com/njhoffman/fzx/compare/v0.101.0...v0.102.0
[0.101.0]: https://github.com/njhoffman/fzx/compare/v0.100.0...v0.101.0
[0.100.0]: https://github.com/njhoffman/fzx/compare/v0.99.2...v0.100.0
[0.99.2]: https://github.com/njhoffman/fzx/compare/v0.99.1...v0.99.2
[0.99.1]: https://github.com/njhoffman/fzx/compare/v0.99.0...v0.99.1
[0.99.0]: https://github.com/njhoffman/fzx/compare/v0.98.0...v0.99.0
[0.98.0]: https://github.com/njhoffman/fzx/compare/v0.97.0...v0.98.0
[0.97.0]: https://github.com/njhoffman/fzx/compare/v0.96.0...v0.97.0
[0.96.0]: https://github.com/njhoffman/fzx/compare/v0.95.0...v0.96.0
[0.95.0]: https://github.com/njhoffman/fzx/compare/v0.94.0...v0.95.0
[0.94.0]: https://github.com/njhoffman/fzx/compare/v0.93.0...v0.94.0
[0.93.0]: https://github.com/njhoffman/fzx/compare/v0.92.0...v0.93.0
[0.92.0]: https://github.com/njhoffman/fzx/compare/v0.91.0...v0.92.0
[0.91.0]: https://github.com/njhoffman/fzx/compare/v0.90.0...v0.91.0
[0.90.0]: https://github.com/njhoffman/fzx/compare/v0.89.0...v0.90.0
[0.89.0]: https://github.com/njhoffman/fzx/compare/v0.88.0...v0.89.0
[0.88.0]: https://github.com/njhoffman/fzx/compare/v0.87.0...v0.88.0
[0.87.0]: https://github.com/njhoffman/fzx/compare/v0.86.0...v0.87.0
[0.86.0]: https://github.com/njhoffman/fzx/compare/v0.85.0...v0.86.0
[0.85.0]: https://github.com/njhoffman/fzx/compare/v0.84.0...v0.85.0
[0.84.0]: https://github.com/njhoffman/fzx/compare/v0.83.1...v0.84.0
[0.83.1]: https://github.com/njhoffman/fzx/compare/v0.83.0...v0.83.1
[0.83.0]: https://github.com/njhoffman/fzx/compare/v0.82.0...v0.83.0
[0.82.0]: https://github.com/njhoffman/fzx/compare/v0.81.0...v0.82.0
[0.81.0]: https://github.com/njhoffman/fzx/compare/v0.80.0...v0.81.0
[0.80.0]: https://github.com/njhoffman/fzx/compare/v0.79.0...v0.80.0
[0.79.0]: https://github.com/njhoffman/fzx/compare/v0.78.0...v0.79.0
[0.78.0]: https://github.com/njhoffman/fzx/compare/v0.77.3...v0.78.0
[0.77.3]: https://github.com/njhoffman/fzx/compare/v0.77.2...v0.77.3
[0.77.2]: https://github.com/njhoffman/fzx/compare/v0.77.1...v0.77.2
[0.77.1]: https://github.com/njhoffman/fzx/compare/v0.77.0...v0.77.1
[0.77.0]: https://github.com/njhoffman/fzx/compare/v0.76.0...v0.77.0
[0.76.0]: https://github.com/njhoffman/fzx/compare/v0.75.0...v0.76.0
[0.75.0]: https://github.com/njhoffman/fzx/compare/v0.74.0...v0.75.0
[0.74.0]: https://github.com/njhoffman/fzx/compare/v0.73.0...v0.74.0
[0.73.0]: https://github.com/njhoffman/fzx/compare/v0.72.0...v0.73.0
[0.72.0]: https://github.com/njhoffman/fzx/compare/v0.71.0...v0.72.0
[0.71.0]: https://github.com/njhoffman/fzx/compare/v0.70.0...v0.71.0
[0.70.0]: https://github.com/njhoffman/fzx/compare/v0.69.0...v0.70.0
[0.69.0]: https://github.com/njhoffman/fzx/compare/v0.68.0...v0.69.0
[0.68.0]: https://github.com/njhoffman/fzx/compare/v0.67.0...v0.68.0
[0.67.0]: https://github.com/njhoffman/fzx/compare/v0.66.1...v0.67.0
[0.66.1]: https://github.com/njhoffman/fzx/compare/v0.66.0...v0.66.1
[0.66.0]: https://github.com/njhoffman/fzx/compare/v0.65.0...v0.66.0
[0.65.0]: https://github.com/njhoffman/fzx/compare/v0.64.0...v0.65.0
[0.64.0]: https://github.com/njhoffman/fzx/compare/v0.63.0...v0.64.0
[0.63.0]: https://github.com/njhoffman/fzx/compare/v0.62.0...v0.63.0
[0.62.0]: https://github.com/njhoffman/fzx/compare/v0.61.0...v0.62.0
[0.61.0]: https://github.com/njhoffman/fzx/compare/v0.60.1...v0.61.0
[0.60.1]: https://github.com/njhoffman/fzx/compare/v0.60.0...v0.60.1
[0.60.0]: https://github.com/njhoffman/fzx/compare/v0.59.0...v0.60.0
[0.59.0]: https://github.com/njhoffman/fzx/compare/v0.58.0...v0.59.0
[0.58.0]: https://github.com/njhoffman/fzx/compare/v0.57.0...v0.58.0
[0.57.0]: https://github.com/njhoffman/fzx/compare/v0.56.0...v0.57.0
[0.56.0]: https://github.com/njhoffman/fzx/compare/v0.55.0...v0.56.0
[0.55.0]: https://github.com/njhoffman/fzx/compare/v0.54.0...v0.55.0
[0.54.0]: https://github.com/njhoffman/fzx/compare/v0.53.0...v0.54.0
[0.53.0]: https://github.com/njhoffman/fzx/compare/v0.52.0...v0.53.0
[0.52.0]: https://github.com/njhoffman/fzx/compare/v0.51.0...v0.52.0
[0.51.0]: https://github.com/njhoffman/fzx/compare/v0.50.0...v0.51.0
[0.50.0]: https://github.com/njhoffman/fzx/compare/v0.49.2...v0.50.0
[0.49.2]: https://github.com/njhoffman/fzx/compare/v0.49.1...v0.49.2
[0.49.1]: https://github.com/njhoffman/fzx/compare/v0.49.0...v0.49.1
[0.49.0]: https://github.com/njhoffman/fzx/compare/v0.48.0...v0.49.0
[0.48.0]: https://github.com/njhoffman/fzx/compare/v0.47.0...v0.48.0
[0.47.0]: https://github.com/njhoffman/fzx/compare/v0.46.0...v0.47.0
[0.46.0]: https://github.com/njhoffman/fzx/compare/v0.45.1...v0.46.0
[0.45.1]: https://github.com/njhoffman/fzx/compare/v0.45.0...v0.45.1
[0.45.0]: https://github.com/njhoffman/fzx/compare/v0.44.0...v0.45.0
[0.44.0]: https://github.com/njhoffman/fzx/compare/v0.43.1...v0.44.0
[0.43.1]: https://github.com/njhoffman/fzx/compare/v0.43.0...v0.43.1
[0.43.0]: https://github.com/njhoffman/fzx/compare/v0.42.1...v0.43.0
[0.42.1]: https://github.com/njhoffman/fzx/compare/v0.42.0...v0.42.1
[0.42.0]: https://github.com/njhoffman/fzx/compare/v0.41.0...v0.42.0
[0.41.0]: https://github.com/njhoffman/fzx/compare/v0.40.0...v0.41.0
[0.40.0]: https://github.com/njhoffman/fzx/compare/v0.39.0...v0.40.0
[0.39.0]: https://github.com/njhoffman/fzx/compare/v0.38.2...v0.39.0
[0.38.2]: https://github.com/njhoffman/fzx/compare/v0.38.1...v0.38.2
[0.38.1]: https://github.com/njhoffman/fzx/compare/v0.38.0...v0.38.1
[0.38.0]: https://github.com/njhoffman/fzx/compare/v0.37.0...v0.38.0
[0.37.0]: https://github.com/njhoffman/fzx/compare/v0.36.0...v0.37.0
[0.36.0]: https://github.com/njhoffman/fzx/compare/v0.35.1...v0.36.0
[0.35.1]: https://github.com/njhoffman/fzx/compare/v0.35.0...v0.35.1
[0.35.0]: https://github.com/njhoffman/fzx/compare/v0.34.1...v0.35.0
[0.34.1]: https://github.com/njhoffman/fzx/compare/v0.34.0...v0.34.1
[0.34.0]: https://github.com/njhoffman/fzx/compare/v0.33.1...v0.34.0
[0.33.1]: https://github.com/njhoffman/fzx/compare/v0.33.0...v0.33.1
[0.33.0]: https://github.com/njhoffman/fzx/compare/v0.32.0...v0.33.0
[0.32.0]: https://github.com/njhoffman/fzx/compare/v0.31.0...v0.32.0
[0.31.0]: https://github.com/njhoffman/fzx/compare/v0.30.0...v0.31.0
[0.30.0]: https://github.com/njhoffman/fzx/compare/v0.29.0...v0.30.0
[0.29.0]: https://github.com/njhoffman/fzx/compare/v0.28.0...v0.29.0
[0.28.0]: https://github.com/njhoffman/fzx/compare/v0.27.0...v0.28.0
[0.27.0]: https://github.com/njhoffman/fzx/compare/v0.26.0...v0.27.0
[0.26.0]: https://github.com/njhoffman/fzx/compare/v0.25.0...v0.26.0
[0.25.0]: https://github.com/njhoffman/fzx/compare/v0.24.0...v0.25.0
[0.24.0]: https://github.com/njhoffman/fzx/compare/v0.23.0...v0.24.0
[0.23.0]: https://github.com/njhoffman/fzx/compare/v0.22.0...v0.23.0
[0.22.0]: https://github.com/njhoffman/fzx/compare/v0.21.0...v0.22.0
[0.21.0]: https://github.com/njhoffman/fzx/compare/v0.20.1...v0.21.0
[0.20.1]: https://github.com/njhoffman/fzx/compare/v0.20.0...v0.20.1
[0.20.0]: https://github.com/njhoffman/fzx/compare/v0.19.0...v0.20.0
[0.19.0]: https://github.com/njhoffman/fzx/compare/v0.18.0...v0.19.0
[0.18.0]: https://github.com/njhoffman/fzx/compare/v0.17.0...v0.18.0
[0.17.0]: https://github.com/njhoffman/fzx/compare/v0.16.0...v0.17.0
[0.16.0]: https://github.com/njhoffman/fzx/compare/v0.15.0...v0.16.0
[0.15.0]: https://github.com/njhoffman/fzx/compare/v0.14.0...v0.15.0
[0.14.0]: https://github.com/njhoffman/fzx/compare/v0.13.0...v0.14.0
[0.13.0]: https://github.com/njhoffman/fzx/compare/v0.12.0...v0.13.0
[0.12.0]: https://github.com/njhoffman/fzx/compare/v0.11.1...v0.12.0
[0.11.1]: https://github.com/njhoffman/fzx/compare/v0.11.0...v0.11.1
[0.11.0]: https://github.com/njhoffman/fzx/compare/v0.10.0...v0.11.0
[0.10.0]: https://github.com/njhoffman/fzx/compare/v0.9.2...v0.10.0
[0.9.2]: https://github.com/njhoffman/fzx/compare/v0.9.1...v0.9.2
[0.9.1]: https://github.com/njhoffman/fzx/compare/v0.9.0...v0.9.1
[0.9.0]: https://github.com/njhoffman/fzx/compare/v0.8.0...v0.9.0
[0.8.0]: https://github.com/njhoffman/fzx/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/njhoffman/fzx/compare/v0.6.0...v0.7.0
[0.6.0]: https://github.com/njhoffman/fzx/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/njhoffman/fzx/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/njhoffman/fzx/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/njhoffman/fzx/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/njhoffman/fzx/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/njhoffman/fzx/releases/tag/v0.1.0
