// APRSMenuSections.swift — APRS menus 516 to 595 of the APRS settings tab

import SwiftUI

struct APRSMenuSections: View {
    @Binding var settings: APRSSettings

    var body: some View {
        objectSection
        qsySection
        waypointSection
        filterSection
        messageSection
        phraseSection
        notificationSection
        digipeatSection
        otherSection
    }

    private var objectSection: some View {
        Section {
            SettingPicker("Object in Use", selection: $settings.objectSelected,
                          options: (1...3).map { "Object \($0)" }, label: "Object in use")
            ForEach(0..<3) { i in
                let name = "Object \(i + 1)"
                SettingTextField("\(name) Name", text: $settings.objects[i].name, maxLength: APRSObject.nameLength,
                                 label: "\(name) name, up to \(APRSObject.nameLength) characters")
                SettingEntryField(title: "\(name) Position", label: "\(name) position, latitude and longitude",
                                  hint: "", entry: .position, bytes: $settings.objects[i].position)
                SettingPicker("\(name) Type", selection: $settings.objects[i].type,
                              options: APRSObject.typeOptions, label: "\(name) type")
                SettingPicker("\(name) Method", selection: $settings.objects[i].method,
                              options: APRSObject.methodOptions, label: "\(name) method, when it is sent")
                SettingPicker("\(name) Symbol Table", selection: $settings.objects[i].symbolTable,
                              options: APRSObject.symbolTableOptions, label: "\(name) symbol table")
                SymbolCodeStepper(title: "\(name) Symbol Code", code: $settings.objects[i].symbolCode,
                                  label: "\(name) symbol code character")
                SettingTextField("\(name) Comment", text: $settings.objects[i].comment,
                                 maxLength: APRSObject.commentLength,
                                 label: "\(name) comment, up to \(APRSObject.commentLength) characters")
            }
        } header: {
            Text("Objects")
        } footer: {
            Text("A position is latitude and longitude in degrees, such as 40.6892, -74.0445. South and west are negative.")
        }
    }

    private var qsySection: some View {
        Section("QSY Information") {
            Toggle("QSY Info in Status", isOn: $settings.qsyInStatus)
                .accessibilityLabel("QSY info in status, puts your voice frequency in the status text")
            Toggle("Tone and Narrow", isOn: $settings.qsyToneNarrow)
                .accessibilityLabel("Include tone and narrow in the QSY info")
            Toggle("Shift and Offset", isOn: $settings.qsyShiftOffset)
                .accessibilityLabel("Include shift and offset in the QSY info")
            SettingPicker("QSY Limit Distance", selection: $settings.qsyLimit,
                          options: APRSSettings.distanceLimitOptions,
                          label: "QSY limit distance, in the unit chosen on the Radio tab")
        }
    }

    private var waypointSection: some View {
        Section("Waypoint") {
            SettingPicker("Format", selection: $settings.waypointFormat,
                          options: APRSSettings.waypointFormatOptions, label: "Waypoint format")
            SettingPicker("Name Length", selection: $settings.waypointLength,
                          options: APRSSettings.waypointLengthOptions, label: "Waypoint name length")
            SettingPicker("Output", selection: $settings.waypointOutput,
                          options: APRSSettings.waypointOutputOptions, label: "Waypoint output")
        }
    }

    private var filterSection: some View {
        Section("Packet Filter") {
            SettingPicker("Position Limit", selection: $settings.positionLimit,
                          options: APRSSettings.distanceLimitOptions,
                          label: "Position limit distance, in the unit chosen on the Radio tab")
            ForEach(Array(APRSSettings.filterTypeNames.enumerated()), id: \.offset) { bit, name in
                Toggle(name, isOn: $settings.filterTypes[bit: bit])
                    .accessibilityLabel("Packet filter type, \(name)")
            }
        }
    }

    private var messageSection: some View {
        Section("Message Auto Reply") {
            Toggle("Auto Reply", isOn: $settings.autoReply)
                .accessibilityLabel("Automatic reply to APRS messages")
            SettingTextField("Reply To", text: $settings.autoReplyTo, maxLength: 9, rule: .code(extra: "-*"),
                             label: "Reply to this callsign, up to 9 characters. A star at the end stands for any ending")
            SettingPicker("Reply Delay Time", selection: $settings.autoReplyDelay,
                          options: APRSSettings.autoReplyDelayOptions, label: "Reply delay time")
            SettingTextField("Reply Text", text: $settings.autoReplyText, maxLength: APRSSettings.autoReplyTextLength,
                             label: "Reply message text, up to \(APRSSettings.autoReplyTextLength) characters")
        }
    }

    private var phraseSection: some View {
        Section("User Phrases") {
            ForEach(0..<20) { i in
                SettingTextField("Phrase \(i + 1)", text: $settings.userPhrases[i],
                                 maxLength: APRSSettings.userPhraseLength,
                                 label: "User phrase \(i + 1), up to \(APRSSettings.userPhraseLength) characters")
            }
        }
    }

    private var notificationSection: some View {
        Section("Notification") {
            SettingPicker("RX Beep", selection: $settings.rxBeep,
                          options: APRSSettings.rxBeepOptions, label: "RX beep, which received packets make a sound")
            Toggle("TX Beep", isOn: $settings.txBeep)
                .accessibilityLabel("TX beep, sounds when a beacon is sent")
            SettingTextField("Special Call", text: $settings.specialCall, maxLength: 9, rule: .code(extra: "-"),
                             label: "Special call, a callsign with its own sound, up to 9 characters")
            SettingPicker("Display Area", selection: $settings.displayArea,
                          options: APRSSettings.displayAreaOptions, label: "Display area for received packets")
            SettingPicker("Interrupt Time", selection: $settings.interruptTime,
                          options: APRSSettings.interruptTimeOptions,
                          label: "Interrupt time, how long a received packet stays shown")
            Toggle("APRS Voice", isOn: $settings.aprsVoice)
                .accessibilityLabel("APRS voice, speaks the callsign of received packets")
        }
    }

    private var digipeatSection: some View {
        Section("Digipeater") {
            Toggle("Digipeat (My Call)", isOn: $settings.digipeatMyCall)
            SettingStepper("UIcheck", value: $settings.uiCheck, in: 0...250, unit: "second",
                           label: "U I check, how long a repeated packet is ignored")
            Toggle("UIdigipeat", isOn: $settings.uiDigipeat)
                .accessibilityLabel("U I digipeat")
            SettingTextField("UIdigi Aliases", text: $settings.uiDigiAliases, maxLength: 39,
                             rule: .codeList(count: 4, length: 9, extra: "-"),
                             label: "U I digi aliases, up to 4 separated by commas, 9 characters each")
            Toggle("UIflood", isOn: $settings.uiFlood)
                .accessibilityLabel("U I flood")
            SettingTextField("UIflood Alias", text: $settings.uiFloodAlias, maxLength: 5, rule: .code(extra: ""),
                             label: "U I flood alias, up to 5 characters")
            SettingPicker("UIflood Substitution", selection: $settings.uiFloodSubstitution,
                          options: APRSSettings.uiFloodSubstitutionOptions, label: "U I flood substitution")
            Toggle("UItrace", isOn: $settings.uiTrace)
                .accessibilityLabel("U I trace")
            SettingTextField("UItrace Alias", text: $settings.uiTraceAlias, maxLength: 5, rule: .code(extra: ""),
                             label: "U I trace alias, up to 5 characters")
        }
    }

    private var otherSection: some View {
        Section("Other APRS Settings") {
            SettingPicker("PC Output", selection: $settings.pcOutput,
                          options: APRSSettings.pcOutputOptions, label: "APRS PC output")
            SettingPicker("Network", selection: $settings.network,
                          options: APRSSettings.networkOptions, label: "APRS network")
            SettingTextField("Altnet Address", text: $settings.altnetAddress, maxLength: 6, rule: .code(extra: ""),
                             label: "Address for Altnet, up to 6 characters")
                .disabled(settings.network != 1)
            SettingPicker("Voice Alert", selection: $settings.voiceAlert,
                          options: APRSSettings.voiceAlertOptions, label: "Voice alert")
            SettingPicker("Voice Alert Tone", selection: $settings.voiceAlertTone,
                          options: APRSSettings.voiceAlertToneOptions, label: "Voice alert tone frequency")
            SettingTextField("Message Groups", text: $settings.messageGroups, maxLength: 59,
                             rule: .codeList(count: 6, length: 9, extra: "-*"),
                             label: "Message group codes, up to 6 separated by commas, 9 characters each")
            SettingTextField("Bulletin Groups", text: $settings.bulletinGroups, maxLength: 35,
                             rule: .codeList(count: 6, length: 5, extra: "-"),
                             label: "Bulletin group codes, up to 6 separated by commas, 5 characters each")
        }
    }
}
