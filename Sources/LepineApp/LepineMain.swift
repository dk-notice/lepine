import Foundation

/// Entry point: `--render` writes one frame to a PNG without opening a window, `--video` a movie
/// (step 17a); anything else
/// starts the window app, listening for control commands if `--control [socket path]` is given
/// (`RemoteControl`, step 10).
@main
enum LepineMain {
    /// The control channel's socket, from `--control`; nil without it.
    static let controlSocketPath = controlSocketPath(in: Array(CommandLine.arguments.dropFirst()))

    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments.contains("--video") {
            VideoCommand.run(arguments: arguments)
        }
        if arguments.contains("--render") {
            exit(RenderCommand.run(arguments: arguments))
        }
        ViewSettings.register()
        LepineApp.main()
    }

    /// `--control` alone listens at `RemoteControl.defaultSocketPath`; followed by a path (not
    /// another option), at that path, a relative one taken from the current folder (which is `/`
    /// for an app started with `open`: give it an absolute path).
    static func controlSocketPath(in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: "--control") else { return nil }
        let next = arguments.dropFirst(index + 1).first
        if let next, !next.hasPrefix("-") { return URL(fileURLWithPath: next).standardizedFileURL.path }
        return RemoteControl.defaultSocketPath
    }
}
