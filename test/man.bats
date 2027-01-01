#!/usr/bin/env bats
# the man module with stubbed man, tldr and nvim (calls logged) and a fixture tldr pages directory

load test_helper

MAN="$(readlink -f "$BATS_TEST_DIRNAME/../modules/man")"

setup() {
  setup_fzx
  export NO_COLOR=1 CALLS="$BATS_TEST_TMPDIR/calls" PAGES="$BATS_TEST_TMPDIR/tldr"
  mkdir -p "$BATS_TEST_TMPDIR/bin" "$PAGES/pages.en/common" "$PAGES/pages.en/linux" "$PAGES/pages.en/osx"
  # the pages man -w names: files of the test's own (a host's /usr/share/man varies: uutils' rust-ls is not on CI,
  # and man::where asks again for a remembered page whose file is gone)
  export MANPAGES="$BATS_TEST_TMPDIR/manpages"
  mkdir -p "$MANPAGES/man1"
  : > "$MANPAGES/man1/rust-ls.1.gz"
  : > "$MANPAGES/man1/printf.1.gz"
  cat > "$BATS_TEST_TMPDIR/bin/man" << 'STUB'
#!/usr/bin/env bash
printf 'man %s\n' "$*" >> "$CALLS"
if [[ "$1" == -k ]]; then
  printf '%s\n' 'ls (1)               - list directory contents' \
    'gzip, gunzip (1)     - compress or expand files' \
    'openssl (1ssl)       - OpenSSL command line program' \
    'mount (8)            - mount a filesystem' \
    'printf (3)           - formatted output conversion' \
    'printf (1)           - format and print data' \
    'passwd (5)           - the password file' \
    'ls (1)               - list directory contents'
  exit 0
fi
# the zsh mode's pages: fixtures in $ZSHMAN (zsh_pages)
[[ "$1" == -- ]] && shift
if [[ "$1" == -w ]]; then
  shift
  [[ "$1" == -- ]] && shift
  [[ -n "${ZSHMAN:-}" && -f "$ZSHMAN/$1" ]] && { printf '%s\n' "$ZSHMAN/$1"; exit 0; }
  # a page another package provides under its own name (uutils' ls), and one in section 1 of two
  case "$1" in
    ls) printf '%s\n' "$MANPAGES/man1/rust-ls.1.gz" ;;
    printf) printf '%s\n' "$MANPAGES/man1/printf.1.gz" ;;
    *) exit 16 ;;
  esac
  exit 0
fi
[[ -n "${ZSHMAN:-}" && -f "$ZSHMAN/${1:-}" ]] && { cat "$ZSHMAN/$1"; exit 0; }
printf 'PAGE %s\n' "$*"
STUB
  cat > "$BATS_TEST_TMPDIR/bin/tldr" << 'STUB'
#!/usr/bin/env bash
printf 'tldr %s\n' "$*" >> "$CALLS"
case "$1" in
  --show-paths) printf 'Cache dir:        /x\nPages dir:        %s/\n' "$PAGES" ;;
  --list)
    if [[ -n "${TLDR_NO_CACHE:-}" ]]; then
      printf 'Page cache not found. Please run `tldr --update` to download the cache.\n\n  [updates]\n  auto_update = true\n'
      exit 1
    fi
    printf 'tar\nzip\n' ;;
  *) printf 'TLDR %s\n' "${@: -1}" ;;
esac
STUB
  printf '#!/usr/bin/env bash\nprintf "nvim %%s\\n" "$*" >> "$CALLS"\n' > "$BATS_TEST_TMPDIR/bin/nvim"
  chmod +x "$BATS_TEST_TMPDIR/bin/"*
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  printf '# tar\n\n> Archiving utility.\n> More.\n' > "$PAGES/pages.en/common/tar.md"
  printf '# tar\n\n> The linux tar.\n' > "$PAGES/pages.en/linux/tar.md"
  printf '# apt\n\n> Debian package manager.\n' > "$PAGES/pages.en/linux/apt.md"
  printf '# brew\n\n> macOS packages.\n' > "$PAGES/pages.en/osx/brew.md"
}

src() { FZX_MODE="$1" "$MAN/source.sh"; }

@test "commands: sections 1 and 8 (1ssl too), names of a shared line apart, each page once, short names first" {
  run src commands
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "${lines[@]}" | cut -f1 | tr '\n' ' ')" = "ls(1) gzip(1) mount(8) gunzip(1) printf(1) openssl(1ssl) " ]
  [[ "${lines[0]}" == "ls(1)"$'\t'"ls "*"1 "*"list directory contents" ]]
}

@test "all: every section; FZX_MAN_SECTIONS picks the commands sections" {
  run src all
  [[ "$output" == *"printf(3)"* && "$output" == *"passwd(5)"* ]]
  [ "${#lines[@]}" -eq 8 ]
  mkdir -p "$FZX_CONFIG_DIR/modules/man"
  echo 'FZX_MAN_SECTIONS=(5)' > "$FZX_CONFIG_DIR/modules/man/config.sh"
  run src commands
  [ "$output" = "passwd(5)"$'\t'"$(printf '%-28s %-8s %s' passwd 5 'the password file')" ]
}

@test "tldr: descriptions from the pages, common before the platform, other platforms left out" {
  run src tldr
  [ "$(printf '%s\n' "${lines[@]}" | cut -f1 | tr '\n' ' ')" = "apt tar " ]
  [[ "$output" == *"tar"*common*"Archiving utility." ]]
  [[ "$output" != *"linux tar"* ]]
}

@test "tldr: without a pages directory, tealdeer's list; with no page cache either, a note row, not its advice" {
  FZX_MAN_TLDR_PAGES="$BATS_TEST_TMPDIR/none" run src tldr
  [ "$(printf '%s\n' "${lines[@]}" | cut -f1 | tr '\n' ' ')" = "tar zip " ]
  TLDR_NO_CACHE=1 FZX_MAN_TLDR_PAGES="$BATS_TEST_TMPDIR/none" run src tldr
  [ "$output" = $'\tno tldr pages: tealdeer has no page cache yet (run tldr --update)' ]
}

@test "preview: the page by section at the preview's width, a tldr page, nothing for no id" {
  FZF_PREVIEW_COLUMNS=50 run "$MAN/preview.sh" 'printf(3)'
  [[ "$output" == *"PAGE 3 -- printf"* ]]
  FZX_MODE=tldr run "$MAN/preview.sh" tar
  [ "$output" = "TLDR tar" ]
  run "$MAN/preview.sh" ''
  [ -z "$output" ]
}

@test "actions: open each page in turn, nvim the first with :Man; tldr pages as their file" {
  "$MAN/actions.sh" open 'ls(1)' 'mount(8)'
  grep -qx 'man 1 -- ls' "$CALLS"
  grep -qx 'man 8 -- mount' "$CALLS"
  "$MAN/actions.sh" nvim 'printf(3)' 'ls(1)'
  grep -qx 'nvim -c Man 3 printf -c only' "$CALLS"
  FZX_MODE=tldr "$MAN/actions.sh" nvim apt
  grep -qx "nvim -R -- $PAGES/pages.en/linux/apt.md" "$CALLS"
  run "$MAN/actions.sh" bogus x
  [ "$status" -eq 2 ]
}

@test "content: man -K over the sections, a row per page with its description; a short query searches nothing and says why" {
  cat > "$BATS_TEST_TMPDIR/bin/man" << 'STUB'
#!/usr/bin/env bash
printf 'man %s\n' "$*" >> "$CALLS"
case "$1" in
  -k) printf '%s\n' 'ls (1)               - list directory contents' ;;
  -K) printf '%s\n' /usr/share/man/man1/ls.1.gz /usr/share/man/de/man1/ls.1.gz /usr/share/man/man8/git.x.8ssl.xz ;;
  *) printf 'one\ntwo\nthree\nfour\nfive\nsix\nthe Needle is here\nafter\n' ;;
esac
STUB
  FZX_MODE=content FZF_QUERY=nee.le run "$MAN/source.sh"
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == $'ls(1)\tls '*'list directory contents' ]]
  [[ "${lines[1]}" == $'git.x(8ssl)\tgit.x '* ]]
  grep -qx 'man -K -w -s 1:8 --regex -- nee.le' "$CALLS"
  : > "$CALLS"
  FZX_MODE=content FZF_QUERY=ne run "$MAN/source.sh"
  [[ "$output" == *"type 3 characters or more"* && "$output" != *ls* ]]
  ! grep -q -- -K "$CALLS"
  # the preview starts just above the match
  FZX_MODE=content FZF_QUERY=nee.le run "$MAN/preview.sh" 'ls(1)'
  [[ "${lines[0]}" == "line 7, the first match" ]]
  [[ "$output" == *"the Needle is here"* && "$output" == *three* && "$output" != *two* ]]
  FZX_MODE=content FZF_QUERY=absent run "$MAN/preview.sh" 'ls(1)'
  [[ "$output" == one* ]]
}

@test "alt-v: the preview goes man, tldr, cheat sheet and round; a cheat sheet is kept, an old one stands in" {
  load_libs log session
  fzx::session_create man "$MAN"
  cat > "$BATS_TEST_TMPDIR/bin/curl" << 'STUB'
#!/usr/bin/env bash
printf 'curl %s\n' "${@: -1}" >> "$CALLS"
[[ -e "$BATS_TEST_TMPDIR/offline" ]] && exit 6
printf '# a cheat sheet\n'
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/curl"
  run "$FZX" _cb transform view
  [ "$output" = 'change-preview-label( tldr )+refresh-preview' ]
  run "$FZX" _cb preview 'ls(1)'
  [[ "$output" == *"TLDR ls"* ]]
  run "$FZX" _cb transform view
  [[ "$output" == *"( cheat )"* ]]
  run "$FZX" _cb preview 'ls(1)'
  [[ "$output" == *"a cheat sheet"* ]]
  run "$FZX" _cb preview 'ls(1)'
  [ "$(grep -c 'curl https://cht.sh/ls?T' "$CALLS")" -eq 1 ]
  # a name with a / or a blank stays one part of the path
  run "$FZX" _cb preview '../x y(1)'
  grep -qx 'curl https://cht.sh/%2E%2E%2F%78%20%79?T' "$CALLS"
  touch "$BATS_TEST_TMPDIR/offline" && touch -d '3 days ago' "$FZX_CACHE_DIR/man/cheat/ls"
  run "$FZX" _cb preview 'ls(1)'
  [[ "$output" == *"a cheat sheet"* ]]
  run "$FZX" _cb preview 'dd(1)'
  [[ "$output" == *"no cheat sheet: dd"* ]]
  run "$FZX" _cb transform view
  [[ "$output" == *"( man )"* ]]
  run "$FZX" _cb preview 'ls(1)'
  [[ "$output" == *"PAGE 1 -- ls"* ]]
}

@test "under fzx: enter opens, alt-n nvim, names lead the ranking" {
  stub_fzf
  run "$FZX" -m man
  [ "$status" -eq 0 ]
  [[ "$(fzf_bind enter)" == *'_cb action open'* ]]
  [[ "$(fzf_bind alt-V)" == *'_cb action nvim'* ]]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --tiebreak=begin,index "* ]]
}

# zsh_pages: fixture zsh manual pages as man prints them (7-column entries, text at 14) in $ZSHMAN
zsh_pages() {
  export ZSHMAN="$BATS_TEST_TMPDIR/zshman"
  mkdir -p "$ZSHMAN"
  cat > "$ZSHMAN/zshoptions" << 'PAGE'
NAME
       zshoptions - zsh options

SPECIFYING OPTIONS
       HISTSIZE is not an entry here: this section is not read.
              Indented text.

DESCRIPTION OF OPTIONS
   Changing Directories
       AUTO_CD (-J)
              If a command is issued that can't be executed, perform the cd command.  More text.

       CD_SILENT
              Never print the working directory after a cd.

   Zle
       EMACS  If ZLE is loaded, turning on this option has the effect of `bindkey -e'.  More.

       lowercase_name
              Not an option name.

OPTION ALIASES
       BRACE_EXPAND
              NO_IGNORE_BRACES (ksh and bash compatibility)
PAGE
  cat > "$ZSHMAN/zshbuiltins" << 'PAGE'
SHELL BUILTIN COMMANDS
       . file [ arg ... ]
              Read commands from file and execute them.

       bindkey
              See the section `Zle Builtins' in zshzle(1).

       sched  See the section `The zsh/sched Module' in zshmodules(1).

       set [ {+|-}options | {+|-}o [ option_name ] ] ... [ {+|-}A [ name ] ]
           [ arg ... ]
              Set the options for the shell and/or set the positional parameters.  More.
PAGE
  cat > "$ZSHMAN/zshparam" << 'PAGE'
PARAMETERS SET BY THE SHELL
       status <S> <Z>
              Same as ?.

PARAMETERS USED BY THE SHELL
       path <S> <Z> (PATH <S>)
              An array (colon-separated list) of directories to search for commands.  When set.
PAGE
  cat > "$ZSHMAN/zshmisc" << 'PAGE'
PRECOMMAND MODIFIERS
       A simple command may be preceded by a precommand modifier, which will alter how the command is
       interpreted.

       -      The command is executed with a `-' prepended to its argv[0] string.

       noglob Filename generation (globbing) is not performed on any of the words.

COMPLEX COMMANDS
       A complex command in zsh is one of the following:

       if list then list [ elif list then list ] ... [ else list ] fi
              The if list is executed, and if it returns a zero exit status, the then list is executed.

       [[ exp ]]
              Evaluates the conditional expression exp and return a zero exit status if it is true.

       word ... () [ term ] command
              where term is one or more newline or ;.  Another form of function definition.
PAGE
  cat > "$ZSHMAN/zshzle" << 'PAGE'
ZLE BUILTINS
       The ZLE module contains three related builtin commands.  The
       bindkey command manipulates keymaps and key bindings.

       bindkey [ options ] -l [ -L ] [ keymap ... ]
       bindkey [ options ] -d
              bindkey's options can be divided into three categories:

STANDARD WIDGETS
       accept-line (^J ^M) (^J ^M) (^J ^M)
              Finish editing the buffer.  Normally this executes it.

       vi-change-whole-line (unbound) (S) (unbound)
              Kill the current line.
PAGE
}

@test "zsh: the manual's entries with their kind and first sentence; inline tags, synopses, pointers" {
  zsh_pages
  run src zsh
  [ "$status" -eq 0 ]
  local ids
  ids="$(printf '%s\n' "$output" | cut -f1 | sort | paste -sd' ')"
  [ "$ids" = "zshbuiltins:. zshbuiltins:sched zshbuiltins:set zshmisc:- zshmisc:[[ zshmisc:if zshmisc:noglob zshoptions:AUTO_CD zshoptions:CD_SILENT zshoptions:EMACS zshparam:path zshparam:status zshzle:accept-line zshzle:bindkey zshzle:vi-change-whole-line" ]
  [[ "$output" == *$'zshoptions:AUTO_CD\tAUTO_CD '*" option      If a command is issued that can't be executed, perform the cd command."* ]]
  [[ "$output" == *$'zshoptions:EMACS\t'*"If ZLE is loaded, turning on this option has the effect of \`bindkey -e'."* ]]
  [[ "$output" == *$'zshbuiltins:set\t'*"builtin     Set the options for the shell and/or set the positional parameters."* ]]
  [[ "$output" == *$'zshzle:bindkey\t'*"zle builtin bindkey's options can be divided into three categories:"* ]]
  [[ "$output" == *$'zshparam:status\t'*"parameter   Same as ?."* ]]
}

@test "zsh: the index is cached by the pages' files and times; a changed page builds it again" {
  zsh_pages
  src zsh > /dev/null
  : > "$CALLS"
  src zsh > /dev/null
  run grep -cx 'man zshoptions' "$CALLS"
  [ "$output" = 0 ]
  [ "$(find "$FZX_CACHE_DIR/man" -name 'zsh-*.tsv' | wc -l)" -eq 1 ]
  touch -d '2001-01-01' "$ZSHMAN/zshoptions"
  src zsh > /dev/null
  grep -qx 'man zshoptions' "$CALLS"
  [ "$(find "$FZX_CACHE_DIR/man" -name 'zsh-*.tsv' | wc -l)" -eq 1 ]
}

@test "zsh: the preview is the entry's text alone; a sentence starting with the name is not the entry" {
  zsh_pages
  FZX_MODE=zsh run "$MAN/preview.sh" zshoptions:AUTO_CD
  [ "${lines[0]}" = "AUTO_CD (-J)" ]
  [[ "$output" == *"perform the cd command"* && "$output" != *CD_SILENT* ]]
  FZX_MODE=zsh run "$MAN/preview.sh" zshzle:bindkey
  [ "${lines[0]}" = "bindkey [ options ] -l [ -L ] [ keymap ... ]" ]
  [[ "$output" != *"keymaps and key bindings"* && "$output" == *"three categories"* ]]
  FZX_MODE=zsh run "$MAN/preview.sh" zshbuiltins:sched
  [[ "${lines[0]}" == "sched  See the section"* ]]
  [ "${#lines[@]}" -eq 1 ]
}

@test "zsh: open runs less at the entry's line (no \$ in the + command), nvim searches at VimEnter" {
  zsh_pages
  printf '#!/usr/bin/env bash\nprintf "less %%s\\n" "$*" >> "$CALLS"\ncat > /dev/null\n' > "$BATS_TEST_TMPDIR/bin/less"
  chmod +x "$BATS_TEST_TMPDIR/bin/less"
  FZX_MODE=zsh "$MAN/actions.sh" open zshoptions:AUTO_CD 'zshbuiltins:.'
  grep -qxF 'less -R -j3 +/^ {7}AUTO_CD\b' "$CALLS"
  grep -qxF 'less -R -j3 +/^ {7}\. ' "$CALLS"
  FZX_MODE=zsh "$MAN/actions.sh" nvim zshoptions:CD_SILENT
  grep -qxF "nvim -c Man zshoptions -c only -c autocmd VimEnter * ++once call search('^\\s\\{7}\\VCD_SILENT\\m\\>')" "$CALLS"
}

@test "zsh: in the menu where the zsh pages are installed, counting the entries" {
  load_libs log
  source "$MAN/manifest.sh"
  run man::applicable man:zsh
  [ "$status" -ne 0 ]
  zsh_pages
  man::applicable man:zsh
  [ "$(man::summary man:zsh)" = "15 entries" ]
}

# overstruck TEXT: man's bold for TEXT (each character struck twice)
bold() { local t="$1" o="" i; for ((i = 0; i < ${#t}; i++)); do o+="${t:i:1}"$'\b'"${t:i:1}"; done; printf '%s' "$o"; }
# under TEXT: man's underline
under() { local t="$1" o="" i; for ((i = 0; i < ${#t}; i++)); do o+=$'_\b'"${t:i:1}"; done; printf '%s' "$o"; }

@test "style: man's bold, options, underlined arguments, headings ruled, subsections, header, references" {
  unset NO_COLOR
  load_libs log
  source "$MAN/preview.sh" || :
  declare -gA FZX_COLORS
  FZX_COLORS=([man_body]=B [man_bold]=K [man_option]=O [man_arg]=A [man_heading]=H [man_rule]=R [man_sub]=S
    [man_header]=T [man_ref]=F [man_match]=M)
  local page
  page="LS(1)   User Commands   LS(1)"$'\n\n'"$(bold NAME)"$'\n'"       $(bold ls) $(bold --all) $(under FILE) see grep(1)"$'\n'
  page+="   $(bold Generic) $(bold Options)"$'\n'"GNU 9.4   2024   LS(1)"
  FZF_PREVIEW_COLUMNS=5 run man::style --page <<< "$page"
  [ "${lines[0]}" = $'\e[TmLS(1)   User Commands   LS(1)\e[0m' ]
  [ "${lines[1]}" = $'\e[HmNAME\e[0m' ]
  [ "${lines[2]}" = $'\e[Rm─────\e[0m' ]
  [ "${lines[3]}" = $'\e[Bm       \e[0m\e[Kmls\e[0m\e[Bm \e[0m\e[Om--all\e[0m\e[Bm \e[0m\e[AmFILE\e[0m\e[Bm see \e[0m\e[Fmgrep(1)\e[0m' ]
  [ "${lines[4]}" = $'\e[Sm   Generic Options\e[0m' ]
  [ "${lines[5]}" = $'\e[TmGNU 9.4   2024   LS(1)\e[0m' ]
  # an excerpt: no header, no headings (its indent was taken off); the match line marked
  run man::style --no-headings --mark 2 <<< $'NAME\nplain'
  [ "${lines[0]}" = $'\e[BmNAME\e[0m' ]
  [[ "${lines[1]}" == $'\e[Mm\e[Bmplain\e[0;Mm\e[K\e[0m' ]]
  # groff's SGR instead of overstrikes; no rule
  FZX_COLORS[man_rule]=""
  run man::style <<< $'TITLE\n   \e[1mls\e[0m \e[4mFILE\e[24m'
  [ "${lines[0]}" = $'\e[HmTITLE\e[0m' ]
  [ "${lines[1]}" = $'\e[Bm   \e[0m\e[Kmls\e[0m\e[Bm \e[0m\e[AmFILE\e[0m' ]
  # NO_COLOR: the text alone
  NO_COLOR=1 run man::style --page <<< "$page"
  [ "${lines[2]}" = "       ls --all FILE see grep(1)" ]
}

@test "style: streamed: the footer is the last line that is not blank, its blank lines after it; overstrikes and SGR" {
  unset NO_COLOR
  load_libs log
  source "$MAN/preview.sh" || :
  declare -gA FZX_COLORS
  FZX_COLORS=([man_body]=B [man_bold]=K [man_option]=O [man_arg]=A [man_heading]=H [man_rule]="" [man_sub]=S
    [man_header]=T [man_ref]=F [man_match]=M)
  run man::style --page <<< $'HEAD\n  text\n\nFOOT\n\n  '
  [ "$output" = $'\e[TmHEAD\e[0m\n\e[Bm  text\e[0m\n\n\e[TmFOOT\e[0m\n\n\e[Bm  \e[0m' ]
  # a last line that is indented is text, not the footer
  run man::style --page <<< $'HEAD\n  last\n'
  [ "${lines[1]}" = $'\e[Bm  last\e[0m' ]
  # bold from groff's SGR ends with its line
  run man::style <<< $'  \e[1mone\n  two\e[0m x'
  [ "${lines[0]}" = $'\e[Bm  \e[0m\e[Kmone\e[0m' ]
  [ "${lines[1]}" = $'\e[Bm  two x\e[0m' ]
  # a backspace overstrikes the character before it; at the start of a line it is text
  run man::style <<< $'  \ba\n\bb'
  [ "${lines[0]}" = $'\e[Bm \e[0m\e[Kma\e[0m' ]
  [ "${lines[1]}" = $'\e[Hm\bb\e[0m' ]
}

@test "style: the preview asks man for its markup; a zsh entry is found in a page that has it" {
  FZF_PREVIEW_COLUMNS=50 run "$MAN/preview.sh" 'ls(1)'
  grep -q 'man 1 -- ls' "$CALLS"
  # the stub prints its markup when asked to keep it
  cat > "$BATS_TEST_TMPDIR/bin/man" << STUB
#!/usr/bin/env bash
[[ "\${MAN_KEEP_FORMATTING:-}" == 1 ]] || { echo "no markup asked"; exit 0; }
printf '%s\n' 'DESCRIPTION OF OPTIONS' '       $(bold AUTO_CD) ($(bold -J))' '              If a command is issued' '       $(bold BEEP)' '              Beep.'
STUB
  FZX_MODE=zsh run "$MAN/preview.sh" zshoptions:AUTO_CD
  [ "${lines[0]}" = "AUTO_CD (-J)" ]
  [[ "$output" == *"If a command is issued"* && "$output" != *Beep* ]]
}

@test "preview-item: a bare name in the first section man finds it in, without listing the pages; a miss as fast" {
  run "$FZX" preview-item man:commands ls
  [ "$status" -eq 0 ]
  # uutils' page for ls: the section is the file's, the name the word's
  [[ "$output" == "PAGE 1 -- ls"* ]]
  run "$FZX" preview-item man:commands 'printf(3)'
  [[ "$output" == "PAGE 3 -- printf"* ]]
  run "$FZX" preview-item man:commands nosuch
  [ "$status" -ne 0 ]
  [[ "$output" == *"no item nosuch"* ]]
  ! grep -q 'man -k' "$CALLS" || false
  # where a page is, is remembered: man -w once per name
  : > "$CALLS"
  "$FZX" preview-item man:commands ls > /dev/null
  ! grep -q 'man -w' "$CALLS" || false
}

@test "preview-item: a bare zsh name in the first page with it; options as zsh reads them, parameters in any case" {
  zsh_pages
  local w want
  declare -A cases=([set]="Set the options" [AUTO_CD]="perform the cd" [autocd]="perform the cd" [Auto_Cd]="perform the cd"
    [NOAUTOCD]="perform the cd" [accept-line]="Finish editing" [PATH]="directories to search" [noglob]="globbing"
    ['[[']="conditional expression" [if]="the then list")
  for w in "${!cases[@]}"; do
    run "$FZX" preview-item man:zsh "$w"
    [[ "$output" == *"${cases[$w]}"* ]] || { echo "$w: $output"; return 1; }
  done
  run "$FZX" preview-item man:zsh nosuch
  [ "$status" -ne 0 ]
  [[ "$output" == *"no item nosuch"* ]]
}

@test "zsh: zshmisc's reserved words and precommand modifiers are entries; a function definition's word is not" {
  zsh_pages
  run src zsh
  [[ "$output" == *$'zshmisc:if\t'*"reserved word"* && "$output" == *$'zshmisc:[[\t'* && "$output" == *$'zshmisc:noglob\t'* ]]
  [[ "$output" == *$'zshmisc:-\t'* ]]
  [[ "$output" != *$'zshmisc:word\t'* && "$output" != *$'zshmisc:A\t'* ]]
}

@test "zsh: a page is rendered once per width for the previews; the next entry is read out of it" {
  zsh_pages
  FZX_MODE=zsh FZF_PREVIEW_COLUMNS=80 "$MAN/preview.sh" zshbuiltins:set > /dev/null
  : > "$CALLS"
  FZX_MODE=zsh FZF_PREVIEW_COLUMNS=80 run "$MAN/preview.sh" zshbuiltins:.
  [[ "$output" == *"Read commands from file"* ]]
  ! grep -q '^man zshbuiltins' "$CALLS" || false
  FZX_MODE=zsh FZF_PREVIEW_COLUMNS=60 "$MAN/preview.sh" zshbuiltins:. > /dev/null
  grep -q '^man zshbuiltins' "$CALLS"
}

@test "content: pages are listed where man -k knows none (no database)" {
  printf '#!/usr/bin/env bash\ncase "$1" in -K) echo /usr/share/man/man1/ls.1.gz ;; esac\n' > "$BATS_TEST_TMPDIR/bin/man"
  FZX_MODE=content FZF_QUERY=needle run "$MAN/source.sh"
  [ "${#lines[@]}" -eq 1 ]
  [[ "${lines[0]}" == $'ls(1)\tls '* ]]
}

@test "content: an expression that is none is named, not taken for no match" {
  printf '#!/usr/bin/env bash\nprintf "man %%s\\n" "$*" >> "$CALLS"\n' > "$BATS_TEST_TMPDIR/bin/man"
  FZX_MODE=content FZF_QUERY='foo(' run "$MAN/source.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == $'\tnot a regular expression: foo(' ]]
  ! grep -q -- -K "$CALLS" 2> /dev/null || false
  FZX_MODE=content FZF_QUERY='foo[(]' run "$MAN/source.sh"
  [[ "$output" == *"no page's text matches foo[(]"* ]]
}
