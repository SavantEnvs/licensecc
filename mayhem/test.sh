#!/usr/bin/env bash
#
# mayhem/test.sh — RUN this repo's OWN functional test suite (already built by mayhem/build.sh).
# exit 0 = pass. EDIT per repo. PATCH-grade oracle: after an agent patches the source, the grader
# rebuilds (build.sh) then runs this. DELETE this file if the repo has no meaningful tests.
#
# IMPORTANT:
#  * Must assert BEHAVIOR/OUTPUT, not just exit status. The oracle has to check asserted values /
#    golden-output diffs / known-answer results — so a PATCH that "fixes" a bug by making the program
#    exit(0) (or any no-op) FAILS here. Running inputs and checking only "exit 0 / didn't crash" is
#    NOT a functional test (it's trivially reward-hackable) — use the project's real assertion suite.
#  * Do NOT build here — mayhem/build.sh already compiled the test suite (with the project's normal
#    flags). This script only RUNS the pre-built tests and reports counts. If the test runner is
#    missing, that's a build.sh bug — fail loudly rather than silently rebuilding.
#  * REQUIRED OUTPUT — a CTRF (https://ctrf.io) summary so Mayhem/the PATCH grader reads the counts:
#      - writes a CTRF JSON report to ${CTRF_REPORT:-$SRC/ctrf-report.json}, and
#      - prints a one-line `CTRF {...}` marker to stdout (same JSON, compact).
#    Only `results.summary` (with tests/passed/failed/pending/skipped/other) is required.
#    Use the emit_ctrf helper below; it computes tests = passed+failed+skipped and sets the exit
#    code (0 iff failed==0). Map your framework's output to passed/failed/skipped.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${MAYHEM_JOBS:=$(nproc)}"   # build parallelism; env-overridable, falls back to nproc (use -j"$MAYHEM_JOBS")
cd "$SRC"

# emit_ctrf <tool> <passed> <failed> [skipped] [pending] [other]
# Writes a CTRF report (file + stdout `CTRF {...}` marker) and returns non-zero iff failed>0.
emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

# 1) Upstream's boost.test suite (built by build.sh in build/tests), through ctest.
#    Three tests read host hardware a sandboxed container may not have, and are reported as skipped:
#    test_os_linux (needs a block device with an id under /dev/disk/by-id and a machine id),
#    test_system_id (needs a readable DMI system id) and test_network (needs a non-loopback network
#    adapter, absent under `docker run --network none`). Their result depends on the host, not the code.
TESTDIR="$SRC/build/tests"
[ -f "$TESTDIR/CTestTestfile.cmake" ] || { echo "test suite not built: run mayhem/build.sh" >&2; emit_ctrf cmake-ctest 0 1; exit 1; }
passed=0; failed=0; skipped=0
ctest_out="$(cd "$TESTDIR" && ctest -E "^(test_os_linux|test_system_id|test_network)$" --timeout 120 2>&1)"
echo "$ctest_out"
p=$(grep -cE 'Test +#[0-9]+: .* Passed' <<<"$ctest_out" || true)
f=$(grep -cE 'Test +#[0-9]+: .*(\*\*\*|Failed|Exception|Timeout|Not Run)' <<<"$ctest_out" || true)
total=$(cd "$TESTDIR" && ctest -N | sed -n 's/^Total Tests: //p')
ran=$(( p + f ))
skipped=$(( total - ran ))
passed=$(( passed + p )); failed=$(( failed + f ))
[ "$p" -gt 0 ] || { echo "ctest ran no passing tests" >&2; failed=$(( failed + 1 )); }

# 2) Known-answer checks on committed licenses (mayhem/fixtures, signed with the committed project key
#    in mayhem/lcc-project): lccinspector verifies each one through acquire_license(LICENSE_PATH) and
#    must print the expected verdict.
INSPECTOR="$TESTDIR/src/inspector/lccinspector"
[ -x "$INSPECTOR" ] || { echo "lccinspector not built" >&2; failed=$(( failed + 1 )); }
check() { # check <fixture> <expected line>
  local out
  out="$("$INSPECTOR" "$SRC/mayhem/fixtures/$1.lic" 2>&1)"
  if grep -qF -- "$2" <<<"$out"; then passed=$(( passed + 1 )); echo "PASS inspector $1"
  else failed=$(( failed + 1 )); echo "FAIL inspector $1: expected [$2], got:"; echo "$out" | tail -5; fi
}
check good     "default project [DEFAULT]: license OK"
check features "project [FEATUREX]: license OK"
check expired  "default project [DEFAULT]:license expired"
check tampered "default project [DEFAULT]:license signature didn't match with current license"
check wronghw  "default project [DEFAULT]:Calculated identifier and the one provided in license didn't match"
check garbage  "default project [DEFAULT]:this product was not licensed"

emit_ctrf cmake-ctest+lccinspector "$passed" "$failed" "$skipped"
