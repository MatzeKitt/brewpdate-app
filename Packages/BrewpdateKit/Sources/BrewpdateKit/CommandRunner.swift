import Foundation

/// What a finished command printed and how it exited.
public struct CommandResult: Sendable {
    public let status: Int32
    public let output: Data
    public let errorOutput: Data

    public var outputText: String { String(decoding: output, as: UTF8.self) }
    public var errorText: String { String(decoding: errorOutput, as: UTF8.self) }
}

enum CommandRunner {
    /// Runs a program to its end without blocking a thread.
    ///
    /// `onLine` receives every line of both streams as it is printed, in order per stream. Whole
    /// lines only, so a multi-byte character split across two reads still decodes.
    static func run(
        _ executable: URL,
        arguments: [String],
        environment: [String: String],
        onLine: (@Sendable (String) -> Void)? = nil
    ) async throws -> CommandResult {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        // Finished once the process has exited *and* both pipes reached their end. The exit alone
        // isn't enough: the last output may still be unread when the termination handler runs.
        let group = DispatchGroup()
        group.enter()
        process.terminationHandler = { _ in group.leave() }
        do {
            try process.run()
        } catch {
            group.leave()
            throw error
        }

        // Attached only after a successful launch: until then the parent holds the pipes' write
        // ends too, so they would never reach their end. Nothing printed meanwhile is lost, it
        // waits in the pipe.
        let output = StreamReader(onLine: onLine)
        let errorOutput = StreamReader(onLine: onLine)
        output.attach(to: outputPipe.fileHandleForReading, group: group)
        errorOutput.attach(to: errorPipe.fileHandleForReading, group: group)

        await withCheckedContinuation { continuation in
            group.notify(queue: .global()) { continuation.resume() }
        }
        return CommandResult(
            status: process.terminationStatus,
            output: output.data,
            errorOutput: errorOutput.data
        )
    }
}

/// Collects one stream of a running process and splits it into lines.
private final class StreamReader: @unchecked Sendable {
    private let lock = NSLock()
    private var collected = Data()
    private var pending = Data()
    private let onLine: (@Sendable (String) -> Void)?

    init(onLine: (@Sendable (String) -> Void)?) {
        self.onLine = onLine
    }

    var data: Data { lock.withLock { collected } }

    func attach(to handle: FileHandle, group: DispatchGroup) {
        group.enter()
        handle.readabilityHandler = { [self] handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                finish()
                group.leave()
            } else {
                append(chunk)
            }
        }
    }

    private func append(_ chunk: Data) {
        let lines: [Data] = lock.withLock {
            collected.append(chunk)
            pending.append(chunk)
            var lines: [Data] = []
            while let newline = pending.firstIndex(of: UInt8(ascii: "\n")) {
                lines.append(pending[pending.startIndex..<newline])
                pending.removeSubrange(pending.startIndex...newline)
            }
            return lines
        }
        for line in lines {
            onLine?(String(decoding: line, as: UTF8.self))
        }
    }

    private func finish() {
        let rest: Data = lock.withLock {
            defer { pending.removeAll() }
            return pending
        }
        if !rest.isEmpty {
            onLine?(String(decoding: rest, as: UTF8.self))
        }
    }
}
