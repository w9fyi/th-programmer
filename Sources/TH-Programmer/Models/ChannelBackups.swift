// ChannelBackups.swift — Copies of the radio's channels, kept before each write

import Foundation

enum ChannelBackups {
    static let folder = URL.applicationSupportDirectory.appending(path: "TH-Programmer/Backups")

    static func save(_ map: MemoryMap, in folder: URL = folder, date: Date = Date()) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let url = folder.appending(path: "TM-D750 \(stamp.string(from: date)).d750ch")
        try map.save(to: url)
        return url
    }
}
