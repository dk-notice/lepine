import Foundation

/// Entry point: `--render` writes one frame to a PNG without opening a window; anything else
/// starts the window app.
@main
enum LepineMain {
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments.contains("--render") {
            exit(RenderCommand.run(arguments: arguments))
        }
        LepineApp.main()
    }
}
