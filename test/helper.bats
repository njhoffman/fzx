#!/usr/bin/env bats
# test/test_helper.bash's own helpers

load test_helper

@test "time_limit: as asked on a quiet machine, longer by the load per CPU, never past the most" {
  local n cpus
  cpus="$(nproc)"
  FZX_TEST_LOAD=0.42 time_limit n 10 60
  [ "$n" -eq 10 ]
  FZX_TEST_LOAD="$((cpus * 3)).10" time_limit n 10 60
  [ "$n" -eq 30 ]
  FZX_TEST_LOAD="$((cpus * 9)).10" time_limit n 10 60
  [ "$n" -eq 60 ]
}
