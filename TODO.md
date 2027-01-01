# fzx TODO

Status: the six steps of `docs/design.md` are done. Modules: actions, applications, audio, audit, aws, bluetooth, browser, capture, claude, clipboard, colors, cron, dirs, displays,
docker, files, firewall, fonts, fzftab, fzx, git, github, glyphs, gpg, history, i3, kdeconnect, keybindings, logs, man, menu, music, network, notifications, nvim, packages, pass, ps, quick, recent, repl, repos, sessions, shell, snippets, ssh, stdin, systemd, sandbox, tasks, tests, tmux, tmux-env,
todos, torrents, transcript, trash, workspaces, youtube; zsh widgets in `shell/fzx.zsh`. What has shipped is in CHANGELOG.md. Keep this file current:
add what you find, and tick items off (`- [x]`) as they land, never delete them; once every item of a section
is ticked, the section moves to `## Completed` at the end as a `### <heading> (completed YYYY-MM-DD)` block
and its heading leaves the open part. Only items dropped undone are deleted.

Every item carries a priority in its first line, `(p1)` high, `(p2)` normal or `(p3)` low, and a
category: `[bug]` `[feature]` `[refactor]` `[docs]` `[test]` `[chore]` `[perf]`, plus this repo's own below.
`(due YYYY-MM-DD)` adds a date and an OVERDUE flag. `/todo` (`~/.shell/scripts/todo-status`) and `/todo-pop`
(`fzx -m todos`) sort and mark by them; `todo-status --check` lists untagged items.

Categories: module

Reviewed: 2026-12-31

## 3. Keys and help

- [x] **All keys list** (p3) [feature] (added 2026-10-24) (done 2026-12-31 10:38): a mode of the keybindings module listing fzf's `--keys` names (every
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
- [x] **help: module summaries cut in the middle of a word** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): Twelve, at 70 characters
      (lib/complete.sh:31): git, github, aws, capture, clipboard, colors, cron, kdeconnect, network, nvim, packages,
      ... Also in completions and the man page. Shorten line 2 of those module.sh files, and test the length.
- [x] **completion: fzx help debug offers modules** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): Not debug's own subcommands (tail,
      state, ...); likely the same for builtin and completion (bash verified, zsh read only).

## 4. Core features

- [x] **Resume: the history position in the header** (p2) [feature] (added 2026-12-30) (done 2026-12-30 12:32): a screen opened from a
      history entry (`fzx --resume` with no session, `--resume=ENTRY`, enter in fzx:history) starts its header with
      the entry's place, dim white `3/15` (1/15 the newest), as fzx:history lists them when it opened.
- [x] **Resume: step to the next and previous history entries** (p2) [feature] (added 2026-12-30) (done 2026-12-30 12:32): on a screen
      opened from a history entry only, keys open the next newer and older entry in its place (the header's 3/15
      moving to 2/15 or 4/15); bound nowhere else.
- [x] **A key that opens fzx:history** (p2) [feature] (added 2026-12-30) (done 2026-12-30 12:32): a global key (FZX_KEYS) for the
      history of ended screens, from any screen.
- [x] **Completion integration** (p3) [feature] (added 2026-10-20) (done 2026-12-30 04:43): `**<TAB>` completion (`_fzf_complete_<cmd>`) backed by fzx
      modules for kill, ssh, docker, systemctl, git (fzf-rsc/completions).
- [x] **fzf sandbox: CHANGELOG walkthrough** (p3) [feature] (added 2026-12-02) (done 2026-12-31 11:05): a sandbox mode stepping through fzf's CHANGELOG
      (fetched once per fzf version into the cache): versions, then each one's entries and fenced examples; an
      example is shown first and runs in the sandbox's target split only on enter (it is code from the
      network). Starts from the installed version and goes back.

- [x] **Quick modules from config** (p3) [feature] (added 2026-12-02) (done 2026-12-30 04:30): FZX_QUICK[name]="source=CMD;preview=CMD;enter=CMD;
      desc=TEXT" in config.sh, turned by a built-in `quick` module into `quick:name` entries with the session
      cache, f1, stats and --to/--loop; one-off lists (a project's logs, a host group) are not worth a module
      directory. From resources/fzfg/README.md:121,241 (profiles) and resources/fzfmenu/menu.zsh:35-50.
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
- [x] **Keep the marked rows through menus and placement moves** (p2) [feature] (added 2026-12-31) (done 2027-01-01 00:33): Marking rows, then
      opening the actions menu and leaving it, the menu, or moving to a popup drops the selection; the cursor and the
      query stay. Reuse the snapshot's restore (by FZX_ID_NTH) for restarts inside a tree.
      Not across modes, whose ids are other things; not with FZX_SNAPSHOTS=0.
- [x] **Piped lines separated by NUL** (p3) [feature] (added 2026-12-31) (done 2027-01-01 00:33): `find -print0 | fzx` warns about null bytes
      and lands in the stdin module. Detect them, or a --read0 switch (FZX_READ0 exists for modules).
      Detected, no switch.

## 5. Module improvements

- [x] **fzftab: a setting that fzf-tab.zsh sets shows fzf-tab's default** (p3) [module] (added 2026-12-31) (done 2026-12-31 17:48): settings knows only the rows of
      fzf-tab-colors.tsv, so `help-key` reads "(none)" though ~/.shell's fzf-tab.zsh sets f1. Show what a new shell has
      (`zstyle -L`), marked as set there.
- [x] **menu: seconds before the list shows** (p2) [perf] (added 2026-12-31) (done 2026-12-31 11:47): every module's applicable check runs before
      a row is drawn (1.5s at the median, over 7s at worst): show the directory's last listing at once and check behind it.
- [x] **A callback stopped by a signal is logged as an error** (p3) [bug] (added 2026-12-31) (done 2026-12-31 11:47): a refresh ended because the
      list was left (rc 143) reads as a failure and hides real ones.
- [x] **packages: go programs** (p2) [feature] (added 2026-12-31) (done 2026-12-31 12:04): a mode for what `go install` put in GOBIN, through gup:
      list, update, pin, remove.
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
- [x] **Retire forgit** (p3) [chore] (added 2026-12-11) (done 2026-12-31 18:09; ~/.shell 0.312.0): forgit step 5, in ~/.shell: the fglo, fgd, fga, fgrh, fgi,
      fgcf, fgcb, fgco, fgclean, fgss, fgcp, fgrb, fgfu aliases on fzx's git modes, then drop wfxr/forgit from
      zsh/plugins/widgets.zsh and zsh/plugin-configs/forgit.zsh; after steps 1-4 have been in use a while.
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
- [x] **colors:fzf: change the palette there** (p3) [feature] (added 2026-12-30) (done 2026-12-31 10:38): the palette's names as rows of the theme
      selector, saved to theme.sh as FZX_PALETTE lines, and FZX_THEME chosen from the presets; now both are set by hand in
      config.sh.

- [x] **git: sort columns and a date style** (p2) [feature] (added 2026-12-31) (done 2026-12-31 14:27): sorts and a header row for the modes with a
      column worth sorting by, and a toggle through off, ago-compact (2d), ago (2 days, the default) and date where dates show.
- [x] **shell:problems: what zsh-complete lint found, and a count in shell:completions** (p2) [feature] (added 2026-12-31) (done 2026-12-31 18:18): from
      `zsh-complete lint --report --tsv`, with edit, recheck, compare, choose, allow and issues; PROB column and sort in
      shell:completions; known problems in the previews of shell:completions and shell:matches.
- [x] **git: show and continue an operation in progress** (p2) [feature] (added 2026-12-31) (done 2027-01-01 00:33): During a merge, rebase,
      cherry-pick or revert nothing says so and nothing continues it. The state in the header, actions continue, skip,
      abort, ours and theirs while it lasts, and -m 1 offered for picking or reverting a merge.
- [x] **git: a remotes mode, and bare repositories** (p3) [feature] (added 2026-12-31) (done 2027-01-01 00:33): remotes: URL, last fetch,
      ahead and behind; it would also serve `git push **<TAB>`. In a bare repository the module does not start: allow
      the modes that need no work tree (log, branches, tags, worktrees), and show git's own message for one it
      refuses.
- [x] **tasks: recipes of just modules** (p3) [feature] (added 2026-12-31) (done 2027-01-01 00:14): `mod sub` recipes are not listed:
      source.sh:112 reads only .recipes. Walk .modules, named sub::recipe.
- [x] **applications: names in your language, and keywords** (p3) [feature] (added 2026-12-31) (done 2027-01-01 00:14): Name[xx], GenericName
      and Comment are never localized, and Keywords are only in the preview: search them too, as desktop launchers do.
      The keywords show, dimmed: fzf does not search what it hides.
- [~] **snippets: placeholders asked for on insert** (p3) [feature] (added 2026-12-31): {{name}} in a snippet is
      pasted as it is.

## 6. New modules

- [x] **tmux: fewer modes** (p2) [module] (added 2026-12-31) (done 2026-12-31 14:43): the reference lists in a module of their own, `tmux-env`
      (keys, options, variables, commands), with styles, formats, status and hooks as kinds of options.

Built from the reference repos in `resources/` (fzfmenu widgets, proto-widgets, vendored widgets and
completers, the fzf attempt's modules, fzf-scripts) and checked against what is installed here
(2026-10-20; tools rechecked 2026-11-03). "has" lists tools found on PATH, "missing" what the old code used that is not installed.

- [x] **notifications** (p2) [module] (added 2026-12-31) (done 2026-12-31 12:04): notifyd's history (`notifyd ctl history --json`): search, show one
      again, copy its text, hide an app for a while, pause all.
- [x] **trash** (p2) [module] (added 2026-12-31) (done 2026-12-31 12:04): what the trash holds (`trash-list --json`), restore, delete for good;
      files only puts things there.
- [~] **notes: rethink zettelkasten setup** (p3) [module] (added 2026-12-31): on hold. A module over the zettelkasten
      (search by title and text, today's note, a new one) waits until its setup is rethought.
- [x] **repl** (p2) [module] (added 2026-10-20) (done 2026-12-30 05:24): live jq/awk/sed/grep/sh filter over a file with the result in the preview
      (`change:reload`). Refs: ref/mods/repl.sh + repl-data, development/fzr-*, fzf/_scratch/repl.*.
      Has: jq, awk, sed. Missing: yq (fzr-yq mode).
      Done: the repl module, modes jq, yq, awk, sed, grep, sh (enter the output, alt-enter the command line,
      history per tool; awk and sed sandboxed, sh only on alt-r). yq mode needs yq, not installed here.
- [ ] **aws: console links and aws-vault unchecked** (p3) [test] (added 2026-11-03): no alt-O URL has been opened (the check needs a
      signed-in browser; the ElastiCache and subnet group pages are the likeliest to be wrong). aws-vault is not
      installed, so its listing, exec and login have run only against a stub, and exec may prompt for MFA inside a
      callback. EKS node group names too: the test cluster had none, so only "no node groups" ran for real.
- [x] **kdeconnect: actions unchecked on a real device** (p3) [test] (added 2026-11-03) (done 2026-12-31 11:22; confirmed by the user): ping, shared text and the lists ran against a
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
- [x] **clipboard** (p2) [module] (added 2026-12-31) (done 2026-12-31 11:25): the clipboard history clipd keeps (~/.shell; alt-y in tmux opens its own
      small picker) as a module: copy, paste into the pane, edit, join, remove, keep as a snippet; what each selection
      holds now. clipd stays the one that records and routes.

## 7. Known issues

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
- [x] **ps.bats: "load callback produces ps output" failed once under load** (p3) [test] (added 2026-12-31) (done 2026-12-31 11:05): a list's
      `tee` died: uutils 0.10's panics ("2nd pipe should have enough spare", uutils/coreutils#15709) when the user's pipes
      are near fs.pipe-user-pages-soft, and the source ended with 141. Reproduced (20 of 356 loads, eight at a time);
      none of 445 with GNU's (`fzx::tee`, lib/core.sh).
- [x] **actions.bats: "mode-scoped descriptions show the parent's mode's part" failed once under load** (p3) [test] (added 2026-12-31) (done 2026-12-31 11:05):
      its rows go through the same `tee` (the item above), whose panic cuts them short. Not reproduced itself (296 runs).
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
- [x] **zsh: running fzx or alt-s leaves umask 077 in the shell** (p1) [bug] (added 2026-12-31) (done 2026-12-31 21:13):
      modules/shell/dump.zsh:87 and :114 set `umask 077` in the calling shell (`emulate -L` does not restore it); the
      `fzx` function and the alt-s widget call them in the foreground. Reproduced: 022 before, 077 after, so every
      file made there later is owner-only. Run the bodies in a subshell, and test umask before and after.
- [x] **keybindings:tmux: every preview fails** (p1) [bug] (added 2026-12-31) (done 2026-12-31 21:13): modules/keybindings/preview.sh:115
      passes ID, DISPLAY and METADATA to tmux-env's preview, which takes ID and METADATA (since 0.242.0): "tmux:
      Expecting value: line 1 column 2". Pass "$1" "${3:-}", and test a preview of the mode.
- [x] **git: lists with nothing in them show a blank row** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): emojify prints a newline for
      empty input (modules/git/source.sh:240 git::emoji), which fzx::or_note takes for a row: git:stash without
      stashes lists an empty row whose preview fails ("refs/stash@{} is not a valid reference"), and log, branches,
      tags and reflog do the same in a repository without any. Skip emojify on empty input, and give log and reflog a
      note instead of git's raw "fatal:".
- [x] **git status in previews and scans takes index.lock** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): Nothing sets
      GIT_OPTIONAL_LOCKS=0: git preview.sh:228, repos preview.sh:22 and source.sh:26, recent preview.sh:12, workspaces
      preview.sh:45. A killed worktrees preview left a stale .git/index.lock in 8 of 80 simulated kills (50k-file
      repository), which blocks the next commit. Export it for sources, previews and headers.
- [x] **files: a name with a tab or a newline gives a row that acts on another file** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34):
      Rows are read a line at a time (modules/files/source.sh, fd and rg output): with `tab` and `tab<TAB>here`
      present, trash on the second was sent `tab` (stub). git's status has the same with a newline (source.sh:172-202:
      drop removed the wrong untracked file). NUL output from the tools, and such names left out with a note, or shown
      escaped with no id.
- [x] **todos: done and add misread a code fence that holds a shorter fence** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34):
      modules/todos/actions.sh:66, :86 and :137 flip `fence` on any fence line, while todos::parse compares its
      character and length. An item with a four-backtick block holding a three-backtick line and a "## " line: ticking
      it moved the section, an open item included, under "## Completed", and add then failed. Use the parser's rule in
      all three.
- [x] **repl:yq: a query starting with - reaches yq as a switch while typing** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34):
      modules/repl/source.sh:51 runs `yq -C eval "$q" "$in"`: typing `-i` passes yq's in-place edit for the file being
      previewed (arguments verified with a stub; yq is not installed here, so the edit itself is not). Use
      --expression="$q", and test it.
- [x] **repl: a filter that never ends grows fzf until the next key** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): No output limit
      in modules/repl/preview.sh:38: an awk `while(1)print` took fzf from 67 to 214 MB in 5 s, not given back. alt-e
      writes without a limit too (actions.sh:38). Cap the lines and bytes ("... cut"), and add a timeout.
- [x] **repl: alt-enter prints a command that differs from what ran** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): repl:sh prints
      `PIPELINE < FILE`, which feeds the last command only: `grep a | wc -l` ran as 1 and prints 3
      (modules/repl/source.sh, repl::command). grep's line also leaves out the `--` for a pattern starting with "-".
      Print `{ PIPELINE; } < FILE` and the `--`; test/repl.bats asserts the wrong form.
- [x] **snapshots: rows of private modules are kept on disk** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): Leaving a clipboard list
      (kdeconnect, notifications by reading) copies the cursor's row, the selection and the query to
      $FZX_STATE_DIR/snapshots, up to 200 entries, though FZX_LOG_ARGS=0 keeps them out of the log: text removed from
      the clipboard history survives there (mode 600). lib/snapshot.sh:26. Save only ids for a private session, or
      skip it.
- [x] **preview: DER and compressed private keys are drawn** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): design.md: a private key
      is named and never shown. `_pv_cert` and `_pv_compressed` (lib/preview.sh) look for PEM and PuTTY markers only:
      a DER key is hex-dumped, and key.pem.gz shows the key. Try `openssl pkey -inform DER -noout`, and check the
      decompressed start.
- [x] **preview: tar archives are hex-dumped without bsdtar or 7z** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): As on this machine:
      `_pv_archive` (lib/preview.sh:252) never tries `tar -tvf`, so every .tar, .tgz and .tar.xz shows xxd. Fall back
      to tar, and have doctor list bsdtar and 7z.
- [x] **config: a config.sh whose last line is false stops fzx** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): `[[ -n "$SSH_TTY" ]]
      && FZX_ICONS=none` as the last line: "config layer failed", exit 1, no reason (lib/config.sh). Fail on a syntax
      error or an unreadable file only.
- [x] **sandbox: option values lose their backslashes** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): modules/sandbox/source.sh:274
      passes the line through `awk -v`: a `\t` delimiter is stored as a tab, nth `\d+` as `d+`, and `\n` splits the
      line. Use ENVIRON.
- [x] **capture: the preview of another pane shows the wrong lines when it has wrapped ones** (p2) [bug] (added
      2026-12-31) (done 2026-12-31 21:34): Rows are numbered after `capture-pane -J` joined wrapped lines, and the preview takes that number
      as a physical line (source.sh:112-131, preview.sh:35): on an 80-column pane `line400` previewed line 1438. The
      origin pane reads a snapshot and is right: do that for every pane.
- [x] **snippets: the preview garbles text that is not ASCII** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): `cat -v`
      (modules/snippets/preview.sh:19) turns "café" into "cafM-CM-)". Drop the control characters and keep UTF-8, as
      clipboard's preview does.
- [x] **browser:tabs: one title cut inside an emoji loses every later tab** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): A lone
      surrogate in Firefox's session file raises UnicodeEncodeError in print (modules/browser/tabs.py:184). Encode
      with "replace" in clean().
- [x] **browser: a snap, flatpak or XDG Firefox is never found** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): Only
      ~/.mozilla/firefox is read (config.sh:39, source.sh:27); here Firefox is the snap, so its history, bookmarks and
      tabs are missing without a word. A list of roots (~/snap/firefox/common/.mozilla/firefox,
      ~/.var/app/org.mozilla.firefox, ~/.config/mozilla/firefox; ~/snap/chromium), each with its open command.
- [x] **github: paths with #, ? or %20 fetch the wrong file** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): github::parse_url
      (source.sh:384) cuts at ? and # and decodes nothing, and github::uri encodes again: `C#/p.cs` requests
      `contents/C`, `a%20b.txt` requests `a%2520b.txt` (stub gh). Encode the URLs the module builds, decode what it
      parses.
- [x] **github: fetched files lose their mode** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): Every fetched file is 0600, from mktemp
      (modules/github/actions.sh:15-26, :155-168): scripts are not executable, and a symlink becomes a file holding
      its target. Take the mode from the tree; links only when they stay inside the destination.
- [x] **git: squash and reword do nothing with rebase.abbreviateCommands** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): The sed
      expects "pick " and git writes "p " (modules/git/actions.sh:350, :356): "Successfully rebased", nothing changed.
      Pass `-c rebase.abbreviateCommands=false` in git::rebase_from.
- [x] **git: a stash of untracked files alone shows nothing** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): Empty preview
      (preview.sh:226 lacks --include-untracked) and an empty ctrl-o (source.sh:384-396 reads the first parent only),
      though the module's own stash action makes such stashes.
- [x] **ssh: hosts from combined options and the real ssh_config syntax** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): History: `ssh
      -fNL 8080:localhost:80 host` lists "8080:localhost:80" and `ssh -vp 2222 host` "2222", never the host
      (source.sh:62). Config: nested Includes, `Host=name`, quoted names and trailing `# comments` are misread
      (source.sh:9-28). Walk a bundle's letters; recurse, split on blanks or "=", honor quotes and #.
- [x] **network: kill on a shared port signals the first process only** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): `nginx +1`
      keeps only the first pid of ss's list (source.sh:103, actions.sh:35): the other lived on, and the question does
      not say so. Keep every pid and name them in the question.
- [x] **firewall: enable and deleting a rule do not warn about the ssh session** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34):
      Denying a profile warns when it covers this session's port; `ufw --force enable` and `--force delete` skip that,
      and --force skips ufw's own warning (modules/firewall/actions.sh:199). Reuse the check.
- [x] **docker: run with a command breaks images with an ENTRYPOINT** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): `log --oneline`
      for alpine/git runs `docker run ... alpine/git sh -c 'log --oneline'` (modules/docker/actions.sh:171). Use
      `--entrypoint sh IMAGE -c CMD`, as the empty command does.
- [x] **tests: failures leaves out a run whose events end mid-line** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): `jq -rs` loses the
      file on one bad line (modules/tests/source.sh:82), so an interrupted run shows its failures in runs but not
      there. `jq -nR '[inputs | fromjson?]'`, as _outcomes does.
- [x] **actions that fail without a word** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): Silent without notify: capture open; github
      browser, settings and web; network open; repos browse (no origin: prints it and returns 0); youtube browser;
      todos done and wip ("the file changed; reload" reaches only the log); audit done, wip, wont-do and reopen. Add
      notify and a non-zero exit, and a test that asks notify of silent actions.
- [x] **copying says "copied 3" where rows carry an id** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): The note shows the copy
      action's argument (lib/callback.sh:634-650): an entry's number in transcript; by reading also history,
      clipboard, notifications, snippets and trash. Let an action give its note's text, or pass the shown field.
- [x] **tasks: picks are lost, and the note row can be picked** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): A pick from a
      repository outside ghq and FZX_TASKS_ROOTS shows nowhere else, nor as picked there (source.sh:208-233). ctrl-t
      or enter on an empty list's note appends blank lines to the state files, which the menu then counts: the guards
      test for "-" and the id is empty now (actions.sh:190-206).
- [x] **fzx keys lists fzx's own keys as free** (p2) [bug] (added 2026-12-31) (done 2026-12-31 21:34): Run by hand the page has no fzx
      section: f1, f2, alt-o, alt-0 and others are under "free" (lib/keys.sh:269). Also `fzx keys KEY` prints the
      whole page, and `fzx keys nope` and `--bogus` exit 0. Add the FZX_KEYS rows (keybindings::fzx_binds), filter to
      the keys named, refuse the rest.
- [x] **zsh and bash: a file named -n is inserted as a switch** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): Making a path relative
      turns /dir/-n into -n (fzx-format, fzx-bash-format): `rm ` and alt-f gives `rm -n`. Prefix ./ when the result
      starts with "-". Also `ghs "-language:go x"` needs --query="$*".
- [x] **shell: dump files are left behind, and two dumps collide** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): dump.tsv.$$ and its
      like (modules/shell/dump.zsh, keybindings/dump.zsh): 26 left in ~/.local/state/fzx/shell, and $$ is the same in
      two background dumps of a shell ("mv: cannot stat"). A unique name, cleanup, and a gc sweep.
- [x] **files: replace applies twice to hard links** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): foo to foobar over two names of
      one inode gives foobarbar, and undo restores half (modules/files/actions.sh:106-130). Skip a device:inode
      already done.
- [x] **git: settings and names that break lists and previews** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): log.showSignature=true
      adds a row without an id per commit (--no-show-signature); grep.column=true puts the column in the text
      (--no-column); a branch named as a tag shows the tag in the preview, ctrl-o and alt-H, and alt-B fails (pass
      refs/heads/NAME); a failing `git status` reads as "the work tree matches HEAD" (source.sh:202); dropping names
      with a tab in clean likely removes nothing (read only).
- [x] **columns padded by bytes or characters, not cells** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): design.md: padding counts
      screen cells. Non-ASCII names shift the columns in gpg (source.sh:67, which can also cut a character), i3, logs,
      ssh and git's author (source.sh:129); by reading displays, audio and kdeconnect. A log name over 28 and gpg's
      brainpoolP256r1 overflow too. cell_pad, or one bash helper.
- [x] **empty lists still blank** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): Nothing, or the header alone: systemd:failed (the
      healthy state), logs:units, audio:streams, ps --ppid without children, network:wifi and routes, claude:own and
      active, sessions, nvim, tmux --prefix, transcript, music, torrents, repl jq, cron:user, bluetooth. fzx::or_note,
      and one test over every mode with empty tools (test/nvim.bats:118 asserts the blank).
- [x] **clicks on some column headers do nothing** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): A sort needs column= when its name
      is not the header's: AGE in pass, clipboard, notifications and trash, PROGRAM in notifications. Newest first is
      also AGE down in some modules and up in repos and logs. Test that every sorted header maps back to its sort.
- [x] **URLs lose a closing bracket that is theirs** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): `.../Foo_(bar)` is cut in capture
      (source.sh:210) and in clipboard's alt-O (source.sh:30). Strip a closing bracket only when the URL has no
      opening one.
- [x] **numeric settings with a unit fail with raw bash errors** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): FZX_LOG_MAX_KB=1M
      stops fzx, FZX_CACHE_MAX_AGE_DAYS=7d and --float=45.5% print arithmetic errors, and 0 days likely removes
      nothing (gc.sh:53). One check after the config is loaded, with a warning and the default.
- [x] **settings that do not reach everything** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): `fzx preview` loads no config, so
      FZX_PREVIEW_TEXT and VIEWERS in config.sh are ignored, and they are missing from docs/settings.md;
      FZX_RESIZE_SETTLE_MS runs from a tmux hook and cannot be set (read only); FZX_STATS=0 for one module silences
      every later screen (exported, lib/run.sh:253); `--resume=SID --query Q` drops Q; `--border="rounded"` and
      `--border none` in FZF_DEFAULT_OPTS are misread (_border_full).
- [x] **preview: blank or misleading previews** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): An mp3 without a tag and a scanned PDF
      are blank; fifos and /proc files say "empty file"; gzip without an extension is hex-dumped; foo.tar.gz.sha256
      and .asc are taken for archives (lib/preview.sh, `*.tar.*`). FZX_PREVIEW_DEBUG=1 on a one-line JSON over 1 MB
      takes 44 s.
- [x] **fzx:history: an entry with an empty date breaks the list** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): _fm_ago
      (modules/fzx/source.sh:7) on an empty `at` file: "arithmetic syntax error"; whether the rows after it are lost
      is unsure. Take a non-numeric one as 0.
- [x] **ps: long user names, and children of kthreadd** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): `-o user` cuts names over 8 to
      systemd+ (source.sh:133): user:32 and a computed width. `--ppid 2` lists nothing, as the kernel-thread filter
      applies to it too.
- [x] **network: routes, mDNS names and wifi** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): `blackhole PREFIX`, `unreachable`,
      `local` and nexthop lines show the type as the destination (source.sh:159); avahi's escaped UTF-8 is garbled
      (source.sh:258: LC_ALL=C); connect ignores the access point picked for a saved network, and rescan hides a
      failure (actions.sh:52).
- [x] **gpg: a failed export empties the clipboard** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): `gpg --export | fzx::clip`
      (actions.sh:20) copies nothing over what was there; notifications actions.sh:46 has the same shape. Copy only
      what succeeded.
- [x] **pass: linked entries and folders are missing** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): `find -H ... -type f`
      (source.sh:49, manifest.sh:15); pass itself follows them: find -L.
- [x] **ssh: smaller gaps** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): IPv6 addresses in known_hosts are listed as hosts; sending
      a local file named a:b.txt is taken for a remote one (prefix ./); a failed connection closes its tmux window
      before the error can be read: keep it until a key on exit 255.
- [x] **systemd: an overdue timer reads "in 10m"** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): source.sh:17 takes the absolute
      value of the next run. Say "due". cron also calls cronie's random ranges (`0~30`) invalid.
- [x] **tmux: rename runs what is typed as a format** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): `#S` expands and `#(cmd)` starts
      a command (modules/tmux/actions.sh:200-204): pass it through fzx::tmux_literal. tmux-env: running a binding on
      `;` does nothing and reports success (actions.sh:60: escape the last ;).
- [x] **nvim: unmodified buffers previewed as unsaved changes** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): Any buffer without a
      file goes through _preview_text (preview.sh:18, :40-46), so terminals and untouched new files get the label.
- [x] **sessions, claude, transcript: smaller bugs** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): sessions: a line break in an
      argument splits the row (source.sh:100-102), and a copy of a live session may use an old query (read only).
      claude: a session without a title shows its prompt uncut (preview.sh:148: IFS tab drops the empty field).
      transcript: completion offers entry numbers, and another project's newest session is shown without naming it.
- [x] **tasks: make targets that are not there, and files that do not parse** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): `::=`,
      `&:`, escaped colons and define blocks are listed as targets, and included files are not read (source.sh:84-95);
      backslashes from jq's @tsv stay doubled; a justfile, package.json or TOML with a syntax error reads as "no tasks
      here".
- [x] **applications: desktop files read in two ways** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): The list strips CR and allows
      `Key = value`; launching, alt-Y and the preview do not (preview.sh:83-98), so alt-Y copies an empty line and
      says it copied. One reader.
- [x] **clipboard, snippets, fonts, colors, browser, man, torrents: small bugs** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00):
      clipboard: pick with one id gone succeeds, 8-bit control characters reach the row. snippets:history: a file with
      a short name ends the list. fonts: alt-Y copies a file per face. colors:256: a color may be named + or 214.
      browser: a tab in a folder's title shifts the columns. man:content: a bad regex reads as no match. torrents:
      tracker errors show only in the preview.
- [x] **todos: files with CRLF** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): The CR stays in section names and plain titles, so in
      ids and pasted text, and the done tag goes after it. A TODO.md without a "## " heading also lists as "no TODO.md
      here".
- [x] **repos, github: remote URLs parsed in two ways** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): repos::url keeps the ssh port
      and a token, and leaves git:// alone (actions.sh:58-70); github::remote_repo takes notgithub.com for GitHub and
      refuses ssh.github.com:443 (issues.sh:13-20). One parser.
- [x] **paths: ~ is put for a directory that only starts like home** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): /home/nicholas2/x
      shows as ~2/x in dirs (source.sh:184); repos source.sh:109 and the `${x/#$HOME/\~}` form in many files do the
      same. One helper with the / boundary.
- [x] **keybindings, keys_outside: bindings misread** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): alacritty's single-quoted strings
      are ignored, and an i3 variable that starts another's name is expanded first ($m in $mod), in
      lib/keys_outside.sh; "bound to" is empty for a macro with a backslash (keybindings preview.sh:15-32, awk -v).
- [x] **shell: secrets the pattern misses, and a function cut at a }** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00):
      FZX_SHELL_SECRETS misses API_KEYS, GH_PAT, PASSPHRASE and passwords in URLs, which show in the preview and go to
      dump.tsv. A function with a lone } in a heredoc is cut there (preview.sh:134).
- [x] **rows: a trailing space in a name is dropped** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): `trail ` lists as `trail`, and
      preview-item finds no such item (lib/rows.sh, word and field). Trim only lists split on blanks.
- [x] **CLI: wrong names and extra words pass silently** (p3) [bug] (added 2026-12-31) (done 2027-01-01 00:00): `fzx bench nope` exits 0 and
      keeps the name in --report; `fzx stats --module nope`, `help --bogus`, `config git extra` exit 0; `fzx debug
      tail nosuch` waits for ever; `fzx config git:log` is not found. Also bench's "cold" runs 2 and 3 read the
      persistent cache (browser:history 609, 290, 332 ms).
- [x] **perf: slow lists and previews, what is left** (p3) [perf] (added 2026-12-31) (done 2027-01-01 01:02): audit:runtimes 3 s (audit's own time),
      menu:list 1 s (a process or more per module), colors:presets' preview 0.4 s. Done by 2027-01-01: tests (test-progress 2.4.1:
      runs 0.4 s, flaky 2.7 s once its runs are kept), the previews of displays (0.3 s) and colors:claude (0.2 s).
      Left as they are: audit:runtimes is audit's own time, the menu shows its kept list at once in a session, presets takes 0.34 s.
- [x] **trash, clipboard: each preview reads the whole store again** (p2) [perf] (added 2026-12-31) (done 2027-01-01 00:14): trash runs
      `trash-list -a --json` over every volume per cursor move (about 0.3 s, up to 5 s on a slow share;
      source.sh:16-18); clipboard reads the whole `clipd history --json` (476 KB here; preview.sh:16). Preview from
      what the source read.
      clipboard still reads clipd each time (0.1 s): no list of copies is written to disk.
- [x] **test: a few files take most of the time** (p3) [test] (added 2026-12-31) (done 2027-01-01 01:02): Of a 1054 s run: theme.bats 163 s
      (palette rows 56 s), actions 109 s, menu 94 s, reserved-keys 82 s, one bench test 49 s. Split theme.bats for the
      parallel run.
      Not split (bats runs a file's tests side by side already): `untraced` in test_helper.bash leaves out bats' trace of every command.
- [x] **test: actions no test mentions** (p3) [test] (added 2026-12-31) (done 2027-01-01 01:02): displays save, audio previous, tmux
      theme-main and sandbox clear first; then applications copy-exec, repos browse, youtube browser, fonts copy and
      copy-files, the copy actions of audio, bluetooth, keybindings, sandbox and workspaces; kdeconnect's recent sort,
      tmux-env's short toggle.
      Most had one by now; added displays save, audio previous, tmux theme-main, sandbox clear, repos browse, youtube browser, tmux-env short.
- [x] **docs and dead code** (p3) [docs] (added 2026-12-31) (done 2027-01-01 01:02): design.md says tmux's commands and options are not
      listable, and its module table lacks ps kernel, git reset, todos icons, shell recheck, allow, issues and
      matches; glyphs' components.tsv:11 holds the glyph itself where \uEB99 was meant; doctor --help says bash 5, the
      code needs 5.1. Without a caller: fzx::help_topics, fzx::key_hints.
      The two functions were gone already.
- [x] **repos, claude: the previews show a token in a remote's URL** (p2) [bug] (added 2026-12-31) (done 2027-01-01 00:14): Both print
      `git remote get-url origin` as it is (modules/repos/preview.sh:14, modules/claude/preview.sh:67), so
      `https://TOKEN@host/...` is on the screen. Leave the user and password out (fzx::remote_web does).
- [x] **shell: secrets in aliases, functions and token-only URLs are not masked** (p3) [bug] (added 2026-12-31) (done 2027-01-01 01:02): A
      password in a URL is masked in parameters and zstyles only, and `https://TOKEN@host` in neither.
      Only the secret itself is replaced there; a value that is a variable or a command stays.
- [x] **notifications, trash: control characters are not cleaned, URLs lose a closing bracket** (p3) [bug] (added
      2026-12-31) (done 2027-01-01 01:02): `[\\x00-\\x1f\\x7f-\\x9f]` matches nothing in jq (modules/notifications/source.sh:21,
      modules/trash/source.sh:31; clipboard writes `\u0000`), and notifications' `link` is the one clipboard had.
- [x] **browser: a Chrome bookmark's backslashes are doubled** (p3) [bug] (added 2026-12-31) (done 2027-01-01 01:02): `@tsv` escapes them
      (modules/browser/source.sh:111); tasks' `row` does not.
- [x] **previews: a name that ends in a blank is not found** (p3) [bug] (added 2026-12-31) (done 2027-01-01 01:02): fzf trims `{1}`; `{s1}`
      keeps the blank, as the actions have it (lib/opts.sh:659). The previews pass `{1}` (modules/files/module.sh:87).
- [x] **columns padded by characters in the other modules** (p3) [bug] (added 2026-12-31) (done 2027-01-01 01:02): fonts, firewall and docker
      still pad with printf or length(); fzx::cell_pad, cell_pad (awk) and FZX_JQ_CELLS are there for it.
      docker: networks only, its other names are ASCII.
- [x] **stdin and dirs:all: nothing to show without a word** (p3) [bug] (added 2026-12-31) (done 2027-01-01 01:02): `stdin` with nothing piped
      in is blank; `dirs:all` fails without a message when the home directory has no directories.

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

## Completed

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
