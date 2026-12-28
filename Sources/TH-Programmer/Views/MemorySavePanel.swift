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
        let namer = Namer(ending: ending, isCertain: map?.handheld != nil)
        panel.delegate = namer   // the panel does not keep its delegate
        objc_setAssociatedObject(panel, &namerKey, namer, .OBJC_ASSOCIATION_RETAIN)
        return panel
    }

    private static var namerKey: UInt8 = 0

    /// Adds the radio's file ending when the user leaves it out, and puts right
    /// the ending of the other handheld: the app goes by the ending when it
    /// checks which radio a file may be uploaded to. The panel asks
    /// for this name before its question about replacing a file, so that
    /// question is about the right file.
    final class Namer: NSObject, NSOpenSavePanelDelegate {
        private let ending: String
        private let isCertain: Bool
        init(ending: String, isCertain: Bool) { self.ending = ending; self.isCertain = isCertain }

        func panel(_ sender: Any, userEnteredFilename filename: String, confirmed okFlag: Bool) -> String? {
            okFlag ? Self.name(filename, ending: ending, isCertain: isCertain) : filename
        }

        nonisolated static func name(_ filename: String, ending: String, isCertain: Bool = false) -> String {
            let typed = (filename as NSString).pathExtension
            if typed.isEmpty { return "\(filename).\(ending)" }
            guard isCertain, ["d74", "d75"].contains(typed.lowercased()), typed.lowercased() != ending else { return filename }
            return "\((filename as NSString).deletingPathExtension).\(ending)"
        }
    }
}
