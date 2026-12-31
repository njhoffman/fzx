# fzx TODO

Status: the six steps of `docs/design.md` are done. Modules: actions, applications, audio, audit, aws, bluetooth, browser, capture, claude, colors, cron, dirs, displays,
docker, files, firewall, fonts, fzftab, fzx, git, github, glyphs, gpg, history, i3, kdeconnect, keybindings, logs, man, menu, music, network, nvim, packages, pass, ps, quick, recent, repl, repos, sessions, shell, snippets, ssh, stdin, systemd, sandbox, tasks, tests, tmux,
todos, torrents, transcript, workspaces, youtube; zsh widgets in `shell/fzx.zsh`. What has shipped is in CHANGELOG.md. Keep this file current:
add what you find, and tick items off (`- [x]`) as they land, never delete them; once every item of a section
is ticked, the section moves to `## Completed` at the end as a `### <heading> (completed YYYY-MM-DD)` block
and its heading leaves the open part. Only items dropped undone are deleted.

Every item carries a priority in its first line, `(p1)` high, `(p2)` normal or `(p3)` low, and a
category: `[bug]` `[feature]` `[refactor]` `[docs]` `[test]` `[chore]` `[perf]`, plus this repo's own below.
`(due YYYY-MM-DD)` adds a date and an OVERDUE flag. `/todo` (`~/.shell/scripts/todo-status`) and `/todo-pop`
(`fzx -m todos`) sort and mark by them; `todo-status --check` lists untagged items.

Categories: module

Reviewed: 2026-12-30

## 3. Keys and help

- [x] **Keys from i3, tmux and autokey** (p2) [feature] (added 2026-10-21) (done 2026-12-05 08:01): scan ~/.config/i3/config, tmux's root table (-n binds;
      the keybindings module already reads tmux) and ~/.config/autokey for keys they take before fzf sees
      them; show them in f1 as their own section, highlighted differently, and keep them out of the free
      keys. A setting chooses whether a remapped key is shown as what it is remapped to or as the original.
      Done: lib/keys_outside.sh (FZX_KEYS_OUTSIDE="tmux i3 alacritty"): tmux's root table (a bind that sends the
      key on in one of its branches is "passed on in some cases"), i3's default-mode binds without super, and
      alacritty's bindings in place of autokey (no longer used: keys are remapped in the terminal), `chars`
      decoded into the key fzf gets (FZX_KEYS_REMAP_SHOW=original|target). Their own section and color in f1
      and the grid, left out of the free keys; a fzx or fzf key they take is marked.
- [~] **All keys list** (p3) [feature] (added 2026-10-24): a mode of the keybindings module listing fzf's `--keys` names (every
      key fzf knows), marking the bound ones with their action.
- [x] **help: `fzx help git:log` lists every mode's keys with raw scoped descriptions** (p3) [bug] (added 2026-12-29) (done 2026-12-30 00:03):
      `fzx::help_module` (lib/help.sh:384-387) prints `alt-k  log, reflog: cherry-pick ...; stash: apply the stash`
      and status-only keys. Pass each through `fzx::mode_desc` for the asked mode, dropping rows that do not apply.
- [x] **help: an unknown subcommand word exits 0 with the parent's page** (p3) [bug] (added 2026-12-29) (done 2026-12-30 00:03):
      `fzx help debug nosuch`, `fzx debug nosuch --help` print the parent page (lib/help.sh:448-451); help-format v1
      wants an error on stderr and non-zero. Also debug.sh:15-22, stats.sh:58 and bench.sh:61 print hand-written
      usage blocks beside the spec: print `fzx::help CMD` to stderr instead.
- [x] **key names hard-coded in previews, notes and headers** (p3) [refactor] (added 2026-12-29) (done 2026-12-30 00:10): design.md: a hint
      names a key through `fzx::key_hint`. pass preview.sh:30,32,52, actions.sh:143,159, source.sh:76; todos
      preview.sh:19,37; kdeconnect source.sh:412; tasks source.sh:302,306; sandbox actions.sh:50, source.sh:261,316;
      github actions.sh:514 and runs.sh:184 (key hints in `--header`), preview.sh `github::_gone` (ctrl-r), the
      stale "narrow: alt-p" comment at actions.sh:369 (bound to alt-H); fzftab's values header (module.sh:59-61).
- [x] **test: nothing catches stale key names in hint text** (p3) [test] (added 2026-12-29) (done 2026-12-30 00:10): test/components.bats
      checks only components.tsv; add a convention test grepping printf/`_keys`/footer_note/`--header` strings in
      modules for literal `alt-x`/`ctrl-x` names, with a small allowlist (states such as nvim's "ctrl-z").
- [x] **docs: design.md says "new and add alt-n"** (p3) [docs] (added 2026-12-29) (done 2026-12-30 00:03): docs/design.md:287, two lines
      above the alt-n/alt-p reservation; test/components.bats:183 enforces alt-N. Likely where fzftab's stale hints came from.
- [x] **repl:sh run key alt-r collides with the global soft reload** (p2) [bug] (added 2026-12-30) (done 2026-12-30 07:04): `fzx -m repl:sh FILE --dry-run` binds alt-r twice: `nav resume` (FZX_KEYS[reload_soft], config/defaults.sh:11)
      and repl's `transform run` (modules/repl/config.sh:15). design.md's keys convention makes run alt-enter, which
      repl gives to "command". Give run alt-enter and command a second-form key, or another free key.
- [x] **help example `fzx preview-item ps 1` fails** (p3) [bug] (added 2026-12-30) (done 2026-12-30 09:15): lib/help.sh:184: exits 1 "no item 1" (ps:user lists only your processes; pid 1 is root's). Use ps:all, and add
      a test that runs the side-effect-free examples (config, keys, rows, preview, preview-item, help, stats) and
      expects exit 0; test/usage.bats:219 checks only their layout.
- [x] **old-style `usage:` lines for gc, rows and preview-item** (p3) [chore] (added 2026-12-30) (done 2026-12-30 09:15): lib/gc.sh:13, lib/rows.sh:209 and :262 print `usage: fzx gc [--all]` (which also omits --quiet) on a bad
      switch, where stats and bench print an error and the help-format v1 page. Same treatment as stats.

## 4. Core features

- [x] **Resume: the history position in the header** (p2) [feature] (added 2026-12-30) (done 2026-12-30 12:32): a screen opened from a
      history entry (`fzx --resume` with no session, `--resume=ENTRY`, enter in fzx:history) starts its header with
      the entry's place, dim white `3/15` (1/15 the newest), as fzx:history lists them when it opened.
- [x] **Resume: step to the next and previous history entries** (p2) [feature] (added 2026-12-30) (done 2026-12-30 12:32): on a screen
      opened from a history entry only, keys open the next newer and older entry in its place (the header's 3/15
      moving to 2/15 or 4/15); bound nowhere else.
- [x] **A key that opens fzx:history** (p2) [feature] (added 2026-12-30) (done 2026-12-30 12:32): a global key (FZX_KEYS) for the
      history of ended screens, from any screen.
- [x] **Rows for shell completion: `fzx rows`, `fzx preview-item`** (p2) [feature] (added 2026-12-11) (done 2026-12-11 21:04): fzf-tab (fork
      1.3.0+nj.31) swaps its plain completion rows for a module's, matched by the word the completion inserts:
      `fzx rows MODULE[:MODE]` prints `WORD<TAB>DISPLAY` (and `<TAB>HEADER` first), `fzx preview-item MODULE[:MODE]
      WORD` the module's preview of that item; no fzf, no tty. First users: ps and systemd.
      Done (0.174.0): lib/rows.sh, from each module's own fzf options; docker and tmux name their word
      (FZX_WORD_NTHS).
- [x] **Grepper and finder arguments in the prompt** (p2) [feature] (done 2026-11-10 21:09): in files (grep and the finder modes), a
      key that puts the rg/fd arguments into the query, enter applies them; show the current arguments in
      the preview's top line or a label. Prior art: resources/ (older setups). Grep mode's switch between
      grepping and fzf filtering (ctrl-t) shipped in 0.40.0; fd and ripgrep are already the tools used.
- [x] **Refresh hook: bindings too** (p3) [refactor] (done 2026-11-03 01:51): `FZX_REFRESH_CHANGE` (0.83.0) rebinds or unbinds the
      change event, so `packages:search` switches in place. `files:grep` stays a restart: its rows have a
      line field the other modes lack, and fzf cannot change `--accept-nth` (nor `--scheme`) while it
      runs; ps:top and ps:tree stay restarts too (the refresh loop, sorting).
- [x] **sessions: resumed trees in a pane** (p3) [feature] (done 2026-11-03 01:40): a kept tree resumed from the sessions list runs
      under the list's owner, not its own, so a placement change into or out of a split or float (which needs
      the tree's owner to relaunch) only works in the list's own placement. Handing the tree to the list's
      owner (it relaunches `state/current` of the resumed root) would let it move like any other.
- [x] **Output to a pane, and a list that stays open** (p2) [feature] (done 2026-11-27 16:48): `--to PANE|left|right|up|down` pastes
      the selection into a tmux pane found once at launch (`--submit`: and Enter), `--loop` keeps the list
      open and reloads after each enter (lib/output.sh, 0.131.0).
- [x] **tasks --paste through --to** (p3) [refactor] (done 2026-11-27 17:59): tasks binds its own enter for `--paste`, so `--to`,
      `--loop` and `--submit` leave it alone (lib/output.sh skips a module's own enter). It pastes a command
      line (`cd DIR && CMD`) rather than what it prints; an output hook (`<module>::output LINES...`) that
      turns the accepted rows into the text to send would let it use the shared path and gain `--loop`.
      Done (0.132.0): the opts hook names an action in `FZX_OUTPUT_ACTION` (tasks' new `line`) and sets
      `FZX_OUTPUT_NEWLINE=0`; `--paste PANE` is `--to PANE`.
- [x] **--to and --loop follow-ups** (p3) [feature] (done 2026-11-27 20:40): zsh completion for `--to` (directions, the window's
      panes), `--loop` and `--submit`; a footer note when the screen's module binds enter itself, so the
      flags do nothing there, rather than only a log line (0.133.0).
- [x] **fzf tables checked against the installed fzf** (p3) [test] (done 2026-12-02 15:32): `FZX_FZF_DEFAULT_BINDS` and the modifier
      groups (lib/keys.sh) and the --color keys (modules/colors/theme.sh) are copies of fzf's man page,
      relabelled by hand on each upgrade (0.75: a diff of man/man1/fzf.1 showed only new actions). A bats test,
      skipped without `man fzf`, that parses AVAILABLE ACTIONS' defaults and COLOR NAMES from the installed
      page and compares, so the next fzf upgrade fails a test instead of needing a manual diff.
      Done: test/fzf_tables.bats reads `fzf --man` (the binary's page; ~/.local/share/man had 0.66's) and binds
      each key of the f1 grid; it found `alt-gutter` missing from colors:theme.
- [x] **An fzx(1) man page** (p3) [docs] (done 2026-12-02 15:36): fzx has `--help` and a zsh completion but no man page. Generate
      `man/fzx.1` from the usage table in bin/fzx (plus the module list from `fzx _complete targets`) with a
      `just man` recipe and a test that it is current, so help, completion and man page share one source.
      Done: `fzx _man` (lib/man.sh) from fzx::usage_table and the repository's modules; test/manpage.bats.
- [x] **Piping** (p3) [feature] (added 2026-10-20) (done 2026-12-11 18:51): when stdin is not a tty and no module is given, match each manifest's `detect`
      against the first lines and pick the module (design.md, "Piping").
      Done (0.170.0): lib/stdin.sh, the stdin module, detect and stdin_rows in files, git, ps and docker; the
      lines shown as they came, in a fit popup in tmux; test/stdin.bats.
- [x] **fit: size from the first rows** (p2) [bug] (added 2026-12-11) (done 2026-12-11 19:46): the fit popup waits for the whole source
      before it sizes itself, so a stream (tail -f, a slow command) never fits; measure the first 100 rows as they
      come and resize then.
      Done (0.170.1): FZX_POPUP_FIT_SAMPLE rows, or what came before a FZX_POPUP_FIT_WAIT_MS pause; piped rows
      stream (the stdin_rows filters flush each line); bare numbers (seq) are no longer taken for pids.
- [x] **man: the page's own formatting and colors** (p3) [feature] (added 2026-12-11) (done 2026-12-11 20:01): the preview drops man's bold and
      underline (`col -bx`) and lets bat's man syntax guess; render the page's markup instead, in a style picked
      from samples, one of them matching Neovim's `:Man` colors (or nvcat).
      Done (0.171.0): the "calm" style picked from seven samples; colors in FZX_COLORS[man_*].
- [x] **Piping: more modules recognise their lines** (p3) [feature] (added 2026-12-11) (done 2026-12-11 20:25): a detect and stdin_rows for
      systemd (`systemctl list-units`), docker compose (`docker compose ps`), logs (`journalctl` lines), ssh
      (`user@host` lists), git branches and status (`git branch`, `git status --short`), and `git log` in its
      long form (the hash on a `commit` line, the lines under it belonging to it).
      Done (0.173.0): git status/branches/long log, systemd, docker compose ps/ls, ssh, journal lines (logs, `journalctl -t`).
- [x] **A popup sized to its rows** (p3) [feature] (added 2026-12-11) (done 2026-12-11 18:28): the `fit` placement, after fzf-tab's
      ftb-tmux-popup, with a minimum size (`FZX_POPUP_MIN`) so it never gets too small; in ctrl-^'s cycle, and
      what a plain popup of menu and actions does (`FZX_POPUP_FIT=1`). Piping's popups use it.
      Done (0.168.0): lib/fit.sh, `--fit`, test/fit.bats.
- [x] **f1: how old the version is** (p3) [feature] (added 2026-12-11) (done 2026-12-11 18:37): next to `fzx X.Y.Z` at the top of the f1 page,
      highlighted, how long ago that version was released (`fzx 0.167.0 (4 days ago)`).
      Done (0.169.0): fzx::version_age (lib/core.sh), the tag's date, else the CHANGELOG section's day.
- [x] **Completion integration** (p3) [feature] (added 2026-10-20) (done 2026-12-30 04:43): `**<TAB>` completion (`_fzf_complete_<cmd>`) backed by fzx
      modules for kill, ssh, docker, systemctl, git (fzf-rsc/completions).
- [x] **fzf sandbox** (p3) [feature] (done 2026-12-02 17:21): a mode for trying fzf options live: a target fzf started with `--listen`,
      the sandbox picks options to change and actions to send (POST to the socket), and reads the target's
      event log (a bind on each event writing to a file) to show what fired. Options that cannot change at
      runtime need a wrapper that relaunches the target. A walkthrough mode that steps through fzf's
      CHANGELOG and runs its code examples.
      Done (0.139.0): the sandbox module (`fzx -m sandbox`): options, actions, events; the target in a tmux
      split, relaunched for options fzf cannot change while running. The walkthrough is its own item below.
- [ ] **fzf sandbox: CHANGELOG walkthrough** (p3) [feature] (added 2026-12-02): a sandbox mode stepping through fzf's CHANGELOG
      (fetched once per fzf version into the cache): versions, then each one's entries and fenced examples; an
      example is shown first and runs in the sandbox's target split only on enter (it is code from the
      network). Starts from the installed version and goes back.

- [x] **change-info-command instead of the double toggle** (p2) [refactor] (added 2026-12-02) (done 2026-12-08 19:29): fzf 0.75.0 (installed) has
      `change-info-command` / `transform-info-command` (junegunn/fzf#4951; checked live over fzf.sock: it
      redraws the info line at once, `change-info-command()` restores the plain one). lib/output.sh redraws
      the --to mark with `+toggle+toggle` (fzx::_output_pane_set, output_cb) and launches an `--info-command`
      that reads meta/output_target on every info update. Print `change-info-command(printf %s "$FZF_INFO
      <target>")` with the target written in (fzf redraws only when the string changes), launch without
      --info-command when there is no target, drop the meta file and design.md's "no action for that".
- [x] **--to/--loop runtime keys are untested** (p2) [test] (added 2026-12-02) (done 2026-12-08 19:43): 0.141.0's fzx::output_pick (pane picked, esc,
      own pane refused inline, no tmux), fzx::output_loop_toggle (state/output_loop, title marks, border
      label), fzx::output_check (gone pane emptied with a footer note), fzx::output_state applied in a child
      screen, and output_owner_end printing the out file after a dropped target have no tests; only
      output_cb's gone path and the skip marks do (test/output.bats). Stub display-panes -P in the tmux stub.
      Done (0.150.2): output_check and the picked pane were covered since 0.143.1; the rest is now.
- [x] **The --to focus check costs a process per cursor move** (p3) [perf] (done 2026-12-02 23:59): `focus:+bg-transform(fzx _cb
      output check)` (lib/output.sh, fzx::output_binds) is bound whenever the tree has output state, even
      with --loop and no pane: every move starts bash, loads log/session/output, and logs "cb output check"
      at info (lib/callback.sh's log line). A single failed display-message (a busy server) also drops the
      target for good. Bind it only while a pane is set, log it at debug, and treat only "can't find pane"
      as gone. `--id-nth` (below) would also stop the extra focus events reloads fire.
- [x] **alt-K is silent on a tmux without display-panes -P** (p3) [bug] (done 2026-12-02 23:59): fzx::output_pick treats any error
      from `display-panes -P` (tmux 3.9's pane mode) like esc, so on an older tmux the key does nothing.
      Probe once (as floats probe `new-pane`) and either say "picking a pane needs tmux 3.9" in the footer
      or leave the key unbound; README's requirements should say what needs tmux 3.9 (floats, alt-K).
- [x] **`--to=` with an empty value is ignored** (p3) [bug] (done 2026-12-02 23:59): bin/fzx's `--to=*` branch leaves the target
      empty and drops the flag (exit 0, no target), while `--to ""` dies with "--to requires a pane". Apply
      the same non-empty check to both forms.
- [x] **--with-nth can change while fzf runs** (p3) [refactor] (done 2026-12-02 23:59): the ticked "Refresh hook: bindings too" and
      design.md say fzf cannot change --with-nth at runtime; `change-with-nth` exists since fzf 0.70.0 (needs
      --with-nth at launch) and `transform-with-nth` takes its whole output since 0.75.0. Only --accept-nth has
      no change action, and enter already goes through meta/accept, so files:grep could switch in place
      instead of restarting. Fix the docs; then try it, keeping fzx::_freeze_opts' --with-nth rewrite.
      Done (0.143.1): design.md corrected. files:grep stays a restart: the path modes' `--scheme=path` and
      `--keep-right` have no runtime action, and grep's line field changes every action's baked-in arguments.
- [x] **Keep the focused item across reloads** (p3) [feature] (added 2026-12-02) (done 2026-12-09 15:04): `--id-nth=1` (fzf 0.71.0) with `track-current`
      keeps focus on the item, not the row index, through toggle, sort and refresh reloads
      (fzx::reload_action) and the output loop's clear-selection+reload; since 0.74.5 (junegunn/fzf#4931)
      focus then fires only when the item changes. Only todos and tests keep their item today. For modules
      whose first field is an id, launch with --id-nth=1 and put track-current before those reloads.
- [x] **Open in the running nvim** (p2) [feature] (added 2026-12-02) (done 2026-12-08 19:46): go/edit always exec $EDITOR (lib/go.sh fzx::go_editor), so
      enter from a popup starts a second editor beside the one open in the window. Find an nvim server in
      this tmux window (pane_pids matched to $XDG_RUNTIME_DIR/nvim.<pid>.* sockets, or $NVIM), send
      `nvim --server S --remote-send ':e +LINE FILE<CR>'`, focus its pane and close fzx; FZX_GO_NVIM=
      window|session|off picks the scope. Covers files, grep, git, recent, todos and tasks at once. From
      resources/fzf-tmux-vim.sh:5-50 (socket discovery, nvr).
- [x] **Cycle the search scope** (p3) [feature] (added 2026-12-02) (done 2026-12-09 15:06): one key (FZX_KEYS[scope], e.g. alt-/) switches the columns
      the query matches with change-nth, named in the prompt or label; components.tsv gains `scope` rows
      (`scope command 4..`, `scope host 3`), listed in f1 and kept through reloads like toggles. Fits history
      (command, directory, host), git log (subject, author), ps (command, user). change-nth is used only by
      the sandbox today. From resources/fzf/core/actions.sh:22,33.
      Done: alt-q, since alt-/ is fzfrc's toggle-preview; history's directory is not a column, so not a scope.
- [x] **Click a column header to sort** (p3) [feature] (added 2026-12-02) (done 2026-12-09 15:13): one core bind, `click-header:transform(fzx _cb ...)`,
      maps FZF_CLICK_HEADER_WORD / _NTH to the module's sort row for that column (a second click reverses
      where the module offers it). Modules with header rows (ssh, history, ps, packages) sort by keys only.
      From resources/fzf/.fzfrc:128 (a stub never filled in).
      Done, by the click's place: in a list of one displayed field fzf names the whole row. No reversing: no
      module offers it.
- [x] **The preview takes what the list leaves** (p3) [feature] (added 2026-12-02) (done 2026-12-09 15:13): an opt-in `~` suffix on a
      FZX_PREVIEW_LAYOUTS entry (`0:down,50%~`) binds result to a layout callback that sizes an up/down
      preview by FZF_LINES - FZF_MATCH_COUNT, clamped, skipped when unchanged; menu groups, todos:here and
      narrow popups show a few rows over half a screen of empty list. lib/layout.sh sizes by width only
      (start/resize). From resources/fzf/core/actions.sh:37-46.
- [x] **Quick modules from config** (p3) [feature] (added 2026-12-02) (done 2026-12-30 04:30): FZX_QUICK[name]="source=CMD;preview=CMD;enter=CMD;
      desc=TEXT" in config.sh, turned by a built-in `quick` module into `quick:name` entries with the session
      cache, f1, stats and --to/--loop; one-off lists (a project's logs, a host group) are not worth a module
      directory. From resources/fzfg/README.md:121,241 (profiles) and resources/fzfmenu/menu.zsh:35-50.
- [x] **Floats: keep a zoomed window zoomed, title the pane** (p3) [bug] (added 2026-12-02) (done 2026-12-09 18:32): fzf creates its floating panes with
      `new-pane -A` on tmux 3.8+ (junegunn/fzf#4927, 0.74.5) so they stay over a zoomed pane, and titles
      them with the border label (#4853). lib/run.sh's fzx::_fzf_float / _fzf_pane call new-pane without -A or
      -T. Check whether an fzx float unzooms a window today, then pass -A where `list-commands new-pane`
      lists it, and -T with the session title.
- [x] **Floats and splits: wait-for instead of polling** (p3) [perf] (done 2026-12-03 05:38): fzx::_fzf_pane loops `sleep 0.1` plus
      `tmux list-panes -a | grep` until split.rc appears, about 20 processes a second while a split or float
      is open. fzf's own floating pane runs `...; tmux wait-for -S SIGNAL` and blocks on wait-for. A pane
      closed by hand never signals: keep a pane-exited hook that signals, or a much slower poll.
- [x] **debug state: the listen status's progress** (p3) [chore] (added 2026-12-02) (done 2026-12-10 17:00): since fzf 0.74.4 (junegunn/fzf#4903,
      #4907) `progress` in the --listen GET status resets when a search starts, so 100 means the matches
      belong to the query shown. lib/debug.sh prints `reading` but not `progress`; live checks
      (test/tmux.bats) could wait for progress 100 instead of a fixed time.
- [x] **debug preview: color highlighting** (p3) [feature] (added 2026-12-11) (done 2026-12-11 20:25): the f2 debug preview
      (`fzx::debug_preview`, lib/debug.sh) is plain text; color its section headings, keys and values (and
      errors or warnings) as the other previews do, from the module's theme colors.
      Done (0.173.0): FZX_COLORS[debug_*]; values by kind, a module debug line reporting a failure in debug_bad.
- [x] **fzx doctor: check the environment and the installed completions/man page** (p3) [feature] (added 2026-12-29) (done 2026-12-30 03:26):
      fzf version (0.75: --popup, --footer, --listen), tmux new-pane, prettypath, curl, jq, and whether the installed
      `_fzx`, bash completion and man page match what `fzx completion zsh|bash` and `fzx _man` print now; the
      completion bugs above went unnoticed because a stale or broken installed completion is silent. From the help spec.
- [x] **notes: footer notes carry ✓/✗ through shared helpers** (p3) [refactor] (added 2026-12-11) (done 2026-12-30 03:22): the core's notify
      writes "✓ <description>" / "✗ <name> failed: <line>"; git (actions.sh:504-518), fzx (actions.sh:45), fzftab
      (actions.sh:132), colors (actions.sh:280) build unmarked notes; silent actions whose effect is hidden give no
      note at all (capture and tmux paste; music remove; aws console and login; fonts folder; recent remove). Fix:
      `fzx::note_ok` / `fzx::note_fail` in lib/callback.sh; `notify` on those actions.
- [x] **Borderless previews pipe every preview through `sed -u`** (p2) [perf] (added 2026-12-30) (done 2026-12-30 07:09): lib/callback.sh:31,33 indent each preview line with `sed -u 's/^/ /'` while FZX_BORDERLESS=1: GNU sed -u
      reads a byte per syscall (the 8s history load, fixed only in fzx::glyphs_plain). 76 KB colored preview: 25 ms vs
      4.6 ms with `stdbuf -oL sed`; 200 KB from a file 225 ms vs 7 ms. On every focus change. Also lib/stdin.sh:117
      (`fzx::stdin_rows_plain`, 1M piped lines 2.24s vs 0.43s) and modules/docker/actions.sh:68.
- [x] **Trigger completion after sudo never reaches fzx** (p2) [bug] (added 2026-12-30) (done 2026-12-30 07:17): fzf picks `_fzf_complete_${words[1]}`: for `sudo systemctl restart **` that is sudo, so path completion
      runs; fzx-complete's skip-past-sudo (shell/fzx.zsh:366-368) and test/zsh.bats:178 cover a call fzf never
      makes. Define `_fzf_complete_sudo` (and env, command, nohup) handing off to the inner command when it is in
      FZX_ZSH_COMPLETE; add a zpty test driving the real fzf-completion widget.
- [x] **Trigger completion mappings that insert the wrong kind of word** (p3) [bug] (added 2026-12-30) (done 2026-12-30 09:26): fzx-complete-target (shell/fzx.zsh:347-349): `git push|pull|fetch **` opens branches where git's first
      operand is a remote (`git push origin/main` fails); `git commit **` opens the log where git wants paths
      (hashes only after --fixup, --squash, -c, -C). Use the previous words to pick the mode.
- [x] **Trigger completion first-prompt gap with a deferred fzf load** (p3) [bug] (added 2026-12-30) (done 2026-12-30 09:26): fzx-complete-install (shell/fzx.zsh:382-396) re-applies fzx's functions only in precmd; when fzf's
      completion loads after the first prompt (zinit wait, zsh-defer), `kill **` and `ssh **` get fzf's own for the
      first command line. Also check from a line-pre-redraw zle hook (cheap: compare
      `$functions[_fzf_complete_kill]`), or wrap the fzf-completion widget.
- [x] **`fzx _complete targets` ignores the user's components.tsv overrides** (p2) [bug] (added 2026-12-30) (done 2026-12-30 07:11): lib/complete.sh:64-72 reads only the module's own components.tsv, not
      $FZX_CONFIG_DIR/modules/M/components.tsv (fzx::comp_load, lib/components.sh:55): added modes never
      complete, modes turned off still do, and the cache's staleness check ignores the override file.
- [x] **Killed searches and reloads leave count.PID, source_err.PID and data/VIEW.PID files** (p2) [bug] (added 2026-12-30) (done 2026-12-30 07:11): lib/callback.sh:463,474-485,494: the redirect creates the file when the pipeline starts, the rm runs only
      when the callback finishes, and fzf kills the previous `_cb search` on every keystroke. Reproduced: three
      killed searches left three count.PID files. Open-and-unlink as fzx::_cb_actions does, or have gc sweep them by
      dead pid as _render_spool does.
- [x] **`fzx preview` outside a session leaks render spools into $TMPDIR** (p3) [bug] (added 2026-12-30) (done 2026-12-30 09:18): lib/render.sh:62-70 sweeps dead render.PID.* only with FZX_SESSION_DIR set; otherwise the spool goes to
      ${TMPDIR:-/tmp} without fzx::mktemp, so gc never sees it. Plain fzf previews (fzf-preview) are killed on each
      cursor move: three killed `fzx preview big.md` runs left three spools. Use fzx::mktemp there too.
- [x] **Common code extensions miss the preview's extension table** (p3) [perf] (added 2026-12-30) (done 2026-12-30 09:18): lib/preview.sh:84 lists .tsx but not .ts, .mts, .cjs, .scss, .php, .kt, .swift, .hs, .ex, .json5, .jsonc,
      .mk, nor Makefile, Dockerfile, *.lock: each forks `file --mime` (`FZX_PREVIEW_DEBUG=1 fzx preview a.ts`:
      mime:text -> nvcat:typescript).
- [x] **Action and notify stderr go into the log uncapped** (p3) [bug] (added 2026-12-30) (done 2026-12-30 09:20): lib/callback.sh:46 appends a non-terminal action's stderr to FZX_LOG_FILE, and _cb_notify (593, 637) the
      whole notify.PID file; FZX_LOG_STDERR_KB caps only sources. A chatty background action (docker pull) can flood
      the log between log-guard checks. Route both through fzx::_cb_stderr. (From reading the code.)
- [x] **meta/footer_seq is read-modify-write without a lock** (p3) [bug] (added 2026-12-30) (done 2026-12-30 09:20): lib/callback.sh:670-673: two notes at once (a background notify and a source failure note) can both read N
      and write N+1, so the first note's restore timer clears the second early. flock, or a unique id
      ($EPOCHREALTIME-$BASHPID) compared for equality. (From reading the code.)
- [x] **`--query` takes the next switch as its value** (p3) [bug] (added 2026-12-30) (done 2026-12-30 09:18): bin/fzx:236-238: `fzx -m files --query --dry-run` uses `--dry-run` as the query and launches fzf. Refuse a
      separate value starting with `-` (`--query=-x` still works); `fzx stats --since` with no value silently means
      no filter: require it.
- [x] **FZX_STDIN_PLACEMENT from the environment is ignored** (p3) [bug] (added 2026-12-30) (done 2026-12-30 09:18): config/defaults.sh:88 sets `FZX_STDIN_PLACEMENT=fit` outright, overriding the environment
      (`FZX_STDIN_PLACEMENT=inline cmd | fzx` still opens a popup); found testing repl. `${FZX_STDIN_PLACEMENT-fit}`,
      and check defaults.sh for others set the same way.
- [x] **bash shell integration** (p3) [feature] (added 2026-12-30) (done 2026-12-30 10:26): shell/ has only fzx.zsh. fzf's bash completion uses the same `_fzf_complete_CMD` contract
      (`_fzf_setup_completion`), and fzx-complete-target's mapping is shell-independent: move it into
      `fzx _complete target CMD WORDS...` and add a small shell/fzx.bash with `**<TAB>` and a few `bind -x` widgets.

## 5. Module improvements

- [x] **colors: richer color preview** (p2) [module] (added 2026-12-30) (done 2026-12-30 11:02): black and white text on the color as
      background, a row of Nerd Font icons in the color, and below the properties an opacity table, 0.9 to 0.1:
      a swatch, sample text on black and on white, the blended hex for each (pure #000000/#ffffff). 256, names,
      custom, and fzx values that are 38;5 or 38;2; the 16 get the text lines and icons only.
- [x] **colors:custom, colors of your own** (p2) [module] (added 2026-12-30) (done 2026-12-30 11:02): a mode listing saved colors
      (~/.config/fzx/colors.tsv, "hex<TAB>name"); a query that parses as a color (`:#00ffff`, `00ffff`,
      `(95,175,175)`, `95,175,175`, `95 175 175`, an optional name after it, else CustomColorN) shows a "+ add" row
      with the full preview, enter saves it; alt-x deletes. Also listed in the names mode and offered in the pick
      mode.
- [x] **music: the Spotify queue in the queue mode** (p2) [feature] (added 2026-12-12) (done 2026-12-29 22:41): `fzx -m music` lists only MPD's
      queue (`music::queue`, `mpc playlist`), so while Spotify plays it shows MPD's leftovers (2026-12-12: 2 MPD
      songs). Show Spotify's queue when Spotify is the player playing, MPD's otherwise, chosen as `i3_music.sh`
      does (Soloist, the app, spotifyd; a stalled app counts as not playing). Source: `musicman player spotify
      queue [COUNT] --format=json` (about 0.2 s), the song playing marked first. The Web API cannot remove,
      reorder or jump within the queue: on Spotify rows enter skips ahead to the chosen song (`player spotify
      next`, that many times) and delete, move and clear are hidden from the actions and f1; the header says
      which player's queue it is. Tests: a stub `musicman` with a queue fixture in test/music.bats; the docs'
      components table.
- [x] **todos: aim at the Claude Code pane in the window** (p2) [feature] (added 2026-12-12) (done 2026-12-12 06:58): launched in tmux with
      none of --to, --loop, --print or --paste, todos sends to the window's Claude Code pane (pane_current_command
      claude) as if given --to PANE --loop; in a popup (fzx's own, or tmux display-popup) --to only. Several
      Claude panes: the one in the same git project, else none. Once per tree (its toggles stay the user's);
      FZX_OUTPUT_CLAUDE=0 turns it off.
- [x] **git: forgit's log tree and emoji** (p2) [feature] (added 2026-12-11) (done 2026-12-11 21:17): replacing forgit (wfxr/forgit, ~/.shell's
      zinit) step 1: a `tree` toggle in git:log, on by default, for `git log --graph`'s branched layout (the
      flat list when off); `:name:` emoji notation in subjects drawn as emoji when `emojify` is installed.
      Done (0.175.0): the tree toggle on alt-T; FZX_GIT_EMOJI.
- [x] **git: a diff mode** (p2) [feature] (added 2026-12-11) (done 2026-12-11 21:23): forgit step 2, `git:diff [REV [REV2]] [-- PATHS]`: the files
      changed between two revisions, or a revision and the work tree, their status letters; the preview the
      file's diff (delta), enter full screen, ctrl-e edits it.
      Done (0.176.0): `git:diff [--rev A | --rev A..B]`, alt-v blame; paths and enter's full screen left out (enter
      prints the paths, as status does; fzx's preview zoom is the full screen).
- [x] **git: blame of any tracked file** (p3) [feature] (added 2026-12-11) (done 2026-12-11 21:29): forgit step 3, forgit's blame picks from every
      tracked file; alt-v already shows blame for status and commit files.
      Done (0.177.0): the blame mode, every tracked file (at --rev too), blamed in the preview.
- [x] **git: forgit's smaller verbs** (p3) [feature] (added 2026-12-11) (done 2026-12-11 21:50): forgit step 4: branches: enter on a query that
      names no branch creates it; a key for the commits a branch has that HEAD lacks (HEAD..BRANCH, to pick);
      status: restore a file from HEAD outside FZX_GIT_DESTRUCTIVE (it asks).
      Done (0.178.0): alt-N (a key of its own: enter stays fzx's), alt-H, alt-D restore.
- [ ] **Retire forgit** (p3) [chore] (added 2026-12-11): forgit step 5, in ~/.shell: the fglo, fgd, fga, fgrh, fgi,
      fgcf, fgcb, fgco, fgclean, fgss, fgcp, fgrb, fgfu aliases on fzx's git modes, then drop wfxr/forgit from
      zsh/plugins/widgets.zsh and zsh/plugin-configs/forgit.zsh; after steps 1-4 have been in use a while.
- [x] **todos: the project's name in the title** (p3) [feature] (added 2026-12-11) (done 2026-12-11 07:40): `todos:fzx` instead of `todos:here`,
      through a `<module>::mode_titles` hook (lib/opts.sh).
- [x] **workspaces: open several, and start new ones** (p2) [feature] (added 2026-12-11) (done 2026-12-11 02:52): enter and alt-enter open
      every marked workspace (`workspace open --detach`, tmux 0.64.0); the claude and repos toggles list directories
      that are not workspaces yet.
- [x] **youtube: hand the picked videos to a music library** (p2) [feature] (added 2026-12-05) (done 2026-12-05 03:52): alt-L,
      or enter with `FZX_YOUTUBE_ENTER=library`, runs `FZX_YOUTUBE_LIBRARY_CMD` (musicman youtube) on the
      marked videos; the module turns on `--multi` itself.
- [x] **todos: follow TODO.md as it changes** (p2) [feature] (done 2026-12-02 15:40): the tmux claude layout (~/.config/tmux
      layouts/10-claude.sh, tmux 0.51.0) keeps `fzx --mode=todos --loop --to=left` open beside Claude, which
      ticks and adds items all session; the list only rescans on ctrl-r or after a paste, so it goes stale and
      enter can hit "no longer the open item". A watcher (inotifywait on the listed files, else a poll of
      their mtimes) started with the session that sends `reload` through fzf's --listen socket, keeping the
      focused item by its title; stops with the session. Opt-in per mode or on with --loop.
      Done: on for every todos screen (FZX_TODOS_WATCH=1); inotifywait, else a poll; `--id-nth=4,5` (title,
      file) with a one-off track-current keeps the focus. Checked live: an item inserted above kept it.
- [x] **git: the dotfiles repository** (p2) [feature] (done 2026-11-10 20:35): the git module over dotbare's bare repository (`~/.cfg`,
      work tree `~`) through `--git-dir`/`--work-tree` arguments, with a menu entry where `~/.cfg` exists;
      status limited to tracked files (dotbare's `status.showUntrackedFiles no`). dotbare is installed here
      (~/.dotbare) and is how ~/.config projects are versioned.
- [x] **git: grep, reset and clean** (p3) [feature] (done 2026-11-03 19:56): a `git grep` mode (as files:grep, over the index or a
      commit), reset to the selected commit (soft, mixed; hard only with FZX_GIT_DESTRUCTIVE=1) and clean
      of untracked files with a dry-run preview. Refs: fzfmenu/proto-widgets/git/fzg-grep, fzg-reset, fzg-clean.
- [x] **dirs: bookmark from the list** (p3) [feature] (done 2026-11-03 19:43): add and remove bookmarks with keys (fzf-marks' mark/unmark),
      kept in a file under FZX_STATE_DIR instead of only FZX_DIRS_BOOKMARKS in config. Ref: fzf-marks.plugin.zsh.
- [x] **music: recommendations and missing albums** (p2) [feature] (added 2026-12-10) (done 2026-12-10 22:02): alt-R and alt-W, through
      `musicman recommend --files` (1.129) and `musicman discography ARTIST --fzf`.
- [x] **music: musicman 1.115 to 1.117** (p2) [feature] (added 2026-12-10) (done 2026-12-10 11:45): smart playlists built and
      changed step by step, their order, limit and Spotify playlist, MPD's modes, saving the queue on Spotify.
- [x] **music: songs mode, and temporary playlists that go back by themselves** (p2) [feature] (added 2026-12-09) (done 2026-12-09 20:49): enter on
      songs plays through musicman 1.109's `player mpd play`, alt-a through `player add`.
- [x] **music: smart playlists and side trips through musicman** (p2) [feature] (done 2026-11-14 23:48): a `music:smart` mode over
      musicman's saved presets (named filter sets that make a dynamic playlist), and playlist control
      through `musicman player` so it reaches Spotify as well as MPD. Needs musicman (github.com/njhoffman/musicman)
      with `musicman smart`, `player play --main`/`--shuffle`/`--files -`, `player back --peek` and the
      runtime back-point file (musicman TODO.md section 9, the "fzx:" items); every part below is skipped,
      not broken, without them.
      - **Presets**: musicman owns them (`~/.config/musicman/smart.yml`, name to filter terms, e.g.
        `study: context:Study mood:Upbeat rating:4.5`), so the CLI, the rofi menu and fzx share one list. fzx
        stores none of its own.
      - **Source**: `musicman smart --list --format tsv`: NAME TERMS SONGS SPOTIFY (the song count, and how
        many have a Spotify id) per preset, in file order; rows show the name, the terms dimmed, and the
        counts. musicman's CLI takes over a second to start (musicman TODO "CLI startup"), so the list is
        cached under FZX_CACHE_DIR, keyed by the mtimes of smart.yml and the library database, and this mode
        is not FZX_PERSIST=none like the rest of the module.
      - **Preview**: from the row plus a cached `musicman smart show NAME --format tsv --limit 30` (the first
        songs: artist, title, rating), written in the background on first focus; `fzx _cb preview` never
        waits on musicman. Below them, the counts by rating and grouping, and the songs without a Spotify id.
      - **Actions** (smart mode): enter plays the preset as the main list (`musicman player play --main
        --shuffle <terms>`: replaces the queue and forgets the back point); alt-enter plays it as a side trip
        (`musicman player play <terms>`: back returns to what played); alt-a adds it (`player add`); alt-e
        edits its terms (asks on the terminal, `musicman smart save NAME TERMS`); alt-w saves the query as a
        new preset (asks for the name; the query is the filter terms); alt-X deletes the selected presets
        (confirm, `musicman smart rm`). Toggles: alt-2 `ordered` plays in library order instead of shuffled;
        alt-3 `mpd` sends to MPD even when Spotify plays (`musicman player mpd ...`).
      - **Back, in every music mode**: alt-b runs `musicman player back` (silent, reload); the header shows
        the back point when there is one (`back: Artist - Title`, read from the runtime file whose path
        `musicman player back --peek --path` prints, looked up once per session; `--peek` itself only when
        that is missing), and alt-b is left out of f1 when there is none. enter in smart mode forgets the
        back point (`--main`): its f1 description says so.
      - **Side trips from the library modes**: artists, albums, playlists and tracks get alt-enter as a side
        trip when musicman has `--files` (it remembers the queue first): the files fzx already lists
        (`mpc -f %file%`) go to `musicman player mpd play --files -`, always MPD since they are library
        files; without it they keep today's mpc replace.
      - **Menu**: a `music:smart` entry where `command -v musicman` succeeds, with the preset count as its
        summary; `music::applicable` passes for that entry without MPD (Spotify only).
      - **Tests**: test/music.bats with a stub `musicman` that answers `smart --list`/`show` from fixtures and
        records `player` calls: the rows, the preview without and with the cache, each action's command line,
        the back header with and without a point, and the mode hidden without musicman.
      - **Docs**: the module paragraph in docs/design.md, the components table (modes, toggles, actions), and
        a CHANGELOG entry.
      - **Landed** (0.116.0) with these differences: back is alt-B and saving the query is alt-s in smart
        mode (alt-b and alt-w are in FZX_RESERVED_KEYS); musicman is read as JSON, not TSV (its global format
        check refuses tsv, musicman TODO "smart --format tsv is refused"), which also gives the terms as
        words; the preview has no grouping counts or songs without a Spotify id (`smart show` gives artist,
        title, rating and file); alt-B stays in f1 whenever musicman is there (the table is fixed at launch),
        and says so in the footer when there is no back point.
- [x] **music: rate and tags listed in modes without songs** (p3) [bug] (done 2026-11-15 00:59): their descriptions are scoped
      `queue, songs:`, and `songs` is not a mode, so `fzx::mode_desc` takes the whole description as
      unscoped and f1 lists them in artists, albums, playlists and smart, where they refuse. Scope them to
      `queue, tracks:` (modules/music/components.tsv).
      Also its "(musicman; asks ...)": a "; " inside the text ends a part, and a part that names no mode
      makes the whole description unscoped (the item below).
- [x] **A "; " inside a scoped description unscopes it** (p2) [bug] (done 2026-11-15 00:59): `fzx::mode_desc` (lib/components.sh)
      splits on every "; ", so text like "(asks soft or mixed; hard with ...)" makes a part without
      "MODE: ", and the whole description then applies in every mode: f1 and the actions menu list the row
      everywhere, and a scoped toggle shows in every footer. Hit now: bluetooth scan (all:), docker run
      (images:), files multiline (grep:), git reset (log, reflog:). Fix in the lib, splitting only at a
      "; " followed by known modes and ": " (robust, one place), or reword the four rows (no lib change,
      but the next description falls into it again); plus a test that scans every module's table.
- [x] **snippets and paste history** (p3) [feature] (done 2026-11-27 01:59): both kinds: an automatic history of what capture and tmux
      buffers paste (newest first, under FZX_STATE_DIR), and named snippets saved on purpose (snippetdb's
      put/get/remove/list). Open: a capture mode, or a module of its own that the zsh widgets can use
      outside tmux too. Ref: resources/fzfmenu/proto-widgets/tmux/snippetdb.
- [x] **Test fzx::pretty against a real prettypath** (p3) [test] (done 2026-11-11 08:48): test/pretty.bats runs every case against a
      stub that reimplements prettypath's `--base`, `--dirs` and `--field` by hand, so a change in prettypath
      (or a stub that drifts from it) goes unnoticed. Add a few cases that use the installed prettypath when
      `prettypath --version` is 0.2.0 or later (skipped otherwise): fzx::pretty with a base and `--dirs`, and
      fzx::pretty_field on a row with a trailing-"/" path, checked with the escapes stripped.
- [x] **Drop support for prettypath before 0.2.0** (p3) [refactor] (done 2026-11-11 08:48): lib/pretty.sh keeps three paths (current,
      sound, legacy): the slash sed, the prefix-strip awk, the plain-display fallback and the join in
      fzx::pretty_field exist only for prettypath 0.1.x and older, with their tests and stub modes. Once no
      machine runs one, require 0.2.0 (a `legacy` level shows plain displays and logs why) and remove them.
- [x] **design.md quotes old prettypath speeds** (p3) [docs] (done 2026-11-11 08:48): docs/design.md gives "about 13µs per path
      (20k paths in 0.26s)", measured on prettypath under lua 5.1 before 0.1.0. Under luajit (prettypath
      0.3.0's launcher) `make bench` there shows about 3-4µs per path for the default format. Update the
      figure or drop it in favor of pointing at prettypath's `make bench`.
- [x] **Actions menu: what enter does** (p2) [feature] (done 2026-11-14 06:10): without a default action row (repos: enter prints the
      path) or with the module's own enter (todos --paste) the menu did not say what enter runs; a first
      `enter` row now does (`meta/enter`, `FZX_ENTER_DESC`).
- [x] **repos: ctrl-r rescans** (p2) [feature] (done 2026-11-14 06:10): ctrl-r only re-read the scan cache and the rescan action had no
      key; the row takes the reload key (`reload` in the key column) and runs in the background (new
      `background` flag), reloading when the ~10s scan is done.
- [x] **todos: parents and a fallback to all** (p2) [feature] (done 2026-11-14 06:10): here mode walks the parents up to ~ (it stopped
      at the repository's top, or at the directory itself outside one), and a launch naming no mode starts
      in all when there is no TODO.md (`<module>::start_mode`), so alt-i always shows something.

- [x] **pass: secrets stay in tmux's paste buffers** (p2) [bug] (done 2026-12-02 20:25): without wl-copy/xclip/xsel (ssh into tmux)
      fzx::clip writes with `tmux load-buffer -`, a new automatic buffer; the restore after FZX_PASS_CLIP_TIME
      pushes another and leaves the secret in the stack until buffer-limit evicts it. tmux:buffers then
      lists and previews it in full, and pasting it from there writes it into the paste history. Use a named
      buffer on the tmux path (`load-buffer -b fzx-pass`, `delete-buffer -b fzx-pass` when the timer ends), or
      refuse to copy secrets without a system clipboard (modules/pass/actions.sh, lib/builtin.sh).
- [x] **Text from elsewhere skips fzx::glyphs_plain** (p3) [bug] (added 2026-12-02) (done 2026-12-09 18:32): the new-module checklist (docs/design.md)
      asks for it on display fields of other people's text; only browser, gpg, history, i3, kdeconnect and
      ssh use it. Missing in git (log, reflog, stash, branch and tag subjects: git/source.sh), github (issue,
      PR, notification titles), youtube, and likely music, logs, claude, todos and docker. glyphs:gitmoji
      (0.138.0) makes it live: 21 of its emoji end in VS16, so commits written with it misalign fzx's own git
      log. Pipe the display fields through `fzx::glyphs_plain N`, with a test per module. Unchecked live.
- [x] **files: move, copy, rename, new** (p2) [feature] (added 2026-12-02) (done 2026-12-10 16:26): files has go, edit, apply, undo and trash but nothing
      that moves or copies. alt-M / alt-C open a dirs child picker (as alt-a opens args) whose enter is the
      destination, then `mv -t` / `cp -a -t` with a confirm and a reload; a rename asks a name for one path
      and edits several as a list in $EDITOR (vidir style, fzx::edit_text); a key makes a new file or
      directory. From resources/fzf/reference/fzf-scripts/fzmv:38-90.
- [x] **capture: the whole window, and more kinds** (p2) [feature] (added 2026-12-02) (done 2026-12-10 16:57): capture reads one pane (alt-. / alt-,
      step between panes) for six kinds. Add a scope toggle (pane / window / session) with a pane column and
      the origin pane as the paste target, kinds for quoted strings, commands typed at a prompt
      (FZX_CAPTURE_PROMPT, or OSC 133 marks), emails and git remotes, and FZX_CAPTURE_PATTERNS[name]=ERE for
      user kinds. From resources/fzfmenu/widgets/tmux/fzf.tmux-capture.lib.sh:5,36-77 and
      fzfmenu/proto-widgets/tmux/quetty.
- [x] **dirs: parents, the shell's stack, named directories** (p3) [feature] (added 2026-12-02) (done 2026-12-10 16:26): modes for every ancestor of
      $PWD (or --dir), nearest first; the zsh dirstack; and `hash -d` names, the last two added to the dump
      modules/shell/dump.zsh writes. dirs has only all and bookmarks. From resources/fzf-rsc/cd.zsh:26-38,
      fzfmenu/vendors/widgets/fzf-insert-named-directory, fzf/reference/fzf-dir-navigator.zsh.
- [x] **ssh: files on a host** (p3) [feature] (added 2026-12-02) (done 2026-12-10 16:26): a hidden ssh:files mode (ctrl-o on a host, `--host H [--dir
      D]`) streaming `ssh H fd -t f . D || find D` (BatchMode, ConnectTimeout), cached per host:dir; the
      preview `ssh H head` (FZX_SSH_PREVIEW_REMOTE=0 off); alt-F rsyncs the picks through the existing fetch,
      instead of typing remote paths. From resources/fzf/reference/fzf-scripts/sshget:47-69.
- [x] **man: full text and cheat.sh** (p3) [feature] (added 2026-12-02) (done 2026-12-10 16:57): man:content, a live search of page contents
      (`man -Kw --regex Q` over FZX_MAN_SECTIONS, restart like files:grep, the preview at the match); and a
      preview toggle cycling man, tldr and `cht.sh/NAME?T`, cached a day like tldr. man uses only `man -k .`.
      From resources/fzfmenu/proto-widgets/development/fzr-man:10-18 and resources/fzf.man:36-38.
- [x] **git: .gitignore templates** (p3) [feature] (added 2026-12-02) (done 2026-12-10 16:57): git:ignore-templates (hidden, a key from status/clean)
      lists `gh api /gitignore/templates` (cached FZX_GITHUB_CACHE_TTL), previews each template, and appends
      the picked ones under `### NAME` headers, skipping ones present; git::ignore appends paths only. From
      resources/fzfmenu/proto-widgets/git/fzg-ignore:2-40 (forgit).
- [x] **menu/actions.sh has no runnable guard** (p3) [chore] (added 2026-12-02) (done 2026-12-10 16:57): the only module source/preview/actions script
      without the `[[ "${BASH_SOURCE[0]}" == "$0" ]]` block CLAUDE.md asks for; add one dispatching
      `menu::transform "$@"`.
- [x] **Modules: floating panes where they open tmux panes** (p3) [module] (added 2026-12-03) (done 2026-12-08 21:20): sandbox (source.sh:306), tests
      (actions.sh:101) and colors (actions.sh:142) open their side panes with `split-window`, and the tmux
      module's scratch action runs the tmux config's popup-shell.sh (`display-popup`, which tmux next-3.9 no
      longer documents). Offer a floating pane there (`new-pane`, probed as the float placement probes it:
      `list-commands new-pane`), with `-A` over a zoomed window; `-O` (modal) only for one-shot tools, since
      a window holds one modal pane and fzx's own float may be it. tmux module: mark floating and modal panes
      in panes mode (`#{pane_floating_flag}`, `#{pane_modal_flag}`), which are otherwise listed as ordinary
      panes. Syntax and findings: docs/tmux.md "Floating panes", ~/.shell/docs/reference/tmux/floating-panes.md.
- [x] **files: undo deletes the backup even for files it did not put back** (p2) [bug] (added 2026-12-29) (done 2026-12-29 22:42):
      `files::replace_undo` (modules/files/actions.sh:150-170) leaves files that changed since the replacement (or
      whose write fails), then `rm -rf "$dir"` anyway: their only pre-replacement copy is gone. Fix: remove the
      backup only when every file went back; otherwise rewrite `$dir/files` to the remaining entries and print its path.
- [x] **firewall: deny on an app profile runs unconfirmed** (p2) [bug] (added 2026-12-29) (done 2026-12-29 22:43): `ufw deny PROFILE`
      updates an existing allow in place (modules/firewall/actions.sh:114-116, components.tsv `deny alt-D`), so one
      alt-D on OpenSSH cuts a remote session; enable, disable and delete already confirm. Add `confirm`, and warn when
      a selected profile covers the current SSH port.
- [x] **ps: ctrl-x on other users' processes escalates through a cached sudo, unasked** (p3) [bug] (added 2026-12-29) (done 2026-12-30 00:23):
      `ps::_signal` falls back to `sudo -n kill` (modules/ps/actions.sh:12); within the sudo timestamp a mistaken
      selection of root daemons is terminated silently. The 2026-12-12 confirm decision covered ps:kill, not this.
      Fix: confirm only when a pid is not ours and would go through `sudo -n`, or leave root processes to sudo-term.
- [x] **github: `ghfetch --dest` hangs, and `--dest` after the URLs is read as a URL** (p2) [bug] (added 2026-12-29) (done 2026-12-29 22:45):
      `--dest) dest="${2:-}" && shift 2` (modules/github/actions.sh:100) loops forever when `--dest` is last
      (`timeout 3 ... fetch --dest` exits 124); options stop at the first URL, but usage says `ghfetch URL... [--dest DIR]`.
      Check the value, collect options anywhere (or change the usage), bats for both.
- [x] **ssh: fetch with selected files falls through and asks for a remote path again** (p2) [bug] (added 2026-12-29) (done 2026-12-29 22:46):
      the `(($# > 1))` branch of `ssh::fetch` (modules/ssh/actions.sh:105-118) pauses but never returns, so alt-F on
      two files asks "fetch from /x/a, remote path:" and would rsync `/x/a:PATH`; the rc 2 refusal too. Add
      `return "$rc"`; test/ssh.bats:261 covers only the ctrl-d path.
- [x] **pass: enter (copy the password) and otp fail without a display** (p2) [bug] (added 2026-12-29) (done 2026-12-29 22:47): `pass show
      --clip` and `pass otp code --clip` (modules/pass/actions.sh:113,119,126) die with "No X11 or Wayland display"
      over ssh; fields already fall back to tmux through `pass::clip_secret`. Without a display tool, pipe
      `pass::value "$entry" 1` (and `pass otp code`) to `pass::clip_secret`; test with `DISPLAY= WAYLAND_DISPLAY=`.
- [x] **tests: lint runs are treated as test runs** (p2) [bug] (added 2026-12-29) (done 2026-12-29 22:48): `test-progress list --tsv` carries
      kind=lint, but rerun always runs the tests (modules/tests/actions.sh:100: alt-enter on a failed lint starts the
      ~4 minute suite), and failures/projects keep only each project's newest run (source.sh:136-140, :190), so a
      clean lint hides failing tests; flaky mixes both. Rerun lint as `test-progress lint`, key the newest run by
      (project, kind), add a lint fixture to test/tests.bats.
- [x] **fzftab: preview and footer name the wrong keys (alt-n, alt-k)** (p2) [bug] (added 2026-12-29) (done 2026-12-29 22:51): new is alt-N
      and save alt-s, but modules/fzftab/preview.sh:307-336 and actions.sh:201 hard-code "alt-n new pattern ... alt-k
      save" through `fzftab::_keys`; alt-n now marks, alt-k does nothing. Build them with `fzx::key_hint`.
- [x] **aws: inspect hides AWS's error behind a jq parse error** (p2) [bug] (added 2026-12-29) (done 2026-12-29 22:55): every inspect branch
      pipes `2>&1 | aws::json` (modules/aws/actions.sh:68); expired credentials give `parse error: Invalid numeric
      literal` and an empty pager, and in multi-id loops one failing id drops the rest. Keep stderr apart, colorize
      only valid JSON (`jq -C . 2>/dev/null || cat`), return the CLI's status and pause on failure.
- [x] **docker: run's default `-v $PWD:/work` breaks in a directory with spaces** (p3) [bug] (added 2026-12-29) (done 2026-12-30 00:27):
      the prefilled text is split again by `read -ra opts` (modules/docker/actions.sh:163-165). Prefill with
      `printf %q` and split quote-aware, or ask for the mount separately.
- [x] **docker: prune in volumes mode removes only anonymous volumes** (p3) [bug] (added 2026-12-29) (done 2026-12-30 00:27): since Docker 23
      `docker volume prune` needs `-a` for named ones (actions.sh:188); the list dims every unused volume and the
      description says "unused volumes". Use `-a` (already behind confirm) and say so in the question, or fix the text.
- [x] **github: rerun on a run still in progress fails with gh's raw error** (p3) [bug] (added 2026-12-29) (done 2026-12-30 02:55):
      modules/github/actions.sh:281-285 reads status only to pick `--failed`; skip runs whose status is not
      completed with "still running (alt-l watches it)".
- [x] **music: insert ignores musicman/Spotify and duplicates add** (p3) [bug] (added 2026-12-29) (done 2026-12-30 02:57): add goes through
      `musicman player add --files -` (already "after the song playing"), insert always `mpc -q insert`
      (modules/music/actions.sh:111-118): during Spotify alt-i inserts into MPD's idle queue. Route insert through
      musicman too (or drop the row there) and fix the descriptions.
- [x] **todos: done never moves a finished section to Completed; add can land in Completed** (p3) [feature] (added 2026-12-29) (done 2026-12-30 03:16):
      `todos::done` (modules/todos/actions.sh:44-49) only ticks, though TODO.md's own rule moves a fully ticked
      section to `## Completed` as `### <heading> (completed DATE)`; `todos::_insert` (:124) appends a new open item
      under Completed when the focus is there (done toggle on). Move the section in the same atomic replace; in
      add, refuse a Completed anchor or fall back to the first open section.
- [x] **bench 2026-12-12: the slowest lists and previews left** (p3) [perf] (added 2026-12-12) (done 2026-12-30 03:58): `fzx bench --runs=1` at
      0.193.1+ (load ~4, 143 targets; previews now timed without a second listing): median rows 308ms, preview 266ms,
      no preview failing. Slowest rows: packages:available 4.8s (apt), dirs 2.0s, glyphs:unicode 1.9s, colors:theme
      1.3s, browser 1.1s, logs 1.1s, colors:fzx 1.0s (systemd:system 0.26s and transcript:sessions ~1s once warm:
      claude-log, in ~/.shell, takes 0.85-3.3s). Slowest previews: packages:available 1.1s, logs 1.0s (ccze takes
      0.75s for 200 lines), packages:snap 0.9s, repos:changed 0.9s, nvim 0.7s. Pick off what can be cached.

- [x] **bench 2026-12-30: previews still over 300 ms** (p3) [perf] (added 2026-12-30) (done 2026-12-30 04:51): after 0.205.1's rows work
      (`fzx bench --runs=3`, load ~4): packages:snap preview 0.5-1.1s (`snap info`), logs preview 0.45-0.65s (ccze
      over 200 lines), glyphs:unicode rows 0.6-1.2s (40,000 rows), browser rows 0.4-1.0s (9,000 rows from the
      history database). Each is its tool's own time: cache snap info per package and version, colour logs with
      a cheaper awk pass than ccze, keep the glyph list built per font set.
      Done: at load 1-2, packages:snap preview 0.14s (snap info kept per revision, refreshed in the background),
      logs preview 0.12s (modules/logs/colorize.awk, the default colorizer), glyphs:unicode rows 0.38s from 0.42
      (LC_ALL=C formatting; the rest is the 40,000 rows themselves), browser rows' formatting 0.19s from up to 0.5
      (cell_pad's ASCII fast path). fzx rows' own start is about 0.18s of every rows figure.
- [x] **logs colorizer is quadratic on long lines** (p1) [perf] (added 2026-12-30) (done 2026-12-30 07:02): modules/logs/colorize.awk:56-77 runs six match() calls over the rest of the line per token: 200 JSON
      container lines of 3.7 KB take 10s, one 24 KB line 4.4s (0.88s under LC_ALL=C); 50 lines of 3.6 KB 0.3s here.
      Remember each kind's next match and match again only once passed, run under LC_ALL=C (the patterns are ASCII),
      and leave the message of lines over ~2000 bytes plain. config.sh's "about 60 ms for 200 lines" holds only for
      short lines.
- [x] **repl: jq/yq paths are quadratic and not always valid jq** (p2) [bug] (added 2026-12-30) (done 2026-12-30 07:04): repl::_paths (modules/repl/source.sh:80-83) dedups with `reduce ... index([$p])` (20k keys: 9.4s) and joins
      keys with "." unquoted: `node_modules/foo`, `my-key`, `0x` give jq errors and `a.b` names another value, and tab
      puts these into the query. Build each part in jq (number: `[]`, identifier: `.key`, else `["..."]` via
      tojson) and dedup with `awk '!seen[$0]++'`.
- [x] **quick: `{N}` filling breaks regex braces and double-quoted placeholders** (p2) [bug] (added 2026-12-30) (done 2026-12-30 07:08): quick::fill (modules/quick/source.sh:22-49) replaces every `{N}`: `grep -E "[0-9]{2}"` becomes
      `grep -E "[0-9]b"`; and values are %q-quoted, so `ls "{1}"` on "my file" runs `ls "my\ file"`. Add an
      escape (`{{`), and document (or warn) that placeholders go unquoted.
- [x] **quick: shipped lists mis-pick rows** (p3) [bug] (added 2026-12-30) (done 2026-12-30 07:08): usb previews `lsusb -v -d {6}` (vendor:product, not unique: the root hubs show two devices); use the
      bus:device (`-s`). mounts and disks split on blanks, so a mount point with a space breaks {1}. path's preview
      runs `ls --color=always | column`, which counts escape bytes (3 columns where 5 fit): `ls -C -w`. quick has no
      FZX_ID_NTH: default it to the FZX_QUICK_ACCEPT field.
- [x] **network:services always times out under `fzx rows`** (p2) [bug] (added 2026-12-30) (done 2026-12-30 07:13): network::services_cache (modules/network/source.sh:217-250) runs avahi-browse for up to 8s
      (FZX_NETWORK_SERVICES_TIMEOUT), more than FZX_ROWS_TIMEOUT (5s): every completion waits 5s and fails (124) before
      the cache is written. Show the kept cache or a note and refresh it detached (fzx::detach, under a lock).
- [x] **Empty lists still blank in many modules** (p2) [module] (added 2026-12-30) (done 2026-12-30 09:54): 33 module directories never call fzx::note_row/fzx::or_note; blank output, exit 0, reproduced for gpg (empty
      GNUPGHOME), claude (no ~/.claude) and browser (no profile); to audit: applications, audio, bluetooth, capture,
      colors, dirs, firewall, fonts, glyphs, history, i3, keybindings, logs, music, nvim, packages, ps, recent, repos,
      sandbox, sessions, shell, systemd, torrents, workspaces, youtube. A test running each source with an empty
      HOME/XDG could require a note row or a non-zero exit with a reason.
- [x] **packages:snap background refreshes can stack** (p3) [perf] (added 2026-12-30) (done 2026-12-30 09:21): packages::_snap (modules/packages/preview.sh:166-171) detaches a fetch on every focus while the kept info is
      over an hour old; nothing marks one running, so moving over stale snaps starts several `snap info` for the same
      snap. fzx::lock per name, or a `.refreshing` marker.
- [x] **todos and repl previews hard-code colors** (p3) [refactor] (added 2026-12-30) (done 2026-12-30 09:23): modules/todos/preview.sh:23-25 (priority 1;31, category 38;5;255, due 36, done 32) and repl's error red
      (modules/repl/preview.sh:10) bypass FZX_COLORS: add todos_* and repl_error to the configs.
- [x] **repl: yq mode listed where yq is not installed** (p3) [module] (added 2026-12-30) (done 2026-12-30 07:04): The mode bar shows yq everywhere; choosing it says "yq is not installed". A computed components.tsv
      (as quick's) could leave a mode out when its tool is missing.
- [x] **Standalone module scripts that do not load config** (p3) [chore] (added 2026-12-30) (done 2026-12-30 09:25): About 38 preview.sh/actions.sh guards (todos, git, files, packages, ps, tmux, ...) source lib/core.sh but
      never fzx::config_load, so `modules/X/preview.sh` run directly ignores config (callbacks are fine). logs was
      fixed in 0.207.0; do the rest the same way.
- [x] **colors: sort by column** (p2) [feature] (added 2026-12-30) (done 2026-12-30 23:28): every mode sorts by the columns that make sense:
      number, name, hue, where the value is set, a preset's author; a header row whose columns can be clicked.
- [x] **A base palette for fzx's colors** (p2) [feature] (added 2026-12-30) (done 2026-12-30 23:43): FZX_COLORS' ~390 keys take their defaults from
      a few named roles in one place, so that modules agree and one change recolors all of them.
- [~] **colors:fzf: change the palette there** (p3) [feature] (added 2026-12-30): the palette's names as rows of the theme
      selector, saved to theme.sh as FZX_PALETTE lines, and FZX_THEME chosen from the presets; now both are set by hand in
      config.sh.

## 6. New modules

- [x] **fzx:history and resume** (p2) [feature] (added 2026-12-11) (done 2026-12-11 22:11): one snapshot per session tree, of its last non-menu
      screen (module, mode, args, cwd, toggles, sort, scope, query, placement, preview layout, cursor item,
      selected items, time), taken as enter, esc, print, an action or a menu key leaves it; `fzx:history` lists
      them, enter opens one again with its cursor and selection put back; `fzx --resume` with no session opens
      the latest.
- [x] **fzx:times and more metrics** (p2) [feature] (added 2026-12-11) (done 2026-12-11 22:25): per module icon, name, runs, last used, slow,
      source p50/p95; the preview compares the module with the others, explains the fields and advises; record
      time to first rows, preview and action durations and the placement too.
- [x] **fzx:stats** (p3) [feature] (added 2026-12-11) (done 2026-12-11 22:31): usage per module: accepts and aborts, the modes, toggles, sorts and
      actions used, where it is reached from, the hours it is used.
- [x] **fzx bench** (p3) [feature] (added 2026-12-11) (done 2026-12-11 22:38): timed source and preview runs of every module (remote and changing
      ones only when named), into bench.tsv apart from stats.tsv; shown in fzx:times; `just bench`.
- [x] **fzftab: previews from real lists** (p2) [module] (added 2026-12-11) (done 2026-12-11 20:47): the sample header from the group
      log's lists (real neighbours, in the group order and the colors fzf-tab gives them), with the lists a
      group, pattern or cycle place shows in; first-seen dates; the seen preview's enter hint typo.

- [x] **fzftab: fzf-tab's group colors** (p2) [module] (added 2026-12-11) (done 2026-12-11 20:26): edit the patterns' colors and the cycle
      in ~/.shell's fzf-tab-colors.tsv, list every group name fzf-tab has met (its group-log) with the color
      each gets, `*` on names something else depends on, and the command patterns fzx modules will format.

Built from the reference repos in `resources/` (fzfmenu widgets, proto-widgets, vendored widgets and
completers, the fzf attempt's modules, fzf-scripts) and checked against what is installed here
(2026-10-20; tools rechecked 2026-11-03). "has" lists tools found on PATH, "missing" what the old code used that is not installed.

- [x] **tests** (p2) [module] (done 2026-12-02 16:18): test runs kept by `~/.shell/scripts/test-progress` (shell 0.146.0+; agreed
      2026-11-27 in a ~/.shell session): see which runners ran and when, and jump to any of them.
      - **Data**: each run is `$XDG_STATE_HOME/test-progress/<project>/<run id>/` (`~/.local/state`,
        `TEST_PROGRESS_DIR`) with `output.log` (raw runner output) and `events.jsonl` (normalized records:
        start, plan, result n/status/name/reason, message n/text, note, end status/counts/elapsed/aborted);
        `<project>/latest` links the newest. Read through the CLI, not the files: `test-progress list`,
        `test-progress watch -r json RUN`, `test-progress __complete runs|projects` (VALUE<TAB>DESCRIPTION,
        active runs first) work today.
      - **Waits on test-progress** (the ~/.shell session builds these next; check `test-progress --help`):
        `list --tsv` with fixed columns, `show RUN` (a run's summary, failures in full, the log's tail: the
        preview), and the start record's tmux session/window/pane and cwd (for jumping back to a run).
      - **Modes**: runs (default; every run across projects, active first: state mark, project, kind,
        counts, duration, when), projects (each project's latest run), failures (failing tests from recent
        runs: project, test, the telling line), timeline (runs grouped by day: what ran when).
      - **Preview**: `test-progress show RUN`; for a failure row, its message lines.
      - **Enter**: an active run jumps to the tmux pane it runs in (from the start record); a finished one
        opens `test-progress watch -r bar --hold RUN` in a popup.
      - **Actions**: rerun (the run's command in its cwd, in a new tmux window, through `test-progress run`
        or detection mode as the start record says), log (`output.log` in the pager), open a failure's
        file:line in nvim, copy a failure, stop an active run (confirm; the start record's pid), dashboard
        (`test-progress dashboard` in a popup), follow (`test-progress watch --follow` in a split).
      - **Toggles**: active only, failed only, this repository only. Reload every 2 s while a run is active.
      - **applicable**: `test-progress` on PATH. **Summary**: running / failed-today counts.
      - **Tests**: `test/tests.bats` with a stub `test-progress` (or a fixture `TEST_PROGRESS_DIR` of
        recorded runs): rows per mode and toggle, the preview, enter for an active and a finished run, the
        actions' commands. **Docs**: a Modules paragraph, CHANGELOG, the status line.
      - **Done** (0.137.0), with these departures from the plan: a finished run's replay and the dashboard run
        in place (foreground, back to the list after) rather than in a popup, which a popup picker could not
        open; rerun is detection mode (`test-progress -C ROOT`), since the recorded command carries the
        formatter flags test-progress added; the reload while a run is going is a watcher the source starts
        and stops, not fzf's `every(2)`, which would start a callback every 2s for as long as the list is open;
        rerun is alt-R (alt-r is fzx's resume).
- [x] **workspaces** (p2) [module] (done 2026-11-15 01:31): tmux workspaces (`~/.config/tmux/scripts/workspace`, tmux 0.33.0+):
      the picker tmux's alt-w opens. `workspace pick` uses this module when `fzx -m workspaces --dry-run`
      exits 0, runs `fzx -m workspaces` and opens the KEY it prints; until then it falls back to plain fzf.
      - **Source**: `workspace list` (the command from `FZX_WORKSPACE_CMD`, default that path): tab-separated
        KEY NAME TYPE ROOT STATE. KEY is what `workspace open` takes (a session name, or the root of a
        closed recent directory); TYPE is claude, git, generic, a predefined session's name (main-nvim) or
        `session` (made by hand); STATE is open or closed. Order as listed: predefined, then the family's
        open sessions, then recent directories, newest first.
      - **Rows**: a state mark (open / closed), NAME without the `main-` family prefix, TYPE with an icon
        per type (`FZX_ICON_MODES`-style colors), ROOT shortened to `~`. Accept KEY (`--accept-nth=1`).
      - **Modes**: all (default), open, recent (closed directories), predefined.
      - **Preview**: `workspace type KEY` (name, type, root, state). Open sessions: their windows and
        panes with each pane's current command (`tmux list-panes -s`). Closed ones: what would be built,
        from the layout file's header comment (`layouts/NN-TYPE.sh`, `layouts/NAME.sh`), plus the root's
        git branch and status for claude/git types, and open TODO.md counts (`todo-status`) for claude.
      - **Enter**: print KEY (what `workspace pick` reads). An `open` action (alt-enter) runs `workspace
        open -c "$WORKSPACE_CLIENT" KEY` itself, for use from the fzx menu outside `workspace pick`.
      - **Actions**: reset (confirm; `workspace reset --yes NAME`, open sessions with a layout), kill the
        session (confirm; through `~/.config/tmux/scripts/family-stay.sh kill` so clients stay in the
        family), forget a recent directory (`workspace forget KEY`, tmux 0.36.0).
      - **Elsewhere**: an "open as workspace" key in the repos and dirs modules (`workspace open {1}`; a
        repository opens at its top level, typed claude or git by the engine).
      - **applicable**: inside tmux, with the workspace command executable. **Summary**: open / recent counts.
      - **Tests**: `test/workspaces.bats` with a stub workspace command printing fixed rows: rows and modes,
        the preview for open and closed rows, enter printing KEY, the actions' commands, and
        `--dry-run` exiting 0. **Docs**: a Modules paragraph, CHANGELOG, the status line.
      - **Landed** (0.117.0). Keys the spec left open: alt-R reset, alt-x kill, alt-d forget, alt-O open as a
        workspace in repos and dirs (alt-o is fzx's menu key). The preview counts TODO.md's open items itself
        (as repos does) instead of running todo-status, and shows git state for open claude and git
        sessions too. Not checked live: enter through `workspace pick` itself, and the open, reset and kill
        actions (each would switch or rebuild a real session).
- [x] **repl** (p2) [module] (added 2026-10-20) (done 2026-12-30 05:24): live jq/awk/sed/grep/sh filter over a file with the result in the preview
      (`change:reload`). Refs: ref/mods/repl.sh + repl-data, development/fzr-*, fzf/_scratch/repl.*.
      Has: jq, awk, sed. Missing: yq (fzr-yq mode).
      Done: the repl module, modes jq, yq, awk, sed, grep, sh (enter the output, alt-enter the command line,
      history per tool; awk and sed sandboxed, sh only on alt-r). yq mode needs yq, not installed here.
- [x] **pass** (p2) [module] (done 2026-12-02 16:47): password-store entries, copy password or a field with a clear timer.
      Refs: system/fzpass.sh, fzpass2.sh, ffpass.sh. Has: pass, gpg, ~/.password-store.
      **Done** (0.138.0): nothing decrypts for the list or preview (fzpass2's preview decrypted on every
      cursor move); fields open as a child screen (ctrl-o, not alt-f, which is reserved), values masked.
- [x] **browser** (p3) [module] (done 2026-11-03 11:17): Chrome and Firefox history and bookmarks from their sqlite/JSON files (copy the
      db first, it is locked while the browser runs). Refs: chrome/{history,bookmarks}.sh,
      vendors/widgets/fzf-chrome-history.sh, fzf-bookmarks.{sh,rb}. Has: google-chrome, firefox, sqlite3.
      Missing: buku (chrome/buku*.sh, fzf-scripts/fzbuku). Open tabs too (fzfmenu list.md "chrome:tabs"):
      Chrome only lists them through its remote debugging port (`--remote-debugging-port`, /json).
- [x] **zsh docs** (p3) [module] (done 2026-11-27 00:50): the zsh manual index (option, builtin, parameter) opening the right section;
      possibly a mode of the man module. Refs: fzfmenu system/zman*, zmandata.tsv.
- [x] **i3** (p3) [module] (done 2026-11-27 02:54): windows and workspaces (focus, move), scratchpads. Refs: list.md "i3". Has: i3-msg.
- [x] **applications** (p3) [module] (done 2026-11-03 11:17): desktop entries (/usr/share/applications and ~/.local/share/applications,
      489 here) by name with their icon and categories, launched detached (`gtk-launch` or the Exec line); for
      launching from a tmux popup bound in i3. Ref: zaw's applications.
- [x] **gpg keys** (p3) [module] (done 2026-11-27 02:39): public and secret keys (`gpg --list-keys --with-colons`, 44 here): copy the
      fingerprint, export armored, edit trust, delete (confirm). Ref: fzfmenu list.md "pgp". Has: gpg.
- [x] **fonts** (p3) [module] (done 2026-11-03 11:17): fc-list families with a sample preview. Has: fc-list.
- [x] **displays** (p3) [module] (done 2026-11-27 01:05): xrandr outputs and modes. Has: xrandr. Done with displayd's profiles and
      extras (rescue, the daemon), as asked on 2026-11-27.
- [x] **bluetooth: background scan** (p3) [feature] (done 2026-11-03 11:56): the scan action blocks for `FZX_BLUETOOTH_SCAN_SECONDS`
      and lists its finds after. A scan kept running while the all mode shows (`bluetoothctl scan on` in the
      background, a reload as `InterfacesAdded` arrives through `busctl monitor`, stopped when fzf leaves the
      mode or exits) would show devices as they appear.
- [x] **cron: system entries through sudo** (p3) [feature] (done 2026-11-03 11:41): disable and run-now act on your crontab only.
      Commenting a line of /etc/cron.d out through `sudo sed`, and running an entry as its user with cron's
      environment (`sudo -u USER env -i SHELL=/bin/sh HOME=... sh -c`), would cover the system's too.
- [x] **cron: CRON_TZ and other users' crontabs** (p3) [feature] (done 2026-11-03 11:41): next runs ignore `CRON_TZ=` lines, and
      only your crontab is read; with a cached sudo, /var/spool/cron/crontabs holds every user's.
- [x] **browser: open tabs** (p3) [feature] (done 2026-11-03 20:05): Chrome lists its tabs only through the remote debugging port
      (`/json`), and since Chrome 136 `--remote-debugging-port` does nothing on the default user data dir
      (it is set here, and 9222 does not answer): it needs Chrome started with `--user-data-dir` too. Firefox
      keeps open tabs in sessionstore-backups/recovery.jsonlz4 (mozlz4: an lz4 block with a magic header,
      which needs a decoder such as python's lz4).
- [x] **applications: desktop actions** (p3) [feature] (done 2026-11-03 19:35): the preview lists an entry's `[Desktop Action]`
      groups (New Window, New Private Window), but neither gtk-launch nor dex starts one. Running the
      action's Exec line (field codes %f %u %F %U removed, %i %c %k expanded) from a second list would.
- [x] **applications: TryExec and OnlyShowIn** (p3) [feature] (done 2026-11-03 19:35): entries whose TryExec is not installed and
      those `OnlyShowIn`/`NotShowIn` excludes from this desktop are listed; the spec hides both.
- [x] **firewall: add rules** (p3) [feature] (done 2026-11-03 11:28): rules come only from profiles (alt-a, alt-D). A prompt for a
      free rule (`allow 8080/tcp from 192.168.1.0/24`, readline as docker's alt-E has, checked with
      `ufw --dry-run`) would add any rule; inserting at a position (`ufw insert N`) from the focused row too.
- [x] **ssh** (p3) [module] (done 2026-11-27 01:37): hosts from ~/.ssh/config and known_hosts, connect or scp. Refs: vendors/widgets/
      fzf-exec-ssh, system/fzscp, fzf-scripts/sshget. Has: ssh, scp, rsync. No ~/.ssh/config here.
- [ ] **kubernetes** (p3) [module] (added 2026-10-20): contexts, namespaces, pods (logs, exec, describe). Refs: kubectl_fzf.plugin.zsh,
      kubernetes/fz-k, vendors/completers/kubectl.zsh. Has: kubectl. Missing: helm.
- [x] **aws: EC2 and log groups** (p3) [module] (done 2026-11-03 20:28): `fzx -m aws[:logs]`, read-only: lists, previews, console output,
      following a log group, the JSON, the console page.
- [x] **aws: ECS, EKS and RDS** (p3) [module] (done 2026-11-03 20:44): `fzx -m aws:ecs`, `aws:eks`, `aws:rds`, read-only.
- [x] **aws: the rest of the old widgets** (p3) [module] (done 2026-11-03 21:15): EBS volumes, VPCs, subnets, security groups, RDS and
      ElastiCache subnet groups, ElastiCache clusters, the profile picker with aws-vault, and EC2 start, stop and
      reboot behind confirm. RDS security groups left out: DB security groups belong to EC2-Classic, which AWS retired.
- [x] **aws: rows unchecked on real resources** (p3) [test] (done 2026-11-03 21:15): every list, preview and JSON action, EC2 console output,
      stop and start with the confirmation, and the profile picker ran against real resources (2026-11-03).
- [ ] **aws: console links and aws-vault unchecked** (p3) [test] (added 2026-11-03): no alt-O URL has been opened (the check needs a
      signed-in browser; the ElastiCache and subnet group pages are the likeliest to be wrong). aws-vault is not
      installed, so its listing, exec and login have run only against a stub, and exec may prompt for MFA inside a
      callback. EKS node group names too: the test cluster had none, so only "no node groups" ran for real.
- [x] **aws: log group preview is slow** (p3) [perf] (done 2026-11-03 20:44): two CLI calls per focus change, about 2.5s, most of it the
      CLI's own startup (modules/aws/preview.sh). Answers are kept in the session for FZX_AWS_PREVIEW_TTL seconds.
- [x] **kdeconnect** (p3) [module] (done 2026-11-03 22:24): `fzx -m kdeconnect[:notifications|:commands]`: devices with their battery,
      notifications, remote commands; ping, ring, share, text, clipboard, keys, SMS, lock, pair.
- [x] **kdeconnect: the chat watcher test fails under load** (p3) [test] (done 2026-11-15 01:51): test/kdeconnect.bats "chat watcher: a
      reload for each change in its thread" saw fewer than 4 posts in a full parallel run at load ~30 (passes
      alone, even at load 43). Wait for the posts with a bounded poll instead of a fixed sleep.
      Done (0.117.1): the watcher runs in a process group of its own until the posts are in (30s at most),
      then half a second for extras; 6 of 6 passed at load 31.
- [ ] **kdeconnect: actions unchecked on a real device** (p3) [test] (added 2026-11-03): ping, shared text and the lists ran against a
      Galaxy Z Fold7 (2026-11-03). Only stubbed: ring, clipboard, share of a file, keys, sending an SMS, dismiss, pair
      and unpair, which reach the phone or a person. Lock, unlock and commands need a device with lockdevice and
      remotecommands (a desktop's KDE Connect): this phone has neither, and the commands' format is from memory of
      kdeconnect-cli's source.
      Plan for a sitting with the phone on hand (one action at a time, watched; 2026-11-15):
      - **ring**: rings until found. No risk.
      - **clipboard**: a test string; overwrites the phone's clipboard.
      - **share a file**: a small test file; lands in Downloads, delete it after.
      - **keys**: a test string; goes into whatever field has focus (open a notes app first).
      - **SMS**: to your own number only (it reaches a person otherwise).
      - **dismiss**: needs a notification on the phone to dismiss.
      - **pair / unpair**: left out unless wanted: re-pairing needs accepting on the phone.
      - **lock, unlock, commands**: not on this phone (no lockdevice, remotecommands); need a desktop
        running KDE Connect, and the commands' format checked against kdeconnect-cli then.
- [ ] **llm** (p3) [module] (added 2026-10-20): ollama models (list, pull, rm). Has: ollama.
- [ ] **tasks-personal** (p3) [module] (added 2026-10-20): taskwarrior tasks and calcurse appointments. Has: task, calcurse.
- [ ] **web search** (p3) [module] (added 2026-10-20): DuckDuckGo, GitHub, Stack Overflow queries opening in the browser.
      Refs: fz-surfraw.sh, fzf-scripts/ddgsearch, ref/mods/stack.sh, wiki.sh. Missing: surfraw.
- [x] **emoji** (p3) [module] (done 2026-12-02 16:47): emoji and gitmoji picker, copy or insert. Refs: fz-emoji.sh, other/fz-gitmoji.
      **Done** (0.138.0) in glyphs: its emoji mode already covered emoji; gitmoji is a new glyphs:gitmoji mode
      (enter the `:code:`, alt-Y the emoji: alt-g, the plan's key, is reserved and alt-y is copy-line).
- [x] **torrents** (p3) [module] (added 2026-10-20) (done 2026-12-11 10:11): transmission queue. Refs: other/transmission.zsh. Missing: transmission-remote.

- [x] **nvim** (p3) [module] (added 2026-12-02) (done 2026-12-11 10:11): running nvim instances (sockets in $XDG_RUNTIME_DIR/nvim.*, each matched to its
      tmux pane by pane_pid) and their buffers (`--remote-expr 'json_encode(getbufinfo({"buflisted":1}))'`:
      name, changed, line), with v:oldfiles a third mode; enter switches to the pane and runs `:b N`, the
      preview the buffer at its cursor line. Shares the socket discovery with "Open in the running nvim".
      From resources/fzf-rsc/README.md:25 and resources/fzf-tmux-vim.sh:5-14.

## 7. Known issues

- [x] **menu "applicable hides an entry" fails under heavy load** (p3) [test] (added 2026-12-11) (done 2026-12-11 21:41): test/menu.bats:98
      failed once at load 40 on 12 CPUs (two suites at once): the counter entry's applicable check ran past
      FZX_APPLICABLE_TIMEOUT and was left out. Alone it passes. Raise the timeout in that test.
      Done (0.177.1): FZX_APPLICABLE_TIMEOUT=10 in test/menu.bats setup.
- [x] **`producer | grep -q` under pipefail** (p3) [chore] (added 2026-12-11) (done 2026-12-12 08:29): grep's early exit can kill the
      producer with SIGPIPE and pipefail turn a match into a failure (fzx::bg_alive's did, 0.173.0). 13 left in
      modules (network, kdeconnect, tasks, displays, packages, cron, todos, shell): short outputs written at once,
      so unlikely; make them `grep -c`/here-strings or drop pipefail locally.
- [x] **The menu's refresh-stop test can wait out the whole refresh under load** (p3) [test] (added 2026-12-11) (done 2026-12-11 20:25): test/menu.bats "refresh:
      leaving the menu stops a refresh still running": failed once in the parallel suite (61s, the load at 20): escape said
      abort and the 60s summary ran to its end. Alone it passes, in about 1s. The test, or a refresh that a stop right
      after its start misses.
      Done (0.173.0): a real bug: fzx::bg_alive's `tr | grep -q` under pipefail failed when tr got SIGPIPE (a large environment), so the refresh was not stopped; grep -z reads the file.
- [x] **Flaky split abort test in CI** (p2) [test] (added 2026-12-05) (done 2026-12-05 03:47): test/placement.bats:428, "split: the
      pane's exit status is the owner's; a pane closed by hand counts as an abort", failed now and then on GitHub's
      runners (the v0.147.0 and v0.147.1 tag runs; main's runs of the same commits passed it).
      Done: the cause was the test's tree_signal, not the sleep: it signalled the pane's processes leaf first, one
      `kill` per pgrep, so the pane's shell could see fzf end and write the rc file (137, 129) before its own
      signal came. It now stops the whole tree, signals every process, then continues it, as tmux's hangup reaches
      them at once; a delay inserted between the steps reproduced the failure before and passes after.
- [x] **recent_dirs test assumes no system fasd** (p2) [test] (added 2026-12-05) (done 2026-12-05 05:34): test/recent_dirs.bats's
      "modes: files first, then the directory trackers that are installed" removes the stub fasd and runs with
      PATH=$BATS_TEST_TMPDIR/bin:/usr/bin:/bin, expecting the dirs mode; a host with fasd in /usr/bin (this one)
      still finds it and starts in fasd, so `just test` fails there (at 0.144.5 too). Fix: hide fasd by a
      stub that fails `command -v` (a PATH of only the stub bin plus the tools the module needs), or make the
      manifest's fasd lookup overridable (FZX_RECENT_FASD) and point it at a missing path in the test.
      Done: test_helper's `path_without NAME...` gives PATH with each directory holding one of them replaced by a
      symlinked copy without it; the test runs on `path_without fasd`, no setting added to the module.
- [x] **Test shells wrote into the user's shell history** (p2) [test] (done 2026-12-03 06:44): test/capture.bats types
      `clear; ...; echo cap-done` into `bash --norc` panes, which appended to `~/.zsh_history` through the
      `HISTFILE` a runner started from an older ~/.shell zsh still exports. Done in 0.144.5: test_helper.bash
      exports `HISTFILE=` and `SHELL_HISTORY=off` for every test; a capture test checks the pane sees them.
- [x] **Three tests fail on a clean tree** (p2) [test] (done 2026-11-27 17:59): on 2026-11-27, at 0.130.2 with no changes,
      test/todos.bats "all: every repository's TODO.md" and "all: the TODO.md files dotbare tracks" list
      nothing in all mode (`todos::files` returns no paths although the ghq stub answers), and
      test/browser.bats "actions: each profile's URLs in one call" gets other firefox-devedition arguments.
      Likely something in this machine's environment changed (they passed at their last commits); find
      what, and make the tests independent of it.
      Done (0.132.0): the machine's coreutils are uutils 0.10.0 now (GNU's kept as `gnurealpath`, `gnusort`).
      uutils' realpath refuses the whole call when one argument is empty, which todos' file list passed
      when `FZX_TODOS_FILES` was empty; and the locale's collation now sorts `firefox|` before
      `firefox-devedition|`, so the browser test sorts in byte order.
- [x] **test/tmux.bats left two tmux servers running** (p3) [test] (done 2026-11-13 21:37): on 2026-11-12, two servers from a run about 32h
      earlier were still up (`tmux -S /tmp/bats-run-qc5pKA/test/983/tmux.sock` and `.../985/`, session `first`
      from `setup()`), their test directories already deleted. `teardown()` does run `tmux kill-server` through the
      stub, so the cause is unconfirmed: the run may have been interrupted between setup and teardown, or a test
      may point the stub at another socket. Have setup record the server PID and teardown kill it if
      `kill-server` left it running.

- [x] **just lint takes two minutes** (p3) [perf] (done 2026-11-13 21:37): the Justfile's lint runs one shellcheck over about 250 files, each
      re-reading what it sources, on one core (115s at 0.108.6, 2026-11-10; each file alone takes 0.1-0.4s). Run it
      in parallel batches (`printf '%s\0' "${files[@]}" | xargs -0 -P"$(nproc)" -n 16 shellcheck`), keeping one
      exit status for CI.
- [ ] **A split-pane menu that would not close** (p2) [bug] (added 2026-11-10): on 2026-11-10 a split (`todos:here`, then
      nav goto `menu:list`; lib/run.sh fzx::_fzf_pane) stayed open about 52 minutes until
      its pane was killed by hand; the keys tried are unknown. Not a test: it ran under the real runtime dir and
      history. In the pane fzx execs fzf, so any fzf exit should end it.
      Found live (0.110.1): esc from the menu in a split while its summaries still ran left the pane blank,
      the terminal cooked and keys echoed for 3-5s (the refresh kept running beside the next screen): fixed,
      the refresh now runs in its own group and leaving the menu stops it (1.6s+2s down to 50ms+170ms).
      Not reproduced: a pane stuck for good; every run recovered. The fzf found was the menu's own, alive,
      so keys may not have reached it (focus back in the Claude pane next to it?). Still open: ask what was
      pressed when it happens again; check `tmux display -p '#{pane_active}'` on the split.
- [x] **design.md: broken table under Reloading and navigation** (p3) [docs] (done 2026-11-10 20:20): docs/design.md:119-122 has two
      header rows, a stale two-column one above the three-column one, so the table renders wrongly. Delete lines
      119-120.
- [x] **Prompts typed under fzx go to the log** (p2) [bug] (done 2026-11-03 23:08): lib/callback.sh:23 sends every action's stderr to the log,
      and `read -e -p` draws its prompt and echoes typing on stderr. Every prompt now goes through `fzx::tty_read`
      (lib/core.sh), a test refuses a bare one, and real errors still reach the log.
- [x] **kdeconnect: read SMS conversations** (p3) [feature] (done 2026-11-03 23:08): `fzx -m kdeconnect:sms`, read-only: threads with contacts'
      names, messages in the preview by D-Bus signal, kept in memory only.
- [x] **kdeconnect: reply to a conversation** (p3) [feature] (done 2026-11-13 19:45): the sms mode reads only. `replyToConversation` (xsav) on
      the conversations interface handles groups, which `--send-sms` does not; confirm like the SMS action.
- [x] **The flag `off` cannot remove alt-y** (p3) [bug] (done 2026-11-13 21:37): docs/design.md says it removes a built-in, and the menu and actions
      modules set it for copy-line, but lib/opts.sh:478 binds alt-y whenever no row has it, so `fzx -m menu` still copies
      lines. Either bind it only for modules that did not switch it off, or say in the docs that the key stays.
- [x] **Timing-sensitive tests under load** (p3) [test] (done 2026-11-13 21:37): test/menu.bats "menu_scores: launches by module ..."
      stamps rows "now minus N days" and compares the decayed scores to six decimals; under the parallel suite
      a second's delay gives 0.999999 (seen 2026-11-01, passes alone): compared rounded to 3 decimals since
      0.83.0. The same
      class hit test/modules.bats's applicability test (the 2s FZX_APPLICABLE_TIMEOUT, fixed in 0.77.1 with a
      longer one), and menu.bats's "modules are listed at once" (0.79.0: a 6s timeout); look for other tests that
      run the menu's summary or applicable timeouts and raise theirs.
- [x] **firewall: header with nothing added** (p3) [bug] (done 2026-11-13 22:37): with ufw off the header says "rules added, not in
      effect" even when `ufw show added` lists none; say it only when there are some.
- [x] **Undocumented fzf behaviour we depend on** (p3) [test] (done 2026-11-13 21:37): `become()` inside a `--popup` runs in the original
      terminal, so every launch re-requests the popup (`fzx::_placement`). Observed on fzf 0.74 (devel);
      re-check on every fzf upgrade with the popup test in design.md's popout notes.
- [x] **grep mode stats noise** (p3) [bug] (done 2026-11-13 23:26): every keystroke in `files:grep` records a `source reload` row;
      record live-search reloads as their own event or not at all.
- [x] **tmux formats screen is slow** (p3) [perf] (done 2026-11-13 22:37): `fzx -m tmux:formats` takes 1-7s on the main server: one
      `display-message` per template (21 here), each running the status line's `#(...)` jobs. Joining the
      templates into one `display-message` mis-splits (tmux's parser runs across them), and a `;` command
      sequence of display-messages also came back short; find out why (modules/tmux/reference.py
      `tmux_sequence`), or skip `#(...)` when rendering samples.
- [x] **`files` alt-up** (p3) [bug] (done 2026-11-13 23:26): each parent directory becomes a new child session instead of reusing an
      existing ancestor in the tree; harmless (cleaned on exit) but deep trees and long labels.
- [x] **Stats prune** (p3) [bug] (done 2026-11-13 22:37) can drop rows appended while the file is being rewritten.
- [x] **nvcat is slow for previews** (p3) [perf] (done 2026-11-28 00:16): about 300-1200ms per focus change (it starts Neovim), for
      markdown and every filetype `nvcat-dispatch` claims (any *.conf, systemd units, ...); files over
      FZX_PREVIEW_NVCAT_MAX_LINES already go to bat. Cache its output under $FZX_CACHE_DIR keyed by path,
      mtime and width (lib/render.sh, fzx::_render_nvcat), or keep one Neovim running.
      Done (0.135.0): cached, keyed by path, mtime, size, width, filetype and a per-launch stamp of Neovim's
      config (FZX_PREVIEW_NVCAT_CACHE); a second view of a file takes milliseconds.
- [x] **files: the flags label falls off long paths** (p3) [bug] (done 2026-11-13 23:26): the header shows the extra rg/fd flags
      (alt-a, 0.110.0) as "  rg: FLAGS" after the base path, so on a long path the label is cut off at the
      terminal's edge and the flags in effect are hidden. Put the label before the path, or shorten the
      path first.
- [x] **files: a refused flag does not say why** (p3) [feature] (done 2026-11-27 00:16): the flags screen (modules/files/actions.sh)
      rings the bell and names the refused flag in the header, but not the reason (not on the FILES_FLAGS_RG
      or FILES_FLAGS_FD whitelist, which keeps out flags that change the output format fzx parses, or a
      value missing). Add the reason and, for an unknown flag, the nearest allowed one.
- [x] **CI never runs the real-prettypath tests** (p3) [test] (done 2026-11-13 21:37): test/pretty.bats's "real prettypath" cases
      (0.111.0) skip without prettypath 0.2.0 or later, and CI does not install it, so only local runs catch
      a prettypath change that breaks the displays. Install it in .github/workflows/ci.yml (luarocks, or
      the repo's launcher), pinned like just.

- [x] **I or O in the claude layout's todos query** (p2) [bug] (done 2026-12-02 19:08): ~/.config/tmux's workspace starts the pane's
      command from a zsh precmd hook (~/.shell's tmux-workspace.zsh), after vi-mode's precmd turned focus
      reporting on and with no preexec to turn it off, so every pane switch typed \e[I / \e[O into fzf's
      query. Fixed in ~/.shell (the command gets the preexec hooks a typed one would) and here: an inline
      fzx turns focus reporting off on its terminal before fzf (lib/run.sh).
- [x] **fzf-tab: I or O in the query on a pane switch** (p2) [bug] (done 2026-11-05 16:15): `fzx-run` only covered fzx's widgets; fzf from
      any other widget kept the shell's focus reporting on. `fzf` in `shell/fzx.zsh` now does the same around it.
- [x] **github: trees never get a prettypath display** (p3) [bug] (done 2026-11-10 19:16): modules/github/source.sh sends tree paths
      with a trailing "/" (so prettypath shows the folder icon) and joins the result back by that key, but
      prettypath's `%path%` drops the slash, so `key in shown` never matches a tree and every directory keeps
      the plain display. Strip the slash from the join key (as recent does with `sub(/\/$/, "", path)`).
- [x] **Focus guard misses fzf started outside the function** (p3) [bug] (done 2026-11-27 02:39): the `fzf` function can't reach scripts a
      widget runs that start fzf themselves, widgets using `$commands[fzf]` or `fzf-tmux`, or
      `ftb-tmux-popup`. They would get the same I or O in the query if focus reports reach them. Fix per case
      when one shows it. fzf-tab was one (2026-11-26): since its 1.3.0+nj.9 `ftb-fzf` runs `$commands[fzf]`,
      past this function, so the 2026-11-13 check below missed it; fzf-tab 1.3.0+nj.17 now turns focus
      reporting off around fzf itself, inline and in the popup (`focus-reporting restore` in ~/.shell's
      fzf-tab config turns it back on after). Checked 2026-11-13: no other case is in use in ~/.shell (fzf
      completion takes fzf-tmux only with FZF_TMUX set).
      Closed 2026-11-27 after a scan of ~/.shell: the widgets that start fzf (fzf-history-widget-unique on alt-W,
      fzf completion's __fzf_comprun on tab) call `fzf` by name and reach the function, whose ZLE_STATE test
      holds in their `$(...)`; FZF_TMUX and FZF_TMUX_OPTS are unset, no _fzf_comprun is defined and fzf's own
      key-binding widgets are not loaded; nothing runs `command fzf` or `$commands[fzf]`. fzf-last-word-widget
      starts no fzf. Every other fzf (scripts/, dotfiles/fzf.zsh, zii) is a typed command, after preexec has
      turned focus reporting off, and tmux popups run in a fresh pty.
- [x] **An empty NO_COLOR turns color off in most of fzx** (p3) [bug] (done 2026-11-13 22:37): 100 checks in lib/ and modules/ (54
      files, recounted 2026-11-11) test `${NO_COLOR+x}`, so `NO_COLOR=` (set, empty) drops color, while bin/fzx (`${NO_COLOR:-}`)
      and prettypath treat an empty one as unset, as no-color.org asks ("present and not an empty string").
      One helper (fzx::no_color) used everywhere would make them agree; the fix is mechanical but touches
      every module, so it wants the full suite and a look at each preview.
- [x] **The reserved-keys test holds up the suite** (p3) [test] (done 2026-11-15 01:51): test/fzx.bats "no shipped module binds a reserved
      key in any of its modes" launches every module in every mode in turn (~150 launches, 7+ minutes under
      parallel load); GNU parallel's --keep-order holds every later file's results behind it, so progress
      looks stalled at ~300. Split it per module (a test each, run in parallel) or use --dry-run launches.
      Done (0.117.1): test/reserved-keys.bats registers a test per module (bats_test_function), 37 in about
      a minute at 8 jobs; modes come from the resolved table, so computed tables (music, repos, dirs, files,
      git, packages, recent) are checked in every mode, not only the default.

- [x] **README's module table misses workspaces** (p2) [docs] (done 2026-11-26 19:12): 0.117.0 added the workspaces module, but the
      `## Modules` table in README.md has no row for it (every other module has one). Add "workspaces | tmux
      workspaces: predefined sessions, the family's open sessions and recent directories".
- [x] **`just lint` dies without saying shellcheck is missing** (p3) [chore] (done 2026-11-26 19:12): on minerva shellcheck is not
      installed, and the recipe ends with "xargs: shellcheck: No such file or directory" and exit 127; charon
      has shellcheck but no `just`. Check `command -v shellcheck` first in the Justfile and print what to
      install, so a missing linter is not mistaken for a lint failure (CI installs it, so only local runs hit it).
- [x] **workspaces/actions.sh names a function that does not exist** (p3) [docs] (done 2026-11-26 19:12): the comment above
      `workspaces::state` calls it `workspaces::open_state`. Rename it in the comment.
- [x] **The menu loads in 6-8s under load, with most summaries timed out** (p3) [perf] (done 2026-11-26 20:11): on 2026-11-26 with
      load average ~10, four menu launches (18:24-18:25 in fzx.log) took 5.7-7.8s for `cb load`; aws, docker,
      git, github, network, packages, systemd and tmux "took over 2s, left out", and dozens of
      "summary of <module>#N failed or timed out rc=143" followed (the same load took ~3s with lighter load).
      The list does arrive and keys work meanwhile, but the summaries column is mostly empty on a busy
      machine. Look at running fewer summaries at once (a job cap scaled to nproc and load), or serving
      them from the cache first and refreshing in the background as `transform refresh` already does.
      Done (0.119.0): the cause was the refresh starting beside the listing (all ~140 summaries at once,
      load average 52 on 8 cores; the listing went from 0.5s to 6-7s and lost 14-15 modules). The refresh
      now starts on `load`, reuses the listing's applicable ids, runs `FZX_SUMMARY_JOBS` (nproc) summaries at
      a time, keeps a summary's last value on failure, and its reload redraws without checking again. Cold
      under 16 busy loops: listing 4s, no module left out, the redraw keeps all 139 lines.
- [x] **aws summaries time out even with a slot of their own** (p3) [perf] (done 2026-11-26 20:22): in every cold refresh measured
      on 2026-11-26 (load 2 to 20) most of the 12 aws entries' summaries hit `FZX_SUMMARY_TIMEOUT` (3s):
      each starts the aws CLI (Python start-up plus an API call). With 0.119.0 a failure keeps the last
      value, so only a first run or a cold cache shows them empty, but they hold 12 of the `nproc` slots for
      3s each. Look at one `aws` call shared by the module's entries (`summary_key`-style, or a module-wide
      cache the entries read), or summaries from the module's own data cache only.
      Done (0.120.0): `aws --version` alone took 2.4-5s (1.8s of CPU), over the 3s timeout before any
      request, and boto3 is not installed for a one-process client. aws now sets `FZX_SUMMARY_TTL=3600` and
      `FZX_SUMMARY_TIMEOUT=15` in its config.sh, and its summaries (with 28 other modules' and github's,
      todos' and history's account-wide entries) are cached once for every directory
      (`<module>::summary_global`) instead of once per directory, which had run all 12 CLI calls again in
      each new directory.

- [x] **repos/claude: a scan killed by fzf leaves its lock for 10 minutes** (p2) [bug] (done 2026-12-02 20:25): the start-up refresh
      runs inside fzf (`start:+bg-transform`, modules/repos/module.sh, modules/claude/module.sh); picking a
      repo (or esc) while it runs kills it with nothing a trap can catch, so the `scan.lock` directory and
      `$cache.$BASHPID` stay (repos/actions.sh repos::lock, claude/source.sh). For 10 minutes nothing
      refreshes, and the rescan action (ctrl-r) waits in a `sleep 0.2` loop until the lock is 600s old. Use
      an flock on an fd (as tasks/source.sh does; the kernel releases it on SIGKILL), or a pid in the lock
      checked with kill -0.
- [x] **Footer notes cancel other background refreshes** (p2) [bug] (done 2026-12-02 20:25): fzx::footer_note (lib/callback.sh) adds
      `+bg-cancel` so the next footer restore replaces the last, but bg-cancel drops every pending
      bg-transform result: a copy, a notify action or an output note (gone pane, loop toggle) sent while
      repos', claude's or the menu's refresh runs throws away its reload (checked with an fzf probe), so the
      list stays stale until the next open. Drop bg-cancel; number the notes (meta/footer_seq) and have `fzx
      _cb footer` restore only when its number is still the latest.
- [x] **Killed previews leak render spool files** (p3) [bug] (added 2026-12-02) (done 2026-12-09 18:32): fzx::_render_spool's
      `$FZX_SESSION_DIR/render.XXXXXX.md` is removed only when the render finishes; fzf kills the preview on
      the next cursor move (nvcat takes 0.3-1.2s uncached), so long-lived sessions collect them (the claude
      layout's todos list, open since 14:17 on 2026-12-02: 54 files in /run/user). fzx::_cb_actions'
      `actions.$BASHPID` leaks the same way from killed transforms. Reuse one spool path per session and
      suffix, or sweep `render.*` / `actions.*` older than a minute when spooling.
- [x] **gc can delete a session still being created** (p3) [bug] (added 2026-12-02) (done 2026-12-09 18:32): fzx::_session_new makes meta/ and then
      writes its keys one by one, root and owner_pid last; fzx::gc runs on every launch, takes a dir with no
      meta/root as its own root, and fzx::owner_alive fails without owner_pid, so the session is destroyed.
      Two fzx started at once (a tmux layout's panes) can hit the window. Build it in sessions/.new.XXXX and
      rename it into place, or have gc skip dirs a few seconds old without owner_pid. Found by reading
      lib/session.sh and lib/gc.sh; not reproduced.
- [x] **preview: private keys are drawn unless the file is .pem/.crt/.cer/.der** (p1) [bug] (added 2026-12-29) (done 2026-12-29 22:36):
      `id_ed25519`, `id_rsa`, `server.key` are text to file(1) and go to bat; `_pv_cert` hides
      `-----BEGIN ... PRIVATE KEY-----` but only type `cert` reaches it (lib/preview.sh:81, :320-336). Reproduced:
      `fzx preview ~/x/id_test` prints the key body. Browsing ~/.ssh in the files module (or plain fzf through
      ~/.shell's fzf-preview) puts keys on screen and in scrollback. Fix: `*.key` to cert, and in preview_detect,
      before the text/mime fallback, read the first line with `read` (no fork) and send `-----BEGIN * PRIVATE KEY-----`
      and `PuTTY-User-Key-File` to the hidden renderer. Same function: `form` is declared only inside the openssl
      branch (:329), so without openssl a DER cert falls to `_pv_text` rather than `_pv_binary`. Test both.
- [x] **nav: actions that stay on the screen still stop its background job** (p2) [bug] (added 2026-12-29) (done 2026-12-29 23:39):
      lib/nav.sh:403 runs `fzx::bg_stop` for every action but relayout, before knowing whether the screen is left;
      `back` at a root (bell), `placement` with nowhere to go (bell; common outside tmux), `entry` on a menu `@group`
      header and goto/entry errors all stay. In `fzx -m tests` during a run, alt-left at the root kills
      `tests::watch` until ctrl-r; capture, sandbox, kdeconnect watchers and the menu's summary refresh the same.
      Fix: stop the job only on the leaving paths (`_nav_become`, placement's abort, `_nav_back abort`).
- [x] **callback: query-following modes keep a session cache (stale hits, partial files)** (p2) [bug] (added 2026-12-29) (done 2026-12-29 23:42):
      `nopersist` modes (files:grep, files:locate, git:grep, man:content) fall to `session` persistence
      (lib/callback.sh:217-248, :470-494; lib/nav.sh:43-50); the view key has no query. (a) grep `foo`, alt-9 away,
      change the query to `bar`, alt-0 back: load serves the `foo` hits under `bar` (also alt-r mid-search). (b) every
      reload fzf kills mid-stream leaves `data/<view>.<pid>` (tee's partial copy) on tmpfs until the session ends,
      kept with `--keep`; MBs per keystroke for a short rg query over a big tree. Fix: treat nopersist as
      persist=none in `fzx::_cb_persist` (or store the query with the cache and call a mismatch a miss).
- [x] **opts: an empty or comma `FZX_KEYS[help]` stops every screen from starting** (p3) [bug] (added 2026-12-29) (done 2026-12-30 00:19):
      `fzx::_help_bind` (lib/opts.sh:344) passes the key list to `--bind` raw; `FZX_KEYS[help]=""` gives
      `--bind ':transform:...'` and fzf exits 2 ("key name required"); `alt-,` breaks the key list the same way.
      Bind once per entry of help_keys (already split at :668), skipping empty ones.
- [x] **opts: the preview-wrap state ignores FZF_DEFAULT_OPTS_FILE** (p3) [bug] (added 2026-12-29) (done 2026-12-30 00:19):
      `_layout_binds` (lib/opts.sh:144-148) reads only `$FZF_DEFAULT_OPTS` and FZX_OPTS for `meta/preview_wrap`;
      lib/keys.sh:152 reads the file. With `--preview-window=wrap` in fzfrc, toggling wrap then resizing re-applies
      the inverted wrap (lib/layout.sh:82-88). Read the file first, as `fzx::user_binds` does.
- [x] **opts: click-header and click-footer listed as module keys on the f1 page** (p3) [bug] (added 2026-12-29) (done 2026-12-30 00:19):
      events are excluded from the help scan only through `FZX_TRACE_EVENTS` (lib/opts.sh:126, :326-336), which
      lacks them; the files dry run passes `k:files\tclick-header\t` to `fzx keys`, shown undescribed and counted as
      taken. Use a separate non-key event list (the trace events plus click-header, click-footer).
- [x] **core: without XDG_RUNTIME_DIR every fzx process runs mkdir and chmod** (p3) [perf] (added 2026-12-29) (done 2026-12-30 03:06):
      the /tmp ownership check (lib/core.sh:13-21) reruns whenever FZX_RUNTIME_DIR is the /tmp default, and it is
      exported, so `_cb preview` pays 2 forks per cursor move (macOS, containers, ssh without pam_systemd). Test
      `[[ -d && -O && ! -L ]]` first and only mkdir/chmod when that fails.
- [x] **bin/fzx: `fzx config --mode=MODULE` fails** (p3) [bug] (added 2026-12-29) (done 2026-12-30 00:18): bin/fzx:152 strips only
      `-m`/`--mode`, while help and the zsh completion advertise `--mode=MODULE`: "module not found: --mode=git".
- [x] **bench: `--report` shows a stale preview rc** (p3) [bug] (added 2026-12-29) (done 2026-12-30 00:18): `fzx::bench_table`'s reset clause
      (lib/bench.sh:178) clears rows, prev, rc and cnt but not `prc[$5]`; a run with no preview attempt shows an
      older run's "rc N". Add `prc[$5] = ""`.
- [x] **action temp files leak when the popup is killed mid-edit** (p3) [chore] (added 2026-12-29) (done 2026-12-30 03:13):
      `fzx::edit_text` (lib/builtin.sh:74, `$TMPDIR/fzx-edit.XXXXXX`), modules/tmux/actions.sh:99,
      modules/files/actions.sh:54,107 and modules/shell/actions.sh:43 remove their file only on the normal path; test/lib.bats
      exempts them on purpose (editors open a named file), but on SIGHUP the file, which can hold pane or buffer
      text, stays in /tmp where gc never looks. Keep the names, add a RETURN/EXIT trap.
- [x] **zsh completion: operands after a command never complete** (p2) [bug] (added 2026-12-29) (done 2026-12-29 23:50): `_fzx_targets`,
      `_fzx_modules`, `_fzx_sessions` (lib/complete.sh:112,120,127) run `"${words[1]}" _complete`, but `_fzx` has
      done `shift words` by then, so they call the subcommand. `fzx debug tail <TAB>`, `fzx stats --module <TAB>`,
      `fzx config -m <TAB>`, `fzx help <TAB>` list nothing. Save the command word before shifting
      (`local _fzx_cmd=${words[1]}`, dynamically scoped) and use it in the helpers.
- [x] **zsh completion: `[:mode]` in an operand label breaks the `_arguments` spec** (p2) [bug] (added 2026-12-29) (done 2026-12-29 23:50):
      `zargs()` (lib/complete.sh ~190) emits `'1::module[:mode]:_fzx_targets'` unescaped; `fzx rows files:<TAB>` prints
      `_arguments:465: command not found: mode]:_fzx_targets` (also preview-item, bench, help's second operand).
      Escape `:` as `zd()` does. test/complete.bats:46 drives only top-level words: add `fzx rows files:<TAB>` and
      `fzx debug tail <TAB>`.
- [x] **bash completion ignores COMP_WORDBREAKS (`:` and `=`)** (p2) [bug] (added 2026-12-29) (done 2026-12-29 23:59): `_fzx` in the bash
      completion reads COMP_WORDS raw, so `fzx git:br<TAB>` offers nothing and `fzx --to=<TAB>` offers commands.
      Use `_get_comp_words_by_ref -n =: ...` plus `__ltrim_colon_completions` (or rebuild from COMP_LINE/COMP_POINT);
      test/usage.bats:206 passes unsplit words, so make it feed readline's split.
- [x] **zsh: the `fzf` override is not a picker** (p2) [bug] (added 2026-12-29) (done 2026-12-29 23:59): with no args on a tty,
      shell/fzx.zsh:256 runs `fzx -m files` without `FZX_PRINT=1`, so enter runs files' go action: `vim $(fzf)` opens
      the file in $EDITOR inside the substitution, then vim starts empty. Use `FZX_PRINT=1`; assert it in
      test/zsh.bats:132.
- [x] **test: fixed sleeps before positive tmux assertions** (p3) [test] (added 2026-12-29) (done 2026-12-30 03:05): test/tmux.bats:345,
      test/capture.bats:162,185 `sleep 0.2` then expect capture-pane to show the pasted text; intermittent under the
      parallel suite. Poll with a bound, like `wait_log`.
- [x] **test: three tests fail under load and pass alone** (p3) [test] (added 2026-12-29) (done 2026-12-30 03:05): in the 2026-12-29 parallel
      run at a load of 40-45 (other work on the machine): music.bats "preview: a song not seen yet shows MPD's tags
      before musicman answers" (`grep -q Halah` on the preview output), placement.bats "split: the pane's exit status
      is the owner's; a pane closed by hand counts as an abort" (status not 130), menu.bats "source: applicable hides
      an entry without renumbering the others" (passes alone, with and without that day's change). Find each one's
      fixed wait or timing assumption and replace it with a bounded poll, as with the tmux sleeps above.
- [ ] **ps.bats: "load callback produces ps output" failed once under load** (p3) [test] (added 2026-12-31): a status other
      than 0 in a full run at load 24; alone, and 100 times in 4 parallel loops, it passes. The test prints the output
      and the log's end when it fails again: start from those.
- [ ] **actions.bats: "mode-scoped descriptions show the parent's mode's part" failed once under load** (p3) [test] (added 2026-12-31):
      in a full run at load 40 and more; alone it passes 13 of 13 times. Cause unknown.
- [x] **shell:completions preview: counts, dates, usage** (p2) [feature] (added 2026-12-31) (done 2026-12-31 07:53): the table and the command
      highlighted; subcommands and switches of the completion in use and of each other source, a line each with its last
      upstream change; how often it was used and its average time, weighed by the load (zsh-complete has to record it).
      On top of the shell:matches mode (0.233.0).
- [x] **README: install leaves out the man page and the bash completion** (p3) [docs] (added 2026-12-29) (done 2026-12-30 03:17):
      `just install` also links man/fzx.1; `fzx completion bash` and where to put it are not mentioned.
- [x] **pass: a copied secret stays on the clipboard when the pane closes** (p1) [bug] (added 2026-12-30) (done 2026-12-31 01:47): the timer
      that gives the clipboard back runs in fzx's own session, so closing the popup or pane within FZX_PASS_CLIP_TIME
      hangs it up (reproduced; pass's own --clip too). Run it through setsid, as fzx::_clip_owner does, for tmux's
      buffer and `show --clip` as well (modules/pass/actions.sh).
- [x] **pass: copying a second secret brings the first one back for good** (p1) [bug] (added 2026-12-30) (done 2026-12-31 01:47): the second
      copy saves the first secret as the text to restore, and its timer puts it back (reproduced). Keep the pending
      timer and its original text in the runtime dir; a new copy ends that timer and takes the text over.
- [x] **History: a reopened screen sends to the old --to pane** (p1) [bug] (added 2026-12-30) (done 2026-12-31 01:47): an entry keeps
      state/output_pane, output_loop and output_auto (fzx::_snap_keeps), so enter's output goes to a pane id that may
      be gone or another pane by now (reproduced). Leave out output_*, resize_hook, float_* and parent_select.
- [x] **Opening a hidden mode takes over the module's own screen** (p2) [bug] (added 2026-12-30) (done 2026-12-31 02:17): `nav goto
      MODULE:MODE` calls fzx::comp_load without `fzx::require components`, so a hidden mode's session is not kept
      apart: from the menu git:templates, back, then git opens the templates again (reproduced; lib/nav.sh
      fzx::_nav_goto; "comp_load: command not found" in the log).
- [x] **The typed query is lost on restart where a module sets --query** (p2) [bug] (added 2026-12-30) (done 2026-12-31 02:44): the saved
      query is added before the module's options, so theirs wins: repl, history, todos and files with args, on alt-r,
      a placement change, a reopened entry and --query on the command line (reproduced with --dry-run). Add it after
      them (lib/opts.sh).
- [x] **Colored and NO_COLOR runs share the persistent cache** (p2) [bug] (added 2026-12-30) (done 2026-12-31 03:58): whichever ran first
      decides for the other until the TTL ends (reproduced). A no-color part in fzx::data_key, or store colored rows
      and strip them when served.
- [x] **alt-z zooms with tmux when a split fell back to inline** (p2) [bug] (added 2026-12-30) (done 2026-12-31 06:57): it reads the root's
      state/placement, not fzx::placement's answer: outside tmux with --split, or --float on a tmux without floating
      panes, fzf's own zoom is replaced (seen with --dry-run; lib/opts.sh).
- [x] **files: moving two files of one name leaves one behind, silently** (p2) [bug] (added 2026-12-30) (done 2026-12-31 02:17): `mv -n` skips
      the second with status 0 (reproduced; files::put). Refuse names that repeat, or check afterwards that each
      source is gone.
- [x] **files: renaming to ~/name makes a directory called ~** (p2) [bug] (added 2026-12-30) (done 2026-12-31 02:17): files::rename_pairs does
      not expand a leading ~/ as files::new does (reproduced).
- [x] **git diff: ranges whose end has a dot break the blame and history previews** (p2) [bug] (added 2026-12-30) (done 2026-12-31 03:58):
      `${GIT_REV##*.}` turns v1.0..v1.1 into 1 (reproduced; modules/git/preview.sh, twice). `##*..`.
- [x] **todos: a title with a * in it is not read as the title** (p2) [bug] (added 2026-12-30) (done 2026-12-31 06:14): `[^*]+` in the title
      regex (todos source, preview and actions, repos and claude previews), so the whole line shows, asterisks
      included (reproduced; items in five of the TODO.md files have one). ~/.shell's todo-status has the same regex
      and claims go by title: change both together.
- [x] **todos: finished-not-pushed items stay hidden after the file's first commit** (p2) [bug] (added 2026-12-30) (done 2026-12-31 03:58):
      the cache's "<commit> none" entry is keyed by the upstream commit alone, but says the file is not in HEAD
      either; once it is committed the entry is stale (reproduced). Check a "none" entry again when HEAD moved.
- [x] **colors:fzf: saving drops saved colors whose key has a hyphen** (p2) [bug] (added 2026-12-30) (done 2026-12-30 23:43): re_fzx in
      colors::theme_saved takes [A-Za-z0-9_] only: aws_icon_cache-subnets and aws_icon_db-subnets are lost by the next
      save (reproduced).
- [x] **glyphs: gc deletes the downloaded tables after 7 days** (p2) [bug] (added 2026-12-30) (done 2026-12-31 02:17): alt-U saves them under
      the cache dir, which gc sweeps by age, and the bundled ones come back unsaid (reproduced). Keep them in the
      state dir.
- [x] **i3: actions hit the wrong workspace with workspace_auto_back_and_forth** (p2) [bug] (added 2026-12-30) (done 2026-12-31 02:17): on
      here: `workspace X` on the focused one goes to the previous, so alt-O moves that and enter leaves (reproduced in
      a private i3). `--no-auto-back-and-forth` in all three commands (modules/i3/actions.sh).
- [x] **network: ctrl-x on a process that has ended goes to sudo** (p2) [bug] (added 2026-12-30) (done 2026-12-31 02:44): `-O /proc/PID` is
      false for a missing pid too, so a stale row runs `sudo kill` on it (reproduced with a stub). Say it is gone;
      signal each pid once.
- [x] **pass: alt-N without a display makes the entry, then fails** (p2) [bug] (added 2026-12-30) (done 2026-12-31 02:17): `pass generate
      --clip` writes the entry before its clip fails (read in both scripts, not run). Generate without --clip, then
      copy through pass::clip_secret; FZX_PASS_CLIP_TIME should hold for pass's own --clip too.
- [x] **firewall: route rules cannot be deleted while ufw is off, nor added** (p2) [bug] (added 2026-12-30) (done 2026-12-31 02:44): `ufw
      delete route allow ...` is refused, `ufw route delete allow ...` is what it takes (checked with ufw's parser);
      the add prompt refuses `route`.
- [x] **packages: the upgradable list drops the architecture** (p2) [bug] (added 2026-12-30) (done 2026-12-31 02:44): `apt list`'s i386 rows
      get the id apt:NAME, so upgrade and remove act on the amd64 package (reproduced with a stub). Append :ARCH when
      it is neither native nor all.
- [x] **bluetooth: a device name that is not ASCII can empty the list** (p2) [bug] (added 2026-12-30) (done 2026-12-31 06:57): in the text
      fallback busctl writes such bytes as octal, which bluetooth::text_json passes on as invalid JSON (the parse
      failure is reproduced, the empty list not on real devices).
- [x] **applications, browser, fonts: a failed launch says nothing** (p2) [bug] (added 2026-12-30) (done 2026-12-31 06:14): `setsid -f`
      returns 0 whatever the program does, so the error branches never run (reproduced). Check the command first, and
      wait briefly for an early failure of gtk-launch and xdg-open. youtube's play has the same gap with a missing
      player.
- [x] **kdeconnect chat: the change bind breaks sending** (p2) [bug] (added 2026-12-30) (done 2026-12-31 06:57): "sent to X" is blanked at
      once, since clearing the query fires `change`; and typing hides the question but leaves it pending, so the next
      enter sends without asking (both reproduced, nothing sent). One transform for change that skips the send's own
      and clears state/chat_pending.
- [x] **ps, docker, logs, systemd: a follower's error flashes by** (p2) [bug] (added 2026-12-30) (done 2026-12-31 06:14): follow actions
      return 0 when strace, docker logs or journalctl fail, so nothing pauses on the message (reproduced for ps and
      docker). One helper that keeps the status and takes ctrl-c's 130 as fine, which also fixes aws's log tail
      reporting a failure after ctrl-c.
- [x] **sandbox: --bind on a letter key is dropped** (p2) [bug] (added 2026-12-30) (done 2026-12-31 06:57): write_target takes ctrl-a, enter,
      tab for event names and never writes them (reproduced). Only names in the events list are events.
- [x] **repl: piped lines with tabs are cut at the first one** (p2) [bug] (added 2026-12-30) (done 2026-12-31 02:44): repl::stdin_rows splits
      on every tab (reproduced). Split at the first only and keep the raw line.
- [x] **quick: an empty field shifts the ones after it** (p2) [bug] (added 2026-12-30) (done 2026-12-31 02:44): with FZX_QUICK_DELIM=tab
      `read` joins tabs in a row, so {2} is the third field in the preview and in FZX_QUICK_RUN (reproduced;
      quick::fill). `mapfile -d`.
- [x] **Menu: rows open entries by their place in the manifest** (p3) [bug] (added 2026-12-30) (done 2026-12-31 10:12): ids are MODULE#N, so a
      menu left open while a module's entries change opens another one. Read in the code; use the entry's target and
      args as the id.
- [x] **Menu: an md5sum per entry on every listing** (p2) [perf] (added 2026-12-30) (done 2026-12-31 09:11): fzx::summary_path forks one for
      each of ~65 entries, about 0.2-0.5s of the listing on a busy machine (the menu's p50 is 1.5s in the stats). Hash
      all in one process, or make the name in bash.
- [x] **workspaces, recent, dirs: git status without a time limit in previews** (p3) [perf] (added 2026-12-30) (done 2026-12-31 09:11): on
      every cursor move, twice in workspaces. One run under `timeout 2`, as repos and claude do.
- [x] **Confirm questions name raw ids** (p2) [feature] (added 2026-12-30) (done 2026-12-31 09:11): tmux asks about `$3 @7`, i3 about con ids,
      docker about hex ids, aws about instance ids, and docker prune names a selection it ignores. Let a module name
      the field to show.
- [x] **systemd: the failed mode counts units it does not list** (p3) [bug] (added 2026-12-30) (done 2026-12-31 09:11): the menu counts every
      type, the list only services (reproduced with a stub). List all types; add a reset-failed action.
- [x] **git: smaller gaps** (p3) [bug] (added 2026-12-30) (done 2026-12-31 09:11): restore refuses a staged rename; its history preview says
      "no commits yet" (both need the original path); git:grep's ctrl-e opens line 1 instead of the match (all
      reproduced).
- [x] **todos: TODO.md files under directories that are not ASCII** (p3) [bug] (added 2026-12-30) (done 2026-12-31 09:11): `git ls-files`
      quotes the path, which is then taken as it is (reproduced; also dotbare's call). `-c core.quotePath=false`.
- [x] **Previews: values with a backslash through awk -v** (p3) [bug] (added 2026-12-30) (done 2026-12-31 09:11): capture's highlight and
      keybindings' "same key in each keymap" miss them (reproduced). ENVIRON, as capture::extract does.
- [x] **Menu summaries count the note row** (p3) [bug] (added 2026-12-30) (done 2026-12-31 09:11): capture says "1 URL" and packages "1
      installed" for an empty list (reproduced): `wc -l` counts the row that says it is empty. Check the other
      manifests that count so (tmux, logs).
- [x] **NO_COLOR is ignored by fzx preview and fzx keys** (p3) [bug] (added 2026-12-30) (done 2026-12-31 09:11): only the preview callback
      strips colors (reproduced).
- [x] **fzx rows and preview-item print an error for files and git** (p3) [bug] (added 2026-12-30) (done 2026-12-31 09:11): "callback verb not
      available standalone: preview2", since 0.228.0 (reproduced). Add --preview2 only in a session.
- [x] **Smaller module bugs** (p3) [bug] (added 2026-12-30) (done 2026-12-31 10:12): youtube: alt-d on a recent search runs yt-dlp on the word
      "search". browser: Firefox profiles outside ~/.mozilla/firefox open with the wrong path. man: content search
      lists nothing when `man -k .` is empty. tests: the list fails when the failures pass 128 KB (an awk argument).
      colors: the picker's preview of your own color lacks its name and rgb (all reproduced). network: a saved wifi
      with a colon in its name does not connect (read only).
- [x] **Docs: keys and pointers that no longer hold** (p3) [docs] (added 2026-12-30) (done 2026-12-31 10:12): docs/design.md: browser's and
      applications' alt-y is alt-Y, youtube's alt-F is ctrl-o, FZX_RESERVED_KEYS lacks alt-n, alt-p and ctrl-], "no
      module asks for wrap", "29 modules whole". README does not name docs/settings.md. snippets' saved mode says
      alt-n for alt-N; gpg's module.sh alt-e for alt-Y. A test comparing the module table's keys with components.tsv
      would catch these.

## 8. Upstream fzf

Changes in fzf to file or watch (scanned 2026-12-30; installed: 0.77.0).

- [ ] **File upstream: focus reports typed into the query** (p3) [chore] (added 2026-12-02): fzf 0.75.0 still reads \e[I / \e[O
      as alt-[ plus a letter (reproduced: `a`, \e[I, \e[O, `x` left `aIOx`). #4926 (0.74.5) drops unknown escape
      sequences but keeps CSIs of 4 bytes or fewer as possible alt keys; no open issue covers it (closed #434
      is from 2016). Ask fzf to send \e[?1004l at start, or to swallow them (perhaps as focus-in/out events).
      Until then keep the guards in lib/run.sh and shell/fzx.zsh. Searched again 2026-12-10: still no issue.
      Reproduced 2026-12-30 on 0.77.0, the same `aIOx`.
- [ ] **Watch: a built-in clip action** (p3) [chore] (added 2026-12-02): junegunn/fzf#4820 (open) proposes `clip` / `clip({1})`
      with $FZF_CLIP_STATUS. If it lands, plain copies (ctrl-y, history, snippets, glyphs) can skip a
      callback; keep fzx::clip for the tmux fallback and pass's clear-after-timeout.
      Checked 2026-12-10: still open; a branch by a contributor (September), not merged.
      Checked 2026-12-30: open, not in 0.77.0.
- [x] **Upgrade to fzf 0.75.1 when it is tagged** (p3) [chore] (added 2026-12-02) (done 2026-12-30 14:04): master has #4972 (Kitty image previews in tmux
      popups no longer drop their rows: lib/preview.sh's chafa path with FZX_PREVIEW_IMAGE_FORMAT=kitty), #4953
      (`--info inline-right:PREFIX` leftovers: modules/colors/sample.sh) and #4958 (a one-line picker
      overwriting the line above). Then run `just test-live` and test/fzf_tables.bats.
      Done with 0.77.0 (0.75.1 was never tagged; all three are in 0.76.0): the key and color tables, CI's fzf and the docs
      follow it; the suite and `just test-live` pass on it.
- [x] **Watch: clicks on the wrong row after a resize with --height** (p3) [bug] (added 2026-12-02) (done 2026-12-30 13:49): junegunn/fzf#4956 (open,
      reproduced upstream): fzf reads the cursor position only at start, so a resize that moves the screen
      shifts every click. Affects inline launches with the user's --height, not popups or floats.
      Checked 2026-12-10: still open; a fix in a fork (5 December) asks for the position again on a resize.
      Done upstream: #4956 closed, fixed in fzf 0.76.0 (its changelog; not clicked through here).
- [ ] **Watch: extended keys** (p3) [chore] (added 2026-11-14): modified keys fzf does not take, so fzx cannot bind them
      yet. Checked 2026-12-30 against fzf 0.75 and 0.77, the same (`--bind KEY:abort`). Rejected as "unsupported key": shift-enter,
      ctrl-enter, ctrl-alt-enter, shift-space, ctrl-tab, alt-tab, ctrl-1 (any ctrl-digit), ctrl-shift-LETTER,
      alt-shift-LETTER (alt-A is the form fzf takes), ctrl-alt-/, ctrl-, shift- and alt-pgup/pgdn, ctrl-insert,
      f13 to f24, modified f-keys (shift-f1, ctrl-f1, alt-f1), super- and meta-. Accepted: alt-enter, shift-tab,
      ctrl-/alt-/ctrl-alt-bspace, ctrl-/alt-space, modified arrows, home, end and delete (ctrl-shift-up too),
      ctrl-/, ctrl-^, ctrl-], ctrl-\, alt-DIGIT, insert.
      What arrives instead: where the terminal sends the legacy byte, the key is its unmodified twin, so a binding
      cannot tell them apart. `tmux send-keys` S-Enter and C-Enter reach the pane as \r (fzf accepts, as enter
      does), C-Tab as \t, C-1 as `1`, S-Space as a space, even with `extended-keys always`. The csi-u forms
      (alacritty's `chars` here: \e[13;2u, \e[13;5u, \e[9;5u; tmux `extended-keys always`,
      `extended-keys-format csi-u`) are dropped by fzf (#4926, 0.74.5, drops unknown CSIs): written straight
      to its pty, \e[13;2u, \e[13;5u, \e[9;5u, \e[49;5u, \e[32;2u and \e[127;5u neither accept nor type
      into the query. Still to check in a real alacritty window: which of the two forms tmux passes on to a
      pane running fzf (a nested detached tmux swallowed the csi-u bytes, so it could not be tested here). ctrl-1/2 work because
      alacritty sends \e1/\e2 for them, which fzf reads as alt-1/alt-2 (lib/keys_outside.sh shows these
      remaps); ctrl-bspace is one key with ctrl-h since fzf 0.66.1 (#4937), and its csi-u forms (\e[127;5u,
      \e[27;5;127~) are not parsed (#4924, open).
      Upstream to watch: junegunn/fzf#3208 (Kitty keyboard protocol, which would bring every modified key),
      #4916 (shift-space as CSI 32;2u), #4924 (ctrl-bspace csi-u), all open. Until then, a tmux `bind -n
      S-Enter` that sends a key fzf knows while fzf has the pane works but is fragile (popups report the pane
      underneath). When fzf takes them: shift-enter and ctrl-enter for fzx (accept-and-stay, open in a split).
- [x] **A second preview (--preview2)** (p3) [feature] (added 2026-12-30) (done 2026-12-30 22:06): fzf 0.77 runs a second preview command beside the first
      (`--preview2`, `--preview2-window 30%`, toggle-preview2, preview2-up/-down). Candidates: git (the file's
      diff and its log), files (contents and git log), ps (the process and its open files), todos. Give modules
      a way to name one (off by default, a key to toggle it), and pass it only on fzf 0.77 or newer: 0.75 exits on it.
      Done for git and files; ps can follow.
- [x] **Zoom: alt-z in fzx's splits and floats** (p3) [feature] (added 2026-12-30) (done 2026-12-30 22:06): fzf 0.76 binds alt-z to `toggle-zoom`: `--height` to full
      screen, and a `--popup` float to the whole window. By its changelog it does nothing elsewhere, so nothing in
      the panes fzx opens itself (lib/run.sh: split-window, new-pane, fzf at --height=100%). There, bind it to
      `tmux resize-pane -Z`, or to a new-pane resize. alt-z is an action of git, colors and fzftab, which hides
      the zoom on those screens: pick another key for one of the two.
- [x] **wait: one redraw for a reload and what follows it** (p3) [refactor] (added 2026-12-30) (done 2026-12-30 22:06): since fzf 0.77 `wait` holds the list and preview
      until the actions around it are done (junegunn/fzf#4989), e.g. `reload-sync(...)+change-query(...)+wait+first`.
      Look at mode and toggle switches (they show the old list filtered, and run its preview) and at
      `track-current+reload-sync` in tests, dirs and shell. Before 0.77 `wait` does not group updates.
      Done for mode switches: reload-sync and wait when the search columns or the header row change and the new list is cached
      (measured: 23 old rows redrawn and one stale preview before, none after). A plain reload showed neither, so it stays.
- [x] **colors: draw the match backgrounds in the preview and sample** (p3) [feature] (added 2026-12-30) (done 2026-12-30 21:54): fzf 0.77's hl-bg, hl-bg+ and selected-hl-bg can be
      set in colors:theme, but modules/colors/preview.sh's small fzf draws matches without them, and
      modules/colors/sample.sh has no second preview for the preview2 keys. A saved one makes fzf 0.75 and 0.76
      exit ("invalid color specification"): leave these keys out of the --color passed to an older fzf.
- [x] **Spinner setting** (p3) [feature] (added 2026-12-30) (done 2026-12-30 22:06): fzf 0.76 takes `--spinner=CHARS` and `--no-spinner`. With FZX_GLYPHS plain, or reloads
      every few seconds (ps:top, transcript), a calmer or hidden one may read better. Needs a version check as above.
- [x] **Raise the minimum fzf to 0.77** (p3) [chore] (added 2026-12-30) (done 2026-12-30 21:54): `fzx doctor` takes 0.75. 0.77 fixes what fzx runs into: `reload` and
      `change-nth` dropped on fast keys, a running reload left behind by `become`, colors carried over a reload,
      {+f} paths under a TMPDIR with spaces. Raising it would drop the version checks the items above need.
      Change lib/doctor.sh, lib/help.sh, README.md and test/doctor.bats together.
- [x] **fzf-tmux: floating panes for its popup mode, splits kept** (p3) [chore] (added 2026-12-03) (done 2026-12-08 21:34): the `fzf-tmux` script (fzf's
      bin/, also behind fzf-tab's `fzf-tmux-*` styles) does both splits (`-d`/`-u`/`-l`/`-r`, `split-window`)
      and popups (`-p`, `tmux popup`, which tmux next-3.9 no longer documents). `fzf --tmux` is only an alias
      for `--popup` (floating panes on tmux with `new-pane`, junegunn/fzf#4927) and has no split mode, so it
      cannot replace fzf-tmux where splits are used. Callers: ~/.shell/functions/rg.fzf (`fzf-tmux -w95% -h85%`
      or `$FZF_TMUX`), zsh/plugin-configs/fzf/completion.zsh (`fzf-tmux $FZF_TMUX_OPTS`, default `-d 40%`),
      zsh/plugin-configs/fzf-tab.zsh, and ~/.config/tmux/scripts/fzf-popup.sh (its own `display-popup`).
      Options: a small wrapper that keeps fzf-tmux for split options and hands `-p`/`-w`/`-h`/`-x`/`-y` to
      `fzf --popup` (translating the size); `fzx --split`/`--float`, which already do both through
      `split-window`/`new-pane`, where the caller is an fzx list; or wait for fzf-tmux's `-p` to move to
      `new-pane` upstream. Check that fzx's placement from FZF_TMUX_OPTS (fzf-tmux syntax, docs/design.md
      "Placement") keeps its split forms either way.
      Done (~/.shell 0.197.0): the wrapper, `~/.shell/scripts/fzf-tmux`, sends `-p`/`-w`/`-h` to `fzf --popup`
      (a float with an attached client) and the rest to fzf-tmux v0.75.0, vendored in its scripts/tools, since
      no fzf-tmux was installed at all. fzx reads FZF_TMUX_OPTS itself and never runs fzf-tmux, so its placement
      is unchanged (test/placement.bats "FZF_TMUX").

## Completed

### 2. Menu and presentation (completed 2026-12-02)

- [x] **Theme selector** (p2) [feature] (done 2026-11-27 23:23): building on `colors:fzx`, a screen listing every color setting
      (fzf's `--color` keys and fzx's `FZX_COLORS`) with their current values; pick one, change it
      interactively, and see it in a live sample fzf launched with the new colors; save to the user config.
      Done (0.134.0): `colors:theme`, its picker `colors:pick`, the sample fzf in a tmux split, saved into
      `~/.config/fzx/theme.sh` (a config layer after config.sh).
- [x] **Theme presets** (p3) [feature] (done 2026-11-28 03:34): presets generated from common color schemes (the 182 base16 schemes
      in fzf-rsc/colors as a start), browsable and previewed in the theme selector.
      Done in 0.136.0: colors:presets (alt-t), 24 fzf keys per scheme; other scheme collections can be
      added as more presets.tsv rows.
- [x] **Floats follow the window** (p3) [feature] (done 2026-11-03 01:30): popups are reopened on a window resize (`fzx _resized`,
      `nav relayout`); a float keeps its first size. `tmux resize-pane -x/-y` plus a move to the new
      position (if new-pane floats can be moved) would do it without a relaunch.
- [x] **Summary wording** (p3) [chore] (done 2026-11-10 20:20): summaries print "1 buffers", "1 recent searches", and the newer
      "1 entries" (cron, git reflog), "1 profiles" (firewall), "1 stars", "1 stashes", "1 scripts"; a small
      plural helper for the manifests (about 20 printf lines under modules/*/manifest.sh).

### 8. Outside this repo (completed 2026-11-10)

- [x] **prettypath follow-ups** (p3) [chore] (done 2026-11-10 19:04) (~/ghq/github.com/njhoffman/prettypath): all landed in prettypath
      (automatic stat 0.1.0; `--base`, `--dirs`, `--field`, NO_COLOR 0.2.0). fzx no longer passes
      `--stat_file=false`, and with prettypath 0.2.0 or later fzx::pretty passes `--base`/`--dirs` instead of
      its prefix-strip awk and slash sed (kept for 0.1.x).
- [x] **Use prettypath --field instead of joining by path** (p3) [refactor] (done 2026-11-10 19:16): dirs, recent and github pipe one
      column through fzx::pretty and join the result back by path with awk. With prettypath 0.2.0+ (level
      `current`), `--field=N` decorates that column in place and keeps the others, in order; the join (and its
      "a path prettypath does not return keeps a plain display" case) would go away for current versions.

### Deep scan (2026-12-09) (completed 2026-12-09)

- [x] **git: drop expands file names as globs** (p1) [bug] (added 2026-12-09) (done 2026-12-09 15:43): paths go to git as pathspecs, so drop on
      `[id].tsx` in status also discards `i.tsx` and `d.tsx`, and dropping an untracked `*` in clean mode deletes every
      untracked file (reproduced). Stage, unstage, stash push and restore_at pass them the same way. Fix:
      `--literal-pathspecs` in git::g (modules/git/source.sh:63), off for a call that needs globs.
- [x] **files and git grep: a path with a colon is cut there** (p1) [bug] (added 2026-12-09) (done 2026-12-09 15:43): a match in `notes:old.txt` is a row
      for `notes`, which trash, edit and preview then act on when it exists (reproduced). modules/files/source.sh:608,
      modules/git/source.sh:245. Fix: `rg --field-match-separator`, `grep -Z`, `git grep -z`.
- [x] **files: replace ignores the rg flags its rows were listed with** (p1) [bug] (added 2026-12-09) (done 2026-12-09 15:43): with `-w`, `foo` to BAR lists
      `BAR fooled BAR` and writes `BAR BARled BAR`; `-F x.y` also rewrites `xzy`. modules/files/actions.sh:62,
      preview.sh:62. Fix: the saved flags (files::flags_add rg) on both rg calls.
- [x] **git: stash drop and pop act by position** (p1) [bug] (added 2026-12-09) (done 2026-12-09 15:43): a stash pushed elsewhere since the list was read
      shifts `stash@{0}`, so drop loses the new one (reproduced; pop only read). modules/git/actions.sh:203, 324, 329.
      Fix: the stash's hash in the row, checked first, and its subject in the question.
- [x] **network: killing a connection can kill the port's server** (p1) [bug] (added 2026-12-09) (done 2026-12-09 15:43): a connection whose process is
      not visible runs `sudo fuser -k -TERM 22/tcp`: sshd and every session on it (checked with a stub sudo).
      modules/network/actions.sh:20. Fix: in connections mode `ss -K` for that one, or refuse.
- [x] **docker: removing one tag removes every tag of the image** (p1) [bug] (added 2026-12-09) (done 2026-12-09 15:43): `docker rmi -f ID`
      (modules/docker/actions.sh:98); pull takes the first tag too (:150). Fix: the row's repo:tag, the ID for `<none>`.
- [x] **pass: alt-x on a field removes the whole entry** (p1) [bug] (added 2026-12-09) (done 2026-12-09 15:43): `remove` is not limited to the entries mode
      (modules/pass/components.tsv:14, actions.sh:156; checked with a stub pass). Fix: scope it.
- [x] **firewall and cron: act by rule or line number unchecked** (p2) [bug] (added 2026-12-09) (done 2026-12-09 16:22): `ufw --force delete N` with the
      number from when the list was read; cron disable and run by FILE:LINE likewise (modules/firewall/actions.sh:95,
      modules/cron/actions.sh:68, :115). Fix: read it again and compare before acting. Not reproduced.
- [x] **tests: stop can interrupt an unrelated process** (p2) [bug] (added 2026-12-09) (done 2026-12-09 15:54): a killed run whose pid was reused counts as
      running (reproduced). modules/tests/actions.sh:15, :121. Fix: check /proc/PID/cmdline or the start time.
- [x] **docker: compose up and pull read the current directory's file** (p2) [bug] (added 2026-12-09) (done 2026-12-09 16:22): no `-f`, so
      `compose -p web up -d` from another repo starts that repo's services as `web` (modules/docker/actions.sh:91, :156).
      Fix: ConfigFiles from `docker compose ls --format json`.
- [x] **todos: tick through a symlinked TODO.md replaces the link** (p2) [bug] (added 2026-12-09) (done 2026-12-09 15:54): the real file stays unticked
      (reproduced). modules/todos/actions.sh:38. Fix: realpath first.
- [x] **snippets: a rename onto a name in use overwrites it** (p2) [bug] (added 2026-12-09) (done 2026-12-09 15:54): reproduced; new and save look the same
      (modules/snippets/actions.sh:67, :73, :82). Fix: ask first.
- [x] **ps: strace's output goes to fzx.log** (p1) [bug] (added 2026-12-09) (done 2026-12-09 15:43): `_cb action` sends stderr to the log
      (lib/callback.sh:25), so alt-t shows nothing and the traced process's reads and writes, passwords included, are
      kept there. modules/ps/actions.sh:48. Fix: `strace -o /dev/tty`. Not reproduced.
- [x] **Foreground actions hide their errors** (p2) [bug] (added 2026-12-09) (done 2026-12-09 15:43): the same redirect hides compose, cargo and sudo output
      and the reason behind "press a key" (docker, firewall, cron, network, aws, packages). Fix: the terminal's stderr
      for actions flagged `foreground`, as kdeconnect::_on_terminal does for its own. Not reproduced.
- [x] **The /tmp runtime directory is not checked** (p3) [bug] (added 2026-12-09) (done 2026-12-09 16:22): without XDG_RUNTIME_DIR, sessions live in
      /tmp/fzx-UID whoever made it, and a session names the script to source: another local user could run code as
      you. lib/core.sh. Fix: mode 700, and refuse one you do not own. Not reproduced.
- [x] **kdeconnect: message text is logged at debug** (p3) [bug] (added 2026-12-09) (done 2026-12-09 16:22): in the returned change-header action, even with
      FZX_LOG_ARGS=0. Not reproduced.
- [x] **A screen opened from another inherits its toggles and sort** (p2) [bug] (added 2026-12-09) (done 2026-12-09 15:54): fzf's environment carries
      FZX_TOGGLES and FZX_SORT to the child, whose own defaults are then off: files opened from the menu hides dotfiles
      (reproduced). lib/components.sh:165. Fix: unset both in fzx::_launch before comp_current.
- [x] **git: log and grep fail when a ref is also a path** (p2) [bug] (added 2026-12-09) (done 2026-12-09 15:54): branch `docs` and `docs/`: "ambiguous
      argument", no rows (reproduced). modules/git/source.sh:126, :234. Fix: end both with `--`.
- [x] **cron: every next run is "never" on a UTC machine** (p2) [bug] (added 2026-12-09) (done 2026-12-09 15:54): systemd-analyze leaves out the `(in UTC)`
      line there (reproduced). modules/cron/source.sh:246. Fix: fall back to `Next elapse:`.
- [x] **systemd: timers and sockets with escaped names keep the doubled backslash** (p2) [bug] (added 2026-12-09) (done 2026-12-09 15:54):
      `x\x2dy.timer` gets an id systemctl cannot find. modules/systemd/source.sh:65. Fix: unescape the JSON.
- [x] **pass: a symlinked store lists nothing** (p2) [bug] (added 2026-12-09) (done 2026-12-09 15:54): reproduced. modules/pass/source.sh:49,
      manifest.sh:15. Fix: `find -H`.
- [x] **tasks: a location under a path with spaces breaks** (p2) [bug] (added 2026-12-09) (done 2026-12-09 15:54): edit and preview split it (reproduced).
      modules/tasks/actions.sh:153, preview.sh:75. Fix: a tab between file and line.
- [x] **repos: alt-O is bound twice** (p2) [bug] (added 2026-12-09) (done 2026-12-09 15:54): the files goto and the workspace action (the dry run shows
      both); the later one hides the other. modules/repos/config.sh:14, components.tsv:25. Fix: another key.
- [x] **FZX_ID_NTH not unique: git reflog, todos, tmux panes** (p3) [bug] (added 2026-12-09) (done 2026-12-09 16:22): the cursor goes to the first row with
      the same id after a reload. Reflog entries of one commit, two todos of one title, a linked window's panes.
- [x] **git clean: quoted names have wrong ids** (p3) [bug] (added 2026-12-09) (done 2026-12-09 16:22): `a"b.txt` is listed C-quoted, and the parsing needs
      git's English. modules/git/source.sh:259. Fix: LC_ALL=C and unquoting.
- [x] **A large compressed file's preview ends in a hex dump** (p3) [bug] (added 2026-12-09) (done 2026-12-09 16:22): over 1 MiB, gzip's SIGPIPE fails the
      pipeline and the binary view follows (reproduced). lib/preview.sh:253. Fix: accept 141 from the decompressor.
- [x] **Preview fit: drops the alt-w wrap, misses a breakpoint change** (p3) [bug] (added 2026-12-09) (done 2026-12-09 16:22): a new height resets the wrap,
      and a resize into a `~` entry waits for the next query to fit (the second not reproduced). lib/layout.sh.
- [x] **todos and transcript: the watcher leaves inotifywait running** (p2) [bug] (added 2026-12-09) (done 2026-12-09 15:54): until the next event in a
      directory that may have none (todos reproduced). modules/todos/source.sh:409, transcript/source.sh:134. Fix: keep
      its pid and kill it on return.
- [x] **aws and docker: merged log followers survive ctrl-c** (p2) [bug] (added 2026-12-09) (done 2026-12-09 15:54): `$!` is the awk's, so `aws logs tail
      --follow` keeps polling (a stub docker did). modules/aws/actions.sh:39, docker/actions.sh:74. Fix:
      `cmd > >(awk ...) &`.
- [x] **Temp files stay when fzf kills a reload** (p2) [bug] (added 2026-12-09) (done 2026-12-09 16:22): browser's copies of the history database stay in
      /tmp; also packages search, systemd, cron. Fix: make them under $FZX_SESSION_DIR, which gc sweeps. Not reproduced.
- [x] **tests: the timeline runs a `date` per row** (p3) [perf] (added 2026-12-09) (done 2026-12-09 16:22): 201 rows take 4.6s against 1.5s for runs, again
      every 2s during a run. modules/tests/source.sh:118. Fix: gawk's strftime.
- [x] **history takes 8s to load: sed -u** (p1) [perf] (added 2026-12-09) (done 2026-12-09 15:54): fzx::glyphs_plain (lib/core.sh:148) has GNU sed read a
      byte per syscall: 15 MB of history took 7.9s (13 MB of test lines: 9.0s with `-u`, 0.04s without). Every toggle,
      sort and ctrl-r pays it. `-u` shows a slow source's rows as they come, so try `stdbuf -oL sed` before dropping it.
- [x] **A launch forks an mv per session key** (p2) [perf] (added 2026-12-09) (done 2026-12-09 16:22): fzx::_kv_set (lib/session.sh), 16-24 a launch;
      written directly, menu's dry run went 323 to 259ms, ps 420 to 309ms. Fix: write directly while the session is
      being created, keep the rename for `state/`.
- [x] **todos' preview starts Neovim on every move** (p2) [perf] (added 2026-12-09) (done 2026-12-09 16:22): the nvcat cache is off for stdin
      (lib/render.sh, modules/todos/preview.sh:84): 205 of 300ms. Fix: key it on a hash of the text.
- [x] **Completing `fzx -m` takes 3s** (p2) [perf] (added 2026-12-09) (done 2026-12-09 16:22): `fzx _complete targets` reads every module's components.tsv,
      running the executable ones. Fix: cache by their mtimes.
- [x] **Keep the marks across a reload** (p2) [feature] (added 2026-12-09) (done 2026-12-09 16:22): with `--id-nth`, fzf keeps the selection over
      `reload-sync` but not `reload`, so a toggle or ctrl-r loses it. fzx::reload_action could use it when
      FZF_SELECT_COUNT > 0; the old rows then stay until the new list is complete. An action that reloads must not
      act twice on what stays marked. Not tried.
- [x] **`fzx git` and mistyped options open the menu** (p2) [feature] (added 2026-12-09) (done 2026-12-09 16:22): a bare module name should run it;
      anything else unknown should be an error, with "did you mean" for modules.
- [x] **Change the header lines without restarting fzf** (p2) [feature] (added 2026-12-09) (done 2026-12-09 16:22): 0.75 has `change-header-lines`;
      lib/nav.sh:41 and docs/design.md:412 say fzf cannot, so switching to a mode with another header count restarts it.
      Not tried.
- [x] **Click the footer's modes, toggles and sort** (p3) [feature] (added 2026-12-09) (done 2026-12-09 16:22): `click-footer` and FZF_CLICK_FOOTER_WORD,
      with `FZX_HEADER_POSITION=footer`.
- [x] **repos: a key to a repository's todos** (p3) [feature] (added 2026-12-09) (done 2026-12-09 15:54): it counts them but only claude has the key
      (alt-t): `nav goto todos --dir {1}`.
- [x] **The log has no bound while a session runs** (p1) [bug] (added 2026-12-09) (done 2026-12-09 15:43): `~/.local/state/fzx/fzx.log.1` was 38 GB
      (last written 2026-12-08 20:46; what wrote it is not known), as fzx::_gc_log_rotate (lib/gc.sh:57) checks only at launch
      and renames whatever size it is. Find the writer (a stderr redirect, as `_cb action`'s for strace, is one
      way), cut the file to its tail on rotation, and check the size in the long-lived watchers.
      Done: emptied in place, its last 1 MB kept, checked every FZX_LOG_CHECK (15) seconds by each running fzx. The
      writer stays unknown: something in a todos session (open 19:30 to 20:46) that stopped reloading at 19:59.
- [x] **77 assertions in the tests cannot fail** (p1) [test] (added 2026-12-09) (done 2026-12-09 15:54): under bats a `! cmd` that is not a test's last line
      is ignored by errexit (126 such lines, 77 not last, in 27 files; counted by pattern). Fix: `run ! cmd` or
      `! cmd || false`, then lint `.bats` for SC2314 and SC2315. Some may fail once they count.
      Done: `|| false` on all of them; three failed (a secret in the shell dump, a link in the presets, a test's own
      process). The .bats files are still not linted.
- [x] **CI runs one test at a time and unbounded** (p3) [chore] (added 2026-12-09) (done 2026-12-09 16:22): no GNU parallel, `timeout-minutes` or
      `concurrency`, and a release runs twice (main and the tag).
- [x] **just lint passes what CI's shellcheck rejects** (p3) [chore] (added 2026-12-09) (done 2026-12-09 16:22): 0.153.0's CI stopped at an SC2015 the local
      one does not report, with its tests skipped. Fix: the same shellcheck version in both.
- [x] **Docs behind the code** (p3) [docs] (added 2026-12-09) (done 2026-12-09 16:22): about 70 settings documented nowhere (FZX_GIT_LOG_LIMIT,
      FZX_REPOS_DEPTH, FZX_CAPTURE_LINES...); README's module table lacks transcript; docs/tmux.md:79 names settings its
      line 2 says are gone; docs/design.md gives alt-y where the tables bind alt-Y and numbers two config layers 5. A
      test could hold the settings and the module tables.

### 9. Deep scan (2026-12-10) (completed 2026-12-10)

- [x] **files: replace from the actions menu replaces every match** (p1) [bug] (added 2026-12-10) (done 2026-12-10 18:06): apply reads
      FZF_SELECT_COUNT, which under ctrl-\ is the menu's own fzf's (0: "nothing selected"), so marking one match of
      three rewrites all three (reproduced; the question's count is the only sign, undo works).
      modules/files/actions.sh:86. github's `web` reads the menu's FZF_QUERY the same way (actions.sh:327, read
      only). Fix: the menu keeps the parent's FZF_SELECT_COUNT and FZF_QUERY and exports them to the action.
- [x] **Actions lose a row's leading and trailing blanks** (p1) [bug] (added 2026-12-10) (done 2026-12-10 18:06): fzf trims `{+1}`, so with
      `notes` and `notes ` marked, alt-x trashes `notes` alone (reproduced), and capture's paste, edit and copy drop
      the indentation of lines. lib/actions.sh:36, lib/opts.sh:544, 584. Fix: `{+s1}` as the default, and in the
      modules that name their own arguments.
- [x] **github: a mark-read that fails freezes fzx** (p1) [bug] (added 2026-12-10) (done 2026-12-10 18:06): alt-u is a silent action, and on
      a gh failure github::_report waits for a key on /dev/tty while fzf waits for it: no key answers and nothing
      says why (reproduced with a stub gh). modules/github/actions.sh:343. Fix: `notify,reload`, returning the
      status without the report; check the other silent actions for it.
- [x] **go: a suspended nvim takes the file, or hangs** (p1) [bug] (added 2026-12-10) (done 2026-12-10 18:06): an nvim stopped with ctrl-z
      still accepts on its socket and is ranked first, so enter closes fzx with the file opened in an editor not on
      screen; the next `nvim --server` call waits for good (the send and the hang reproduced, fzx's own path read).
      lib/go.sh:176. Fix: skip an nvim whose terminal process is stopped (state T), and a timeout on every `nvim
      --server` call.
- [x] **Private rows reach the log with FZX_LOG_ARGS=0** (p1) [bug] (added 2026-12-10) (done 2026-12-10 18:06): ctrl-\ in kdeconnect logs
      the selected messages (`session created module=actions args=...` and the `cb nav goto` line; reproduced),
      since the actions session has not that module's setting; a one-row copy logs its text (read only).
      lib/nav.sh:629, 638, lib/session.sh:17, 32, lib/callback.sh:454. Fix: the setting read before those lines and
      kept by child sessions.
- [x] **todos: a save of a big TODO.md costs seconds** (p1) [perf] (added 2026-12-10) (done 2026-12-10 18:06): with the updated sort, or
      done items shown, every save blames the whole file again: 482 of 874 reloads took over 1s, 238 over 2s; a list
      of 485 items takes 4s, most of it the blame's textconv, which runs a sed per old version (284 commits), and
      fzf takes no typing meanwhile. modules/todos/source.sh:208, 304. Fix: keep the committed file's blame by
      commit and take only uncommitted lines from a diff; no blame when the sort is not updated and every done item
      has its tag.
- [x] **ssh: a fetch overwrites local files without asking** (p2) [bug] (added 2026-12-10) (done 2026-12-10 18:06): every picked file goes
      into one directory (the current one by default): `a/config` and `b/config` become one file, and a local
      `config` is lost (reproduced with a stub rsync). modules/ssh/actions.sh:57. Fix: ask before replacing, and
      refuse or rename names that collide.
- [x] **ssh: ctrl-d at the directory question starts the copy** (p2) [bug] (added 2026-12-10) (done 2026-12-10 18:06): fzx::ask fails alike
      for a blank line (the default) and for end of input, and fetch and send read both as the default (reproduced
      for fetch). lib/ask.sh:17, modules/ssh/actions.sh:50, 75, 86. Fix: another status for end of input.
- [x] **history: a command deleted from histdb stays listed** (p2) [bug] (added 2026-12-10) (done 2026-12-10 18:06): the cached rows are
      made again only when the newest id goes down, so a typed secret forgotten with `histdb --forget` is still
      listed, and kept on disk, after the next command (reproduced). modules/history/source.sh:119. Fix: the count
      of rows kept beside the last id, the cache made again when they do not add up.
- [x] **A resumed session runs in the wrong directory** (p2) [bug] (added 2026-12-10) (done 2026-12-10 18:06): meta/cwd is stored but
      run_resume never goes there: a list read from another directory is also cached under the first one's key, so a
      new session there shows the wrong files (reproduced with callbacks; --resume itself read only).
      lib/run.sh:115. Fix: cd to meta/cwd, and say when it is gone.
- [x] **gc removes a lock that is held** (p2) [bug] (added 2026-12-10) (done 2026-12-10 18:06): it deletes cache files not written for 6
      days at every launch, and taking a lock does not touch its file, so a scan's lock can go while it is held
      (reproduced) and a second scan start beside it. lib/gc.sh:50, lib/core.sh:127. Fix: leave `*.lock` out.
- [x] **A source's output cut short is cached as whole** (p2) [bug] (added 2026-12-10) (done 2026-12-10 18:06): only the source's own status
      is checked: when tee or a later filter fails (the runtime tmpfs is full), the short list is kept, in the
      persistent cache too (read only). lib/callback.sh:348. Fix: every status of the pipe 0 before the mv.
- [x] **A noisy source floods the log and erases it** (p2) [bug] (added 2026-12-10) (done 2026-12-10 18:06): sources' stderr goes to fzx.log
      without a limit or a time: the wait loop wrote 53M, and the rotation then kept nothing else.
      lib/callback.sh:152, 335, 348. Fix: at most 64K per callback, then how many lines were dropped.
- [x] **github: a preview can show another issue** (p2) [bug] (added 2026-12-10) (done 2026-12-10 18:06): rows point by index into a list
      file that any other fzx rewrites: after a refetch #1 previews as #3, and after a close or comment elsewhere as
      a jq error (reproduced); alt-u may then find nothing and say nothing (read only).
      modules/github/{issues,runs,notifications,preview}.sh. Fix: look the item up by its URL, and age the files
      rather than delete them.
- [x] **git: unstage and stash take half of a renamed file** (p2) [bug] (added 2026-12-10) (done 2026-12-10 18:06): only the new path goes
      to git: after `git mv old new`, alt-z leaves `D old` staged and neither file in the tree, alt-u leaves `D old`
      and `?? new` (reproduced). modules/git/actions.sh. Fix: the original path in status rows, as commit mode has,
      and both passed.
- [x] **files: renaming a directory and one in it half applies** (p2) [bug] (added 2026-12-10) (done 2026-12-10 18:06): deepest first,
      `foo/sub` to `bar/sub` makes `bar`, then `foo` to `bar` is refused, which is what `:%s/foo/bar/` in dirs mode
      asks for (reproduced). modules/files/actions.sh, files::rename_pairs. Fix: the parent first and the child's
      path made anew, else refuse before anything moves.
- [x] **files: replace spoils UTF-16 files** (p2) [bug] (added 2026-12-10) (done 2026-12-10 18:06): ripgrep's lines are UTF-8 and go between
      the original's UTF-16 ones; a UTF-8 BOM is lost when line 1 matches (reproduced; undo restores).
      modules/files/actions.sh, files::_replace_file. Fix: refuse a UTF-16 BOM, keep a UTF-8 one.
- [x] **capture: ctrl-r does not read the pane again** (p2) [bug] (added 2026-12-10) (done 2026-12-10 18:06): the origin's snapshot is taken
      once a session, so a popup or split over a running build keeps showing the pane as it was at the start
      (reproduced). modules/capture/source.sh, capture::snapshot. Fix: taken again on a reload, except when fzf runs
      in that very pane.
- [x] **music: remove and play act on a stale position** (p2) [bug] (added 2026-12-10) (done 2026-12-10 18:06): the queue's rows hold
      positions, so when the queue moves (consume, a temporary playlist, another client) alt-x removes another song,
      unasked (read; a stub shows only the position is sent). modules/music/actions.sh:55, 81. Fix: MPD's song ids,
      or the file checked first.
- [x] **cron: an entry ending in a blank cannot be run or disabled** (p2) [bug] (added 2026-12-10) (done 2026-12-10 18:06): its command
      comes back trimmed and no longer matches the file, so both refuse ("reload the list") every time (reproduced).
      modules/cron/actions.sh, cron::_unchanged. Fix: with the actions' blanks above, or trim when reading.
- [x] **git: the preview of an untracked file is a raw cat** (p2) [perf] (added 2026-12-10) (done 2026-12-10 18:06): 300M of binary went to
      the preview whole, escape sequences included, and text has no highlighting; a nested repository previews as
      "deleted" (reproduced). modules/git/preview.sh, git::preview_status. Fix: fzx::preview_body, as clean mode
      does, and a listing for a directory.
- [x] **Callbacks: half the time is comp_current** (p2) [perf] (added 2026-12-10) (done 2026-12-10 18:06): 7 to 14ms of the 8 to 16ms every
      preview and transform spends reading the mode (measured under load; github's table is the slowest).
      lib/components.sh. Fix: read the mode list once, without subshells, or keep the result per mode in the
      session.
- [x] **Keys tmux takes first in a split** (p2) [bug] (added 2026-12-10) (done 2026-12-10 18:06): alt-J and alt-K (loop and target, "free in
      every module") resize panes in tmux's root table, so they do nothing in the todos split beside Claude; alt-C
      (files: copy), alt-O, alt-t, alt-D and alt-E are taken too outside popups (from the configs, not pressed).
      Fix: move the two core keys, and list such keys (`fzx keys --conflicts`).
- [x] **todos: add an item** (p2) [feature] (added 2026-12-10) (done 2026-12-10 18:06): the module used most has no way to add one: a key
      that asks title, priority and category and writes `- [ ] **Title** (pN) [cat] (added DATE)` in the focused
      item's section.
- [x] **docker: the ctrl-c test checks nothing in the suite** (p2) [test] (added 2026-12-10) (done 2026-12-10 18:06): it takes 48s, the
      slowest of all: the suite's jobs ignore SIGINT, so the stubs just end by themselves (alone: 1.2s).
      test/docker.bats:223. Fix: SIGINT's default restored for the job, and a failure past 10s.
- [x] **Watcher tests race under load** (p2) [test] (added 2026-12-10) (done 2026-12-10 18:06): test/transcript.bats:147 (failed at load 39
      on 2026-12-10, passed alone) and test/todos.bats:416, 424 sleep, then write once: a watcher not yet ready
      never sees it (cause read, not reproduced). Fix: the watcher says when it is ready, or write until the first
      reload.
- [x] **CI: downloads are tried once** (p2) [chore] (added 2026-12-10) (done 2026-12-10 18:06): a 504 failed the 0.157.0 run before any
      test. .github/workflows/ci.yml:37. Fix: `curl --retry 5 --retry-all-errors`, a retry around the clone, the
      pinned tools cached by version.
- [x] **Actions run in modes they are not for** (p3) [bug] (added 2026-12-10) (done 2026-12-10 18:22): the f1 help hides them but the key
      still fires: in i3's workspaces mode the window actions ran and showed a tick (reproduced with a stub).
      lib/callback.sh:377. Fix: refused there, with a note, when the description has no part for the mode.
- [x] **A menu summary that times out leaves its command running** (p3) [bug] (added 2026-12-10) (done 2026-12-10 18:22): `sleep 41` lived
      on after its 1s limit (reproduced); real ones are gh, docker and curl. lib/menu.sh:404. Fix: a process group
      of its own, killed whole.
- [x] **firewall: an expired sudo is reported as a changed rule** (p3) [bug] (added 2026-12-10) (done 2026-12-10 18:22): the rules are read
      again with `sudo -n`, whose failure counts as "no longer there", so delete and insert refuse (reproduced with
      a stub). modules/firewall/actions.sh. Fix: `sudo -v` first, and wait on a failure.
- [x] **git: unstage with no commits, ignore's globs, a branch named as a tag** (p3) [bug] (added 2026-12-10) (done 2026-12-10 18:22): alt-u
      fails before the first commit; alt-i on `[ab].log` writes a glob that ignores `a.log` and not that file; a
      branch with a tag's name is listed as `heads/NAME` and cannot be switched to (all reproduced).
      modules/git/{actions,source}.sh.
- [x] **ssh: a host on another port is dialled on 22** (p3) [bug] (added 2026-12-10) (done 2026-12-10 18:22): `[host]:2222` in known_hosts,
      and `ssh -p` in the history, lose the port (reproduced for known_hosts). modules/ssh/source.sh:29, 62. Fix:
      keep it with the target, for connect, copy and the preview.
- [x] **network: an IPv6 service opens a broken URL** (p3) [bug] (added 2026-12-10) (done 2026-12-10 18:22): `http://fe80::1:80`
      (reproduced). modules/network/actions.sh:67. Fix: brackets around it.
- [x] **todos: a backslash in a left-behind item's title** (p3) [bug] (added 2026-12-10) (done 2026-12-10 18:22): claims go through `awk
      -v`, which reads escapes, so the item is not shown as left behind (reproduced). modules/todos/source.sh:215,
      preview.sh:30. Fix: through ENVIRON.
- [x] **repos and workspaces: items being worked on are not counted** (p3) [bug] (added 2026-12-10) (done 2026-12-10 18:22): both count `- [
      ]` and leave out `- [~]`, which is open too (read only). modules/repos/{source,preview}.sh,
      workspaces/preview.sh:50.
- [x] **$EDITOR with arguments** (p3) [bug] (added 2026-12-10) (done 2026-12-10 18:22): `EDITOR="code -w"` is run as one word in recent
      (reproduced), tasks, shell, files, git and github; ssh and todos split it. Fix: fzx::go_editor everywhere.
- [x] **youtube: two videos with one title** (p3) [bug] (added 2026-12-10) (done 2026-12-10 18:22): the second is taken as downloaded
      already, the file being named by title alone (read only). modules/youtube/actions.sh:66, 129. Fix: `[%(id)s]`
      in the name.
- [x] **preview: broken JSON is drawn twice** (p3) [bug] (added 2026-12-10) (done 2026-12-10 18:22): what jq printed before the error, then
      the whole file (reproduced). lib/preview.sh:284. Fix: jq's output kept until it succeeds.
- [x] **stats: medians and slow sources** (p3) [feature] (added 2026-12-10) (done 2026-12-10 18:22): `fzx stats` averages are swamped by
      lists left open for days (a mean run of 7h30m, a 17-minute source): show the median and the 95th percentile,
      and how many loads were slow.
- [x] **tests: a flaky mode** (p3) [feature] (added 2026-12-10) (done 2026-12-10 18:22): tests that passed in some of the last N runs and
      failed in others, with the counts and the load, from test-progress's events; failures shows only the latest
      run.
- [x] **dirs: the last list at once** (p3) [perf] (added 2026-12-10) (done 2026-12-10 18:22): 1.7 to 7.7s for 37,000 directories on every
      open, though fd takes 0.3s. Fix: show the last list and refresh behind it, as repos and claude do.
- [x] **music: show the tags before musicman answers** (p3) [perf] (added 2026-12-10) (done 2026-12-10 18:22): a song not cached yet
      previews as nothing until `musicman view` returns, and moving on drops the answer (read only).
      modules/music/preview.sh:113. Fix: MPD's tags first, the rest from a process of its own.
- [x] **Launch: fewer forks** (p3) [perf] (added 2026-12-10) (done 2026-12-10 18:22): `fzx -m ps --dry-run` forks 96 times, much of it
      `$(fzx::cb ...)`, one per bind. lib/opts.sh. Fix: fzx::cb into a variable.
- [x] **Destructive actions without a test** (p3) [test] (added 2026-12-10) (done 2026-12-10 18:22): i3's rename, pass's rename and docker's
      restart are in no test (found by name): one each, against stubs.
- [x] **design.md: the shell section is behind** (p3) [docs] (added 2026-12-10) (done 2026-12-10 18:22): it says fzf's ctrl-r is left alone,
      though shell/fzx.zsh binds it to history, and its key table lacks ctrl-r, alt-r and alt-s.
- [x] **File upstream: bash 5.3 spins in wait** (p3) [chore] (added 2026-12-10) (done 2026-12-10 18:22): not filed, bash's patch 5.3.10 (jobs.c) describes it. `setsid sleep 5 & f() { sleep 0.1 &
      wait; }; x="$(f)"` prints "pid N is not a child of this shell" until the sleep ends, a core busy (5.3.9). fzx
      names its pids now (0.158.1). Check bash's newer patches first, then bug-bash.

### 9. Deep scan (2026-12-11) (completed 2026-12-29)

- [x] **pass: the first entry is taken for the header** (p1) [bug] (added 2026-12-11) (done 2026-12-11 23:41): modules/pass/components.tsv's
      two sort rows turn the header row on (lib/components.sh:218, `--header-lines=1` in the dry run), but pass::source
      (source.sh:85) prints none: the first entry becomes fzf's header and cannot be picked. A one-entry store lists
      nothing (`fzx rows pass` exits 1), so ~/.shell's fzf-tab `pass *` source gets nothing. Verified. Fix:
      `fzx::header_print` for NAME/AGE before the entries, as the other 24 sorted modules do; a test.
- [x] **packages: packages::header is defined twice, and standalone runs lose the first package** (p2) [bug] (added 2026-12-11) (done 2026-12-11 23:41):
      module.sh:45 `packages::header <var>` (key hints) and source.sh:357 `packages::header <mode>` (the header row):
      the last sourced wins. Sessions source only source.sh; `fzx rows`, preview-item, bench and module.sh source both,
      so every mode loses its first item (apt 0ad-data, ...) and the column titles; snap-available and
      flatpak-available print "printf: not a valid identifier". fzf-tab's three packages sources are affected.
      Verified mode by mode. Fix: rename module.sh's to `packages::key_hints`; a test failing when a module's scripts
      define one `<module>::fn` twice (only this one today).
- [x] **A view that says it has a header row is not checked for one** (p2) [test] (added 2026-12-11) (done 2026-12-11 23:41): the header row is
      opt-out (any sort rows give `--header-lines=1` unless FZX_SORTED_COLUMNS=0, lib/components.sh:215-219) and
      nothing checks that the source prints it; pass and packages slipped through. Fix: a test that, for every
      module:mode listable standalone, under FZX_SORT_HEADER=1 the first source line has empty or "-" ids;
      optionally `_cb_source` logs a warning.
- [x] **A failing source shows "[Command failed: .../bin/fzx _cb load]" and never why** (p2) [bug] (added 2026-12-11) (done 2026-12-12 00:10):
      `_cb_source` (lib/callback.sh:425, :446) logs it and `_cb_stderr` sends the message to the log: fzf shows an
      empty list and bin/fzx's path. Verified live with a scratch module. Reported module by module too: torrents
      (Transmission down), transcript, keybindings, audio (no pactl), i3, pass (no store), glyphs (no unicode-data),
      browser (no sqlite3), workspaces; claude without claude-projects and logs:docker (`2> /dev/null`) even exit 0,
      bluetooth fails in jq without jq. Fix: `_cb_stderr` keeps the first line in `state/source_error`, cleared on
      success; `load:+transform(fzx _cb loaded)` answers `change-footer` with "✗ <line>" (fzx::footer_note); claude
      and logs exit non-zero when their tool fails.
- [x] **A foreground action's error vanishes at once; one pause helper** (p2) [bug] (added 2026-12-11) (done 2026-12-12 00:10): lib/callback.sh:28
      runs a foreground action on the terminal and fzf redraws as soon as it returns, so a failed `systemctl start`, a
      workspaces reset, docker start/stop/kill/remove or music's rate/tags/save (an invalid rating, music/edit.sh:62)
      flash past unread. About 23 modules carry their own pause in three or four wordings (docker::wait,
      network::wait, firewall::wait, files::wait, git::_report, github::_report and ::_pause, packages::_report,
      aws::_report, music::shown, bluetooth::wait, repos::wait, claude::wait (never called), tasks "(exit N; press a
      key)", youtube, ssh, ...). Fix: the action callback, with a tty and rc != 0, prints one dim "failed (exit N),
      press a key" and reads a key (or `fzx::pause [rc]` in lib, no wait off a tty); drop the copies.
- [x] **rows: message, error and non-word rows reach completion** (p2) [bug] (added 2026-12-11) (done 2026-12-12 00:21): lib/rows.sh:149-158 takes
      every row's accept field: tasks' "-" message rows (source.sh:293-295), github's error rows (`GH_TOKEN=bogus fzx
      rows github:issues` offers "HTTP 401: Bad credentials"; github::list also logs a jq "Cannot index string").
      todos (the printable line), cron (the command), sandbox, fzftab and capture answer `fzx rows` with words no
      shell inserts; tmux's reference modes (keys, commands, options) give whole command lines; network:interfaces
      gives the first address (set `FZX_WORD_NTHS[interfaces]=1`); menu gives "audio#1" (`FZX_WORD_NTH=4`). Fix:
      rows skips ids "" and "-" and rows of kind error; an `FZX_WORD_NTH=none` opt-out rows refuses, as for --disabled
      modes; the word fixes above. Candidates the other way: shell's aliases, functions, params have fast real-word
      rows no fzf-tab line uses yet.
- [x] **fzx rows has no cache and no time limit: dirs never finishes** (p2) [perf] (added 2026-12-11) (done 2026-12-12 00:21): dirs:all needs a
      session for its kept list (source.sh:172), so `fzx rows dirs` walks ~ (230k directories, killed at 30-60s);
      tests 10s, aws 4.6s, browser 3.8s, systemd 2-4s (list-unit-files), kdeconnect 2.6s. lib/rows.sh:79 runs every
      source cold. Fix: rows serves the module's persistent cache entry (FZX_PERSIST cache:<ttl>, keyed as
      `_session_new` does) and dirs reads `dirs::all_file` when fresh; `FZX_ROWS_TIMEOUT` (fzx::kill_tree on expiry).
      (~/.shell 0.225.1 caps fzf-tab's calls at 2s meanwhile.)
- [x] **A stdin spool is left behind when fzx stops before its session** (p3) [bug] (added 2026-12-11) (done 2026-12-12 06:09): fzx::stdin_spool
      (bin/fzx:351) spools before module_find, `--to` and `--submit` checks; their fzx::die leaves stdin.* (the EXIT
      trap is set only in run_new, lib/run.sh:23). Verified: `seq 5 | fzx -m nosuchmodule`. Fix: the trap right after
      spooling; gc removes stdin.* whose writer pid is gone.
- [x] **recent and dirs: previews broken when run standalone (fzx preview-item, module.sh)** (p3) [bug] (added 2026-12-11) (done 2026-12-12 06:10):
      recent/preview.sh:5 sources files/preview.sh, which loads lib/core.sh only in its own guard: "fzx::require:
      command not found" (`fzx preview-item recent ...`, `bash modules/dirs/preview.sh ~/.config`). 11 preview.sh files
      never load core when run directly (actions, colors, dirs, glyphs, logs, recent, stdin, systemd, tmux, todos,
      youtube); actions.sh guards too (actions, menu). Fix: `declare -F fzx::require >/dev/null || source
      .../lib/core.sh` in the guards; a rows.bats case running every module's preview through `fzx preview-item`.
- [x] **fzx: a module icon color in single quotes breaks the escape (tmux)** (p3) [bug] (added 2026-12-11) (done 2026-12-12 06:11):
      modules/fzx/source.sh:40-41 strips only double quotes; tmux/config.sh:13 `FZX_COLORS[tmux_icon]='38;5;34'` gives
      `\e['38;5;34'm` (`fzx rows fzx`); shell's shell_param_icon too. Fix: strip either quote, or `fzx::module_icon`
      sourcing the config layers; make tmux's quoting consistent.
- [x] **Snapshot keys: a comma-list escape, print, actions or menu key is not split** (p3) [bug] (added 2026-12-11) (done 2026-12-12 06:19):
      lib/snapshot.sh:41 uses FZX_KEYS[escape|print|actions|menu] whole; `FZX_KEYS[escape]="esc,ctrl-g"` matches
      neither key. From the code. Fix: fzx::split_keys.
- [x] **Launch: split_keys walks every key a character at a time, and bind's duplicate check is quadratic** (p3) [perf] (added 2026-12-11) (done 2026-12-12 06:23):
      xtrace of `fzx -m git --dry-run`: fzx::split_keys (lib/core.sh:54) 5238 of 19669 trace lines (~190 calls);
      fzx::bind (lib/opts.sh:276) scans FZX_HELP per key; _action_preview_args rescans FZX_OPTS per action;
      header_print forks per cell and a `printf | wc -m` per sorted cell (lib/header.sh:81, :18). 1000 split_keys: 75ms,
      19ms with a comma-free fast path. Fix: the fast path; an associative array for bound keys; --preview found once;
      arithmetic for the flags (~10% of a launch). Done: the fast paths, one glob match over FZX_HELP (its loop only on a hit), no forks per header cell;
      `fzx -m git --dry-run` 516ms to 499ms, trace 19669 to 14500 lines. _action_preview_args runs once (the view
      action, ~2ms): left as it is.
- [x] **menu: timed-out summaries leave `FILE.PID` temp files** (p3) [bug] (added 2026-12-11) (done 2026-12-12 04:42): lib/menu.sh:392
      (`fzx::_summary_run`) leaks `$file.$BASHPID` when the refresh is killed: 238 in ~/.cache/fzx/summary/global (aws
      32, tests 30, capture 17, logs 16, packages 15, colors 15). Fix: gc removes `summary/*/*.[0-9]*` older than a
      day, or a trap in the refresh.
- [x] **bench and stats tests fail under heavy load** (p3) [test] (added 2026-12-11) (done 2026-12-11 23:17): test/bench.bats "rows and previews
      timed per target" and test/stats.bats "previews are not recorded" failed in the full suite at load ~26 (the
      deep scan's seven readers) and pass alone. Fix: the timeouts these assume, or FZX_*_TIMEOUT raised in the tests
      (as menu.bats did in 0.177.1).
- [x] **tests: the flaky mode takes 11s per load and the watcher reloads every 2s** (p2) [perf] (added 2026-12-11) (done 2026-12-12 00:40):
      modules/tests/source.sh:46 (tests::flaky), :72 (watch_start in every mode), :196. flaky 11.3s, `fzx rows
      tests:flaky` 21.7s, runs/timeline 3.5-6s; `test-progress list --tsv -n 400` alone 3.3s. While a run goes, the
      watcher posts reload-sync every 2s, shorter than one source run, so reloads pile up. Fix: the next sleep after
      the reload finishes (or interval >= last source time); cache flaky/failures per finished run directory; no
      watcher in flaky and failures.
- [x] **git: with --dotfiles, ctrl-o and alt-H open a screen that fails** (p2) [bug] (added 2026-12-11) (done 2026-12-12 00:40):
      modules/git/actions.sh:470-472, :528 pass "$GIT_TOP" (~ for dotbare) instead of --dotfiles; the child prints
      "git: not inside a git work tree". templates (:481) already does it right. Fix: --dotfiles when GIT_DOTFILES is
      set; a test in the "dotfiles:" group.
- [x] **files: grep reads the user's ripgreprc** (p2) [bug] (added 2026-12-11) (done 2026-12-12 00:40): modules/files/source.sh:95 (files::grep)
      lacks `--no-config` (the replace functions have it): `--column`, `--max-columns`, `--heading`, `-o` in a config
      break the rows. Reproduced with RIPGREP_CONFIG_PATH. Fix: `--no-config`.
- [x] **stdin: tabs in piped lines come out as four spaces** (p2) [bug] (added 2026-12-11) (done 2026-12-12 00:40): lib/stdin.sh:105 and every
      module's stdin_rows replace tabs; enter/--print accept the display field (`--accept-nth=-1`), so
      `cut -f1,3 x.tsv | fzx` prints lines without their tabs. Fix: keep the raw line in an accepted, undisplayed
      field (or \x1f between id and line).
- [x] **git: a staged rename's status preview shows the whole file as new** (p3) [bug] (added 2026-12-11) (done 2026-12-12 06:14):
      modules/git/preview.sh:47 `diff --cached -- NEW` without -M or the original path ({3} holds it). Fix:
      `diff -M --cached -- ORIG NEW` as the commit and diff modes do.
- [x] **github: the mine and starred header does not follow the sort** (p3) [bug] (added 2026-12-11) (done 2026-12-12 06:03): module.sh:25, :32 say
      "last pushed first" / "last starred first" under FZX_SORT=stars. Fix: the phrase from FZX_SORT.
- [x] **fzx: history rows cut a multibyte item mid-character and pad by bytes** (p3) [bug] (added 2026-12-11) (done 2026-12-12 06:25):
      modules/fzx/source.sh:82 `%.60s`, :79 `%-28s` count bytes; a CJK cursor line ends in broken UTF-8. A subshell
      and sed per entry (:46-51, :75): 200 entries ~1.9s CPU per load. Fix: strip SGR in one awk; cut and pad by
      characters (`${item:0:60}`).
- [x] **tests: the counts column is not padded, so duration and age drift** (p3) [bug] (added 2026-12-11) (done 2026-12-12 05:16):
      source.sh:122-127, :166. Fix: pad to the widest plain counts string; right-align dur().
- [x] **github: the hub's counts column is off by one** (p3) [bug] (added 2026-12-11) (done 2026-12-12 05:16): runs.sh:172-175 hand-padded labels
      (13 vs 14 columns). Fix: pad every label to 14 in jq.
- [x] **github: notification rows cannot be commented on, closed or checked out** (p3) [feature] (added 2026-12-11) (done 2026-12-12 09:15):
      components.tsv:36-39 scope checkout, comment, close, reopen to "issues, prs"; lib/callback.sh:483-490 refuses
      them in notifications, though design.md says notification rows take their subject's actions. Fix: add
      `notifications` to those scopes.
- [x] **github: alt-k on an issue creates a branch on GitHub without asking** (p3) [bug] (added 2026-12-11) (done 2026-12-12 06:03):
      actions.sh:242 `gh issue develop N --checkout` writes to the remote, unconfirmed. Fix: confirm for issue rows,
      naming the remote branch.
- [x] **git: the menu has no entries for the diff and blame modes** (p3) [feature] (added 2026-12-11) (done 2026-12-12 06:14): manifest.sh:4-16,
      git::summary. Fix: entries with summaries (`git diff --name-only | wc -l`, the ls-files count).
- [x] **github: recent-search and error previews call the API on every focus** (p3) [perf] (added 2026-12-11) (done 2026-12-12 06:19):
      preview.sh:397, :399 github::limits `gh api rate_limit` (~0.6s) per focus. Fix: cache 10-30s in the cache dir.
- [x] **git: piped `git status` forks per line** (p3) [perf] (added 2026-12-11) (done 2026-12-12 07:59): source.sh:527 realpath and :521 dirname
      per path (~2000 forks for 1000 lines). Fix: one awk pass, or normalise in bash.
- [x] **git: the clean preview walks a whole directory twice on every focus** (p3) [perf] (added 2026-12-11) (done 2026-12-12 08:01):
      preview.sh:136-137 `find | wc -l` then find, sort, head; node_modules rows walk 100k files per move. Fix: one
      `find -type f | head -n 10001` for both (count shown as 10000+).
- [x] **colors: colors:fzx and the first colors:theme load take seconds** (p2) [perf] (added 2026-12-11) (done 2026-12-12 04:34): source.sh:63
      (`colors::fzx_table`) loads every module's config.sh in a subshell (~52 x 60ms) and the global layer twice:
      9.5s (fzx), 11.9s (theme) under load; FZX_PERSIST=none pays it every open; manifest.sh:31's summary runs past
      FZX_SUMMARY_TIMEOUT. Fix: cache the table in the cache dir keyed by the config files' mtimes; serve fzx mode,
      theme_fzx_table and the summary from it.
- [x] **packages: cache temp files from plain mktemp are left behind** (p3) [bug] (added 2026-12-11) (done 2026-12-12 05:08): source.sh:94
      (`packages::_cached`) and remote.sh:243 (`packages::_info_write`) leave `$file.XXXXXX` when fzf kills the reload;
      17 found in ~/.cache/fzx/packages, gc does not look there. Fix: fzx::mktemp, or cleanup on RETURN/INT/TERM.
- [x] **music: library modes read the whole library on every load** (p3) [perf] (added 2026-12-11) (done 2026-12-12 09:23): config.sh:47
      FZX_PERSIST=none for every mode: songs (8350 rows) ~1s, artists, albums ~0.5-0.7s; play, add, insert and enter
      reload. Fix: cache library modes keyed by `mpc stats`'s "DB Updated" and the byartist toggle.
- [x] **music: remove reports nothing when it fails** (p3) [bug] (added 2026-12-11) (done 2026-12-12 05:10): components.tsv:42 `silent,reload`;
      play, add, insert, back are notify. Fix: `notify,reload`.
- [x] **music: without musicman, add and insert are listed in the queue, where they always fail** (p3) [bug] (added 2026-12-11) (done 2026-12-12 05:12):
      components.tsv:37-39 unscoped. Fix: scope as the musicman rows are.
- [x] **music: previews repeat mpc and musicman lookups** (p3) [perf] (added 2026-12-11) (done 2026-12-12 08:22): preview.sh:214-216 runs
      album_songs three times; the song preview resolves music_dir and md5sum twice (song ~550ms, album ~650ms). A
      missing cover is remembered forever (`$img.none`, :22). Fix: compute once; a TTL or mtime check for .none.
- [x] **colors: sgr and escape copy nothing in presets but report success** (p3) [bug] (added 2026-12-11) (done 2026-12-12 05:59):
      components.tsv:16-17 unscoped; presets rows have empty fields 3 and 4. Fix: scope them; fail "nothing to copy".
- [x] **colors: hard-coded key hints in the theme and presets previews** (p3) [refactor] (added 2026-12-11) (done 2026-12-12 05:59): preview.sh:48,
      :143 go stale under remapped keys. Fix: from `fzx::comp_rows action`, or drop them (f1 lists them).
- [x] **aws, fonts: console, login and folder fail silently** (p3) [bug] (added 2026-12-11) (done 2026-12-12 06:00): aws components.tsv:22, :29,
      fonts :7 are `silent`. Fix: `notify`.
- [x] **aws: a console-output failure returns 0** (p3) [bug] (added 2026-12-11) (done 2026-12-12 05:10): actions.sh:110-113 sets rc inside a
      pipeline subshell. Fix: `${PIPESTATUS[0]}`.
- [x] **aws: ec2 and rds rows within a state keep the API's order** (p3) [feature] (added 2026-12-11) (done 2026-12-12 06:01): source.sh:144,
      services.sh:153 sort on the rank alone. Fix: key `rank "\t" tolower(label)`.
- [x] **recent: remove is offered in nvim mode and fails silently** (p3) [bug] (added 2026-12-11) (done 2026-12-12 05:12): components.tsv:27
      unscoped, silent. Fix: scope it to fasd, zlua, dirs, fasd-dirs, visited; `notify,reload`.
- [x] **packages: the preview of an installed snap asks the store on every focus** (p3) [perf] (added 2026-12-11) (done 2026-12-12 06:19):
      preview.sh:152 `snap info` (0.9s). Fix: keep it a minute in the session, as aws::_cached does.
- [x] **fonts: docs: the module comment names the wrong key** (p3) [docs] (added 2026-12-11) (done 2026-12-12 05:10): module.sh:3 says alt-y;
      copy-files is alt-Y.
- [x] **fzftab: cd <TAB> waited over a minute for `fzx rows dirs`** (p1) [bug] (added 2026-12-11) (done 2026-12-11 23:00):
      ~/.shell 0.225.0's fzf-tab-sources.tsv mapped `cd *` / `*director*` to dirs, whose standalone all mode walks ~
      with fd (killed at 60s). Done: ~/.shell 0.225.1 drops the line and runs every fzx rows / preview-item under
      FZF_TAB_ROWS_TIMEOUT (2s); fzx 0.182.1's sources preview takes the same cap. Still open: dirs' standalone cost
      (see "dirs: `fzx rows dirs` walks all of ~ every time").
- [x] **kdeconnect: every device list waits 2s in `kdeconnect-cli -l`** (p2) [perf] (added 2026-12-11) (done 2026-12-12 04:30): source.sh:218
      `kdeconnect-cli -l --id-name-only` forces a network refresh and sleeps 2s (2.01s every time; `-a` 0.02s): each
      load, `fzx rows kdeconnect` 2.6s, preview-item 2.4s per focus in fzf-tab (now at fzf-tab-rows' 2s cap). `busctl
      --user call org.kde.kdeconnect /modules/kdeconnect org.kde.kdeconnect.daemon deviceNames bb false false` gives
      the pairs in 0.00s. Fix: list through that call; leave the refresh to alt-c.
- [x] **kdeconnect: typed SMS, shared text and keystrokes go on a command line** (p2) [bug] (added 2026-12-11) (done 2026-12-12 01:06):
      actions.sh:106 `--send-sms=$message`, :219 `--share-text=$line`, :221 `--send-keys=$line` put the text on argv,
      readable in /proc (no hidepid), against the file's own header; reply already uses stdin. Fix: D-Bus as
      kdeconnect::reply does (sms sendSms, share shareText, remotekeyboard sendKeyPress).
- [x] **shell: a stale completions cache blocks the list for minutes** (p2) [perf] (added 2026-12-11) (done 2026-12-12 01:19): source.sh:226-230
      runs `zsh-complete list --tsv` (120s for 5088 rows) before any row once the cache is past its TTL; rescan
      (alt-R, foreground,reload) holds the terminal as long. Fix: serve the stale cache, refresh in the background
      with a lock and reload when done; rescan background,reload.
- [x] **capture: pane text reaches rows and preview without fzx::glyphs_plain** (p2) [bug] (added 2026-12-11) (done 2026-12-12 01:06): source.sh
      ~357-366, preview.sh:43-55. Fix: `| fzx::glyphs_plain 2` on the display field only, and on the preview.
- [x] **fzftab: the sources preview reads descriptions from the bare components.tsv** (p3) [bug] (added 2026-12-11) (done 2026-12-12 05:55):
      preview.sh:186-187 reads `$FZX_ROOT/modules/$mod/components.tsv` as text: nothing for executable tables (dirs,
      capture), and modules under ~/.config/fzx/modules are missed. Fix: fzx::module_find and the resolved
      components. (Its `fzx rows` sample is capped at 2s since 0.182.1; a per-target cache would make it instant.)
- [x] **fzftab: a seen name becomes an unescaped glob** (p3) [bug] (added 2026-12-11) (done 2026-12-12 05:55): enter on a seen row stores the name
      as a pattern as it is; "a (b)" or "files [git]" do not match themselves under extended_glob. Verified. Fix:
      escape the glob metacharacters for patterns from seen names.
- [x] **fzftab: alt-x remove flashes the terminal** (p3) [bug] (added 2026-12-11) (done 2026-12-12 05:55): components.tsv:6 flags remove only
      `reload` (an execute); up and down are silent,reload. Fix: `silent,reload`.
- [x] **fzftab: the preview writes the working copy** (p3) [bug] (added 2026-12-11) (done 2026-12-12 05:55): fzftab::work runs 3-6 times per
      focus, creating state/fzftab_work and folding theme_pending in, racing a reload; `_write` and `save` use fixed
      `.tmp` names. Fix: a read-only working-copy read, once per preview; tmp names with $BASHPID.
- [x] **cron: alt-enter runs entries with no question** (p3) [feature] (added 2026-12-11) (done 2026-12-12 05:58): run (components.tsv:11,
      foreground) runs every selected entry, root's through sudo. Fix: `confirm`, or `asks` showing command, user, dir.
- [x] **cron: date forks per run in the preview and per expression in the source** (p3) [perf] (added 2026-12-11) (done 2026-12-12 05:58):
      cron::runs (preview.sh:12-20) ~11 forks (223ms of 0.5s); cron::_next one `date -d` per expression. Fix: one
      `date -f -` each way.
- [x] **shell: builtin and parameter previews redo whole tables per focus** (p3) [perf] (added 2026-12-11) (done 2026-12-12 08:18):
      shell::builtin_doc renders all of zshbuiltins (385ms); a parameter's preview builds the whole table for one row
      (363ms; 660ms for PATH) and forks up to four `zsh -f`. Fix: cache zshbuiltins per MANWIDTH; look one name up.
- [x] **todos: the category stays in titles without a bold lead** (p3) [bug] (added 2026-12-11) (done 2026-12-12 06:48): title() (source.sh
      ~108-112) strips (pN), (added), (done) but not [category]: `(P1) [bug] [bug] working ...`. Fix: drop the tag
      category() found.
- [x] **sandbox: enter applies only the first marked option** (p3) [bug] (added 2026-12-11) (done 2026-12-12 06:27): actions.sh:111-117 uses `$1`
      in a --multi list. Fix: loop, asking per option, or say apply takes one.
- [x] **capture, tmux: paste gives no feedback** (p3) [chore] (added 2026-12-11) (done 2026-12-12 08:19): alt-p (components.tsv:13, silent) pastes
      into a hidden pane. Fix: `silent,notify`.
- [x] **man: the preview takes seconds on long pages** (p1) [perf] (added 2026-12-11) (done 2026-12-11 23:41): modules/man/preview.sh:40-130
      (man::style, 0.171.0) holds every line until END (:72), then walks each line a character at a time (:80), on
      every focus change. Measured: ls(1) 1.3s, bash(1) 7.7s, zshall(1) 25s, ffmpeg-all(1) 38s. Fix: stream (hold back
      only the last line for the footer); a fast path for lines with no \b or \033; stop styling past a few thousand lines.
- [x] **tmux: one buffer with a cut UTF-8 sample empties the buffers list** (p2) [bug] (added 2026-12-11) (done 2026-12-12 01:06):
      modules/tmux/reference.py:818 reads stdin strictly as UTF-8; `#{buffer_sample}` can end mid-character, so a
      UnicodeDecodeError ends the stream. Reproduced live (`fzx rows tmux:buffers`). Fix:
      `sys.stdin.reconfigure(errors="replace")` in stream(), and a test with a truncated sample.
- [x] **tmux: move, swap and link ask for ids the screen never shows** (p2) [bug] (added 2026-12-11) (done 2026-12-12 01:06):
      actions.sh:212-243 want `$N`/`@N`/`%N` and refuse names; rows and preview show only names. Fix: accept tmux
      targets (SESSION, SESSION:W, SESSION:W.P) checked with `tmux display -p -t`, or pick the destination in a
      child list.
- [x] **docker: ctrl-x on a compose project runs `compose down` without asking** (p2) [bug] (added 2026-12-11) (done 2026-12-12 01:06):
      actions.sh:125 (`stop:compose`): down removes containers and networks, unconfirmed, where ctrl-x elsewhere is a
      harmless stop. Fix: stop:compose runs `compose stop`; a separate confirmed `down` action.
- [x] **displays: the preview polls the hardware three times per focus** (p2) [perf] (added 2026-12-11) (done 2026-12-12 01:06):
      source.sh:27,54 `xrandr --query` re-probes every output (EDID); the preview calls outputs once and modes twice
      plus `displayd monitors`. `--query` 50-260ms against `--current` ~0ms; one preview 1.0s. Fix: `--current` for
      source, preview and summaries; `--query` on ctrl-r and after actions.
- [x] **history: with FZX_HISTORY_MULTILINE=0 the list appears only when complete** (p3) [bug] (added 2026-12-11) (done 2026-12-12 08:14):
      source.sh:309 always pipes through `fzx::glyphs_plain -z`, so sed holds the whole output: first byte 0.7s
      (multiline 1) against 3.3s (0). Fix: -z only when FZX_HISTORY_MULTILINE=1.
- [x] **history: session mode on a host with no history is an SQL error** (p3) [bug] (added 2026-12-11) (done 2026-12-12 05:12): source.sh:41,
      history::session prints "" so the query reads `history.session =  group by` ("near group: syntax error",
      reproduced with HOST=nohost). Fix: fall back to -1, or a "-" row.
- [x] **history: the directory summary counts less than the list** (p3) [bug] (added 2026-12-11) (done 2026-12-12 07:22): manifest.sh:19 counts
      `places.dir = '$dir'` only; the mode also takes subdirectories and the resolved path (summary 145, list 198).
      Fix: reuse history::where directory.
- [x] **history: the preview costs about 1s per focus on frequent commands** (p3) [perf] (added 2026-12-11) (done 2026-12-12 08:16): six sqlite3
      processes on a 33MB database; the median query (:74) ~100ms. Fix: one sqlite3 call with several selects, or
      window functions.
- [x] **tasks: wrong or missing empty-state text in all and projects** (p3) [bug] (added 2026-12-11) (done 2026-12-12 07:20): source.sh:294-296's
      else branch tells all mode to pick with ctrl-t (the cause is an empty scan); projects prints nothing. Fix: one
      message per mode ("no repository has tasks: alt-s scans again").
- [x] **tasks: run, args and edit act on the first selected task only** (p3) [bug] (added 2026-12-11) (done 2026-12-12 06:27): actions.sh:137-158
      use `${1:-}` and drop the other marks silently. Fix: run in turn, stopping at a failure, or say only one runs.
- [x] **ssh: "last commands" in the preview matches the host anywhere in the text** (p3) [bug] (added 2026-12-11) (done 2026-12-12 06:59):
      preview.sh:54 `c.argv like '%$q%'`: short aliases match paths, `_` is a wildcard. Fix: word bounds plus the
      `@host` and `host:` forms, or ssh::from_history's parsing.
- [x] **ssh: ctrl-e misses hosts defined in Include files; editor not through fzx::go_editor** (p3) [bug] (added 2026-12-11) (done 2026-12-12 06:59):
      actions.sh:138 searches ~/.ssh/config only; :140 builds the editor itself. Fix: search ssh::_config_files,
      open the defining file through fzx::go_editor.
- [x] **ssh: the menu's applicable and summary run the full histdb query** (p3) [perf] (added 2026-12-11) (done 2026-12-12 06:59): manifest.sh:10
      builds every host to see whether one exists (applicable 0.7s, summary 0.9s, against FZX_APPLICABLE_TIMEOUT=2);
      source.sh:204 a subshell per row. Fix: config and known_hosts first, histdb only when both are empty; printf -v.
- [x] **firewall: each focus runs sudo and ufw (python) up to twice** (p3) [perf] (added 2026-12-11) (done 2026-12-12 07:01): preview.sh:44,72
      (from the code). Fix: the source writes the numbered status to the session cache; the preview reads it.
- [x] **displays: the displayd header goes stale after actions** (p3) [bug] (added 2026-12-11) (done 2026-12-12 07:02): module.sh:26 builds
      `--header` once; no displays::refresh. Fix: a header row from the source (as firewall), or transform-header on reload.
- [x] **network: interfaces complete to an IP; connections sort IPs as text** (p3) [bug] (added 2026-12-11) (done 2026-12-12 07:03): source.sh:126
      word = first address (127.0.0.1 for lo); set `FZX_WORD_NTHS[interfaces]=1`. :91 sorts the remote column as a
      string. Fix: a key padded per octet / IPv6 group. Done: the address-aware key; the interfaces word was already the name (FZX_WORD_NTHS, de7feec).
- [x] **tmux: the reference modes complete to whole command lines** (p3) [bug] (added 2026-12-11) (done 2026-12-12 07:15): FZX_WORD_NTHS covers
      sessions, windows, panes only; `fzx rows tmux:keys` gives "bind-key -T copy-mode Escape ...". Fix: word = key,
      command or option name; or rows refuses these modes.
- [x] **docker: blank list when the daemon is down or nothing exists; long names misalign** (p3) [bug] (added 2026-12-11) (done 2026-12-12 07:16):
      only the header row on failure or emptiness; :37 pads NAME (28) and IMAGE (34) without cutting. Fix: a dim
      message row; cut with an ellipsis as volumes do.
- [x] **repos, claude: "(status took too long)" when git status has more lines than the preview shows** (p2) [bug] (added 2026-12-11) (done 2026-12-12 04:31):
      repos/preview.sh:20, claude/preview.sh:55 `timeout 2 git status -sb | head -n 15 || printf '(status took too
      long)'`: under pipefail git's SIGPIPE fails the pipeline. Verified on 3000 untracked files. Fix: capture, head
      the capture, say "too long" only on rc 124.
- [x] **bluetooth: the menu loses the module after a scan finds a device with ManufacturerData** (p2) [bug] (added 2026-12-11) (done 2026-12-12 01:06):
      the source falls back to bluetooth::text_json when `busctl --json` fails on a{qv}; manifest.sh:11 (applicable)
      and :16 (summary) call busctl --json directly. From the code. Fix: bluetooth::objects in both; check jq in applicable.
- [x] **systemd: list-unit-files makes every load and every fzf-tab Tab slow** (p3) [perf] (added 2026-12-11) (done 2026-12-12 07:19): source.sh:32
      on each load: 1.7-3.5s vs 0.02s for list-units; `fzx rows systemd:system` 3.9s, user 2.3s (fzf-tab uses both).
      Fix: cache keyed by the unit directories' mtimes and the last daemon-reload, or merge files only with the files toggle.
- [x] **claude: the preview's TODO count leaves out items being worked on** (p3) [bug] (added 2026-12-11) (done 2026-12-12 07:17):
      preview.sh:61-66 count `- [ ]` only; repos and workspaces count `- \[[ ~]\]`. Fix: the same regex.
- [x] **claude: the preview reads the session transcripts on every focus change** (p3) [perf] (added 2026-12-11) (done 2026-12-12 08:10):
      preview.sh:79 claude::session_line over the 5 newest transcripts (40MB, 0.29s of a 0.7s preview). Fix: cache per
      path+mtime, or read from the end.
- [x] **workspaces: the preview runs `workspace type` on every focus change** (p3) [perf] (added 2026-12-11) (done 2026-12-12 08:01):
      preview.sh:63 forks it (0.25s); the row passes key, state, type, root. Fix: use the fields; fork only for piped rows.
- [x] **applications: the preview forks about a dozen awks and looks up an icon it may not draw** (p3) [perf] (added 2026-12-11) (done 2026-12-12 08:04):
      _field per key; icon_file runs with ICON_ROWS=0 or no chafa (0.36s without an icon). Fix: one awk pass into an
      array; icon lookup only when drawn.
- [x] **applications: the summary counts files, not the entries listed** (p3) [bug] (added 2026-12-11) (done 2026-12-12 05:16): manifest.sh:15
      ("494 entries", list 226). Fix: count the source (cached), or "N desktop files".
- [x] **glyphs: the neighbour grid is cut off in a right preview under ~125 columns** (p3) [bug] (added 2026-12-11) (done 2026-12-12 08:05):
      54-column grid, preview right at 45% from 100 columns. Fix: breakpoint ~125, or 8 per row under 56.
- [x] **glyphs: --to and --loop do nothing** (p3) [feature] (added 2026-12-11) (done 2026-12-12 07:27): module.sh:30's own enter transform. Fix:
      answer the output callback when FZX_OUTPUT_PANE or FZX_LOOP is set.
- [x] **dirs: bookmark and named names longer than 7 push the path column far right** (p3) [bug] (added 2026-12-11) (done 2026-12-12 07:23):
      source.sh:131/141 `printf "%*s", 7 - length($1)`: a negative width pads to its absolute value. Fix: size to the
      widest name, or clamp at 0.
- [x] **ps: an exported COLUMNS truncates the command column** (p3) [bug] (added 2026-12-11) (done 2026-12-12 05:16): source.sh:133 `ps -o ...,args`
      without -ww (COLUMNS=100 cuts at 97). Fix: `ps -ww` here and in preview.sh.
- [x] **browser: the visits sort shows no visit count** (p3) [feature] (added 2026-12-11) (done 2026-12-12 08:02): rows show the date only. Fix: a
      VISITS column, `column=VISITS` on the sort row.
- [x] **browser: the config describes the wrong Firefox flag** (p3) [docs] (added 2026-12-11) (done 2026-12-12 05:10): config.sh:32 says
      "-P PROFILE", actions.sh passes `--profile DIR`. Fix the comment; `just settings`.
- [x] **glyphs: a build killed by fzf leaves a temp file in the cache** (p3) [bug] (added 2026-12-11) (done 2026-12-12 05:08): source.sh:58,
      actions.sh:24/40 `$file.$BASHPID`. Fix: fzx::mktemp, or remove stale ones before building.
- [x] **transcript: long sessions cost seconds of CPU per reload and per focus change** (p2) [perf] (added 2026-12-11) (done 2026-12-12 04:37):
      source.sh:82, preview.sh:16 and :25 each run claude-log over the whole transcript: on a 90 MB transcript the
      source takes 1.8s CPU, `--show ID` 1.7s, the sessions preview 1.5s (measured). The watcher (source.sh:134-152)
      posts a full reload-sync per burst of writes, so a session being worked in keeps a core busy. Fix: throttle
      the watcher (one reload per max(2s, 2x last source time), with a trailing one); cache previews keyed on
      path+size+id; the sessions preview reads only the transcript's last few MB.
- [x] **keybindings: zsh-syntax-highlighting's wrappers hide the description on 2/3 of the rows** (p2) [bug] (added 2026-12-11) (done 2026-12-12 01:19):
      fast-syntax-highlighting makes builtin widgets user widgets `_zsh_highlight_widget_orig-s000-r738-NAME`;
      source.sh:138 takes the user branch and shows that function instead of zle's description, and the preview
      says "user widget ... in fast-syntax-highlighting.plugin.zsh". 390 of 585 rows. Fix: a user widget whose
      function matches `^_zsh_highlight_widget_` is the widget it wraps (doc[widget]), marked wrapped at most.
- [x] **keybindings: each focus change rebuilds every row (about 1s)** (p2) [perf] (added 2026-12-11) (done 2026-12-12 01:19): preview.sh:24
      reruns keybindings::zsh_rows (0.55s: comment() rereads the fsh plugin file per widget) and :21 runs zle_docs,
      which forks `man -w zshzle` each call (source.sh:47). 0.97s per preview, measured. Fix: cache zsh_rows keyed on
      the dump's mtime, read each file once in comment(), check the man page's age only when the cache is a day old.
- [x] **transcript: ctrl-y copies entry numbers** (p2) [bug] (added 2026-12-11) (done 2026-12-12 01:06): no copy row or FZX_ACTION_ARGS_FOR, so the
      built-in copy gets `{+s1}`, the entry's place (dry run: `_cb notify copy {+s1}`); the text is on alt-c only.
      Fix: a `copy ctrl-y` row running `transcript::action text` (sessions mode: the session id).
- [x] **actions: the preview shows a mode-scoped description raw** (p3) [bug] (added 2026-12-11) (done 2026-12-12 07:27): preview.sh:51 prints
      `${desc#-}` as stored ("one: mark the items; two: mark them twice") where the row reads "mark them twice".
      Reproduced from test/actions.bats:370's setup. Fix: fzx::mode_desc with the parent's mode, as source.sh does.
- [x] **menu: the preview lists scoped toggles raw, and in modes they do not apply to** (p3) [bug] (added 2026-12-11) (done 2026-12-12 07:31):
      preview.sh:68 runs fzx::mode_desc for action, sort and scope rows only; `preview-item menu transcript#1` lists
      notices, tools, turns as "log, prompts: add ..." in sessions mode. Fix: toggles through mode_desc, left out when it fails.
- [x] **menu: the sort and scope headings in the preview hard-code their keys** (p3) [bug] (added 2026-12-11) (done 2026-12-12 07:31): preview.sh:72
      prints "sort (f11/f12)" and "search scope (alt-q)" whatever FZX_KEYS says (and leaves out ctrl-_). Fix: from
      FZX_KEYS through fzx::key_label.
- [x] **audio: `--move` with no value loops forever** (p3) [bug] (added 2026-12-11) (done 2026-12-12 04:40): source.sh:12 `shift 2` fails with one
      word left; `fzx -m audio --move` hangs the launch (reproduced under timeout). Fix: check `$# -ge 2`, error out.
- [x] **keybindings: the keymap column is 8 wide, but keymaps are up to 14** (p3) [bug] (added 2026-12-11) (done 2026-12-12 04:52): source.sh:143
      `%-8s`: histdb-isearch (97 rows), menuselect, listscroll push the columns out of line and preview.sh:27's
      `substr(d, 1, 27)` cuts their key. Fix: size to the widest keymap in the END block; cut at the second field.
- [x] **audio: stream titles and player tracks skip fzx::glyphs_plain** (p3) [bug] (added 2026-12-11) (done 2026-12-12 07:33): media.name
      (source.sh:68, the streams preview) and playerctl's artist/title (source.sh:92) are other people's text; a
      newline in a title starts a stray row. Fix: rows and preview through fzx::glyphs_plain; tabs/newlines replaced.
- [x] **torrents: every RPC call makes two HTTP requests** (p3) [perf] (added 2026-12-11) (done 2026-12-12 08:03): source.sh:27 starts each call
      with an empty session id, refused with 409 and resent (2 curl, 4-5 jq forks per focus). Fix: keep
      X-Transmission-Session-Id in the cache dir; the 409 path when stale.
- [x] **transcript: view and text write a temp file that is not from fzx::mktemp** (p3) [bug] (added 2026-12-11) (done 2026-12-12 05:08):
      actions.sh:48-56 `${FZX_SESSION_DIR:-/tmp}/transcript_view.$$`, predictable standalone and left on early return
      (:44). Fix: fzx::mktemp and cleanup on every path.
- [x] **snippets: an awk fork per history row** (p3) [perf] (added 2026-12-11) (done 2026-12-12 07:32): snippets::_line (source.sh:11) runs awk per
      entry (219 forks for 200 pastes, strace); a single-line entry reads "(+1 lines)". Fix: one awk over all files
      (FNR==1/ENDFILE) or `mapfile -n 2`; fzx::plural for the count.
- [x] **menu: `fzx rows menu` words are internal ids** (p3) [feature] (added 2026-12-11) (done 2026-12-12 08:20): accept-nth=1 gives "audio#1"; the
      target ("audio:sources") is field 4, which copy uses. Fix: `FZX_WORD_NTH=4` in modules/menu/config.sh. Done in de7feec; a test added.
- [x] **gpg: a subshell per row; escaped user ids are shown raw** (p3) [perf] (added 2026-12-11) (done 2026-12-12 07:32): source.sh:55
      `$( ((secret)) && printf ...)` per key (82 forks for 44 keys); `\x3a`/`\xNN` uid escapes shown raw (:25, from
      the code). Fix: an if for the secret cell; decode `\xNN` in the awk.
- [x] **actions: the actions.sh and preview.sh guards do not load lib/core.sh** (p3) [chore] (added 2026-12-11) (done 2026-12-12 00:10):
      actions.sh:52, preview.sh:100 standalone print "fzx::in_session: command not found". Fix: source.sh's guard.
- [x] **bench on minerva: the logs preview times out, and the slowest lists and previews** (p3) [perf] (added 2026-12-11) (done 2026-12-12 09:20):
      `just bench` on minerva (0.182.0, load ~6, 120 targets): median rows 229ms, median preview 312ms. Failed: logs
      and logs:units previews (rc 124, the bench's limit), dirs and recent previews (rc 127: the standalone-preview
      core-load item above), man:tldr preview (rc 1); the 15 `rows failed (rc 1)` are lists with nothing there (no
      music, docker volumes, repo for git). Slowest rows: packages:available 4.2s, glyphs:unicode 1.7s, systemd:system
      1.6s, dirs 1.4s, browser 1.1s. Slowest previews: systemd:system 1.5s, transcript:sessions 1.2s, colors:theme and
      colors:fzx 0.8-0.9s, nvim 0.7s, packages:snap 0.7s, keybindings 0.7s. Fix the logs preview first (why it runs
      past the limit), then the items above for the rest.
      Done: the preview follows only under fzf; bench previews no longer list the rows again; modes a completion cannot
      list are no failures (rows exit 3). What is left: the next item.

### 10. Consistency (deep scan 2026-12-11) (completed 2026-12-29)

- [x] **keys: alt-x removes, ctrl-x stops or kills** (p3) [refactor] (added 2026-12-11) (done 2026-12-12 12:34): alt-x removes/deletes in 14
      modules (bluetooth, docker, firewall, fzftab, fzx, gpg, kdeconnect, music, packages, pass, sessions, snippets,
      torrents), ctrl-x ends something running in aws, docker, network, systemd, tmux, torrents, nvim. Deviating:
      recent:remove and history:delete on ctrl-x; i3:kill, workspaces:kill and tests:stop on alt-x.
- [x] **keys: stop, kill and destructive actions confirm** (p3) [refactor] (added 2026-12-11) (done 2026-12-12 12:35): aws:stop, docker:kill,
      ps:kill, tmux:kill, network:kill confirm. docker:stop, systemd:stop, systemd:disable, fzftab:remove do not;
      docker's stop:compose even runs `compose down` (see the docker item); nvim quits a clean instance unasked;
      cron's alt-enter runs entries (root's through sudo) unasked; github's alt-k on an issue creates a remote branch.
      Decided 2026-12-12: of the unconfirmed ones only nvim's quit of a clean instance asks; docker:stop, systemd:stop and :disable, fzftab:remove, cron's run and github's branch stay as they are.
- [x] **keys: rename alt-R, edit ctrl-e, run alt-enter, add/new alt-n, follow ctrl-l** (p3) [refactor] (added 2026-12-11) (done 2026-12-12 12:56):
      rename is alt-R in files, i3, snippets, but alt-m in pass and alt-n in tmux (alt-R is also reset in workspaces and
      sandbox, rerun in tests, rescan in shell); edit is ctrl-e in 17 modules, alt-e in applications; run is alt-enter
      in cron, history, tmux, alt-e in kdeconnect (docker's exec elsewhere); add/new is alt-n in snippets, firewall,
      torrents, fzftab, pass:generate, alt-N in files, music, todos, git.new_branch; follow is ctrl-l in docker,
      systemd, aws, alt-F in logs and tests; save is alt-k (colors, fzftab), alt-s (music, nvim), alt-S (displays,
      snippets): pick one.
      Decided 2026-12-12: save is alt-s everywhere (network's wifi scan keeps alt-s: it has no save); tests' rerun goes to alt-enter, workspaces' and sandbox's reset to alt-X.
      Also decided: displays' power is ctrl-alt-o (ctrl-o stays its drill into the modes), colors' SGR copy has no key;
      git's revert, displays' rotate and music's recommend keep alt-R (no rename there). Later the same day: alt-n and
      alt-p are for marking (toggle+down, toggle+up) on every screen and reserved, so new and add are alt-N, next and
      previous alt-. and alt-,, and the other alt-n/alt-p actions moved (see the 0.197.0 CHANGELOG).
- [x] **keys: drill into an item is ctrl-o, open outside is alt-O, a second copy is alt-Y** (p3) [refactor] (added 2026-12-11) (done 2026-12-12 13:21):
      ctrl-o opens the child list in dirs, network, ssh, tmux, displays, torrents; youtube's formats is alt-F (ctrl-o
      plays: move play to alt-enter as music), claude and repos use alt-d for files and alt-l / ctrl-o for git,
      workspaces' alt-d is forget and its directory rows have no git/files/todos keys, ps uses alt-O. alt-O opens
      outside in aws, browser, capture, fonts, github, network, youtube; repos:browse and github:web use alt-W,
      workspaces:open alt-enter, i3's alt-O moves to an output. A second copy is alt-Y in applications, fonts, browser,
      glyphs, shell; transcript text alt-c, torrents magnet alt-m, gpg export alt-e.
      Done 2026-12-12: repos' browse keeps alt-W (its alt-O opens a workspace, an outside open of its own) and github's
      web too (its alt-O opens the item); i3's alt-O moves to an output (no outside open there); workspaces' directory
      rows still have no git or files keys (alt-d forgets there).
- [x] **keys: rescan takes the reload key** (p3) [refactor] (added 2026-12-11) (done 2026-12-12 13:18): repos' rescan is ctrl-r
      (background,reload); tasks:rescan alt-s, claude:rescan no key (foreground), shell:rescan alt-R (foreground),
      kdeconnect:refresh alt-c, gpg:refresh none. Use reload where a rescan is what a reload should do (keep network's
      wifi scan on alt-s).
- [x] **keys: alt-a always widens to all** (p3) [refactor] (added 2026-12-11) (done 2026-12-12 13:14): alt-a narrows to running items in aws and
      docker and to unsaved buffers in nvim, but widens to all outputs in displays and every run in history.
      Decided 2026-12-12: aws and docker open on running items and alt-a widens to all (as `docker ps -a`); nvim opens on all buffers, narrowing to unsaved moves to a toggle of its own.
- [x] **keys: keycaps through fzx::key_label; no key hints in --header** (p3) [refactor] (added 2026-12-11) (done 2026-12-12 13:26): the actions
      menu (source.sh:129, its preview) prints raw fzf names under FZX_KEY_STYLE short/glyph; menu's preview hard-codes
      "sort (f11/f12)" and "search scope (alt-q)"; colors' theme and presets previews hard-code key hints; packages
      (module.sh:46) and systemd (module.sh:23-27) put action keys in --header, where others keep context. Fix:
      fzx::key_label everywhere; hints only from FZX_KEYS / comp_rows, or dropped.
- [x] **colors: previews and rows honour NO_COLOR and take FZX_COLORS** (p3) [refactor] (added 2026-12-11) (done 2026-12-12 11:33): ignoring
      NO_COLOR: git (all modes, --color=always), docker, youtube, logs, repos, systemd, claude (rows and previews),
      keybindings, nvim, menu, packages, colors, recent, files, fzftab, todos (preview), history (all but labels).
      Hard-coded 38;5;244 or palettes instead of FZX_COLORS[dim]: keybindings, nvim, torrents, tasks, network, docker,
      history, files, capture, fzftab, colors, glyphs, logs, systemd; packages' own packages_dim/packages_key. The
      common form: `${FZX_COLORS[dim]:-38;5;244}`, blanked when NO_COLOR is set (audio, sessions, snippets, transcript,
      actions, firewall, ssh, displays, aws, music, fonts, cron, shell, sandbox, kdeconnect).
- [x] **text from elsewhere goes through fzx::glyphs_plain** (p3) [refactor] (added 2026-12-11) (done 2026-12-12 11:10): missing in files
      grep/replace rows, tests' test names, applications (desktop Name/Comment), bluetooth aliases, ps command lines,
      systemd descriptions, audio stream titles and player tracks (a newline in a title starts a row), capture's pane
      text; logs, claude, browser, git:grep, todos, kdeconnect, history, transcript do it.
- [x] **empty and error states: a shared fzx::note_row** (p3) [refactor] (added 2026-12-11) (done 2026-12-12 11:54): aws, kdeconnect, tasks,
      network, firewall, bluetooth draw a dim row with empty or "-" ids; github has error rows and runs' "no workflow
      runs". Blank instead: docker (daemon down or nothing), displays (no X), tmux buffers, ssh, man:content under its
      minimum, pass, snippets, github issues/prs/notifications, git status/stash/clean, tests with a toggle, cron with
      no crontab, todos:all with no files, fzftab:seen and :sources (stderr only), tasks:all and projects (wrong or no
      text). git:grep and files:grep give no "type to grep" hint. Fix: `fzx::note_row [-z] <id fields> MESSAGE` (dim,
      after any header row, skipped by rows and actions), used by every source; failures through the failing-source
      item above.
- [x] **previews: one title and label layout (fzx::pv_title, fzx::pv_kv)** (p3) [refactor] (added 2026-12-11) (done 2026-12-12 12:03): most draw a
      bold title, a blank line, then dim aligned labels (audio, bluetooth, browser, kdeconnect, packages, sessions,
      ssh, workspaces, displays, firewall, docker). Deviating: i3 (no title, no color), network's interfaces, routes
      and wifi (raw `ip`/`nmcli` output), glyphs (starts blank). 20 previews hand-roll `%-Ns` tables (packages %-12s,
      aws %-10s, music %-6s/%-8s, ...), 35 never read FZF_PREVIEW_COLUMNS (audio's title cut at 80). Fix:
      `fzx::pv_title TEXT [NOTE]`, `fzx::pv_kv LABEL VALUE ...` (labels padded to the widest, values wrapped to the
      preview width, FZX_COLORS).
- [x] **lists: header rows, short ages and cell widths** (p3) [refactor] (added 2026-12-11) (done 2026-12-12 12:21): docker's volumes, networks and
      compose have no header row or sort (containers and images do); fzx's times and stats hand-build a lowercase dim
      header instead of fzx::header_print, and its history delete/copy are unscoped (alt-x asks, then does nothing in
      times and stats); git's branches COMMITTED shows "1 year, 2 months ago" (wider than 16) flagged desc, stash and
      reflog %cr, where every other age column shows short ages newest-first (github's age() buckets); pad() in
      browser, applications, pass counts characters not cells (278 of 9169 browser rows misalign; workspaces' awk under
      LC_ALL=C counts bytes). Fix: header rows through lib/header.sh everywhere; one short-age helper; a shared awk
      `cells()` for padding.
- [x] **selection: --multi where actions take {+...}; every marked item acted on** (p3) [refactor] (added 2026-12-11) (done 2026-12-12 12:22):
      17 of 52 modules set --multi; bluetooth, applications, browser, ps, repos, systemd, logs, dirs do not though their
      actions say "the selected ..." (global default in opts_build, or per module). tasks' run/args/edit and sandbox's
      apply take `$1` and drop the other marks silently.
- [x] **prompts: fzx::ask with history everywhere** (p3) [refactor] (added 2026-12-11) (done 2026-12-12 12:26): tmux::ask (actions.sh:15) is a bare
      `read`; tasks' args prompt (actions.sh:139) fzx::tty_read without history; docker cmd, firewall add, ssh,
      displays save use fzx::ask with a history file.
- [x] **temp files: about 60 writers name theirs `$file.$BASHPID` or `$file.$$` beside the target** (p3) [refactor] (added 2026-12-12) (done 2026-12-12 09:05):
      fzf kills reloads and previews part way, and those names are left where gc never looks (github source, issues,
      runs, notifications; aws, youtube, dirs, repos, sandbox, shell, history, man and git previews/sources; lib/rows.sh,
      callback.sh, render.sh, stats.sh, snapshot.sh, ...: `grep -rnE '\.\$BASHPID"|\.\$\$"' lib modules`). Found while
      converting packages, glyphs and transcript (0.187.1). Fix: fzx::mktemp then mv, module by module, and widen
      the list in test/lib.bats "temp files come from fzx::mktemp" until it covers lib and modules whole. Not a gc
      sweep of `*.<digits>`: real caches end that way (colors' fzx_table.0).

### 1. Next up (completed 2026-12-30)

- [x] **man: preview-item for bare names, fast, for fzf-tab's man previews** (p2) [feature] (added 2026-12-12) (done 2026-12-12 13:42):
      asked by the fzf-tab session (fzf-tab-...-manpage-preview-map), to be told the version that adds 1, 2 and 4.
      (1) `fzx preview-item man:commands NAME` with a bare name (`ls`, not `ls(1)`): the first section that has
      the page (today "no item ls", which breaks fzf-tab's `man <tab>` previews). (2) `man:zsh NAME` bare: the
      first page with the entry (`setopt` zshbuiltins, `accept-line` zshzle, `autocd`/`AUTO_CD` zshoptions,
      case and underscores ignored as zsh does). (3) zshmisc's reserved words (if, for, while, case, select,
      coproc, repeat, function, time, `[[`, precommand modifiers) in man:zsh. (4) Under 300 ms: commands takes
      550-650 ms, zsh ~850, a miss 300-450, since the whole row list is built for one item; look it up directly.
      (5) `fzx rows man:tldr` lists tealdeer's config lines as rows; fzftab's sources preview
      (modules/fzftab/preview.sh, `read -r cmd group target note`) reads an optional 5th column KIND of
      fzf-tab-sources.tsv (`preview`: preview only, fzx draws no list) as its own field and shows it.
- [x] **capture: what tmux-fingers would hint** (p2) [feature] (added 2026-12-11) (done 2026-12-11 08:07): a mode of every match in the pane and
      its scrollback, with how many lines up it is and its pattern; moving in the list shows the match in the pane.
- [x] **fzx --help in help-format v1** (p2) [docs] (added 2026-12-12) (done 2026-12-12 05:42): ~/.claude/CLAUDE.md's "--help format":
      line 1 `fzx - summary`, Usage, Commands, Switches, Examples; `fzx SUB --help` (and -h, `fzx help SUB`) for
      every subcommand (rows, preview-item, bench, config, debug, ...), colored, width-aware, under 300 ms (timed in
      the tests); help, man page, README usage and the zsh and bash completions from one spec. fzf-tab's previews
      run `fzx SUB --help` and cut single switch entries out of it (~/.shell/scripts/fzf-tab-preview). Asked for by
      the fzf-tab session; musicman is the model. A word after a subcommand (an action word, a literal value)
      is previewed by its entry in Commands:, else Arguments:, so list those with the exact word in the first column.
      When it lands, tell the fzf-tab session: it adds fzx to ftb_help_preview_commands.
- [x] **fzftab: settings, global colors and a second color per group** (p2) [feature] (added 2026-12-12) (done 2026-12-12 05:36): asked for
      by the user through the fzf-tab session. fzf-tab-colors.tsv gains `map PATTERN STYLE [STYLE2]`, `cycle STYLE
      [STYLE2]`, `color ROLE STYLE` (roles from `fzf-tab-preview --roles`) and `set NAME VALUE` (fzf-tab zstyles; fzx
      owns the catalog: modules/fzftab/settings.tsv). fzftab:colors and fzftab:settings modes (enter: the value
      picker, or a values list / the query; alt-x removes; pending until alt-k), a second-color picker in groups and
      cycle, rows of unknown kinds kept on save, never an empty middle column. Own version; tell the fzf-tab
      session when committed.
- [x] **fzftab: settings from fzf-tab's zstyle spec** (p2) [feature] (added 2026-12-12) (done 2026-12-12 13:46): asked for by the user
      through the fzf-tab session (fzf-tab 1.3.0+nj.74). Read fzf-tab's lib/zstyles.tsv (NAME KIND VALUES DEFAULT
      SUMMARY ORIGIN, # comments, "-" for none; all 55 zstyles) instead of modules/fzftab/settings.tsv: found at
      $FZX_FZFTAB_SPEC, $FZF_TAB_HOME/lib/zstyles.tsv, ~/.zinit/plugins/njhoffman---fzf-tab/lib/zstyles.tsv,
      ~/ghq/github.com/njhoffman/fzf-tab/lib/zstyles.tsv. Every lookup through fzftab::catalog (source.sh:46, 485,
      module.sh:53, preview.sh:242), editable kinds only (one any text number numbers; bool shown as one with
      "yes no"; key keys style styles list map command path skipped). settings.tsv removed; tests use a fixture via
      FZX_FZFTAB_SPEC (fzftab.bats:305 counts its rows). ORIGIN fork: a dim "fork" tag on the row (no effect under
      upstream fzf-tab; agreed with the fzf-tab session). Tell the fzf-tab session when committed.

### Tests, docs and CI (completed 2026-12-30)

- [x] **165 test assertions cannot fail: `[ a ] && [ b ]` before a test's last line** (p1) [test] (added 2026-12-30) (done 2026-12-30 07:38): errexit ignores a failure in an && list except its last command, so a false first check lets the test go on
      (the ticked "77 assertions cannot fail" item covered `! cmd` only). 165 such lines in 38 files (files 16,
      output 13, git 13, music 11, lib 10, ...); with `|| false` added, 14 files ran clean but one: test/claude.bats:124
      "no claude-projects" (modules/claude/source.sh exits 1 where the test expects 0). Fix them, and have `just lint`
      grep for the pattern (.bats files are not linted).
- [x] **bats BW02 warnings in every full run** (p2) [test] (added 2026-12-30) (done 2026-12-30 07:09): test/debug.bats:100 and test/usage.bats:78-101 use `run --separate-stderr`/`-N` without
      `bats_require_minimum_version 1.5.0`. Put it once in test/test_helper.bash and drop the per-file copies.
- [x] **Fixed sleeps the earlier passes missed** (p3) [test] (added 2026-12-30) (done 2026-12-30 09:30): Positive waits: logs.bats:282,304 (sleep 1 then kill -0 / pgrep), :296, kdeconnect.bats:286, complete.bats:75,138.
      Waits then asserting absence (pass whatever the code does when slow): dirs.bats:217, callback.bats:94,
      capture.bats:190. Bounded polls for the first; for the second, wait for a done marker or the pid to exit first.
- [x] **TODO.md status line stale** (p3) [docs] (added 2026-12-30) (done 2026-12-30 09:27): Said 0.199.1 and left out audit, quick and repl (updated by hand 2026-12-30). A test comparing its module list
      with modules/ would keep it current; or drop the version from it.
- [x] **CHANGELOG link references stop at 0.3.0** (p3) [docs] (added 2026-12-30) (done 2026-12-30 09:27): CHANGELOG.md's link block defines 0.1.0-0.3.0 and `[Unreleased]` compares v0.3.0...HEAD: the other 291
      headings are dangling reference links. Generate the block from the tags in the release step (and test it), or
      drop the links.
- [x] **Shell integration settings undocumented** (p3) [docs] (added 2026-12-30) (done 2026-12-30 09:27): FZX_ZSH_BIN, FZX_ZSH_NO_KEYS_DUMP, FZX_ZSH_NO_SHELL_DUMP appear only in shell/fzx.zsh; its header names the
      ** commands but not FZX_ZSH_COMPLETE; docs/settings.md has no FZX_ZSH_* (generated from config files only). A
      table in design.md, or settings-gen.sh reading fzx.zsh's `: ${FZX_ZSH_...}` defaults.
- [x] **CI: the leafo actions target Node 20** (p3) [chore] (added 2026-12-30) (done 2026-12-30 21:54) GitHub deprecated Node 20 and forces `leafo/gh-actions-lua@v10` and `leafo/gh-actions-luarocks@v4` onto Node 24.
      They still work, with a warning on every run (.github/workflows/ci.yml), and v10 logs a failed cache restore
      and save too ("Cache service responded with 400"), so Lua is built each time. Newer majors of both are out:
      move to them and check that prettypath still installs under Lua 5.1.
      Done: v13 and v6. prettypath 0.10.0 installs with what they install (Lua 5.1.5, LuaRocks 3.13.0), tried here;
      the workflow itself runs on the next push.
- [x] **Four tests fail when the machine is busy** (p3) [test] (added 2026-12-30) (done 2026-12-30 21:54) In a full run beside another project's suite (load 28 on 8 cores) these failed; each passed on its own.
      test/network.bats:182 (its first run must end within the stub's 2.5s sleep), test/shell.bats:263 (the second
      run must land inside a 1s refresh), test/complete.bats:46 and the test after it (zpty listings with time
      limits). Have the stubs wait for a file the test creates instead of sleeping.
      Done: network and shell in 0.220.0 (their stubs wait for a file); the completion listings now end at a command's
      output, not at 0.4s without any.
