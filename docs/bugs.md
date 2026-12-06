# Bugs

<!-- template:start intro -->
Known faults that are not fixed yet. A small one can be fixed in a `/light-step` session; a
bigger one gets a `/next-step` session of its own ("Kind of session" there). An entry says what
was seen, where and when, whether it has been reproduced, and a first guess at the cause. A
fixed bug is deleted from here in the commit that fixes it. Limits accepted on purpose are not
bugs: they are under "Known limits" on the feature's page in
[features/](features/).
<!-- template:end intro -->

## `--samples` above 1024 hangs forever

Seen 2026-12-05 (step 7b-2), reproduced: `.build/release/Lepine --render f.png --size 64x48
--samples 2000` never finishes, at 0% CPU; `--samples 1024` takes under a second. Cause, nearly
certain: `RayTracedLighting.encode` makes every 16-sample batch's command buffer before
committing any, and a command queue allows 64 uncommitted or unfinished ones by default, so
`makeCommandBuffer` waits forever for the 65th (1024 samples is exactly 64). Fix: commit each
batch once encoded, or make the queue with a larger `maxCommandBufferCount`; the usage text says
`--samples` goes to 16384.
