#!/bin/sh
# Run one GPU test suite many times and count the runs that fail: for faults that show once in
# hundreds or thousands of frames, as the GPU hangs (docs/bugs.md). Not part of the normal run.
#
#   scripts/soak.sh [<runs>] [<filter>]   default: 10 runs of RepeatedRenderTests
#   scripts/soak.sh 10 all                 10 full test runs
#
# Each run goes through scripts/test.sh (so it takes the GPU-test lock and prints its
# conditions line). Results go in build/soak/<date-time>/: summary.txt, and for each failed run
# its test log and the system's GPU log lines from the run (`log show`), where macOS's own
# account of a hang or fault is kept. Close Lepine first: it fills the GPU by default.

cd "$(dirname "$0")/.." || exit 1
runs=${1:-10}
filter=${2:-RepeatedRenderTests}
# test.sh takes no filter for a full run.
filter_arg=$filter
[ "$filter" = all ] && filter_arg=
out=build/soak/$(date +%Y-%m-%d-%H%M%S)
mkdir -p "$out"
summary=$out/summary.txt
echo "Soak: $runs runs of $filter, started $(date '+%Y-%m-%d %H:%M:%S')" | tee "$summary"

# The build is done once, by a first run that isn't counted (it would time the compiler too).
scripts/test.sh ${filter_arg:+"$filter_arg"} >/dev/null 2>&1

failed=0
began=$(date +%s)
i=1
while [ "$i" -le "$runs" ]; do
    start=$(date '+%Y-%m-%d %H:%M:%S')
    result=$(scripts/test.sh ${filter_arg:+"$filter_arg"} 2>&1)
    status=$?
    conditions=$(printf '%s\n' "$result" | head -n 1 | sed 's/^Conditions: //')
    if [ $status -eq 0 ]; then
        echo "run $i: passed ($conditions)" | tee -a "$summary"
    else
        failed=$((failed + 1))
        cp build/test.log "$out/run-$i.log"
        # What the tests said, then macOS's GPU lines from the run's minutes.
        issues=$(grep -E '^✘ Test .* recorded an issue' build/test.log | sed -E 's/.*recorded an issue[^:]*: //' | head -n 3)
        log show --style compact --start "$start" --end "$(date '+%Y-%m-%d %H:%M:%S')" \
            --predicate '(eventMessage CONTAINS[c] "gpu" OR eventMessage CONTAINS[c] "hang" OR subsystem CONTAINS[c] "metal" OR sender CONTAINS[c] "AGX") AND NOT eventMessage CONTAINS "Ignoring GPU update"' \
            >"$out/run-$i-system.log" 2>&1
        echo "run $i: FAILED ($conditions)" | tee -a "$summary"
        printf '%s\n' "$issues" | sed 's/^/    /' | tee -a "$summary"
    fi
    i=$((i + 1))
done
seconds=$(( $(date +%s) - began ))
echo "Soak: $failed of $runs runs failed, $((seconds / 60)) min $((seconds % 60)) s ($out)" | tee -a "$summary"
[ "$failed" -eq 0 ]
