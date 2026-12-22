#!/bin/sh
# Build Lepine and run its tests (Swift Testing, through SwiftPM), printing only a short summary.
#
#   scripts/test.sh                       all tests
#   scripts/test.sh <Suite>               one suite, e.g. scripts/test.sh GoingTrainTests
#   scripts/test.sh <Suite>/<test>        one test,  e.g. scripts/test.sh GoingTrainTests/centerWheelTurnsOncePerHour
#   scripts/test.sh --no-gpu [<filter>]   leave out the suites listed in scripts/gpu-tests.txt
#                                         (for a machine without a real GPU; none uses it now)
#   scripts/test.sh --debug [<filter>]    build without optimization: slower tests, but a crash
#                                         points at the exact line (options combine, any order)
#   scripts/test.sh --validate [<filter>] run with Metal's API and shader validation: every GPU
#                                         call and memory access checked, many times slower; its
#                                         reports are counted and kept in the log
#
# Tests are built optimized (`-c release`): the geometry and rendering tests then take about 20 s
# in all, build included, against about five minutes unoptimized, though a rebuild after a change
# takes longer (about 24 s against 3 s). `-enable-testing` lets `@testable import` see inside
# the modules, and `-assert-config Debug` keeps `assert` and `assertionFailure` checks, which an
# optimized build would otherwise drop.
#
# The filter argument is passed to `swift test --filter`, so it is a regular expression matched
# against "<Module>.<Suite>/<test>()".
#
# Full output: build/test.log. Exit code 0 only when the build succeeded, at least one test ran,
# and every test passed.
#
# Traps it guards against:
# - Running from the wrong folder: it always runs from the repository root.
# - A filter that matches nothing: `swift test` then reports success with zero tests run. Here
#   that is a failure.
# - Mixed XCTest and Swift Testing summaries ("Executed 0 tests" next to a real result): XCTest is
#   switched off; the project uses Swift Testing only.
# - Build products scattered outside build/: SwiftPM's scratch folder is build/spm (ignored by git).
# - GPU suites timing each other: tests run one at a time (`--no-parallel`, below).
# - A GPU failure with no record of what else was running: the first line printed (and of the log)
#   gives the power source and any other Lepine or test run going.
# - Two projects' GPU tests at once on one Mac: each run holds a lock on a file shared by every
#   project using this line (below), so a second run waits for the first rather than sharing the
#   GPU with it (docs/bugs.md, GPU hangs).

# The lock: the script runs itself again under lockf(1), which holds the file locked until it
# ends. Exit code 75 (EX_TEMPFAIL) from the first try means another run holds it; 71 to 74, that
# lockf couldn't use the file (it then never started the tests, so they ran nowhere).
gpu_lock=/tmp/gpu-test-run.lock
if [ -z "$GPU_TEST_LOCK_HELD" ]; then
    export GPU_TEST_LOCK_HELD=1
    lockf -s -t 0 "$gpu_lock" "$0" "$@"
    lock_status=$?
    if [ $lock_status -ge 71 ] && [ $lock_status -le 74 ]; then
        echo "Couldn't lock $gpu_lock (lockf exit $lock_status); remove it if another user owns it." >&2
        exit 1
    fi
    if [ $lock_status -ne 75 ]; then exit $lock_status; fi
    echo "Waiting for another GPU test run on this Mac to finish ($gpu_lock)…"
    exec lockf -s "$gpu_lock" "$0" "$@"
fi

cd "$(dirname "$0")/.." || exit 1
mkdir -p build
# Pass record: a full run (no arguments) calls scripts/record-pass.py before the tests and again
# once every test passed; it records the commit for scripts/guard.py (no push to main without a
# pass) and the tests' time for scripts/check-tests.py (a step's "Test cost").
# ($# is reused below for swift test's own arguments, so the full run is remembered here.)
full_run=; [ $# -eq 0 ] && full_run=1
[ -n "$full_run" ] && python3 scripts/record-pass.py --start       # pass record
log=build/test.log

if [ ! -f Package.swift ]; then
    echo "No Package.swift yet (step 1 creates the Swift package)." >&2
    exit 1
fi

no_gpu=
debug=
validate=
while [ "$1" = --no-gpu ] || [ "$1" = --debug ] || [ "$1" = --validate ]; do
    [ "$1" = --no-gpu ] && no_gpu=1
    [ "$1" = --debug ] && debug=1
    [ "$1" = --validate ] && validate=1
    shift
done

if [ $# -gt 1 ]; then
    echo "usage: scripts/test.sh [--no-gpu] [--debug] [--validate] [<Suite> | <Suite>/<test>]" >&2
    exit 2
fi

filter=$1
# Swift compiler warnings are errors, so none pile up unseen (an Xcode update can bring new ones).
set -- -Xswiftc -warnings-as-errors
if [ -z "$debug" ]; then
    set -- "$@" -c release -Xswiftc -enable-testing -Xswiftc -assert-config -Xswiftc Debug
fi
if [ -n "$filter" ]; then
    set -- "$@" --filter "$filter"
fi
skipped=
if [ -n "$no_gpu" ]; then
    if [ ! -f scripts/gpu-tests.txt ]; then
        echo "--no-gpu needs scripts/gpu-tests.txt, which is missing." >&2
        exit 2
    fi
    # One suite name per line; strip comments and blank lines. Globbing off, so a name is never
    # matched against files. Anchored as ".<Suite>/" so a longer suite name isn't skipped too.
    set -f
    for suite in $(sed -e 's/#.*//' scripts/gpu-tests.txt); do
        set -- "$@" --skip "\\.$suite/"
        skipped="$skipped $suite"
    done
    set +f
fi
# NO_COLOR keeps terminal color codes out of the log, so grep can read it. --no-parallel runs one
# test at a time: suites sharing the GPU slow each other's passes, and PassTimerTests then saw tone
# mapping take 35–650 µs instead of about 9 (5 of 30 full runs failed in parallel, 0 of 30 serial;
# a full run takes about 19 s against 13).
# The conditions the run started in: GPU suites have failed now and then (docs/bugs.md, GPU
# hangs), more often on days the Mac was on battery or another GPU program or test run was
# going. Printed first and kept at the top of the log, so a failure can be set against them.
power=$(pmset -g batt 2>/dev/null | sed -nE "1s/.*'(.*)'.*/\1/p")
others=$(ps -Ao comm= | sed 's|.*/||' | grep -E '^(Lepine|swiftpm-testing-helper|xctest)$|PackageTests' | sort | uniq -c | awk '{printf "%s%s×%s", sep, $2, $1; sep=", "}')
# How long the Mac has been up, and the GPU restarts macOS has recorded since it started (its
# gpuEvent reports): before a restart on 2026-12-08, after about 14 days up, these failures were
# common; after it, none in hours of runs (docs/bugs.md).
boot=$(sysctl -n kern.boottime | sed -E 's/^\{ sec = ([0-9]+).*/\1/')
up_hours=$(( ($(date +%s) - boot) / 3600 ))
restarts=0
for report in /Library/Logs/DiagnosticReports/gpuEvent-*.ips; do
    [ -f "$report" ] && [ "$(stat -f %m "$report")" -gt "$boot" ] && restarts=$((restarts + 1))
done
conditions="Conditions: ${power:-power unknown}; other GPU programs or test runs: ${others:-none}; up ${up_hours} h, GPU restarts since: $restarts"
echo "$conditions"
echo "$conditions" >"$log"
if [ -n "$validate" ]; then
    # Metal's validation (Xcode's "Metal API Validation" and "Shader Validation"), switched on for
    # the test process by environment. nslog: report each error and carry on, so one run counts
    # them all rather than stopping at the first.
    export MTL_DEBUG_LAYER=1 MTL_DEBUG_LAYER_ERROR_MODE=nslog MTL_DEBUG_LAYER_WARNING_MODE=nslog
    export MTL_SHADER_VALIDATION=1
fi
NO_COLOR=1 swift test --scratch-path build/spm --disable-xctest --no-parallel "$@" >>"$log" 2>&1
status=$?
if [ -n "$validate" ]; then
    # Left out: the "enabled" banners, each encoder's "End Encoding Validation" heading and its
    # "unused binding" notes (a value set that one shader doesn't read: harmless).
    reports=$(grep -iE 'validation|MTLDebug|fault|invalid|out of bounds' "$log" |
        grep -vciE 'Validation Enabled|End Encoding Validation|unused (fragment|vertex|compute|kernel) binding')
    echo "Metal validation: $reports reports (grep -iE 'validation|MTLDebug' $log)."
fi

# Swift Testing ends each run with a line such as
#   "✔ Test run with 12 tests in 3 suites passed after 0.031 seconds."
#   "✘ Test run with 12 tests in 3 suites failed after 0.031 seconds with 2 issues."
# SwiftPM runs each test target as a separate run, so there is one such line per target: add
# them up, or an early target's result is hidden behind the last one's.
runs=$(grep -E 'Test run with [0-9]+ tests?' "$log")

# A test that crashes (a failed assert or precondition, say) takes its whole run with it: that
# run prints no summary line, only SwiftPM's "exited with unexpected signal".
crashed() { grep -q 'exited with unexpected signal' "$log"; }
report_crash() {
    echo "A test crashed:"
    # Swift's own message names the file and line ("…/X.swift:12: Fatal error: …").
    grep -E 'Fatal error|failed: file|Precondition failed|Assertion failed' "$log" | head -n 5
    [ -z "$debug" ] && echo "For the exact line: scripts/test.sh --debug${no_gpu:+ --no-gpu}${filter:+ $filter}"
    return 0
}

if [ -z "$runs" ]; then
    if grep -q 'No matching test cases were run' "$log"; then
        echo "No tests matched '$filter': counted as a failure."
        [ -n "$skipped" ] && echo "(--no-gpu left out:$skipped)"
    elif crashed; then
        report_crash
        echo "Full log: $log"
    else
        echo "Build failed. Errors:"
        if grep -q 'unable to spawn process.*MetalToolchain' "$log"; then
            # macOS mounts the Metal compiler under a new folder name now and then, and the build
            # cache remembers the old one.
            echo "The build cache points at an old Metal compiler. Move it away and run again:"
            echo "  mv build/spm build/spm-old-$(date +%Y%m%d-%H%M%S)"
        fi
        # Compiler errors start with a file path; package errors with "error:".
        grep -E '^(/.*: )?error:' "$log" | sed "s|^$(pwd)/||" | sort -u | head -n 20
        echo "Full log: $log"
    fi
    exit 1
fi

# Each failed expectation, one line each.
grep -E '^✘ Test .* recorded an issue' "$log" | head -n 20
if crashed; then report_crash; status=1; fi
count=$(printf '%s\n' "$runs" | sed -nE 's/.*Test run with ([0-9]+) tests?.*/\1/p' | awk '{n += $1} END {print n + 0}')
failed_runs=$(printf '%s\n' "$runs" | grep -c ' failed after')
if [ "$failed_runs" -gt 0 ] || [ $status -ne 0 ]; then
    echo "✘ $count tests in $(printf '%s\n' "$runs" | wc -l | tr -d ' ') runs: FAILED."
else
    echo "✔ $count tests in $(printf '%s\n' "$runs" | wc -l | tr -d ' ') runs: all passed."
fi
[ -n "$skipped" ] && echo "Left out (need a GPU, scripts/gpu-tests.txt):$skipped"
if [ "$count" = 0 ]; then
    echo "No tests ran: counted as a failure."
    exit 1
fi
if [ "$failed_runs" -gt 0 ] && [ $status -eq 0 ]; then status=1; fi
[ $status -ne 0 ] && echo "Full log: $log"

if [ $status -eq 0 ] && [ -n "$full_run" ]; then
    # The tests' own time, added up over the runs, so a rebuild doesn't count as slower tests.
    seconds=$(printf '%s\n' "$runs" | sed -nE 's/.* after ([0-9.]+) seconds.*/\1/p' | awk '{s += $1} END {print s + 0}')
    python3 scripts/record-pass.py --seconds "$seconds"            # pass record
    # Where the time went: the slowest suites, from lines such as
    #   "✔ Suite GoingTrainTests passed after 0.002 seconds."
    echo "Tests took $(printf %.0f "$seconds") s. Slowest suites:"
    sed -nE 's/^✔ Suite "?([^"]+)"? passed after ([0-9.]+) seconds.*/\2 \1/p' "$log" |
        sort -rn | head -n 5 | awk '{printf "  %.1f s  %s\n", $1, $2}'
    # The budget (recommended, owner OK'd, 2026-12-21): over it, prune (docs/howto.md, "Tests still lean").
    if awk "BEGIN {exit !($seconds > 60)}"; then
        echo "Warning: over the 60 s budget for a full run (docs/howto.md, \"Tests still lean\")."
    fi
fi
exit $status
