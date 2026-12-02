#!/usr/bin/env bash
# tests menu entries, where test-progress is installed (FZX_TESTS_CMD)

tests::manifest() {
  fzx::entry tests "test runs (test-progress): every project's"
  fzx::entry tests:failures "test runs: the failing tests"
}

tests::applicable() {
  command -v "${FZX_TESTS_CMD:-test-progress}" > /dev/null
}

# tests::summary <target>: how many runs are going and how many failed today
tests::summary() {
  "${FZX_TESTS_CMD:-test-progress}" list --tsv -n "${FZX_TESTS_RUNS:-400}" 2> /dev/null |
    command awk -F'\t' -v midnight="$(date -d 'today 00:00' +%s)" '
      $5 == "running" { r++ }
      $5 ~ /^failed/ && $11 >= midnight { f++ }
      END { printf "%d running, %d failed today\n", r, f }'
}

# the summaries are cached once for every directory: they describe the machine's runs
tests::summary_global() { :; }
