import Testing
@testable import LepineApp

/// The control channel's lines (step 10) read into commands, and anything else answered with a
/// message saying what is wrong rather than doing something unasked.
@Suite struct ControlCommandTests {
    private func parse(_ line: String) -> Result<ControlCommand, ControlError> {
        Result { () throws(ControlError) in try ControlCommand.parse(line) }
    }

    /// Every option takes each of the choices `help` lists for it, by the names `--render` uses.
    @Test func everyListedChoiceIsAccepted() throws {
        for option in ControlOption.allCases {
            for choice in option.choices.split(separator: "|").map(String.init) {
                #expect(try ControlCommand.parse("set \(option.rawValue) \(choice)") == .set(option, choice))
            }
        }
    }

    @Test func settingsTakeTheRenderCommandsValues() {
        #expect(parse("set ray-tracing off") == .success(.set(.rayTracing, "off")))
        #expect(parse("set depth-of-field f/8") == .success(.set(.depthOfField, "f/8")))
        #expect(parse("set finishes cotes,bluing") == .success(.set(.finishes, "cotes,bluing")))
        #expect(parse("  set   dial   none ") == .success(.set(.dial, "none")))
        #expect(parse("set paths one") == .success(.set(.paths, "one")))
        #expect(parse("set samples auto") == .success(.set(.samples, "auto")))
        #expect(parse("set scaling 33") == .success(.set(.scaling, "33")))
        #expect(parse("set scaling dynamic") == .success(.set(.scaling, "dynamic")))
    }

    /// A wrong value, option or command changes nothing and says what was expected.
    @Test func mistakesAreRefusedWithAMessage() throws {
        for line in ["set dial square", "set frame yes", "set finishes cotes,stripes", "set speed 2",
                     "set nothing on", "get nothing", "set dial", "fly", "", "stats now", "time 12:00:00",
                     "screenshot shot.png", "screenshot", "set frame-rate 90", "frames", "frames 0",
                     "frames 61", "frames 1.5", "frames 10 20", "set samples 3", "set samples 32",
                     "set paths 2", "set paths auto", "set samples fill", "set scaling 70", "set scaling 50%",
                     "set speed paused", "record", "record 10", "record 0 /tmp/a", "record 121 /tmp/a",
                     "record 10 frames", "still", "still 256", "still 0 /tmp/a.png", "still 256 a.png"] {
            guard case .failure(let error) = parse(line) else {
                Issue.record("\"\(line)\" was accepted")
                continue
            }
            #expect(!error.message.isEmpty)
        }
        guard case .failure(let error) = parse("set dial square") else { return }
        #expect(error.message.contains("ring|full|none"))
    }

    @Test func getReadsOneOptionOrAll() {
        #expect(parse("get") == .success(.get(nil)))
        #expect(parse("get antialiasing") == .success(.get(.antialiasing)))
    }

    /// The camera line sets only what it names; anything not a finite number is refused.
    @Test func cameraSetsOnlyWhatItNames() {
        #expect(parse("camera") == .success(.camera(nil)))
        #expect(parse("camera pitch -0.5") == .success(.camera(.init(pitch: -0.5))))
        #expect(parse("camera yaw 3.1416 distance 40 target 1 -2 0.5")
            == .success(.camera(.init(yaw: 3.1416, distance: 40, target: [1, -2, 0.5]))))
        for line in ["camera yaw", "camera yaw nan", "camera distance inf", "camera target 1 2",
                     "camera roll 1", "camera yaw 1 yaw 2"] {
            guard case .failure = parse(line) else {
                Issue.record("\"\(line)\" was accepted")
                continue
            }
        }
    }

    /// The `time` reply is always a real time of day, even a moment before a minute or midnight.
    @Test func timeRepliesAreRealTimesOfDay() {
        #expect(RemoteControl.timeText(10 * 3600 + 8 * 60 + 30.25) == "10:08:30.250")
        #expect(RemoteControl.timeText(10 * 3600 + 8 * 60 + 59.9996) == "10:09:00.000")
        #expect(RemoteControl.timeText(86_399.9999) == "00:00:00.000")
    }

    /// The path is the rest of the line, so a folder with a space in its name works.
    @Test func screenshotTakesTheRestOfTheLine() {
        #expect(parse("screenshot /Users/a b/shot.png") == .success(.screenshot(path: "/Users/a b/shot.png")))
    }

    @Test func framesTakesWholeSecondsUpToAMinute() {
        #expect(parse("frames 1") == .success(.frames(seconds: 1)))
        #expect(parse("frames 60") == .success(.frames(seconds: 60)))
        #expect(parse("set frame-rate 60") == .success(.set(.frameRate, "60")))
    }

    /// The channel waits for a `frames` reply as long as it records, plus its usual limit.
    @Test func framesRepliesMayTakeTheirRecordingTime() {
        #expect(ControlCommand.replyTimeout(for: "frames 30") == ControlChannel.replyTimeout + 30)
        #expect(ControlCommand.replyTimeout(for: "stats") == ControlChannel.replyTimeout)
        #expect(ControlCommand.replyTimeout(for: "frames 99") == ControlChannel.replyTimeout)
    }

    /// Step 11b's measuring commands: a folder or path may hold spaces, and the watch can stop.
    @Test func measuringCommandsAreRead() {
        #expect(parse("record 60 /tmp/settle run") == .success(.record(count: 60, folder: "/tmp/settle run")))
        #expect(parse("still 256 /tmp/still one.png") == .success(.still(samples: 256, path: "/tmp/still one.png")))
        #expect(parse("set samples 4") == .success(.set(.samples, "4")))
        #expect(parse("set speed stopped") == .success(.set(.speed, "stopped")))
    }

    /// Every Time-menu choice has a name the channel takes (step 13c), and each name is its own.
    @Test func everySpeedHasItsOwnName() {
        for speed in WatchClock.Speed.allCases {
            #expect(WatchClock.Speed(name: speed.name) == speed)
            #expect(ControlOption.speed.accepts(speed.name))
        }
        #expect(ControlOption.speed.choices == "stopped|1/1000|1/100|1/10|real-time|x10|x60|x3600")
    }

    /// A recording waits for its frames and their PNGs; a still for its render.
    @Test func measuringCommandsWaitLongEnough() {
        #expect(ControlCommand.replyTimeout(for: "record 120 /tmp/a") == ControlChannel.replyTimeout + 30)
        #expect(ControlCommand.replyTimeout(for: "still 256 /tmp/a.png") == ControlCommand.stillTimeout)
    }

    /// `video` takes the sheet's choices by name, in any order, then a path that may hold spaces
    /// (step 17b); without a speed it keeps the window's.
    @Test func videoTakesTheSheetsChoicesThenAPath() {
        #expect(parse("video /tmp/a b.mp4") == .success(.video(VideoExportChoices(), path: "/tmp/a b.mp4")))
        let choices = VideoExportChoices(seconds: 2.5, framesPerSecond: 60, width: 640, height: 360, speed: .tenth,
                                         orbit: -1, quality: .window, codec: .prores)
        #expect(parse("video codec prores orbit -1 seconds 2.5 fps 60 size 640x360 speed 1/10 quality window /tmp/a.mov")
                == .success(.video(choices, path: "/tmp/a.mov")))
        #expect(parse("video status") == .success(.videoStatus))
        #expect(parse("video cancel") == .success(.videoCancel))
        for wrong in ["video", "video a.mp4", "video seconds /tmp/a.mp4", "video seconds nan /tmp/a.mp4",
                      "video size 640 /tmp/a.mp4", "video size 1x360 /tmp/a.mp4", "video speed 2 /tmp/a.mp4",
                      "video codec av1 /tmp/a.mp4", "video quality best /tmp/a.mp4", "video length 2 /tmp/a.mp4",
                      "video seconds 2 seconds 20 /tmp/a.mp4"] {
            #expect(parse(wrong) == .failure(ControlError(ControlCommand.videoUsage)), "\(wrong)")
        }
    }
}
