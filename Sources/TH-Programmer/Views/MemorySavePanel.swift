// MemorySavePanel.swift — Ask where to save a memory file

import AppKit
import UniformTypeIdentifiers

@MainActor
enum MemorySavePanel {
    /// The panel adds the radio's file ending when the user leaves it out, so
    /// its question about replacing a file is about the right file.
    static func make(for map: MemoryMap?) -> NSSavePanel {
        let ending = map?.fileExtension ?? HandheldModel.d75.fileExtension
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: ending)].compactMap { $0 }
        panel.allowsOtherFileTypes = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = "memory.\(ending)"
        panel.message = "Save memory image"
        panel.prompt = "Save"
        return panel
    }
}
