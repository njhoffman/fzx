default:
    @just --list

# test-progress (~/.shell) shows the run live and keeps it (~/.local/state/test-progress); without it, plain
# bats. TEST_PROGRESS_MODE=pane|events|bar|plain picks its view
tp := if path_exists(home_directory() / ".shell/scripts/test-progress") == "true" { home_directory() / ".shell/scripts/test-progress run --" } else { "" }

# run the bats test suite, 4 files at once when GNU parallel is installed (bats -j needs it; moreutils' parallel is
# another program): every core for a quarter of an hour throttled the CPU at 100C. FZX_TEST_JOBS=N: N at once, 1 serially
test *ARGS:
    #!/usr/bin/env bash
    set -euo pipefail
    jobs="${FZX_TEST_JOBS:-4}"
    if ((jobs > 1)) && parallel --version 2> /dev/null | grep -q '^GNU parallel'; then
      exec {{ tp }} bats --jobs "$jobs" {{ ARGS }} test
    fi
    exec {{ tp }} bats {{ ARGS }} test

# docker and systemd against the real daemon and user manager (test/live.bats; skipped in `just test`):
# makes and removes a container, volume, network and user unit named fzx-live-*
test-live *ARGS:
    FZX_TEST_LIVE=1 bats {{ ARGS }} test/live.bats

# time every module's rows and first preview, cold (bench.tsv; fzx -m fzx:times shows them): just bench git ps
bench *ARGS:
    bin/fzx bench {{ ARGS }}

# shellcheck every bash file, executable components.tsv tables included (.bats files excluded: their
# idioms trip most checks)
lint:
    #!/usr/bin/env bash
    set -euo pipefail
    # a missing linter is not a lint failure: say what to install instead of xargs' exit 127
    if ! command -v shellcheck > /dev/null; then
      echo "just lint: shellcheck is not installed (apt install shellcheck, or https://github.com/koalaman/shellcheck)" >&2
      exit 2
    fi
    files=()
    while IFS= read -r -d '' f; do
      case "$f" in
        # reference material (untracked), not fzx's code
        resources/*) ;;
        *.sh | *.bash | bin/fzx) files+=("$f") ;;
        */components.tsv) [[ -x "$f" ]] && files+=("$f") ;;
      esac
    done < <(git ls-files -z --cached --others --exclude-standard)
    # batches across every core: one shellcheck over all of them took two minutes, each file re-reading what it
    # sources (xargs exits 123 when any batch finds something, so CI still fails)
    # the step's command line and a closing line, so the log is never empty (test-progress names the step by it)
    echo "shellcheck ${#files[@]} files, 8 at a time on $(nproc) cores"
    printf '%s\0' "${files[@]}" | xargs -0 -P "$(nproc)" -n 8 shellcheck
    echo "no findings in ${#files[@]} files"
    # bats files are not shellchecked: their && lists of checks that cannot fail (test/lint-and.py)
    echo "lint-and test/*.bats"
    python3 -I test/lint-and.py
    echo "no && checks without || false"

# write CHANGELOG.md's link references from its version headings (after opening a version's section;
# test/usage.bats fails when they are out of date)
changelog-links:
    #!/usr/bin/env bash
    set -euo pipefail
    docs/changelog-links.sh > CHANGELOG.md.new && mv CHANGELOG.md.new CHANGELOG.md

# regenerate the colors module's base16 presets from a checkout of base16-fzf
# (https://github.com/tinted-theming/base16-fzf)
presets DIR:
    bash modules/colors/presets-gen.sh {{ DIR }} > modules/colors/presets.tsv

# print the resolved fzf command for a module
dry-run MODULE *ARGS:
    bin/fzx -m {{ MODULE }} --dry-run {{ ARGS }}

# write man/fzx.1 from the help's spec and the modules (test/manpage.bats fails when it is out of date)
man:
    bin/fzx _man > man/fzx.1

# write the README's usage block (`fzx --help`, between its fzx-help markers) from the help's spec
# (test/usage.bats fails when it is out of date)
readme:
    #!/usr/bin/env bash
    set -euo pipefail
    block="$(bin/fzx _readme)"
    awk -v block="$block" '/<!-- fzx-help:start -->/ { print; print block; skip = 1; next } /<!-- fzx-help:end -->/ { skip = 0 } !skip' README.md > README.md.new
    mv README.md.new README.md

# write docs/settings.md from the config files (test/settings.bats fails when it is out of date)
settings:
    docs/settings-gen.sh > docs/settings.md

# symlink bin/fzx into ~/.local/bin (or $XDG_BIN_HOME) and man/fzx.1 into ~/.local/share/man/man1 (or
# $XDG_DATA_HOME's); refuses to replace anything that is not a symlink
install:
    #!/usr/bin/env bash
    set -euo pipefail
    src="$(pwd -P)/bin/fzx"
    dest="${XDG_BIN_HOME:-$HOME/.local/bin}/fzx"
    mkdir -p "${dest%/*}"
    if [[ -e "$dest" && ! -L "$dest" ]]; then
      echo "install: $dest exists and is not a symlink; remove it first" >&2
      exit 1
    fi
    ln -sfn "$src" "$dest"
    echo "$dest -> $src"
    man_src="$(pwd -P)/man/fzx.1"
    man_dest="${XDG_DATA_HOME:-$HOME/.local/share}/man/man1/fzx.1"
    mkdir -p "${man_dest%/*}"
    if [[ -e "$man_dest" && ! -L "$man_dest" ]]; then
      echo "install: $man_dest exists and is not a symlink; remove it first" >&2
      exit 1
    fi
    ln -sfn "$man_src" "$man_dest"
    echo "$man_dest -> $man_src"
    echo "zsh widgets: add 'source $(pwd -P)/shell/fzx.zsh' to your zshrc"
    echo "bash widgets: add 'source $(pwd -P)/shell/fzx.bash' to your bashrc (after fzf's)"
