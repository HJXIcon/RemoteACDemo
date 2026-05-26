import Foundation

final class AppLogger {
    enum Level: String {
        case debug = "DEBUG"
        case info = "INFO"
        case warning = "WARNING"
        case error = "ERROR"
    }

    static let shared = AppLogger()

    let logFileURL: URL

    private let queue = DispatchQueue(label: "RemoteACDemo.AppLogger")
    private let fileManager = FileManager.default

    private init() {
        let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        logFileURL = documentsURL.appendingPathComponent("RemoteACDemo-current.log")
        fileManager.createFile(atPath: logFileURL.path, contents: Data(), attributes: nil)
    }

    func debug(category: String, message: String, metadata: [String: String] = [:]) {
        write(level: .debug, category: category, message: message, metadata: metadata)
    }

    func info(category: String, message: String, metadata: [String: String] = [:]) {
        write(level: .info, category: category, message: message, metadata: metadata)
    }

    func warning(category: String, message: String, metadata: [String: String] = [:]) {
        write(level: .warning, category: category, message: message, metadata: metadata)
    }

    func error(category: String, message: String, metadata: [String: String] = [:]) {
        write(level: .error, category: category, message: message, metadata: metadata)
    }

    func readLogText() throws -> String {
        try String(contentsOf: logFileURL, encoding: .utf8)
    }

    private func write(level: Level, category: String, message: String, metadata: [String: String]) {
        let line = formatLine(level: level, category: category, message: message, metadata: metadata)
        print(line)

        queue.async { [logFileURL] in
            guard let data = (line + "\n").data(using: .utf8) else { return }
            do {
                let handle = try FileHandle(forWritingTo: logFileURL)
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
                try handle.close()
            } catch {
                print("\(Self.timestamp()) [ERROR] [Logger] 写入日志失败 error=\(error.localizedDescription)")
            }
        }
    }

    private func formatLine(level: Level, category: String, message: String, metadata: [String: String]) -> String {
        let metadataText = metadata
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\(sanitize($0.value))" }
            .joined(separator: " ")

        if metadataText.isEmpty {
            return "\(Self.timestamp()) [\(level.rawValue)] [\(sanitize(category))] \(sanitize(message))"
        }
        return "\(Self.timestamp()) [\(level.rawValue)] [\(sanitize(category))] \(sanitize(message)) \(metadataText)"
    }

    private func sanitize(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
    }

    private static func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX"
        return formatter.string(from: Date())
    }
}
