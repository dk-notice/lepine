import Darwin
import Foundation
import Testing
@testable import LepineApp

/// The control channel's listener (step 10) over a real Unix socket: one reply line per line,
/// in order; a file only the owner can open; a stale socket replaced, a live one left alone.
@Suite(.serialized) struct ControlChannelTests {
    /// A fresh socket path in the user's temporary folder, short enough for a socket address.
    private func socketPath() -> String {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("lepine-test-\(UUID().uuidString.prefix(8)).sock").path
    }

    /// Connects to `path`, sends `text`, and reads until `lines` lines have come back.
    /// With `closingWrites`, the client says it has nothing more to send once `text` is written,
    /// as `nc` does at the end of its input.
    private func exchange(_ text: String, at path: String, lines: Int, closingWrites: Bool = false) throws -> [String] {
        let client = socket(AF_UNIX, SOCK_STREAM, 0)
        try #require(client >= 0)
        defer { close(client) }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: Array(path.utf8)) }
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(client, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        try #require(connected == 0)
        var timeout = timeval(tv_sec: 5, tv_usec: 0)  // a missing reply fails the test, not hangs it
        setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        let bytes = Array(text.utf8)
        try #require(write(client, bytes, bytes.count) == bytes.count)
        if closingWrites { shutdown(client, SHUT_WR) }
        var received = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while received.filter({ $0 == UInt8(ascii: "\n") }).count < lines {
            let count = read(client, &buffer, buffer.count)
            guard count > 0 else { break }
            received.append(contentsOf: buffer[0..<count])
        }
        return String(decoding: received, as: UTF8.self).split(separator: "\n").map(String.init)
    }

    /// Lines sent in one write get their replies in order; a blank line gets none.
    @Test func eachLineGetsOneReplyInOrder() throws {
        let path = socketPath()
        let channel = try ControlChannel(path: path) { line in "you said \(line)" }
        defer { channel.close() }
        #expect(try exchange("first\n\nsecond\nthird\n", at: path, lines: 3)
            == ["you said first", "you said second", "you said third"])
    }

    /// A last line with no newline, as `printf stats | nc -U …` sends, is still answered.
    @Test func aLastLineWithoutANewlineIsAnswered() throws {
        let path = socketPath()
        let channel = try ControlChannel(path: path) { line in "you said \(line)" }
        defer { channel.close() }
        #expect(try exchange("first\nlast", at: path, lines: 2, closingWrites: true)
            == ["you said first", "you said last"])
    }

    /// A reply holding a line break still comes back as one line.
    @Test func aReplyIsAlwaysOneLine() throws {
        let path = socketPath()
        let channel = try ControlChannel(path: path) { _ in "two\nlines" }
        defer { channel.close() }
        #expect(try exchange("x\ny\n", at: path, lines: 2) == ["two lines", "two lines"])
    }

    /// Only the owner's account can connect: no permissions for the group or others.
    @Test func onlyTheOwnerCanOpenTheSocket() throws {
        let path = socketPath()
        let channel = try ControlChannel(path: path) { $0 }
        defer { channel.close() }
        var info = stat()
        try #require(lstat(path, &info) == 0)
        #expect(info.st_mode & S_IFMT == S_IFSOCK)
        #expect(info.st_mode & 0o077 == 0)
    }

    /// A socket left behind by an app that quit is taken over; one still answering is not, and
    /// closing removes the file.
    @Test func aStaleSocketIsReplacedAndALiveOneKept() throws {
        let path = socketPath()
        let first = try ControlChannel(path: path) { _ in "first" }
        #expect(throws: ControlChannelError.self) { try ControlChannel(path: path) { _ in "second" } }
        #expect(try exchange("x\n", at: path, lines: 1) == ["first"])

        // A socket file nobody listens on, as a crash would leave.
        let stale = socket(AF_UNIX, SOCK_STREAM, 0)
        first.close()
        #expect(!FileManager.default.fileExists(atPath: path))
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: Array(path.utf8)) }
        _ = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(stale, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        close(stale)
        #expect(FileManager.default.fileExists(atPath: path))

        let second = try ControlChannel(path: path) { _ in "second" }
        defer { second.close() }
        #expect(try exchange("x\n", at: path, lines: 1) == ["second"])
    }

    /// Any other file at the path is never deleted.
    @Test func anOrdinaryFileIsLeftAlone() throws {
        let path = socketPath()
        try Data("keep".utf8).write(to: URL(fileURLWithPath: path))
        defer { try? FileManager.default.removeItem(atPath: path) }
        #expect(throws: ControlChannelError.self) { try ControlChannel(path: path) { $0 } }
        #expect(try String(contentsOfFile: path, encoding: .utf8) == "keep")
    }
}
