// ChannelBackups.swift — Copies of the radio's channels, kept before each write

import Foundation

enum ChannelBackups {
    static let folder = URL.applicationSupportDirectory.appending(path: "TH-Programmer/Backups")

    static func save(_ map: MemoryMap, in folder: URL = folder, date: Date = Date()) throws -> URL {
        let url = try newFile("TM-D750", "d750ch", in: folder, date: date)
        try map.save(to: url)
        return url
    }

    /// The hotspot list's pages, exactly as the radio stored them.
    static func save(hotspotPages: Data, in folder: URL = folder, date: Date = Date()) throws -> URL {
        let url = try newFile("TM-D750 hotspots", "bin", in: folder, date: date)
        try hotspotPages.write(to: url, options: .atomic)
        return url
    }

    /// Pages of a list, exactly as the radio stored them.
    static func save(listPages: Data, named name: String, from radio: String = "TH-D75", in folder: URL = folder, date: Date = Date()) throws -> URL {
        let url = try newFile("\(radio) \(name)", "bin", in: folder, date: date)
        try listPages.write(to: url, options: .atomic)
        return url
    }

    private static func newFile(_ name: String, _ type: String, in folder: URL, date: Date) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return folder.appending(path: "\(name) \(stamp.string(from: date)).\(type)")
    }
}
