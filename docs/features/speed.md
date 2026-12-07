# Speed

## What it does

Runs the watch slower or faster than real time, or pauses it. Slow speeds show the escapement:
a beat's motion lasts 8.3 ms, about one frame at real speed, and most of a second at 1/100.
Fast speeds show the slow wheels and the hands: at ×60 the center wheel and minute hand go round
once a minute; at ×3600 the minute hand goes round once a second and the hour hand once every
12 seconds. Every window shows the same time.

The choices, slowest first: Paused, 1/1000, 1/100, 1/10, Real Time, ×10, ×60, ×3600.

## How to use it

- **The Time menu** picks a choice. The menu lists them slowest to fastest, with Paused last.
- **Time → Faster (⌘])** and **Time → Slower (⌘[)** move one choice up or down that list.
  Slower from 1/1000 pauses; Faster from Paused starts at 1/1000. Each is greyed out at its end
  of the list.
- Away from real time the window's title shows the speed ("Lepine — ×60 Speed"), because the
  hands no longer show the real time.
- **Real Time** jumps the hands back to the real time. Lepine always opens at Real Time.
- Over the control channel: `set speed stopped|1/1000|1/100|1/10|real-time|x10|x60|x3600`, and
  `get speed` ([control-channel.md](control-channel.md)).

## How it works

The App module's `WatchClock` gives each frame its time. At real time that is the local time.
At any other speed it is the time shown when the speed was chosen, plus the real time since,
times the speed. It is worked out from the clock each frame, not added up frame by frame, so it
can't drift (`CLAUDE.md`, "Architecture"). Movement still only takes a time; `WatchTime` wraps
it into one day, so ×3600 carries on past midnight.

`WatchClock.Speed` lists the choices slowest first; `faster` and `slower` step along that order,
which is also the menu's order (Paused moved to the end). A speed change starts from the latest
moment any window's frame was posed for (`WindowRenderer.latestPosedDate`), or from now if that
is already past: frames are posed a few tens of ms ahead of when they are prepared, and at
×3600 starting from now would step the hands back a minute or two. `title` is the name the menu and the
window title show; `name` (in `ControlCommand.swift`) is the control channel's.

## Files

- `Sources/LepineApp/WatchClock.swift`: the clock, the speeds, their order and titles.
- `Sources/LepineApp/LepineApp.swift`: the Time menu, Faster and Slower, the window title, and
  `set speed` from the control channel.
- `Sources/LepineApp/MovementView.swift`: reads the clock for each frame and keeps
  `WindowRenderer.latestPosedDate`.
- `Sources/Movement/WatchTime.swift`: wraps the time into one day.
- `Sources/LepineApp/ControlCommand.swift` (`WatchClock.Speed.name`),
  `RemoteControl.swift` (`get` and `set speed`).
- `Tests/AppTests/WatchClockTests.swift`, `Tests/AppTests/ControlCommandTests.swift`.

## How it was checked

- `WatchClockTests`: real time is the local time; 1/100 runs 0.1 s in 10 s and changing to 1/10
  carries on from the time shown; back to real time shows the real time; stopped holds the time
  shown; ×60 runs 600 s in 10 s and ×3600 carries on past midnight;
  `fasterAndSlowerStepThroughEveryChoice` checks the order and both ends.
- `ControlCommandTests.everySpeedHasItsOwnName`: every speed's control name reads back to it and
  is accepted.
- In the built app over the control channel, each speed moved `time` by its multiple over 2 s
  (×10: 20.2 s, ×60: 2 min 1 s, ×3600: 2 h 1 min, 1/1000: 2 ms) and Paused held it; ×3600
  screenshots a second apart showed the hands an hour and a half apart; the Time menu listed the
  choices in order, Faster went ×60 → ×3600 with the title "Lepine — ×3600 Speed", Slower went
  1/1000 → Paused and no further; pausing from ×3600 showed no step back (one-off, step 13c).

## Not checked

- Whether fast motion looks smooth: judged by eye only.
- The ⌘] and ⌘[ keys themselves (desktop control couldn't send them; the menu items were used),
  and the greyed-out ends as seen in the menu. No test covers the menu, the window title or the
  `latestPosedDate` starting point.

## Known limits

- **Fast parts strobe at high speeds.** The screen draws at most 120 frames a second, so a part
  that swings or turns faster than that seems to flicker, stand still or run backwards, as in
  film. The balance swings 2.5 times a second: at ×10 it gets about 5 frames a swing, and above
  that it is a blur of random positions. The seconds hand turns 60 times a second at ×3600.
  The slow wheels and the hands read clearly.
- There is no stepping one beat at a time while paused (`docs/ideas.md`, "Better slow motion").

## Decisions

- **Fixed choices in a menu, not a slider,** with ⌘] and ⌘[ to step: simpler, and every choice
  can be reached from the control channel by name (step 13c, owner approved 2026-12-07).
- **Speed is not kept between launches,** so Lepine always opens at the real time; going back to
  real time jumps to the real time rather than carrying on from the shown time (step 5b, owner
  agreed the slow-motion choice 2026-12-05).
- **The window title shows the speed** away from real time, so hands that don't show the real
  time aren't mistaken for wrong (step 13c, owner approved 2026-12-07).
- **Paused keeps the control channel's name `stopped`,** which the measuring scripts use
  (`scripts/measure-performance.py`, `scripts/settling-time.swift`) (step 13c).
