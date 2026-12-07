import Darwin
import Foundation
import Synchronization

/// The control channel's listener (step 10): a Unix-domain socket, a file only the owner's account
/// can open (mode 0600), not a network port. Each connection sends lines of text and gets one
/// line back for each, in order; what a line means is `respond`'s business.
///
/// Plain POSIX sockets on threads of its own: a connection blocks while it waits for a line, and
/// while the app works out the reply, so it never holds up the main thread. Replies come from
/// `respond`, which runs wherever its caller isolates it (`RemoteControl` on the main actor).
///
/// Started only with `--control`; off by default.
final class ControlChannel: Sendable {
    let path: String
    private let listener: Int32
    private let isClosed = Atomic<Bool>(false)

    /// How long a reply may take before the connection gets "error: timed out" instead, so a
    /// screenshot asked of a window that isn't drawing (minimized) doesn't hang the client.
    /// `timeout` may give a line longer (a `frames` check records for a while).
    static let replyTimeout: TimeInterval = 10

    /// Listens at `path`. A socket file left there by an app that has quit is replaced; one that
    /// another running app still answers is not, and nor is any other file.
    init(path: String, timeout: @escaping @Sendable (String) -> TimeInterval = { _ in replyTimeout },
         respond: @escaping @Sendable (String) async -> String) throws(ControlChannelError) {
        self.path = path
        var address = try Self.address(path)
        if FileManager.default.fileExists(atPath: path) {
            guard Self.isSocket(path) else { throw ControlChannelError("\(path) exists and isn't a socket") }
            if Self.answers(&address) { throw ControlChannelError("another Lepine is listening at \(path)") }
            unlink(path)
        }
        let listener = socket(AF_UNIX, SOCK_STREAM, 0)
        guard listener >= 0 else { throw ControlChannelError("socket: \(Self.lastError)") }
        // Made with no permissions for the group or others, then 0600 in case the umask allowed more.
        let oldMask = umask(0o077)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(listener, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        umask(oldMask)
        guard bound == 0, chmod(path, 0o600) == 0, listen(listener, 8) == 0 else {
            let error = Self.lastError
            Darwin.close(listener)
            throw ControlChannelError("listening at \(path): \(error)")
        }
        self.listener = listener
        let thread = Thread { [self] in acceptConnections(timeout: timeout, respond: respond) }
        thread.name = "Lepine control channel"
        thread.start()
    }

    /// Stops listening and removes the socket file; the listening thread closes the socket within
    /// a fifth of a second. Connections already open run on until their client closes them.
    func close() {
        guard !isClosed.exchange(true, ordering: .relaxed) else { return }
        unlink(path)
    }

    /// Waits for connections in short polls rather than a blocking accept(), which closing the
    /// socket from another thread doesn't reliably wake on macOS. Only this thread closes the
    /// listener, so its descriptor number can't be reused by another socket while it still waits.
    private func acceptConnections(timeout: @escaping @Sendable (String) -> TimeInterval,
                                   respond: @escaping @Sendable (String) async -> String) {
        defer { Darwin.close(listener) }
        while !isClosed.load(ordering: .relaxed) {
            var ready = pollfd(fd: listener, events: Int16(POLLIN), revents: 0)
            guard poll(&ready, 1, 200) > 0 else { continue }  // timed out, or interrupted
            let connection = accept(listener, nil, nil)
            guard connection >= 0 else { continue }
            // A client that hangs up before its reply must not kill the app with SIGPIPE.
            var on: Int32 = 1
            setsockopt(connection, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
            let thread = Thread { Self.serve(connection, timeout: timeout, respond: respond) }
            thread.name = "Lepine control connection"
            thread.start()
        }
    }

    /// Reads lines until the client closes, replying to each before reading the next.
    private static func serve(_ connection: Int32, timeout: @escaping @Sendable (String) -> TimeInterval,
                              respond: @escaping @Sendable (String) async -> String) {
        defer { Darwin.close(connection) }
        var pending = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = read(connection, &buffer, buffer.count)
            if count < 0, errno == EINTR { continue }
            guard count > 0 else {
                // The client is done sending: a last line without a newline still gets its reply.
                let line = String(decoding: pending, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                if !line.isEmpty { _ = writeAll(Data((Self.reply(to: line, timeout: timeout(line), respond: respond) + "\n").utf8), to: connection) }
                return
            }
            pending.append(contentsOf: buffer[0..<count])
            while let newline = pending.firstIndex(of: UInt8(ascii: "\n")) {
                let line = String(decoding: pending[pending.startIndex..<newline], as: UTF8.self)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                pending.removeSubrange(pending.startIndex...newline)
                guard !line.isEmpty else { continue }
                let reply = Self.reply(to: line, timeout: timeout(line), respond: respond)
                guard writeAll(Data((reply + "\n").utf8), to: connection) else { return }
            }
        }
    }

    /// Waits on this connection's thread for `respond`, which may need the main thread.
    private static func reply(to line: String, timeout: TimeInterval,
                              respond: @escaping @Sendable (String) async -> String) -> String {
        let result = Mutex<String?>(nil)
        let done = DispatchSemaphore(value: 0)
        Task {
            let reply = await respond(line)
            result.withLock { $0 = reply }
            done.signal()
        }
        guard done.wait(timeout: .now() + timeout) == .success else { return "error: timed out" }
        // One line per reply, whatever `respond` gave.
        return result.withLock { $0 ?? "" }.replacingOccurrences(of: "\n", with: " ")
    }

    private static func writeAll(_ data: Data, to connection: Int32) -> Bool {
        data.withUnsafeBytes { bytes in
            var offset = 0
            while offset < bytes.count {
                let written = write(connection, bytes.baseAddress! + offset, bytes.count - offset)
                if written < 0, errno == EINTR { continue }
                guard written > 0 else { return false }
                offset += written
            }
            return true
        }
    }

    private static func address(_ path: String) throws(ControlChannelError) -> sockaddr_un {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        // sun_path is a fixed 104 bytes on macOS, ending in a zero.
        let capacity = MemoryLayout.size(ofValue: address.sun_path)
        guard !bytes.isEmpty, bytes.count < capacity else {
            throw ControlChannelError("socket path too long (at most \(capacity - 1) bytes): \(path)")
        }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        return address
    }

    private static func isSocket(_ path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0 && (info.st_mode & S_IFMT) == S_IFSOCK
    }

    /// Whether something is listening at `address`.
    private static func answers(_ address: inout sockaddr_un) -> Bool {
        let probe = socket(AF_UNIX, SOCK_STREAM, 0)
        guard probe >= 0 else { return false }
        defer { Darwin.close(probe) }
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(probe, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) == 0
            }
        }
    }

    private static var lastError: String { String(cString: strerror(errno)) }
}

struct ControlChannelError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
