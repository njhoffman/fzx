# fzx

fzf module manager in bash. Design, process model and module contract: `docs/design.md` (read it before
changing lib/ or adding a module; a new module follows its "New-module checklist").

## Commands

- `just test`: full suite, in parallel with GNU parallel installed (4 jobs, to keep the CPU cool; `FZX_TEST_JOBS=N` for N),
  through ~/.shell's test-progress when present (`TEST_PROGRESS_MODE=pane|events`);
  `bats test/<file>.bats` for one area
- `just test-live`: docker and systemd against the real daemon and user manager (test/live.bats; it makes
  and removes fzx-live-* containers, volumes, networks and a user unit; skipped by `just test`)
- `just lint`: shellcheck over every bash file (keep it clean; CI runs it); `.bats` files are not linted
- `bin/fzx -m <module> --dry-run`: the resolved fzf command
- `bin/fzx config -m <module>`: resolved config layers, keys, colors, settings
- `bin/fzx doctor`: fzf, tmux and the optional tools; whether the installed man page and completions are current
- `bin/fzx preview <path>[:line]`: a file as previews draw it (`FZX_PREVIEW_DEBUG=1`: which detector and renderer)
- `just install`: symlink `bin/fzx` into ~/.local/bin and `man/fzx.1` into ~/.local/share/man/man1;
  `shell/fzx.zsh`: zsh widgets (source from zshrc); `shell/fzx.bash`: bash's (bashrc); both source
  `shell/complete-target.sh`, the `**<TAB>` mapping
- `just man`: regenerate `man/fzx.1` from the help's spec (`lib/help.sh`) and the modules (after changing either;
  test/manpage.bats checks it); `just readme`: the README's `fzx --help` block (test/usage.bats checks it)
- `lib/help.sh`: the one spec behind `fzx --help`, `fzx COMMAND --help`, `fzx help TOPIC`, the man page, the README
  block and both completions (help-format v1; test/usage.bats checks layout, speed and the completion data)
- `just settings`: regenerate `docs/settings.md` from the config files (after changing a setting; test/settings.bats)
- `bin/fzx completion zsh|bash`: the completions (lists come from `fzx _complete` at completion time)
- `FZX_LOG_LEVEL=debug` then `bin/fzx debug tail`: callbacks, their durations and the fzf actions they return
- `bin/fzx debug attach` (or `debug state` / `debug send ACTION`): inspect and drive the fzf on screen

## Conventions

- Module scripts define `<module>::<fn>` functions and end with a `[[ "${BASH_SOURCE[0]}" == "$0" ]]` guard
  so they are importable and runnable on their own.
- Bind strings are built with `fzx::cb <verb>`; logic lives behind `fzx _cb`, never inline in binds.
- Key bindings use `fzx::bind <key> <action> <description>` so they appear in the f1 help.
- `fzx _cb preview` runs on every focus change: keep its load path minimal (core, log, session, config).
- Previews draw no underlines (they pull the eye; the sorted column's dim dashed one is the exception in
  lists) unless the underline is the content, as in the colors module's attribute samples.
- A source's or preview's temporary files come from `fzx::mktemp` (fzf kills reloads; gc removes what they leave).
- Functions returning through a variable name prefix their locals with `_`.
- Tests are isolated through `setup_fzx` (runtime, state, config and cache dirs under `$BATS_TEST_TMPDIR`).
- Verify UI changes live in a detached tmux server (`tmux -L <name>`); drive popups through the session's
  `fzf.sock`, since `send-keys` only reaches the pane underneath.
- Live checks that need an attached client (popups) must not use `script ... < /dev/zero`: it floods the client
  with NUL (ctrl-space) keystrokes and once pegged the CPU until a hard reboot. Attach from a second detached
  server (`tmux -L outer new-session -d "env -u TMUX tmux -L <name> attach"`) and run the whole check under
  `systemd-run --user --wait --pipe --collect -p CPUQuota=50% -p MemoryMax=1G -p RuntimeMaxSec=60`, so the
  cgroup, daemonized tmux servers included, is killed when it ends. Keep the runtime dir path short: the
  fzf.sock path must stay under 108 characters.

## Roadmap and known issues

`TODO.md`. Its open items are shown at session start (SessionStart hook in `.claude/settings.local.json`)
and on demand with `/todo [section]`; both use `~/.shell/scripts/todo-status`. `/todo-pop` picks items
in a tmux popup (`fzx -m todos --paste`, this repo's todos module) and pastes them into the prompt. Tick
items off as they land.
