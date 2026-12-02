#!/usr/bin/env bats
# fzx's copies of fzf's tables against the installed fzf: the default binds (lib/keys.sh), the keys fzf takes with
# each modifier (the f1 grid) and the --color keys (colors:theme). An fzf upgrade that changes one fails here.
# The man page comes from `fzf --man` (fzf 0.53+), the binary's own, never a stale one on MANPATH.

load test_helper

setup() {
  setup_fzx
  export FZX_REPO
  command -v fzf > /dev/null || skip "fzf not installed"
  MAN="$BATS_TEST_TMPDIR/fzf.txt"
  MANWIDTH=200 fzf --man 2> /dev/null | col -bx > "$MAN" || :
  grep -q 'AVAILABLE ACTIONS' "$MAN" || skip "fzf --man gives no page (fzf before 0.53, or man missing)"
}

# man_binds: "key<TAB>action" from AVAILABLE ACTIONS' DEFAULT BINDINGS column; notes in parentheses dropped
man_binds() {
  awk '
    /^[ \t]*ACTION:/ { on = 1; next }
    on && /^ {0,4}[A-Z]/ { exit }
    on && /^[ \t]+[a-z]/ {
      line = $0; sub(/^[ \t]+/, "", line)
      act = line; sub(/[ \t].*/, "", act)
      rest = substr(line, length(act) + 1); sub(/\(.*/, "", rest)
      n = split(rest, t, /[ \t]+/)
      for (i = 1; i <= n; i++) if (t[i] != "") print t[i] "\t" act
    }' "$MAN"
}

# man_colors: "name<TAB>parent" from COLOR NAMES; a name indented under another falls back to it
man_colors() {
  awk '
    /^ *COLOR NAMES:/ { on = 1; next }
    on && /^ *$/ { exit }
    on {
      match($0, /^ */); ind = RLENGTH
      while (depth > 0 && inds[depth] >= ind) depth--
      parent = depth > 0 ? names[depth] : "-"
      depth++; inds[depth] = ind; names[depth] = $1
      print $1 "\t" parent
    }' "$MAN"
}

@test "fzf tables: the default binds match fzf's AVAILABLE ACTIONS" {
  run bash -c '
    source "$FZX_REPO/lib/core.sh"; source "$FZX_REPO/lib/keys.sh"
    while IFS=$'"'\t'"' read -r key act; do
      fzx::key_name "$key" key
      printf "%s\t%s\n" "$key" "$act"
    done | LC_ALL=C sort -u > "$BATS_TEST_TMPDIR/man.tsv"
    printf "%s\n" "$FZX_FZF_DEFAULT_BINDS" | LC_ALL=C sort -u | diff - "$BATS_TEST_TMPDIR/man.tsv"' < <(man_binds)
  [ "$status" -eq 0 ] || { printf 'FZX_FZF_DEFAULT_BINDS (<) vs fzf --man (>):\n%s\n' "$output"; return 1; }
  # the parse found the table, not nothing
  [ "$(man_binds | wc -l)" -gt 30 ]
}

@test "fzf tables: the --color keys and their fallbacks match fzf's COLOR NAMES" {
  run bash -c '
    source "$FZX_REPO/lib/core.sh"; source "$FZX_REPO/modules/colors/theme.sh"
    while IFS=$'"'\t'"' read -r name parent; do
      name="$(colors::_fzf_alias "$name")"
      [[ "$parent" == - ]] || parent="$(colors::_fzf_alias "$parent")"
      printf "%s\t%s\n" "$name" "$parent"
    done | LC_ALL=C sort > "$BATS_TEST_TMPDIR/man.tsv"
    printf "%s\n" "$COLORS_FZF_KEYS" | cut -f1,2 | LC_ALL=C sort | diff - "$BATS_TEST_TMPDIR/man.tsv"' < <(man_colors)
  [ "$status" -eq 0 ] || { printf 'COLORS_FZF_KEYS (<) vs fzf --man (>):\n%s\n' "$output"; return 1; }
  [ "$(man_colors | wc -l)" -gt 30 ]
}

@test "fzf tables: fzf binds every key the f1 grid lists" {
  run bash -c '
    source "$FZX_REPO/lib/core.sh"; source "$FZX_REPO/lib/keys.sh"
    bad=() n=0
    while IFS="|" read -ra groups; do
      prefix="${groups[0]}"
      for group in "${groups[@]:1}"; do
        for key in $group; do
          norm="$prefix$key"
          [[ "$prefix" == alt-shift- && "$key" =~ ^[A-Z]$ ]] && norm="alt-$key"
          fzx::key_name "$norm" norm
          n=$((n + 1))
          printf "x\n" | fzf --filter x --bind "$norm:accept" > /dev/null 2>&1 || bad+=("$norm")
        done
      done
    done < <(fzx::_keys_grid_rows)
    ((n > 150)) || { echo "only $n keys"; exit 1; }
    ((${#bad[@]} == 0)) || { printf "fzf refuses: %s\n" "${bad[*]}"; exit 1; }'
  [ "$status" -eq 0 ] || { printf '%s\n' "$output"; return 1; }
}
