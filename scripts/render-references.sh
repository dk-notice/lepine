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
# Studio-lit renders repeat exactly; ray-traced ones differ by a few pixels from run to run (up to
# about 20 of 256,000 at 640 x 400), and the stored images may come from an earlier GPU or driver.
# So the files are compared with the test's tolerance, not byte for byte.
set -e
cd "$(dirname "$0")/.."
swift build -c release >/dev/null
mkdir -p build/new-refs

render() {   # name view dial frame ray-tracing [more options]
    name=$1 view=$2 dial=$3 frame=$4 rayTracing=$5
    shift 5
    .build/release/Lepine --render "build/new-refs/$name.png" --size 640x400 --time 10:08:30 \
        --view "$view" --dial "$dial" --frame "$frame" --ray-tracing "$rayTracing" "$@" >/dev/null
    echo "$name: $(swift scripts/compare-images.swift "build/new-refs/$name.png" "Tests/AppTests/References/$name.png" || true)"
}

render dial-ring dial ring on on
render dial-full dial full on on
render dial-none dial none on on
render back-ring back ring on on
render back-ring-no-frame back ring off on
render back-ring-studio back ring on off --ambient-occlusion off
render back-ring-occlusion back ring on off
