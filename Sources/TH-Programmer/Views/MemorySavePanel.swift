// MemorySavePanel.swift — Ask where to save a memory file

import AppKit
import UniformTypeIdentifiers

@MainActor
enum MemorySavePanel {
    static func make(for map: MemoryMap?) -> NSSavePanel {
        let ending = map?.fileExtension ?? HandheldModel.d75.fileExtension
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: ending)].compactMap { $0 }
        panel.allowsOtherFileTypes = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = "memory.\(ending)"
        panel.message = "Save memory image"
        panel.prompt = "Save"
        let namer = Namer(ending: ending)
        panel.delegate = namer   // the panel does not keep its delegate
        objc_setAssociatedObject(panel, &namerKey, namer, .OBJC_ASSOCIATION_RETAIN)
        return panel
    }

    private static var namerKey: UInt8 = 0

    /// Adds the radio's file ending when the user leaves it out. The panel asks
    /// for this name before its question about replacing a file, so that
    /// question is about the right file.
    final class Namer: NSObject, NSOpenSavePanelDelegate {
        private let ending: String
        init(ending: String) { self.ending = ending }

        func panel(_ sender: Any, userEnteredFilename filename: String, confirmed okFlag: Bool) -> String? {
            okFlag ? Self.name(filename, ending: ending) : filename
        }

        nonisolated static func name(_ filename: String, ending: String) -> String {
            (filename as NSString).pathExtension.isEmpty ? "\(filename).\(ending)" : filename
        }
    }
}
