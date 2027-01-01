#!/usr/bin/env bats
# the todos module over fixture TODO.md files

load test_helper

TODOS="$(readlink -f "$BATS_TEST_DIRNAME/../modules/todos")"

setup() {
  setup_fzx
  export TODO_TODAY=2026-10-26 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  # the done action's time; done items are recent since 2026-10-26 08:00 (in place of the boot)
  export FZX_TODOS_NOW="2026-10-26 09:15" FZX_TODOS_SINCE="$(date -d '2026-10-26 08:00' +%s)"
  # an untagged done item is dated by its file: the fixtures' are from before then
  touch_old() { touch -d '2026-10-01 12:00' "$@"; }
  # no Claude Code claims (the real todo-claims reads the user's store); the claims test stubs one
  export FZX_TODOS_CLAIMS=""
  # category names, not the icons toggle's icons (on when FZX_TOGGLES is unset; its own tests turn it on)
  export FZX_TOGGLES=""
  P="$BATS_TEST_TMPDIR/proj"
  Q="$BATS_TEST_TMPDIR/other"
  mkdir -p "$P/sub" "$Q"
  git init -q "$P" && git init -q "$Q"
  cat > "$P/TODO.md" << 'EOF'
# Project

Categories: module

## 1. Roadmap: what comes next

- [ ] **Low thing.** (p3) [chore] tidy up
- [ ] **Urgent bug.** (p1) [bug]: it breaks
      when run twice

      ```
      - [ ] **Not an item.** (p1) [bug] inside a fence
      ```
- [x] **Shipped.** (p1) [feature] done already
- [ ] **Late.** (p2) [feature] (due 2026-10-01) overdue
- [ ] **New module.** [module] no priority given

## 2. Later

- [ ] **Someday: maybe.** (p2) [feature] a colon in the title
EOF
  printf '## Stuff\n\n- [ ] **Other repo item.** (p1) [bug] x\n' > "$Q/TODO.md"
  touch_old "$P/TODO.md" "$Q/TODO.md"
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/usr/bin/env bash\n[[ "$1" == list ]] && printf "%%s\\n" "%s" "%s"\n' "$P" "$Q" > "$BATS_TEST_TMPDIR/bin/ghq"
  chmod +x "$BATS_TEST_TMPDIR/bin/ghq"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  # the machine's dotbare repository and repositories under ~ stay out
  export FZX_TODOS_DOTBARE_DIR="" FZX_TODOS_HOME_REPOS=0
}

plain() { sed 's/\x1b\[[0-9;:]*m//g'; }
# the printable line (field 3) of each row
lines_of() { (cd "$1" && FZX_MODE="${2:-here}" "$TODOS/source.sh") | cut -f3; }

@test "here: open items by urgency, the fence skipped, categories from the Categories line" {
  run lines_of "$P/sub"
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 5 ]
  [ "${lines[0]}" = 'TODO.md:15 ☐  (P2) [feature] Late [due 2026-10-01]' ]
  [ "${lines[1]}" = 'TODO.md:8 ☐  (P1) [bug] Urgent bug' ]
  [ "${lines[2]}" = 'TODO.md:16 ☐  (P2) [module] New module' ]
  [ "${lines[3]}" = 'TODO.md:20 ☐  (P2) [feature] Someday: maybe' ]
  [ "${lines[4]}" = 'TODO.md:7 ☐  (P3) [chore] Low thing' ]
}

@test "done toggle adds completed items last; file order sorts by line" {
  FZX_TOGGLES=done run lines_of "$P"
  [ "${#lines[@]}" -eq 6 ]
  [ "${lines[5]}" = 'TODO.md:14 ☑  (P1) [feature] Shipped' ]
  FZX_SORT=file run lines_of "$P"
  [[ "${lines[0]}" == 'TODO.md:7 '* && "${lines[4]}" == 'TODO.md:20 '* ]]
}

@test "all: every repository's TODO.md, labelled by repository" {
  run lines_of "$BATS_TEST_TMPDIR" all
  [ "${#lines[@]}" -eq 6 ]
  [[ "$output" == *'other/TODO.md:3 ☐  (P1) [bug] Other repo item'* ]]
  [[ "$output" == *'proj/TODO.md:8 ☐  (P1) [bug] Urgent bug'* ]]
}

# the computed table's mode rows, from a directory: "name description" per mode
modes_of() { (cd "$1" && FZX_MODULE_DIR="$TODOS" FZX_ARGS_Q="${2:-}" "$TODOS/components.tsv") | awk '$1 == "mode" { print $2 }' | tr '\n' ' '; }

@test "child modes: one per TODO.md below the project, named for its directory, between here and all; each its own file" {
  mkdir -p "$P/sub/deep" "$P/vendor/x" "$P/a/docs" "$P/b/docs" "$P/c/all"
  printf '## Sub\n\n- [ ] **Sub item.** (p2) [bug] x\n' > "$P/sub/deep/TODO.md"
  printf '## Vendored\n\n- [ ] **Vendored item.** (p1) [bug] x\n' > "$P/vendor/x/TODO.md"
  local d
  for d in a/docs b/docs c/all; do printf '## D\n\n- [ ] **In %s.** (p2) [bug] x\n' "$d" > "$P/$d/TODO.md"; done
  printf 'vendor/\n' > "$P/.gitignore"
  git -C "$P" add sub/deep/TODO.md
  # tracked or not; .gitignore'd left out; a taken name gets its parent's in front
  [ "$(modes_of "$P/sub")" = "here docs b-docs c-all deep all " ]
  # a child mode is that file alone, shown as here shows its file
  run bash -c "cd '$P/sub' && FZX_MODE=deep '$TODOS/source.sh' | cut -f3"
  [ "$output" = 'TODO.md:3 ☐  (P2) [bug] Sub item' ]
  # --dir: the children of that directory's project (the module's arguments, FZX_ARGS_Q)
  [ "$(modes_of "$Q" "--dir $(printf %q "$P")")" = "here docs b-docs c-all deep all " ]
  [ "$(modes_of "$Q")" = "here all " ]
  # every row for the man page: none of a directory's
  [ "$(cd "$P" && FZX_COMPONENTS_ALL=1 FZX_MODULE_DIR="$TODOS" "$TODOS/components.tsv" | awk '$1 == "mode" { print $2 }' | tr '\n' ' ')" = "here all " ]
}

@test "child modes: outside a repository, a walk below the directory (fd or find), hidden directories and depth limited" {
  local D="$BATS_TEST_TMPDIR/plain"
  mkdir -p "$D/a" "$D/.hidden" "$D/1/2/3/4/5"
  printf '## A\n\n- [ ] **A item.** (p2) [bug] x\n' > "$D/a/TODO.md"
  printf '## H\n\n- [ ] **Hidden item.** (p2) [bug] x\n' > "$D/.hidden/TODO.md"
  printf '## Deep\n\n- [ ] **Too deep.** (p2) [bug] x\n' > "$D/1/2/3/4/5/TODO.md"
  # no project (a TODO.md, CLAUDE.md or VERSION in the directory itself): no child modes
  [ "$(modes_of "$D")" = "here all " ]
  local f
  for f in TODO.md CLAUDE.md VERSION; do
    touch "$D/$f"
    [ "$(modes_of "$D")" = "here a all " ]
    [ "$(modes_of "$Q" "--dir $(printf %q "$D")")" = "here a all " ]
    # not one of a directory above
    [ "$(modes_of "$D/1")" = "here all " ]
    rm "$D/$f"
  done
  # the dotbare repository is not one either, even where git finds it from its work tree
  git init -q "$D"
  [[ "$(modes_of "$D")" == *" a "* ]]
  [ "$(FZX_TODOS_DOTBARE_DIR="$D/.git" modes_of "$D")" = "here all " ]
  rm -rf "$D/.git"
  touch "$D/VERSION"
  # find's walk, without fd
  mkdir -p "$BATS_TEST_TMPDIR/nofd"
  local t
  for t in bash awk sed cut sort realpath xargs find git cat date wc tr head mkdir rm grep stat dirname basename readlink env; do
    ln -sf "$(type -P "$t")" "$BATS_TEST_TMPDIR/nofd/$t"
  done
  [ "$(PATH="$BATS_TEST_TMPDIR/nofd" modes_of "$D")" = "here a all " ]
  run bash -c "cd '$D' && FZX_MODE=a '$TODOS/source.sh' | cut -f3"
  [ "$output" = 'TODO.md:3 ☐  (P2) [bug] A item' ]
}

@test "row columns: category and project as wide as their longest entry, a project cut at 28" {
  # the longest category is feature (7), the longest project Roadmap (7): no fixed 8 and 28
  run bash -c "cd '$P' && NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  [ "$status" -eq 0 ]
  printf '%s\n' "${lines[@]}" | grep -qxF '☐  P3  chore    Roadmap  Low thing'
  printf '%s\n' "${lines[@]}" | grep -qxF '☐  P2  feature  Later    Someday: maybe'
  # a heading over 28 characters is cut to 27 and "~", and the column is that wide
  printf '\n## %s\n\n- [ ] **Long one.** (p2) [docs] x\n' "$(printf 'w%.0s' {1..40})" >> "$P/TODO.md"
  run bash -c "cd '$P' && NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  printf '%s\n' "${lines[@]}" | grep -qxF "☐  P2  docs     $(printf 'w%.0s' {1..27})~  Long one"
  printf '%s\n' "${lines[@]}" | grep -qxF "☐  P3  chore    $(printf "%-28s" Roadmap)  Low thing"
}

@test "icons toggle: on by default, an icon per category, any other category the * icon; off or without nerd icons, the names" {
  local bug feature module other
  bug="$(printf '\U000F00E4')" feature="$(printf '\U000F0674')" module="$(printf '\U000F0431')" other="$(printf '\U000F04FC')"
  # unset FZX_TOGGLES: the components' defaults, icons on
  run bash -c "cd '$P' && unset FZX_TOGGLES && NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  [ "$status" -eq 0 ]
  printf '%s\n' "${lines[@]}" | grep -qxF "☐  P1  $bug  Roadmap  Urgent bug"
  printf '%s\n' "${lines[@]}" | grep -qxF "☐  P2  $feature  Later    Someday: maybe"
  printf '%s\n' "${lines[@]}" | grep -qxF "☐  P2  $module  Roadmap  New module"
  # the copied line keeps the name
  run bash -c "cd '$P' && FZX_TOGGLES=icons NO_COLOR=1 '$TODOS/source.sh' | cut -f3"
  [[ "$output" == *'(P1) [bug] Urgent bug'* ]]
  # a category with no icon of its own (from the Categories line) takes the "*" icon
  sed -i 's/^Categories: module$/Categories: module ux/; s/\[chore\] tidy up/[ux] tidy up/' "$P/TODO.md"
  run bash -c "cd '$P' && FZX_TOGGLES=icons NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  printf '%s\n' "${lines[@]}" | grep -qxF "☐  P3  $other  Roadmap  Low thing"
  # a user's icon for a category
  mkdir -p "$FZX_CONFIG_DIR/modules/todos"
  printf 'FZX_TODOS_CATEGORY_ICONS[bug]=B\n' > "$FZX_CONFIG_DIR/modules/todos/config.sh"
  run bash -c "cd '$P' && FZX_TOGGLES=icons NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  printf '%s\n' "${lines[@]}" | grep -qxF "☐  P1  B  Roadmap  Urgent bug"
  # off, or icons other than Nerd Font's: the names
  run bash -c "cd '$P' && FZX_TOGGLES=done NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  printf '%s\n' "${lines[@]}" | grep -qxF '☐  P1  bug      Roadmap  Urgent bug'
  run bash -c "cd '$P' && FZX_TOGGLES=icons FZX_ICONS=unicode NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  printf '%s\n' "${lines[@]}" | grep -qxF '☐  P1  bug      Roadmap  Urgent bug'
}

@test "category colors: one per category, icon or name; todos_category for any other; a user's wins" {
  local feature other
  feature="$(printf '\U000F0674')" other="$(printf '\U000F04FC')"
  sed -i 's/^Categories: module$/Categories: module ux/; s/\[chore\] tidy up/[ux] tidy up/' "$P/TODO.md"
  run bash -c "cd '$P' && FZX_TOGGLES=icons '$TODOS/source.sh' | cut -f2"
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\e[38;5;114m'"$feature"* ]]
  [[ "$output" == *$'\e[36m'"$other"* ]]
  # the names take the same colors
  run bash -c "cd '$P' && FZX_TOGGLES= '$TODOS/source.sh' | cut -f2"
  [[ "$output" == *$'\e[38;5;114mfeature'* ]]
  mkdir -p "$FZX_CONFIG_DIR/modules/todos"
  printf 'FZX_COLORS[todos_category_bug]="1;35"\nFZX_COLORS[todos_category]="33"\n' > "$FZX_CONFIG_DIR/modules/todos/config.sh"
  run bash -c "cd '$P' && FZX_TOGGLES= '$TODOS/source.sh' | cut -f2"
  [[ "$output" == *$'\e[1;35mbug'* ]]
  [[ "$output" == *$'\e[33mux'* ]]
}

@test "unpushed: a ticked item its upstream has open is listed first as a green circle until pushed" {
  local g=(git -C "$P" -c user.name=t -c user.email=t@t -c commit.gpgsign=false)
  git init -q --bare "$BATS_TEST_TMPDIR/origin.git"
  "${g[@]}" add TODO.md && "${g[@]}" commit -qm one && "${g[@]}" branch -qM main
  "${g[@]}" push -q -u "$BATS_TEST_TMPDIR/origin.git" main 2> /dev/null
  "${g[@]}" remote add origin "$BATS_TEST_TMPDIR/origin.git" && "${g[@]}" fetch -q origin && "${g[@]}" branch -q -u origin/main
  # pushed already: Shipped is done (left out without the done toggle)
  run bash -c "cd '$P' && NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  [ "$status" -eq 0 ]
  [[ "$output" != *Shipped* ]]
  # ticked here, not committed: first, a green circle; its line says ticked
  sed -i 's/^- \[ \] \*\*Low thing/- [x] **Low thing/' "$P/TODO.md"
  run bash -c "cd '$P' && NO_COLOR=1 '$TODOS/source.sh'"
  [[ "$(cut -f2 <<< "${lines[0]}")" == '●  P3  chore '*'Low thing' ]]
  [[ "$(cut -f3 <<< "${lines[0]}")" == 'TODO.md:7 ☑  (P3) [chore] Low thing' ]]
  [[ "$output" != *Shipped* ]]
  # in color: its own
  run bash -c "cd '$P' && '$TODOS/source.sh' | sed -n 1p | cut -f2"
  [[ "$output" == $'\e[38;5;78m●\e[0m'* ]]
  # committed, not pushed: the same
  "${g[@]}" commit -qam tick
  run bash -c "cd '$P' && NO_COLOR=1 '$TODOS/source.sh' | sed -n 1p | cut -f2"
  [[ "$output" == '●  '*'Low thing' ]]
  # the done toggle: unpushed first, then the open items, then the done ones
  run bash -c "cd '$P' && FZX_TOGGLES=done NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  [[ "${lines[0]}" == '●  '*'Low thing' && "${lines[-1]}" == *Shipped ]]
  # pushed: done; the cache follows the upstream's new commit
  "${g[@]}" push -q 2> /dev/null
  run bash -c "cd '$P' && NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  [[ "$output" != *'Low thing'* && "$output" != *'●'* ]]
  [ "$(head -1 "$FZX_CACHE_DIR/todos/pushed/${P//\//%}%TODO.md")" = "$("${g[@]}" rev-parse origin/main)" ]
  # a ticked item already pushed, moved to another section in a commit not pushed: still done (by its title)
  printf '\n## Completed\n\n- [x] **Shipped.** (p1) [feature] done already\n' >> "$P/TODO.md"
  sed -i '/^- \[x\] \*\*Shipped\.\*\* (p1) \[feature\] done already$/{x;s/^/n/;/^nn$/!{x;d};x}' "$P/TODO.md"
  grep -c 'Shipped' "$P/TODO.md" | grep -qx 1
  "${g[@]}" commit -qam move
  run bash -c "cd '$P' && NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  [[ "$output" != *'●'* ]]
  # the preview says so
  sed -i 's/^- \[ \] \*\*Late/- [x] **Late/' "$P/TODO.md"
  run bash -c "cd '$P' && NO_COLOR=1 '$TODOS/preview.sh' \"\$(NO_COLOR=1 '$TODOS/source.sh' | sed -n 1p | cut -f1)\""
  [[ "$output" == *'finished, not pushed'* ]]
}

@test "unpushed: a file committed for the first time after the list was read: its ticked items show until pushed" {
  local g=(git -C "$P" -c user.name=t -c user.email=t@t -c commit.gpgsign=false)
  git init -q --bare "$BATS_TEST_TMPDIR/origin.git"
  echo x > "$P/other" && "${g[@]}" add other && "${g[@]}" commit -qm one && "${g[@]}" branch -qM main
  "${g[@]}" remote add origin "$BATS_TEST_TMPDIR/origin.git" && "${g[@]}" push -q -u origin main 2> /dev/null
  # not in git yet: its ticked items are done
  run bash -c "cd '$P' && NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  [[ "$output" != *'●'* && "$output" != *Shipped* ]]
  "${g[@]}" add TODO.md && "${g[@]}" commit -qm todo
  run bash -c "cd '$P' && NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  [[ "${lines[0]}" == '●  '*Shipped ]]
  "${g[@]}" push -q 2> /dev/null
  run bash -c "cd '$P' && NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  [[ "$output" != *'●'* && "$output" != *Shipped* ]]
}

@test "completed: items under ## Completed go by their ### section, without its (completed DATE)" {
  printf '\n## Completed\n\n### Widgets and options (completed 2026-12-20)\n\n- [x] **Old widget.** (p2) [feature] (added 2026-12-01) (done 2026-12-02 10:00) x\n' >> "$P/TODO.md"
  run bash -c "cd '$P' && FZX_TOGGLES=done NO_COLOR=1 '$TODOS/source.sh' | grep 'Old widget' | cut -f2"
  [[ "$output" == *'Widgets and options'*'Old widget' ]]
  [[ "$output" != *Completed* && "$output" != *'2026-12-20'* ]]
  run bash -c "source '$TODOS/source.sh'; todos::parse --all '$P/TODO.md' | grep 'Old widget' | cut -f3"
  [ "$output" = 'Widgets and options' ]
}

@test "unpushed: no upstream (or no repository) leaves ticked items done" {
  sed -i 's/^- \[ \] \*\*Low thing/- [x] **Low thing/' "$P/TODO.md"
  run bash -c "cd '$P' && NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  [[ "$output" != *'Low thing'* && "$output" != *'●'* ]]
  rm -rf "$P/.git"
  run bash -c "cd '$P' && NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  [[ "$output" != *'Low thing'* ]]
}

@test "all: one parse for every file, each read afresh (lines, categories, an open item end at its file)" {
  R="$BATS_TEST_TMPDIR/third"
  mkdir -p "$R"
  # after other/TODO.md: an indented first line is not other's last item's (no due date for it), and
  # proj's Categories line (module) is not this file's
  printf '   (due 2026-01-01) not the last file'"'"'s\n## Things\n\n- [ ] **Third item.** (p2) [module] x\n' > "$R/TODO.md"
  printf '#!/usr/bin/env bash\n[[ "$1" == list ]] && printf "%%s\\n" "%s" "%s" "%s"\n' "$P" "$Q" "$R" > "$BATS_TEST_TMPDIR/bin/ghq"
  run lines_of "$P" all
  [ "$status" -eq 0 ]
  printf '%s\n' "${lines[@]}" | grep -qxF 'other/TODO.md:3 ☐  (P1) [bug] Other repo item'
  printf '%s\n' "${lines[@]}" | grep -qxF 'third/TODO.md:4 ☐  (P2) Third item'
  printf '%s\n' "${lines[@]}" | grep -qxF 'proj/TODO.md:16 ☐  (P2) [module] New module'
}

@test "all: the TODO.md files dotbare tracks and those of git repositories directly under ~" {
  local H="$BATS_TEST_TMPDIR/home"
  mkdir -p "$H/.config/tmux" "$H/.config/untracked" "$H/.shell/.git" "$H/notes/.git" "$H/plain"
  printf '## A\n\n- [ ] **Tmux item.** (p2) [feature] x\n' > "$H/.config/tmux/TODO.md"
  printf '## A\n\n- [ ] **Untracked item.** (p2) [feature] x\n' > "$H/.config/untracked/TODO.md"
  printf '## A\n\n- [ ] **Shell item.** (p1) [bug] x\n' > "$H/.shell/TODO.md"
  printf '## A\n\n- [ ] **Plain item.** (p1) [bug] x\n' > "$H/plain/TODO.md"
  git --git-dir="$H/.cfg" init -q
  git --git-dir="$H/.cfg" --work-tree="$H" -C "$H" add .config/tmux/TODO.md
  HOME="$H" FZX_TODOS_DOTBARE_DIR="$H/.cfg" FZX_TODOS_DOTBARE_TREE="$H" FZX_TODOS_HOME_REPOS=1 run lines_of "$BATS_TEST_TMPDIR" all
  [[ "$output" == *'tmux/TODO.md:3 ☐  (P2) [feature] Tmux item'* ]]
  [[ "$output" == *'.shell/TODO.md:3 ☐  (P1) [bug] Shell item'* ]]
  # neither untracked config directories nor plain directories under ~
  [[ "$output" != *Untracked* && "$output" != *Plain* ]]
  [ "${#lines[@]}" -eq 8 ]
  HOME="$H" FZX_TODOS_DOTBARE_DIR="" FZX_TODOS_HOME_REPOS=0 run lines_of "$BATS_TEST_TMPDIR" all
  [ "${#lines[@]}" -eq 6 ]
}

@test "done: items finished since boot come first among the done, bright, undimmed; the done action records the time" {
  export FZX_ICONS=nerd
  # ticked through the action: tagged with the time (FZX_TODOS_NOW), after the since time: recent
  local id
  id="$(cd "$P" && FZX_MODE=here "$TODOS/source.sh" | grep -F 'Low thing' | cut -f1)"
  run "$TODOS/actions.sh" done "$id"
  [ "$status" -eq 0 ]
  [ "$(sed -n 7p "$P/TODO.md")" = '- [x] **Low thing.** (p3) [chore] (done 2026-10-26 09:15) tidy up' ]
  touch_old "$P/TODO.md"
  FZX_TOGGLES=done run lines_of "$P"
  [ "${#lines[@]}" -eq 6 ]
  [ "${lines[4]}" = 'TODO.md:7 ☑  (P3) [chore] Low thing' ]
  [ "${lines[5]}" = 'TODO.md:14 ☑  (P1) [feature] Shipped' ]
  # the recent one: a bright filled box, its title not dimmed; the older one (untagged, its file from before
  # the since time): the outline box, dimmed
  run bash -c "cd '$P' && FZX_TOGGLES=done '$TODOS/source.sh' | cut -f2 | tail -2"
  [[ "${lines[0]}" == $'\e[38;5;36m\U000f0132\e[0m'* && "${lines[0]}" != *$'\e[2mLow thing'* ]]
  [[ "${lines[1]}" == $'\e[2;32m\U000f0135\e[0m'* && "${lines[1]}" == *$'\e[2mShipped'* ]]
  # the preview says when
  run bash -c "'$TODOS/preview.sh' \"\$1\" | sed 's/\x1b\[[0-9;:]*m//g'" _ "$id"
  [[ "$output" == *'☑ completed 2026-10-26 09:15'* && "$output" != *'(done'* ]]
  # tagged before the since time: not recent; a day alone counts as that whole day
  sed -i 's/(done 2026-10-26 09:15)/(done 2026-10-25 23:00)/' "$P/TODO.md"
  touch_old "$P/TODO.md"
  FZX_TOGGLES=done run bash -c "cd '$P' && '$TODOS/source.sh' | cut -f2 | grep -c '38;5;36'"
  [ "$output" = 0 ]
  sed -i 's/(done 2026-10-25 23:00)/(done 2026-10-26)/' "$P/TODO.md"
  touch_old "$P/TODO.md"
  FZX_TOGGLES=done run bash -c "cd '$P' && '$TODOS/source.sh' | cut -f2 | grep -c '38;5;36'"
  [ "$output" = 1 ]
  # an untagged item ticked by hand: recent by when its line changed. Outside a commit that is the file's mtime,
  # for every line: the untagged Shipped turns recent with it (3: Low thing, Late, Shipped)
  sed -i 's/^- \[ \] \*\*Late\./- [x] **Late./' "$P/TODO.md"
  touch -d '2026-10-26 10:00' "$P/TODO.md"
  FZX_TOGGLES=done run bash -c "cd '$P' && '$TODOS/source.sh' | cut -f3"
  [[ "$output" == *'TODO.md:15 ☑'* ]]
  FZX_TOGGLES=done run bash -c "cd '$P' && '$TODOS/source.sh' | cut -f2 | grep -c '38;5;36'"
  [ "$output" = 3 ]
  # the file sort keeps file order; with no since time (no boot time known), nothing is recent
  FZX_SORT=file FZX_TOGGLES=done run lines_of "$P"
  [[ "${lines[0]}" == 'TODO.md:7 '* ]]
  FZX_TODOS_SINCE=0 FZX_TOGGLES=done run bash -c "cd '$P' && '$TODOS/source.sh' | cut -f2 | grep -c '38;5;36'"
  [ "$output" = 0 ]
}

@test "since: the system's boot time, from /proc/stat, unless FZX_TODOS_SINCE says otherwise" {
  [ -r /proc/stat ] || skip "no /proc/stat"
  run bash -c "unset FZX_TODOS_SINCE; source '$TODOS/source.sh'; todos::since v; echo \$v"
  [ "$output" = "$(awk '$1 == "btime" { print $2 }' /proc/stat)" ]
  run bash -c "FZX_TODOS_SINCE=123; source '$TODOS/source.sh'; todos::since v; echo \$v"
  [ "$output" = 123 ]
}

@test "display: box, priority, category, section up to its colon, overdue in red" {
  run bash -c "cd '$P' && FZX_MODE=here '$TODOS/source.sh' | sed '1!d' | cut -f2"
  [[ "$output" == *$'\e[1;31m[due 2026-10-01, OVERDUE]'* ]]
  [[ "$(plain <<< "$output")" == '☐  P2  feature  Roadmap  Late  [due 2026-10-01, OVERDUE]' ]]
}

@test "display: a title is drawn without what misaligns a row; the id and the copied line keep it" {
  local vs thumb
  vs="$(printf '\u2764\ufe0f')" thumb="$(printf '\U1F44D\U1F3FB')"
  printf '## A\n\n- [ ] **Hug %s %s.** (p1) [bug] x\n' "$vs" "$thumb" > "$P/TODO.md"
  cd "$P"
  FZX_MODE=here run "$TODOS/source.sh"
  [[ "$(cut -f1 <<< "$output")" == *"Hug $vs $thumb"* && "$(cut -f3 <<< "$output")" == *"Hug $vs $thumb"* ]]
  [[ "$(cut -f2 <<< "$output")" == *"Hug $(printf '\u2764') $(printf '\U1F44D')"* ]]
}

@test "preview: the card with the item's details" {
  local id
  id="$(cd "$P" && FZX_MODE=here "$TODOS/source.sh" | sed -n 2p | cut -f1)"
  run bash -c "'$TODOS/preview.sh' \"\$1\" | sed 's/\x1b\[[0-9;:]*m//g'" _ "$id"
  [ "$status" -eq 0 ]
  [[ "$output" == *'Roadmap: what comes next'* && "$output" == *'● P1 high   bug'* ]]
  [[ "$output" == *'Urgent bug'*'TODO.md:8'* && "$output" == *'it breaks when run twice'* ]]
}

@test "wip: - [~] is open with its own mark; alt-s toggles it; done takes it, send leaves it; the preview says so" {
  local id
  id="$(cd "$P" && FZX_MODE=here "$TODOS/source.sh" | sed -n 2p | cut -f1)"
  run "$TODOS/actions.sh" wip "$id"
  [ "$status" -eq 0 ]
  [ "$(sed -n 8p "$P/TODO.md")" = '- [~] **Urgent bug.** (p1) [bug]: it breaks' ]
  run lines_of "$P"
  # in progress: first
  [ "${lines[0]}" = 'TODO.md:8 ◐  (P1) [bug] Urgent bug' ]
  [[ "$(cd "$P" && NO_COLOR=1 FZX_MODE=here "$TODOS/source.sh" | sed -n 1p | cut -f2)" == "◐  P1  bug"* ]]
  FZX_TODOS_WIP_ICON=W run lines_of "$P"
  [ "${lines[0]}" = 'TODO.md:8 W  (P1) [bug] Urgent bug' ]
  run bash -c "'$TODOS/preview.sh' '$id' | sed 's/\x1b\[[0-9;]*m//g'"
  [[ "$output" == *"◐ in-progress"* && "$output" == *"it breaks"* && "$output" != *"[~]"* ]]
  # a file of [~] items only is still in the format
  printf '## A

- [~] **Only.** (p2) [bug] x
' > "$BATS_TEST_TMPDIR/only.md"
  run bash -c "source '$TODOS/source.sh'; todos::fits '$BATS_TEST_TMPDIR/only.md'"
  [ "$status" -eq 0 ]
  # back to open
  "$TODOS/actions.sh" wip "$id"
  [ "$(sed -n 8p "$P/TODO.md")" = '- [ ] **Urgent bug.** (p1) [bug]: it breaks' ]
  # send (--to / --paste) prints the lines and marks nothing: only a submit to Claude does (~/.shell's
  # claude-todo-submit-hook)
  run "$TODOS/actions.sh" send "$id" 'TODO.md:8 ☐  (P1) [bug] Urgent bug'
  [ "$output" = 'TODO.md:8 ☐  (P1) [bug] Urgent bug' ]
  [ "$(sed -n 8p "$P/TODO.md")" = '- [ ] **Urgent bug.** (p1) [bug]: it breaks' ]
  "$TODOS/actions.sh" wip "$id"
  # done ticks an item being worked on
  "$TODOS/actions.sh" done "$id"
  [ "$(sed -n 8p "$P/TODO.md")" = '- [x] **Urgent bug.** (p1) [bug] (done 2026-10-26 09:15): it breaks' ]
  run "$TODOS/actions.sh" wip "$id"
  [ "$status" -eq 1 ]
}

@test "done checks the box only while the line still holds that item" {
  local id
  id="$(cd "$P" && FZX_MODE=here "$TODOS/source.sh" | sed -n 2p | cut -f1)"
  chmod 640 "$P/TODO.md"
  run "$TODOS/actions.sh" done "$id"
  [ "$status" -eq 0 ]
  [ "$(sed -n 8p "$P/TODO.md")" = '- [x] **Urgent bug.** (p1) [bug] (done 2026-10-26 09:15): it breaks' ]
  [ "$(stat -c %a "$P/TODO.md")" = 640 ]
  # the same id again: no longer open
  run "$TODOS/actions.sh" done "$id"
  [ "$status" -eq 1 ]
  # an item that moved: a line inserted above makes the old id stale
  id="$(cd "$P" && FZX_MODE=here "$TODOS/source.sh" | sed -n 1p | cut -f1)"
  sed -i '3i extra line' "$P/TODO.md"
  run "$TODOS/actions.sh" done "$id"
  [ "$status" -eq 1 ]
  [[ "$output" == *'no longer the open item "Late"'* ]]
  [ "$(grep -c '^- \[x\]' "$P/TODO.md")" = 2 ]
}

@test "edit opens the editor at the item's line" {
  local id
  id="$(cd "$P" && FZX_MODE=here "$TODOS/source.sh" | sed -n 2p | cut -f1)"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" > "%s/editor.args"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/ed1"
  chmod +x "$BATS_TEST_TMPDIR/bin/ed1"
  VISUAL=ed1 EDITOR=ed1 run "$TODOS/actions.sh" edit "$id"
  [ "$(cat "$BATS_TEST_TMPDIR/editor.args")" = $'+8\n--\n'"$P/TODO.md" ]
}

@test "under fzx: enter prints the lines; --paste makes enter paste into the pane; copy keys" {
  stub_fzf
  cd "$P"
  run "$FZX" -m todos -- p1 bug
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --accept-nth=3 "* && " ${FZF_ARGS[*]} " == *" --query=p1 bug "* ]]
  [[ "$(fzf_bind ctrl-y)" == *'{+4}'* && "$(fzf_bind alt-y)" == *'{+3}'* ]]
  run "$FZX" -m todos -- --paste %7
  # --paste is fzx's --to: the output callback pastes what the send action prints (test/output.bats); enter
  # asks it with loop, and without --loop it answers with the closing become() (meta/output_close)
  [ "$(fzf_binds enter | tail -1)" = "enter:transform($FZX _cb output loop action send {+1} {+3})" ]
  # fzx's own --to does the same
  run "$FZX" -m todos --to %7
  [ "$(fzf_binds enter | tail -1)" = "enter:transform($FZX _cb output loop action send {+1} {+3})" ]
}

@test "here: the nearest TODO.md in the format, up through the parents to ~; others passed over" {
  export HOME="$BATS_TEST_TMPDIR"
  # a subdirectory's own list wins over the top's
  mkdir -p "$P/sub/deep"
  printf '## Sub\n\n- [ ] **Sub item.** (p1) [bug] x\n' > "$P/sub/TODO.md"
  run lines_of "$P/sub/deep"
  [ "$output" = 'TODO.md:3 ☐  (P1) [bug] Sub item' ]
  # a TODO.md in another format is skipped for the next one up
  printf '# notes\n\n* something\n' > "$P/sub/TODO.md"
  run lines_of "$P/sub/deep"
  [ "${#lines[@]}" -eq 5 ]
  # outside a repository the parents count too
  mkdir -p "$BATS_TEST_TMPDIR/plain/inner"
  printf '## Plain\n\n- [ ] **Up.** (p1) [bug] x\n' > "$BATS_TEST_TMPDIR/plain/TODO.md"
  run lines_of "$BATS_TEST_TMPDIR/plain/inner"
  [ "$output" = 'TODO.md:3 ☐  (P1) [bug] Up' ]
  # and past a repository's top: ~'s own list, for a repository without one
  printf '## Home\n\n- [ ] **Home item.** (p2) [chore] x\n' > "$HOME/TODO.md"
  git init -q "$BATS_TEST_TMPDIR/bare-repo"
  mkdir -p "$BATS_TEST_TMPDIR/bare-repo/src"
  run lines_of "$BATS_TEST_TMPDIR/bare-repo/src"
  [ "$output" = 'TODO.md:3 ☐  (P2) [chore] Home item' ]
  # never above ~
  export HOME="$BATS_TEST_TMPDIR/plain"
  run lines_of "$BATS_TEST_TMPDIR/plain/inner"
  [ "$output" = 'TODO.md:3 ☐  (P1) [bug] Up' ]
  mkdir -p "$BATS_TEST_TMPDIR/plain/inner/x"
  HOME="$BATS_TEST_TMPDIR/plain/inner" run lines_of "$BATS_TEST_TMPDIR/plain/inner/x"
  [ -z "$output" ]
}

@test "start mode: no TODO.md here starts in all; a mode or --dir named keeps here" {
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME/empty"
  stub_fzf
  cd "$HOME/empty"
  run "$FZX" -m todos
  [ "$status" -eq 0 ]
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = all ]
  run "$FZX" -m todos:here
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = here ]
  run "$FZX" -m todos -- --dir "$HOME/empty"
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = here ]
  # a TODO.md up the tree: here
  cd "$P/sub"
  run "$FZX" -m todos
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = here ]
  # standalone too, unless FZX_MODE names one
  cd "$HOME/empty"
  run "$TODOS/module.sh"
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = all ]
  FZX_MODE=here run "$TODOS/module.sh"
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = here ]
}

@test "border title: the here mode goes by its project's directory; all keeps its name" {
  export HOME="$BATS_TEST_TMPDIR/home" FZX_TITLE_CURRENT_COLOR="" FZX_ICONS=none NO_COLOR=1
  stub_fzf
  mkdir -p "$HOME/my (odd) app/lib" "$HOME/none"
  printf '## 1. X\n\n- [ ] **A.** (p2) [bug] x\n' > "$HOME/my (odd) app/TODO.md"
  # from below it, and with --dir from elsewhere
  cd "$HOME/my (odd) app/lib"
  run "$FZX" -m todos
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --border-label= todos:my odd app "* ]]
  cd "$HOME/none"
  run "$FZX" -m todos -- --dir "$HOME/my (odd) app"
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --border-label= todos:my odd app "* ]]
  # standalone
  cd "$HOME/my (odd) app"
  run "$TODOS/module.sh"
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --border-label= todos:my odd app "* ]]
  # no TODO.md: the directory; the all mode by its name
  cd "$HOME/none"
  run "$FZX" -m todos:here
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --border-label= todos:none "* ]]
  run "$FZX" -m todos:all
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --border-label= todos:all "* ]]
  # the home directory's
  mv "$HOME/my (odd) app/TODO.md" "$HOME/TODO.md"
  run "$FZX" -m todos
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --border-label= todos:~ "* ]]
}

@test "border title: a mode switch in place, and a screen opened from it, keep the project's name" {
  load_libs log session opts
  fzx::session_create todos "$P" < /dev/null
  fzx::state_set mode here
  fzx::meta_set mode_title.here proj
  local label
  fzx::session_label label
  [ "$label" = todos:proj ]
  fzx::state_set mode all
  fzx::session_label label
  [ "$label" = todos:all ]
  fzx::state_set mode here
  fzx::session_create_child files "$P"
  fzx::state_set mode grep
  fzx::session_label label
  [ "$label" = "todos:proj > files:grep" ]
}

@test "here with --dir: the nearest TODO.md from that directory, wherever fzx runs; --paste and words ignored" {
  mkdir -p "$P/sub/deep" "$BATS_TEST_TMPDIR/elsewhere"
  printf '## Sub\n\n- [ ] **Sub item.** (p1) [bug] x\n' > "$P/sub/TODO.md"
  run bash -c "cd '$BATS_TEST_TMPDIR/elsewhere' && FZX_MODE=here '$TODOS/source.sh' --paste %1 --dir '$P/sub/deep' word | cut -f3"
  [ "$output" = 'TODO.md:3 ☐  (P1) [bug] Sub item' ]
  # a directory that does not exist has no TODO.md: a note says so
  run bash -c "NO_COLOR=1 FZX_MODE=here '$TODOS/source.sh' --dir '$BATS_TEST_TMPDIR/nope'"
  [ "$output" = $'\tno TODO.md here or in a directory above' ]
}

@test "under fzx: --dir is not part of the query" {
  stub_fzf
  run "$FZX" -m todos -- --dir "$P" word
  [ "$status" -eq 0 ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --query=word "* ]]
}

@test "paste: the lines go to a tmux buffer, the server pastes them into the pane a moment later" {
  printf '#!/usr/bin/env bash\n{ printf "%%s|" "$@"; echo; if [[ "$1" == load-buffer ]]; then command cat; fi; } >> "%s/tmux.calls"; [[ "$1" == display-message ]] && echo "$4"; exit 0\n' \
    "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/tmux"
  chmod +x "$BATS_TEST_TMPDIR/bin/tmux"
  local a b
  a="$(cd "$P" && FZX_MODE=here "$TODOS/source.sh" | sed -n 2p | cut -f1)"
  b="$(cd "$P" && FZX_MODE=here "$TODOS/source.sh" | grep -m1 'Low thing' | cut -f1)"
  run "$TODOS/actions.sh" paste %7 "$a" "$b" 'TODO.md:8 ☐  (P1) [bug] Urgent bug' 'TODO.md:7 ☐  (P3) [chore] Low thing'
  [ "$status" -eq 0 ]
  # pasted, not submitted: the items stay open (a submit to Claude marks them)
  [ "$(sed -n 7,8p "$P/TODO.md" | cut -c1-6 | paste -sd' ')" = "- [ ]  - [ ] " ]
  # a buffer of its own per paste (lib/output.sh), so two pastes close together cannot overwrite each other
  run cat "$BATS_TEST_TMPDIR/tmux.calls"
  [ "${lines[0]}" = "display-message|-p|-t|%7|#{pane_id}|" ]
  [[ "${lines[1]}" =~ ^load-buffer\|-b\|fzx-out-[0-9]+-[0-9]+\|-\|$ ]]
  [ "${lines[2]}" = 'TODO.md:8 ☐  (P1) [bug] Urgent bug' ]
  [ "${lines[3]}" = 'TODO.md:7 ☐  (P3) [chore] Low thing' ]
  [[ "${lines[4]}" =~ ^run-shell\|-b\|-d\|0.3\|tmux\ paste-buffer\ -p\ -d\ -b\ fzx-out-[0-9]+-[0-9]+\ -t\ %7\|$ ]]
  run "$TODOS/actions.sh" paste 'x; rm -rf /' line
  [ "$status" -eq 2 ]
}

@test "rows: the file is the last field, and an item is its title and file across reloads (--id-nth=4,5,6)" {
  run bash -c "cd '$P' && FZX_MODE=here '$TODOS/source.sh' | cut -f4,5 | sort -u | head -1"
  [ "$output" = "Late"$'\t'"$P/TODO.md" ]
  stub_fzf
  run "$FZX" -m todos -- --dir "$P"
  [ "$status" -eq 0 ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --id-nth=4,5,6 "* ]]
}

# watch_setup: curl records what the watcher posts to fzf; a socket file stands in for fzf's
watch_setup() {
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "${@: -1}" >> "%s/posts"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/curl"
  chmod +x "$BATS_TEST_TMPDIR/bin/curl"
  SOCK="$BATS_TEST_TMPDIR/s.sock"
  /usr/bin/python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$SOCK"
  printf '%s\n' "$P/TODO.md" > "$BATS_TEST_TMPDIR/list"
}

# watch_bg: the watcher in a process group of its own (WATCH_PID), over $SOCK and the list
watch_bg() {
  export FZX_WATCH_READY="$BATS_TEST_TMPDIR/watch-ready"
  rm -f "$FZX_WATCH_READY"
  setsid bash -c 'source "$1/lib/core.sh"; fzx::require log; source "$2/source.sh"; todos::watch "$3" "$4"' _ \
    "$FZX_REPO" "$TODOS" "$SOCK" "$BATS_TEST_TMPDIR/list" 3>&- &
  WATCH_PID=$!
  # until it sees changes
  local i
  for ((i = 0; i < 300; i++)); do [ -e "$FZX_WATCH_READY" ] && return 0; sleep 0.1; done
  return 1
}

watch_stop() {
  kill -- "-$WATCH_PID" 2> /dev/null || kill "$WATCH_PID" 2> /dev/null
  wait "$WATCH_PID" 2> /dev/null || :
}

# posts_reach <n>: wait (at most 20s, for a loaded parallel suite) until the watcher has posted n times
posts_reach() {
  local i
  for ((i = 0; i < 200; i++)); do
    (($(cat "$BATS_TEST_TMPDIR/posts" 2> /dev/null | wc -l) >= $1)) && return 0
    sleep 0.1
  done
  return 1
}

@test "watcher: a write or a replace of a listed file reloads once, keeping the focus; a file beside it does not" {
  command -v inotifywait > /dev/null || skip "inotifywait not installed"
  watch_setup
  watch_bg
  printf -- '- [ ] **Added.** (p2) [feature] by Claude\n' >> "$P/TODO.md"
  posts_reach 1
  [ "$(sort -u "$BATS_TEST_TMPDIR/posts")" = "track-current+reload($FZX _cb source)" ]
  # an editor's save: a temporary file renamed over it, several events, one reload
  cp "$P/TODO.md" "$P/.TODO.md.tmp" && printf 'x\n' >> "$P/.TODO.md.tmp" && mv "$P/.TODO.md.tmp" "$P/TODO.md"
  posts_reach 2
  printf 'notes\n' > "$P/NOTES.md"
  sleep 1
  watch_stop
  [ "$(wc -l < "$BATS_TEST_TMPDIR/posts")" -eq 2 ]
}

@test "watcher: without inotifywait it polls the files, and ends when fzf's socket goes" {
  watch_setup
  FZX_TODOS_WATCH_INOTIFY=0 FZX_TODOS_WATCH_POLL=0.2 watch_bg
  [ ! -e "$BATS_TEST_TMPDIR/posts" ]
  printf -- '- [ ] **Added.** (p2) [feature] by Claude\n' >> "$P/TODO.md"
  posts_reach 1
  [[ "$(cat "$BATS_TEST_TMPDIR/posts")" == "track-current+"*"reload($FZX _cb source)" ]]
  rm -f "$SOCK"
  local i
  for ((i = 0; i < 50; i++)); do kill -0 "$WATCH_PID" 2> /dev/null || break; sleep 0.1; done
  ! kill -0 "$WATCH_PID" 2> /dev/null || false
  wait "$WATCH_PID" 2> /dev/null || :
}

@test "watcher in a session: the source starts it once, another file list replaces it, leaving ends it" {
  stub_fzf
  cd "$P"
  run "$FZX" -m todos --keep
  [ "$status" -eq 0 ]
  local sid dir pgid
  sid="$(basename "$(session_dirs)")" dir="$FZX_RUNTIME_DIR/sessions/$sid"
  /usr/bin/python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$dir/fzf.sock"
  FZX_SESSION="$sid" "$FZX" _cb source > /dev/null
  pgid="$(cat "$dir/state/bg_pgid")"
  kill -0 -- "-$pgid"
  [ "$(cat "$dir/state/todos_watch")" = "$P/TODO.md" ]
  # a reload over the same files keeps it
  FZX_SESSION="$sid" "$FZX" _cb source > /dev/null
  [ "$(cat "$dir/state/bg_pgid")" = "$pgid" ]
  # another list (a mode switch) replaces it
  printf 'other\n' > "$dir/state/todos_watch"
  FZX_SESSION="$sid" "$FZX" _cb source > /dev/null
  [ "$(cat "$dir/state/bg_pgid")" != "$pgid" ]
  local i
  for ((i = 0; i < 30; i++)); do kill -0 -- "-$pgid" 2> /dev/null || break; sleep 0.1; done
  ! kill -0 -- "-$pgid" 2> /dev/null || false
  # leaving the screen ends it
  pgid="$(cat "$dir/state/bg_pgid")"
  FZX_SESSION="$sid" run "$FZX" _cb nav escape
  for ((i = 0; i < 30; i++)); do kill -0 -- "-$pgid" 2> /dev/null || break; sleep 0.1; done
  ! kill -0 -- "-$pgid" 2> /dev/null || false
  # FZX_TODOS_WATCH=0: none
  rm -f "$dir/state/bg_pgid"
  FZX_TODOS_WATCH=0 FZX_SESSION="$sid" "$FZX" _cb source > /dev/null
  [ ! -e "$dir/state/bg_pgid" ]
}

@test "order: in progress, then queued, come right after the unpushed items, whatever the sort; left-behind ones do not" {
  sed -i 's/^- \[ \] \*\*Low thing/- [~] **Low thing/; s/^- \[ \] \*\*Someday: maybe/- [~] **Someday: maybe/' "$P/TODO.md"
  local real stub="$BATS_TEST_TMPDIR/claims"
  real="$(realpath "$P/TODO.md")"
  # Someday is the one being worked on; Low thing (p3) is queued, without a claim
  printf '#!/usr/bin/env bash\nprintf "%%s\\t%%s\\t%%s\\t%%s\\t%%s\\t%%s\\t%%s\\n" "%s" "Someday: maybe" "abcdef0123456789" 1 1796212800 "${STATE:-live}" active\n' "$real" > "$stub"
  chmod +x "$stub"
  export FZX_TODOS_CLAIMS="$stub"
  local sort
  for sort in urgency updated file; do
    FZX_SORT=$sort run lines_of "$P"
    [[ "${lines[0]}" == *"Someday: maybe" && "${lines[1]}" == *"Low thing" ]]
  done
  # the done toggle: the ticked items still last
  FZX_TOGGLES=done run lines_of "$P"
  [[ "${lines[0]}" == *"Someday: maybe" && "${lines[5]}" == *"Shipped" ]]
  # file order otherwise unchanged: the rest by line
  FZX_SORT=file FZX_TOGGLES=done run lines_of "$P"
  [[ "${lines[2]}" == 'TODO.md:8 '* && "${lines[3]}" == 'TODO.md:14 '* ]]
  # its session gone: left behind, back among the open items by urgency
  STATE=stale run lines_of "$P"
  [[ "${lines[0]}" == *"Low thing" && "${lines[1]}" == *"Late"* ]]
}

@test "claims: a [~] item whose session is gone is left behind (◌, its line ◌ too); the preview names the session" {
  sed -i 's/^- \[ \] \*\*Urgent bug/- [~] **Urgent bug/' "$P/TODO.md"
  local real stub="$BATS_TEST_TMPDIR/claims"
  real="$(realpath "$P/TODO.md")"
  # todo-claims list [FILE]: file, title, session, pid, epoch, state, active|queued
  printf '#!/usr/bin/env bash\nprintf "%%s\\t%%s\\t%%s\\t%%s\\t%%s\\t%%s\\t%%s\\n" "%s" "Urgent bug" "abcdef0123456789" 1 1796212800 "$STATE" "${NOW:-queued}"\n' "$real" > "$stub"
  chmod +x "$stub"
  export FZX_TODOS_CLAIMS="$stub"
  STATE=stale run lines_of "$P"
  [ "${lines[1]}" = 'TODO.md:8 ◌  (P1) [bug] Urgent bug' ]
  [[ "$(cd "$P" && STATE=stale NO_COLOR=1 FZX_MODE=here "$TODOS/source.sh" | sed -n 2p | cut -f2)" == "◌  P1  bug"* ]]
  local id
  id="$(cd "$P" && FZX_MODE=here "$TODOS/source.sh" | grep -a 'Urgent bug' | cut -f1)"
  STATE=stale run bash -c "'$TODOS/preview.sh' '$id' | sed 's/\x1b\[[0-9;]*m//g'"
  [[ "$output" == *"◌ left behind (session abcdef, "*" gives it back)"* ]]
  # while the session runs: in progress, by it
  export FZX_TODOS_NOW="@$((1796212800 + 12700))"
  STATE=live run lines_of "$P"
  [ "${lines[0]}" = 'TODO.md:8 ◐  (P1) [bug] Urgent bug' ]
  STATE=live run bash -c "'$TODOS/preview.sh' '$id' | sed 's/\x1b\[[0-9;]*m//g'"
  [[ "$output" == *"◐ queued (session abcdef, "*" ago)"* ]]
  # the item the session works on now: in progress, its own mark (the line stays ◐: a paste is a [~] item)
  STATE=live NOW=active run lines_of "$P"
  [ "${lines[0]}" = 'TODO.md:8 ◐  (P1) [bug] Urgent bug' ]
  [[ "$(cd "$P" && STATE=live NOW=active NO_COLOR=1 FZX_MODE=here "$TODOS/source.sh" | sed -n 1p | cut -f2)" == "▶  P1  bug"* ]]
  [[ "$(cd "$P" && STATE=live NOW=active FZX_MODE=here "$TODOS/source.sh" | sed -n 1p | cut -f2)" == $'\e[1;38;5;214m▶\e[0m'* ]]
  STATE=live NOW=active run bash -c "'$TODOS/preview.sh' '$id' | sed 's/\x1b\[[0-9;]*m//g'"
  [[ "$output" == *"▶ in-progress (session abcdef, "*" ago)"* ]]
  # at the right end of the section's line, the time in tenths of an hour; under it when the preview is narrow
  FZF_PREVIEW_COLUMNS=90 STATE=live NOW=active run bash -c "'$TODOS/preview.sh' '$id' | sed 's/\x1b\[[0-9;]*m//g'"
  [[ "${lines[0]}" == "1. Roadmap: what comes next "*" ▶ in-progress (session abcdef, 3.5 hours ago)" ]]
  [ "$(LC_ALL=C.UTF-8; echo "${#lines[0]}")" -eq 90 ]
  FZF_PREVIEW_COLUMNS=30 STATE=live NOW=active run bash -c "'$TODOS/preview.sh' '$id' | sed 's/\x1b\[[0-9;]*m//g'"
  [[ "${lines[1]}" == "▶ in-progress (session abcdef, "* ]]
  # a gone session's active item is left behind all the same
  [[ "$(cd "$P" && STATE=stale NOW=active NO_COLOR=1 FZX_MODE=here "$TODOS/source.sh" | sed -n 2p | cut -f2)" == "◌  P1  bug"* ]]
  # no claim at all: marked, by no session
  FZX_TODOS_CLAIMS="" run bash -c "'$TODOS/preview.sh' '$id' | sed 's/\x1b\[[0-9;]*m//g'"
  [[ "$output" == *"◐ in-progress"* && "$output" != *queued* ]]
}

@test "updated sort: open, then finished this session, then done; each by its newest line, tags and moves no change" {
  local R="$BATS_TEST_TMPDIR/upd"
  mkdir -p "$R"
  git init -q "$R"
  commit() { git -C "$R" add TODO.md && GIT_AUTHOR_DATE="$1T10:00:00" GIT_COMMITTER_DATE="$1T10:00:00" git -C "$R" -c user.name=t -c user.email=t@t commit -qm "$1"; }
  printf '## A\n\n- [ ] **Oldest.** (p1) [bug] x\n- [ ] **Middle.** (p3) [bug] x\n  details\n- [x] **Done long ago.** (p2) [bug] x\n- [ ] **Newest.** (p2) [bug] x\n' > "$R/TODO.md"
  commit 2026-01-01
  # a continuation line counts as the item's change
  sed -i 's/^  details$/  details, more of them/' "$R/TODO.md"
  commit 2026-02-01
  sed -i 's/^- \[ \] \*\*Newest\.\*\* (p2) \[bug\] x$/- [ ] **Newest.** (p2) [bug] y/' "$R/TODO.md"
  commit 2026-03-01
  # tagging every item (todo-status --backfill-added, --backfill-done) is no change
  sed -i 's/\[bug\] /[bug] (added 2025-12-01) /' "$R/TODO.md"
  sed -i 's/^\(- \[x\] .*(added 2025-12-01)\)/\1 (done 2025-12-20 10:00)/' "$R/TODO.md"
  commit 2026-04-01
  grep -qF '(done 2025-12-20 10:00)' "$R/TODO.md"
  FZX_SORT=updated run lines_of "$R"
  [ "${#lines[@]}" -eq 3 ]
  [[ "${lines[0]}" == *'Newest' && "${lines[1]}" == *'Middle' && "${lines[2]}" == *'Oldest' ]]
  # an uncommitted change is the newest (the file's mtime); a done item stays after the open ones
  sed -i 's/^- \[ \] \*\*Oldest\.\*\* (p1) \[bug\] (added 2025-12-01) x$/- [ ] **Oldest.** (p1) [bug] (added 2025-12-01) z/' "$R/TODO.md"
  FZX_TOGGLES=done FZX_SORT=updated run lines_of "$R"
  [ "${#lines[@]}" -eq 4 ]
  [[ "${lines[0]}" == *'Oldest' && "${lines[1]}" == *'Newest' && "${lines[2]}" == *'Middle' && "${lines[3]}" == *'☑'*'Done long ago' ]]
  # the cache: a stamp line, then one time per line of the file
  local cache=("$FZX_CACHE_DIR"/todos/updated/*upd%TODO.md)
  [ "$(($(wc -l < "${cache[0]}") - 1))" -eq "$(wc -l < "$R/TODO.md")" ]
  # the preview has how long ago it was added and last changed (Middle: its continuation line), from that cache,
  # against FZX_TODOS_NOW (2026-10-26)
  local id
  id="$(cd "$R" && FZX_SORT=updated FZX_MODE=here "$TODOS/source.sh" | sed -n 3p | cut -f1)"
  run bash -c "'$TODOS/preview.sh' \"\$1\" | sed 's/\x1b\[[0-9;:]*m//g'" _ "$id"
  [[ "$output" == *'☐ incomplete (8 months ago)'*'added 10 months ago'* && "$output" == *'Middle'* && "$output" != *updated* ]]
  [[ "$output" != *'2025-12-01'* && "$output" != *'2026-02-01'* ]]
  # each in its own color, the change on the second line for an item that is not incomplete
  run "$TODOS/preview.sh" "$id"
  [[ "$output" == *$'\e[38;5;110madded '* ]]
  [[ "$output" != *"(done"* ]]
  [[ "$output" != *'(added'* ]]
  id="$(cd "$R" && FZX_TOGGLES=done FZX_SORT=updated FZX_MODE=here "$TODOS/source.sh" | sed -n 4p | cut -f1)"
  run "$TODOS/preview.sh" "$id"
  [[ "$output" == *$'\e[38;5;180mupdated '* ]]
  # in a session, a cache older than the file is read again by the preview itself
  sed -i 's/details, more of them$/details, even more/' "$R/TODO.md"
  touch -d '2026-10-26 08:52' "$R/TODO.md"
  id="$(cd "$R" && FZX_MODE=here "$TODOS/source.sh" | grep -a Middle | cut -f1)"
  mkdir -p "$BATS_TEST_TMPDIR/sess"
  local _i
  for _i in {1..40}; do
    FZX_SESSION_DIR="$BATS_TEST_TMPDIR/sess" run bash -c "'$TODOS/preview.sh' \"\$1\" | sed 's/\x1b\[[0-9;:]*m//g'" _ "$id"
    [[ "${lines[0]}" == *'incomplete (23 minutes ago)' ]] && break
    sleep 0.25
  done
  [[ "${lines[0]}" == *'incomplete (23 minutes ago)' ]]
}

@test "updated sort: a file outside git takes its mtime for every line; recently finished before the done" {
  local R="$BATS_TEST_TMPDIR/loose"
  mkdir -p "$R"
  printf '## A\n\n- [ ] **One.** (p2) [bug] x\n- [x] **Two.** (p2) [bug] (done 2026-05-05 12:00) x\n- [ ] **Three.** (p2) [bug] x\n' > "$R/TODO.md"
  touch -d '2026-05-05 12:00' "$R/TODO.md"
  FZX_TOGGLES=done FZX_SORT=updated run lines_of "$R"
  local cache=("$FZX_CACHE_DIR"/todos/updated/*loose%TODO.md)
  [ "$(sed -n 2p "${cache[0]}")" = "$(stat -c %Y "$R/TODO.md")" ]
  # ticked by hand after the since time, untagged: recent by the file's mtime
  sed -i 's/^- \[ \] \*\*Three/- [x] **Three/' "$R/TODO.md"
  touch -d '2026-10-26 10:00' "$R/TODO.md"
  FZX_TOGGLES=done FZX_SORT=updated run lines_of "$R"
  [ "${#lines[@]}" -eq 3 ]
  [[ "${lines[0]}" == *'One' && "${lines[1]}" == *'Three' && "${lines[2]}" == *'Two' ]]
}

@test "parse: the added day is the last field, and no part of a plain title" {
  printf '## A\n\n- [ ] plain words (p2) [bug] (added 2026-10-01) more\n- [ ] **Bold.** (p1) [bug]\n' > "$Q/TODO.md"
  run bash -c "source '$TODOS/source.sh'; todos::parse '$Q/TODO.md'"
  [ "$(cut -f4,11 <<< "${lines[0]}")" = $'plain words more\t2026-10-01' ]
  [ "$(cut -f11 <<< "${lines[1]}")" = "" ]
  # a category tag is not part of the title either (the row has its column); another bracketed word stays
  printf 'Categories: bug\n\n## A\n\n- [ ] (p1) [bug] working on [x] it (added 2026-10-01)\n' > "$Q/TODO.md"
  run bash -c "source '$TODOS/source.sh'; todos::parse '$Q/TODO.md'"
  [ "$(cut -f4,8 <<< "${lines[0]}")" = $'working on [x] it\tbug' ]
}

@test "ago: just now, minutes, hours, yesterday, days, weeks, months, years; singular at one" {
  run bash -c 'source "$1/source.sh"
    for s in 0 59 60 150 3600 7200 86399 86400 172800 1209599 1209600 5183999 5184000 31535999 31536000 99999999 -5; do
      todos::ago "$s" a; printf "%s\n" "$a"; done' _ "$TODOS"
  [ "$status" -eq 0 ]
  [ "$output" = "just now
just now
1 minute ago
2 minutes ago
1 hour ago
2 hours ago
23 hours ago
yesterday
2 days ago
13 days ago
2 weeks ago
8 weeks ago
2 months ago
12 months ago
1 year ago
3 years ago
just now" ]
}

@test "preview: added today and yesterday by the calendar day, not by hours" {
  local R="$BATS_TEST_TMPDIR/r"
  mkdir -p "$R"
  printf '## A\n\n- [ ] **Today.** (p2) [bug] (added 2026-10-26) x\n- [ ] **Before.** (p2) [bug] (added 2026-10-25) y\n- [ ] **Week.** (p2) [bug] (added 2026-10-19) z\n' > "$R/TODO.md"
  local sep=$'\x1f'
  run bash -c "'$TODOS/preview.sh' \"\$1\" | sed 's/\x1b\[[0-9;:]*m//g'" _ "$R/TODO.md${sep}3${sep}Today"
  [[ "$output" == *'added today'* ]]
  run bash -c "'$TODOS/preview.sh' \"\$1\" | sed 's/\x1b\[[0-9;:]*m//g'" _ "$R/TODO.md${sep}4${sep}Before"
  [[ "$output" == *'added yesterday'* ]]
  run bash -c "'$TODOS/preview.sh' \"\$1\" | sed 's/\x1b\[[0-9;:]*m//g'" _ "$R/TODO.md${sep}5${sep}Week"
  [[ "$output" == *'added 7 days ago'* ]]
}

@test "done: a linked TODO.md stays a link, its file ticked" {
  mv "$P/TODO.md" "$BATS_TEST_TMPDIR/real.md" && ln -s "$BATS_TEST_TMPDIR/real.md" "$P/TODO.md"
  source "$TODOS/source.sh" || :
  local n title
  IFS=$'\t' read -r n _ _ title _ < <(todos::parse "$P/TODO.md" | grep Urgent)
  "$TODOS/actions.sh" done "$P/TODO.md"$'\x1f'"$n"$'\x1f'"$title"
  [ -L "$P/TODO.md" ]
  grep -q '^- \[x\] \*\*Urgent bug' "$BATS_TEST_TMPDIR/real.md"
}

@test "watcher: leaves no inotifywait once the socket is gone" {
  command -v inotifywait > /dev/null || skip "inotifywait not installed"
  watch_setup
  source "$TODOS/source.sh" || :
  load_libs log
  # two seconds of it instead of ten: the loop reads with -t 10, so an event ends its wait
  ( sleep 0.7; rm -f "$SOCK"; echo >> "$P/TODO.md" ) 3>&- &
  todos::watch "$SOCK" "$BATS_TEST_TMPDIR/list" 3>&-
  sleep 0.2
  run pgrep -f "inotifywait .*$P\$"
  [ "$status" -eq 1 ]
}

@test "updated: a job left running in the shell above does not hold it" {
  load_libs log
  printf -- '- [ ] one\n' > "$BATS_TEST_TMPDIR/T.md"
  run timeout 8 bash -c 'source "$1/lib/core.sh"; fzx::require log; source "$1/modules/todos/source.sh"
    sleep 60 > /dev/null 2>&1 3>&- &
    out="$(todos::updated "$2")"; kill "$!"; printf "%s\n" "$out"' _ "$FZX_REPO" "$BATS_TEST_TMPDIR/T.md"
  [ "$status" -eq 0 ]
  [[ "$output" == "$BATS_TEST_TMPDIR/T.md"$'\x1f'* && "$output" != *"not a child"* ]]
}

@test "add: an item at the end of the focused one's section, title, priority and category asked; ctrl-d adds nothing" {
  export FZX_TTY="$BATS_TEST_TMPDIR/tty"
  # a wrong category is asked again; the file's own (module) is one
  printf 'Fresh **thing**\n1\nnope\nmodule\n' > "$FZX_TTY"
  FZF_CURRENT_ITEM="$P/TODO.md"$'\x1f7\x1fLow thing\trest' run "$TODOS/actions.sh" add -- query
  [ "$status" -eq 0 ]
  [ "$(sed -n 17p "$P/TODO.md")" = '- [ ] **Fresh thing** (p1) [module] (added 2026-10-26)' ]
  [ "$(sed -n 18,19p "$P/TODO.md")" = $'\n## 2. Later' ]
  # the last section, at the end of the file; the defaults
  printf 'Last one\n\n\n' > "$FZX_TTY"
  FZF_CURRENT_ITEM="$P/TODO.md"$'\x1f21\x1fSomeday: maybe\trest' run "$TODOS/actions.sh" add --
  [ "$(tail -n 1 "$P/TODO.md")" = '- [ ] **Last one** (p2) [feature] (added 2026-10-26)' ]
  # an empty list: the TODO.md here
  cd "$Q"
  printf 'From nothing\n3\nbug\n' > "$FZX_TTY"
  run "$TODOS/actions.sh" add -- q
  [ "$(tail -n 1 "$Q/TODO.md")" = '- [ ] **From nothing** (p3) [bug] (added 2026-10-26)' ]
  cp "$Q/TODO.md" "$BATS_TEST_TMPDIR/before"
  printf 'Half\n' > "$FZX_TTY"
  run "$TODOS/actions.sh" add -- q
  [ "$status" -eq 0 ]
  cmp "$Q/TODO.md" "$BATS_TEST_TMPDIR/before"
}

@test "done: a section whose items are all ticked moves to Completed, after its blocks; add never lands there" {
  local d="$BATS_TEST_TMPDIR/sec" id1 id2
  mkdir -p "$d"
  cat > "$d/TODO.md" << 'EOF'
# list

## One

- [ ] **First.** (p2) [bug] (added 2026-10-01)
- [x] **Gone.** (p2) [bug] (added 2026-10-01) (done 2026-10-02 10:00)

## Two

- [ ] **Second.** (p2) [bug] (added 2026-10-01)
- [ ] **Third.** (p2) [bug] (added 2026-10-01)

## Completed

### Zero (completed 2026-09-01)

- [x] **Old.** (p2) [bug] (added 2026-08-01) (done 2026-09-01 10:00)
EOF
  id1="$d/TODO.md"$'\x1f5\x1fFirst'
  # ticking the last open item of One: One moves, after Zero's block
  FZX_TODOS_NOW='2026-10-26 09:15' run "$TODOS/actions.sh" done "$id1"
  [ "$status" -eq 0 ]
  [ "$(grep -c '^## One' "$d/TODO.md")" -eq 0 ]
  [ "$(sed -n '/^## Completed/,$p' "$d/TODO.md")" = '## Completed

### Zero (completed 2026-09-01)

- [x] **Old.** (p2) [bug] (added 2026-08-01) (done 2026-09-01 10:00)

### One (completed 2026-10-26)

- [x] **First.** (p2) [bug] (added 2026-10-01) (done 2026-10-26 09:15)
- [x] **Gone.** (p2) [bug] (added 2026-10-01) (done 2026-10-02 10:00)' ]
  # two ids of one section at once: both ticked (the move waits for every box), Two moved once
  id1="$d/TODO.md"$'\x1f5\x1fSecond' id2="$d/TODO.md"$'\x1f6\x1fThird'
  FZX_TODOS_NOW='2026-10-27 08:00' run "$TODOS/actions.sh" done "$id1" "$id2"
  [ "$status" -eq 0 ]
  [ "$(sed -n 1,3p "$d/TODO.md")" = $'# list\n\n## Completed' ]
  [ "$(grep -c '^### Two (completed 2026-10-27)$' "$d/TODO.md")" -eq 1 ]
  [ "$(grep -c '^- \[x\]' "$d/TODO.md")" -eq 5 ]
  # an open section left: nothing moves, the file untouched beyond the tick
  printf '\n## Three\n\n- [ ] **A.** (p2) [bug] (added 2026-10-01)\n- [ ] **B.** (p2) [bug] (added 2026-10-01)\n' >> "$d/TODO.md"
  local n
  n="$(grep -n 'A\.\*\*' "$d/TODO.md" | cut -d: -f1)"
  FZX_TODOS_NOW='2026-10-28 08:00' run "$TODOS/actions.sh" done "$d/TODO.md"$'\x1f'"$n"$'\x1fA'
  [ "$(tail -n 4 "$d/TODO.md" | head -1)" = '## Three' ]
  # add, focused on a finished item under Completed: the first open section takes it
  export FZX_TTY="$BATS_TEST_TMPDIR/tty"
  printf 'Newer\n2\nbug\n' > "$FZX_TTY"
  n="$(grep -n 'Old\.\*\*' "$d/TODO.md" | cut -d: -f1)"
  FZF_CURRENT_ITEM="$d/TODO.md"$'\x1f'"$n"$'\x1fOld\trest' run "$TODOS/actions.sh" add -- q
  [ "$status" -eq 0 ]
  [ "$(tail -n 1 "$d/TODO.md")" = '- [ ] **Newer** (p2) [bug] (added 2026-10-26)' ]
}

@test "done items dated from git blame: kept by commit, the same after another commit" {
  cd "$P"
  git config user.email t@t && git config user.name T
  git add -A && git commit -qm one
  FZX_TOGGLES=done FZX_SORT=updated run lines_of "$P"
  local first="$output"
  compgen -G "$FZX_CACHE_DIR/todos/*.base" || find "$FZX_CACHE_DIR" -name '*.base' | grep -q .
  printf '\n- [x] **More.** (p1) [bug] z\n' >> TODO.md
  git commit -qam two
  FZX_TOGGLES=done FZX_SORT=updated run lines_of "$P"
  local inc="$output"
  rm -rf "$FZX_CACHE_DIR"
  FZX_TOGGLES=done FZX_SORT=updated run lines_of "$P"
  [ "$inc" = "$output" ]
  [ "$inc" != "$first" ]
}

@test "claims: a title with a backslash is found too" {
  export FZX_TODOS_CLAIMS="$BATS_TEST_TMPDIR/claims"
  printf '## S\n\n- [~] **Fix \\n and C:\\temp.** (p1) [bug] x\n' > "$Q/TODO.md"
  { printf "#!/usr/bin/env bash\ncat << 'X'\n"; printf '%s\t%s\tabc\t1\t1\tstale\n' "$(realpath "$Q/TODO.md")" 'Fix \n and C:\temp'; echo X; } > "$FZX_TODOS_CLAIMS"
  chmod +x "$FZX_TODOS_CLAIMS"
  run lines_of "$Q"
  [[ "$output" == *'◌'* ]]
}

@test "titles: an asterisk inside the bold title is part of it, in rows, the preview and a tick" {
  printf -- '# TODO\n\n## A\n\n- [ ] **Text in /* */ and `click.*` hooks** (p1) [bug] (added 2026-12-01): the **rest** of it\n' > "$P/TODO.md"
  run bash -c "cd '$P' && NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  [[ "$output" == *'Text in /* */ and `click.*` hooks' ]]
  run bash -c "cd '$P' && NO_COLOR=1 '$TODOS/preview.sh' \"\$(NO_COLOR=1 '$TODOS/source.sh' | sed -n 1p | cut -f1)\""
  [ "$(grep -c 'click' <<< "$output")" -eq 1 ]
  [[ "$output" == *'the rest of it'* || "$output" == *'the **rest** of it'* ]]
}

@test "child modes: a TODO.md under a directory that is not ASCII" {
  local r="$BATS_TEST_TMPDIR/uni"
  git init -q "$r" && mkdir -p "$r/día"
  printf '# x\n' > "$r/TODO.md" && printf '# y\n' > "$r/día/TODO.md"
  run bash -c 'source "$1/lib/core.sh"; source "$2/source.sh"; todos::tree "$3"' _ "$FZX_REPO" "$TODOS" "$r"
  [[ "$output" == *"$r/día/TODO.md"* ]]
}

@test "archive: with the done toggle, the items moved to TODO.done.md are listed as done; no action edits them" {
  local id before
  printf '# Done\n\n## 1. Roadmap: what comes next\n\n- [x] **Old module.** (p2) [module] (added 2026-09-01) (done 2026-09-02 10:00) long gone\n' > "$P/TODO.done.md"
  before="$(cat "$P/TODO.done.md")"
  run lines_of "$P"
  [[ "$output" != *'Old module'* ]]
  FZX_TOGGLES=done run lines_of "$P"
  [[ "$output" == *'TODO.done.md:5 ☑  (P2) [module] Old module'* && "$output" == *'TODO.md:14 ☑  (P1) [feature] Shipped'* ]]
  # in file order it comes after the file's own items; all mode names the project
  FZX_SORT=file FZX_TOGGLES=done run lines_of "$P"
  [[ "${lines[-1]}" == 'TODO.done.md:5 '* ]]
  FZX_TOGGLES=done run bash -c "cd '$P' && FZX_MODE=all NO_COLOR=1 '$TODOS/source.sh' | grep 'Old module'"
  [[ "$(cut -f2 <<< "$output")" == *'module'*' proj '*'Old module' && "$(cut -f3 <<< "$output")" == 'proj/TODO.done.md:5 '* ]]
  id="$P/TODO.done.md"$'\x1f5\x1fOld module'
  run "$TODOS/preview.sh" "$id"
  [[ "$(plain <<< "$output")" == *'completed 2026-09-02 10:00'* ]]
  for a in done wip; do
    run "$TODOS/actions.sh" "$a" "$id"
    [ "$status" -ne 0 ]
    [[ "$output" == *'is finished and in '*'TODO.done.md'* ]]
  done
  # add goes to the TODO.md beside it
  export FZX_TTY="$BATS_TEST_TMPDIR/tty"
  printf 'New one\n\n\n' > "$FZX_TTY"
  FZF_CURRENT_ITEM="$id"$'\trest' run "$TODOS/actions.sh" add --
  [ "$status" -eq 0 ]
  grep -qF -- '- [ ] **New one** (p2) [feature]' "$P/TODO.md"
  [ "$(cat "$P/TODO.done.md")" = "$before" ]
}

@test "archive: an item moved there in a commit not pushed is done, not unpushed" {
  local g=(git -C "$P" -c user.name=t -c user.email=t@t -c commit.gpgsign=false)
  git init -q --bare "$BATS_TEST_TMPDIR/origin.git"
  "${g[@]}" add TODO.md && "${g[@]}" commit -qm one && "${g[@]}" branch -qM main
  "${g[@]}" remote add origin "$BATS_TEST_TMPDIR/origin.git" && "${g[@]}" push -q -u origin main 2> /dev/null
  printf '## 1. Roadmap\n\n- [x] **Shipped.** (p1) [feature] done already\n' > "$P/TODO.done.md"
  sed -i '/Shipped/d' "$P/TODO.md"
  "${g[@]}" add -A && "${g[@]}" commit -qm rotate
  run bash -c "cd '$P' && NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  [[ "$output" != *Shipped* ]]
  run bash -c "cd '$P' && FZX_TOGGLES=done NO_COLOR=1 '$TODOS/source.sh' | cut -f2"
  [[ "$output" == *Shipped* && "$output" != *'●'* ]]
  run "$TODOS/preview.sh" "$P/TODO.done.md"$'\x1f3\x1fShipped'
  [[ "$output" != *'not pushed'* ]]
}

@test "dates: between the section and the title, added or done; the toggle's ways to write them, off leaves no column" {
  local d="$BATS_TEST_TMPDIR/dated"
  mkdir -p "$d"
  cat > "$d/TODO.md" << 'EOF2'
# T

## Sec

- [ ] **Old one.** (p2) [bug] (added 2026-10-20) x
- [ ] **New one.** (p2) [bug] (added 2026-10-26) x
- [ ] **No date.** (p2) [bug] x
- [x] **Finished.** (p2) [bug] (added 2026-10-01) (done 2026-10-26 06:15) x
EOF2
  row() { NO_COLOR=1 FZX_TOGGLES="done${1:+ $1}" "$TODOS/source.sh" --dir "$d" | cut -f2 | grep -F "$2"; }
  [[ "$(row dates=ago 'Old one')" == *"Sec  6 days   Old one" ]]
  [[ "$(row dates=ago 'New one')" == *"Sec  today    New one" ]]
  [[ "$(row dates=ago 'No date')" == *"Sec           No date" ]]
  [[ "$(row dates=ago Finished)" == *"Sec  3 hours  Finished" ]]
  [[ "$(row dates=ago-min 'Old one')" == *"Sec  6d     Old one" ]]
  [[ "$(row dates=ago-min Finished)" == *"Sec  3h     Finished" ]]
  [[ "$(row dates=date 'Old one')" == *"Sec  2026-10-20  Old one" ]]
  [[ "$(row dates=date Finished)" == *"Sec  2026-10-26  Finished" ]]
  [[ "$(row "" 'Old one')" == *"Sec  Old one" ]]
}

@test "add and done: a shorter or another fence inside a code block does not end it" {
  printf '# P\n\n## One\n\n- [ ] **First.** (p2) [bug] x\n\n````\n```\n## Not a heading\n- [ ] **Sample.** (p1) [bug] y\n````\n\n## Two\n\n- [ ] **Second.** (p2) [bug] z\n' > "$P/TODO.md"
  run bash -c "source '$FZX_REPO/lib/core.sh'; source '$FZX_REPO/modules/todos/source.sh'; awk \"\$TODOS_AWK_FENCE\"'{ fences() } fence == \"\" && /^## /' '$P/TODO.md'"
  [ "$output" = $'## One\n## Two' ]
}

@test "CRLF: no CR in sections, titles, categories or ids; a tick, a move to Completed and an added item keep the line ends" {
  printf '%s\r\n' '# T' '' 'Categories: module' '' '## One' '' '- [ ] Plain title' '      goes on' '' '## Two' '' \
    '- [ ] **Bold.** [module]' '- [ ] Other' > "$P/TODO.md"
  cd "$P"
  run "$TODOS/source.sh"
  [ "${#lines[@]}" -eq 3 ]
  [[ "$output" != *$'\r'* && "$output" == *'TODO.md:12 ☐  (P2) [module] Bold'* ]]
  [ "$(cut -f1 <<< "${lines[0]}")" = "$P/TODO.md"$'\x1f7\x1fPlain title' ]
  run "$TODOS/preview.sh" "$P/TODO.md"$'\x1f7\x1fPlain title'
  [[ "$output" == *"goes on"* && "$output" != *$'\r'* ]]
  "$TODOS/actions.sh" done "$P/TODO.md"$'\x1f7\x1fPlain title'
  [ "$(< "$P/TODO.md")" = "$(printf '%s\r\n' '# T' '' 'Categories: module' '' '## Two' '' '- [ ] **Bold.** [module]' '- [ ] Other' '' \
    '## Completed' '' '### One (completed 2026-10-26)' '' '- [x] Plain title (done 2026-10-26 09:15)' '      goes on')" ]
  export FZX_TTY="$BATS_TEST_TMPDIR/tty"
  printf 'New\n1\nmodule\n' > "$FZX_TTY"
  FZF_CURRENT_ITEM="$P/TODO.md"$'\x1f7\x1fBold\trest' "$TODOS/actions.sh" add --
  [ "$(sed -n 9p "$P/TODO.md")" = $'- [ ] **New** (p1) [module] (added 2026-10-26)\r' ]
}

@test "here: a TODO.md without a ## heading lists its items, and takes another" {
  printf '# Notes\n\n- [ ] **Alone.** (p1) [bug] x\n\ntext\n' > "$P/sub/TODO.md"
  run lines_of "$P/sub"
  [ "$output" = 'TODO.md:3 ☐  (P1) [bug] Alone' ]
  export FZX_TTY="$BATS_TEST_TMPDIR/tty"
  printf 'Two\n3\nbug\n' > "$FZX_TTY"
  cd "$P/sub"
  run "$TODOS/actions.sh" add --
  [ "$status" -eq 0 ]
  run lines_of "$P/sub"
  [ "${#lines[@]}" -eq 2 ]
}
