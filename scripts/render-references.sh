#!/bin/sh
# Render the reference-image cases with the release build and say which differ from the stored ones.
#
#   scripts/render-references.sh
#
# Writes build/new-refs/<case>.png for each case of ReferenceImageTests (same size, time, views,
# dials, frame setting and lighting) and prints "matches" or "differs" against
# Tests/AppTests/References/, judged as the test judges them (scripts/compare-images.swift). Use
# it when a step changes the scene: look at the ones that differ, show them to the owner, and only
# then copy them over the stored ones (docs/howto.md, "Writing a test"). Keep the list below in
# step with ReferenceImageTests.cases.
#
# Renders repeat exactly, but the stored images may come from an earlier GPU or driver, so the
# files are compared with the test's tolerance, not byte for byte.
set -e
cd "$(dirname "$0")/.."
swift build -c release >/dev/null
mkdir -p build/new-refs

render() {   # name view dial frame ray-tracing
    .build/release/Lepine --render "build/new-refs/$1.png" --size 640x400 --time 10:08:30 \
        --view "$2" --dial "$3" --frame "$4" --ray-tracing "$5" >/dev/null
    echo "$1: $(swift scripts/compare-images.swift "build/new-refs/$1.png" "Tests/AppTests/References/$1.png" || true)"
}

render dial-ring dial ring on on
render dial-full dial full on on
render dial-none dial none on on
render back-ring back ring on on
render back-ring-no-frame back ring off on
render back-ring-studio back ring on off
