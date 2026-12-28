// DiagnosticLog.swift — One text file on the Desktop with connection details

import Foundation

enum DiagnosticLog {
    private static let path = NSHomeDirectory() + "/Desktop/rfcomm_connect.log"
    private static let queue = DispatchQueue(label: "com.th-programmer.diagnostic-log", qos: .utility)

    static func write(_ message: String) {
        let time = Date()
        queue.async {
            let line = Data("\(ISO8601DateFormatter().string(from: time)) \(message)\n".utf8)
            if let handle = FileHandle(forWritingAtPath: path) {
                handle.seekToEndOfFile()
                handle.write(line)
                handle.closeFile()
            } else {
                FileManager.default.createFile(atPath: path, contents: line)
            }
        }
    }
}
