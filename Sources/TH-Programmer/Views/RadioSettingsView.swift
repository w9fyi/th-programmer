// RadioSettingsView.swift — Radio-wide settings editor
// Covers all options from the Java TH-D75 Programmer RadioSettings tab

import SwiftUI

// MARK: - Standalone sheet (Save/Cancel/Revert toolbar)

struct RadioSettingsView: View {
    @EnvironmentObject var store: RadioStore
    @Environment(\.dismiss) private var dismiss

    @State private var settings: RadioSettings
    private let original: RadioSettings

    init(settings: RadioSettings) {
        _settings = State(initialValue: settings)
        original = settings
    }

    var body: some View {
        NavigationStack {
            RadioSettingsForm(settings: $settings)
                .navigationTitle("Radio Settings")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            store.applyRadioSettings(settings)
                            dismiss()
                        }
                        .accessibilityLabel("Save radio settings to image")
                    }
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .navigation) {
                        Button("Revert") {
                            settings = original
                            store.announceAccessibility("Settings reverted to last saved values.")
                        }
                        .accessibilityLabel("Revert all settings to last saved values")
                        .disabled(settings == original)
                    }
                }
        }
        .frame(minWidth: 520, minHeight: 600)
    }
}

// MARK: - Embeddable form (used by Settings tab)

struct RadioSettingsForm: View {
    @Binding var settings: RadioSettings

    var body: some View {
        Form {
            radioSection
            vfoSection
            scanSection
            voxSection
            dtmfSection
            dtmfMemorySection
            echoLinkSection
            cwSection
            displaySection
            audioSection
            equalizerSection
            powerBluetoothSection
            pfKeysSection
            lockSection
            unitsSection
            gpsSection
            positionSection
            trackLogSection
            groupSection
            interfaceSection
            pcInterfaceSection
            txPowerSection
        }
        .formStyle(.grouped)
    }

    // MARK: - Radio

    private var radioSection: some View {
        Section("Radio") {
            SettingPicker("Beat Shift", selection: $settings.beatShift,
                          options: RadioSettings.beatShiftOptions,
                          label: "Beat shift, moves an internal signal that interferes with reception")

            Toggle("TX Inhibit", isOn: $settings.txInhibit)
                .accessibilityLabel("TX inhibit, disables transmit")

            SettingPicker("Time Out Timer", selection: $settings.timeOutTimer,
                          options: RadioSettings.timeOutTimerOptions,
                          label: "Time out timer, auto-disables TX after selected time")

            Toggle("Auto Repeater Shift", isOn: $settings.autoRepeaterShift)

            SettingPicker("Mic Sensitivity", selection: $settings.micSensitivity,
                          options: RadioSettings.micSensOptions,
                          label: "Microphone sensitivity level")

            Toggle("WX Alert", isOn: $settings.wxAlert)
                .accessibilityLabel("Weather alert, sounds alarm on WX channels")

            Picker("SSB High-Cut Filter", selection: $settings.ssbHighCut) {
                ForEach(Array(RadioSettings.ssbHighCutOptions.enumerated()), id: \.offset) { i, label in
                    Text(label).tag(UInt8(i))
                }
            }
            Picker("CW Width", selection: $settings.cwWidth) {
                ForEach(Array(RadioSettings.cwWidthOptions.enumerated()), id: \.offset) { i, label in
                    Text(label).tag(UInt8(i))
                }
            }
            Picker("AM High-Cut Filter", selection: $settings.amHighCut) {
                ForEach(Array(RadioSettings.amHighCutOptions.enumerated()), id: \.offset) { i, label in
                    Text(label).tag(UInt8(i))
                }
            }
            Picker("Bar Antenna", selection: $settings.barAntenna) {
                Text("External").tag(UInt8(0))
                Text("Internal").tag(UInt8(1))
            }
            .accessibilityLabel("Bar antenna selection")
            SettingPicker("CALL Key", selection: $settings.callKey,
                          options: RadioSettings.callKeyOptions,
                          label: "What the CALL key does")
            Toggle("1750 Hz TX Hold", isOn: $settings.toneBurstHold)
            Toggle("QSO Log", isOn: $settings.qsoLog)

            SettingPicker("Detect Output", selection: $settings.detectOutSelect,
                          options: RadioSettings.detectOutOptions,
                          label: "Detect output select, AF output, IF output, or demodulator detect output")
        }
    }

    // MARK: - VFO

    // Rows made by two loops in one section get mixed up, because both count
    // from 0. So each loop has a section of its own, here and for the equalizer.
    @ViewBuilder private var vfoSection: some View {
        Section {
            ForEach(VFOBand.limits.indices, id: \.self) { i in
                let band = VFOBand.limits[i]
                let entry = SettingEntry.megahertz(band.range)
                // Radios sold elsewhere can lack a band.
                if entry.bytes(from: entry.show(settings.vfoLimits[i])) != nil {
                    SettingEntryField(title: "Tuning Range, \(band.name)", label: "Programmable VFO, A band, \(band.name)",
                                      hint: "", entry: entry, bytes: $settings.vfoLimits[i])
                }
            }
        } header: {
            Text("A Band Tuning Range")
        } footer: {
            Text("The lowest and highest megahertz, such as 144-147, for tuning the VFO. Memory channels are not limited.")
        }
        Section("VFO Offset Frequency") {
            ForEach(VFOBand.offsets.indices, id: \.self) { i in
                let name = VFOBand.offsets[i].name
                SettingEntryField(title: "Offset, \(name)", label: "Offset frequency, \(name)",
                                  hint: "", entry: .offset, bytes: $settings.offsets[i])
            }
        }
        Section("VFO FM Narrow") {
            ForEach(VFOBand.narrow.indices, id: \.self) { i in
                Toggle("FM Narrow, \(VFOBand.narrow[i].name)", isOn: $settings.fmNarrow[i])
            }
        }
    }

    // MARK: - Scan

    private var scanSection: some View {
        Section("Scan") {
            SettingPicker("Resume (Analog)", selection: $settings.scanResumeAnalog,
                          options: RadioSettings.scanResumeOptions,
                          label: "Analog scan resume method")

            SettingPicker("Resume (Digital)", selection: $settings.scanResumeDigital,
                          options: RadioSettings.scanResumeOptions,
                          label: "Digital scan resume method")

            SettingStepper("Time Restart", value: $settings.scanTimeRestart, in: 1...10, unit: "second",
                           label: "Time restart, how long a scan stays on a signal when it resumes by time")

            SettingStepper("Carrier Restart", value: $settings.scanCarrierRestart, in: 1...10, unit: "second",
                           label: "Carrier restart, how long a scan waits after a signal ends when it resumes by carrier")

            Toggle("Priority Scan", isOn: $settings.priorityScan)

            Toggle("Auto Backlight on Scan", isOn: $settings.scanAutoBacklight)
            SettingPicker("Auto Weather Scan", selection: $settings.scanWeatherAuto,
                          options: RadioSettings.weatherScanOptions,
                          label: "Auto weather scan")
        }
    }

    // MARK: - VOX

    private var voxSection: some View {
        Section("VOX") {
            Toggle("VOX Enabled", isOn: $settings.voxEnabled)

            Stepper("VOX Gain: \(settings.voxGain)",
                    value: $settings.voxGain, in: 0...9)
                .accessibilityLabel("VOX gain, 0 to 9")
                .accessibilityValue("\(settings.voxGain)")

            SettingPicker("VOX Delay", selection: $settings.voxDelay,
                          options: RadioSettings.voxDelayOptions,
                          label: "VOX delay before TX drops")

            Toggle("TX on Busy", isOn: $settings.voxTxOnBusy)
                .accessibilityLabel("VOX TX on busy, lets VOX transmit while a signal is received")
        }
    }

    // MARK: - DTMF

    private var dtmfSection: some View {
        Section("DTMF") {
            SettingPicker("Speed", selection: $settings.dtmfSpeed,
                          options: RadioSettings.dtmfSpeedOptions,
                          label: "DTMF tone speed")

            SettingPicker("Pause Time", selection: $settings.dtmfPause,
                          options: RadioSettings.dtmfPauseOptions,
                          label: "DTMF pause time")

            Toggle("TX Hold", isOn: $settings.dtmfTxHold)
                .accessibilityLabel("DTMF TX hold, keeps transmitting between tones")
        }
    }

    private var dtmfMemorySection: some View {
        Section("DTMF Memory") {
            ForEach(0..<10, id: \.self) { i in
                SettingTextField("Channel \(i) Name", text: $settings.dtmfNames[i], maxLength: 16,
                                 label: "DTMF memory \(i), name")
                SettingTextField("Channel \(i) Code", text: $settings.dtmfCodes[i], maxLength: 16,
                                 rule: .tones, label: "DTMF memory \(i), code")
            }
        }
    }

    private var echoLinkSection: some View {
        Section("EchoLink Memory") {
            ForEach(0..<10, id: \.self) { i in
                SettingTextField("Channel \(i) Name", text: $settings.echoLinkNames[i], maxLength: 8,
                                 label: "EchoLink memory \(i), name")
                SettingTextField("Channel \(i) Code", text: $settings.echoLinkCodes[i], maxLength: 8,
                                 rule: .tones, label: "EchoLink memory \(i), code")
            }
        }
    }

    // MARK: - CW

    private var cwSection: some View {
        Section("CW") {
            SettingPicker("CW Pitch", selection: $settings.cwPitch,
                          options: RadioSettings.cwPitchOptions,
                          label: "CW sidetone pitch frequency")

            Toggle("CW Reverse", isOn: $settings.cwReverse)
                .accessibilityLabel("CW reverse, swaps CW sidebands")
        }
    }

    // MARK: - Display

    private var displaySection: some View {
        Section("Display") {
            SettingPicker("Backlight", selection: $settings.displayBacklight,
                          options: RadioSettings.backlightOptions,
                          label: "Display backlight mode")

            SettingStepper("Backlight Timer", value: $settings.displayBacklightTimer, in: 3...60, unit: "second",
                           label: "Backlight timer, how long the backlight stays on")

            SettingPicker("Brightness", selection: $settings.displayBrightness,
                          options: RadioSettings.brightnessOptions,
                          label: "Display brightness level")

            SettingPicker("Single Band Info", selection: $settings.displaySingleBand,
                          options: RadioSettings.singleBandDisplayOptions,
                          label: "Information shown in single band display area")

            SettingPicker("Meter Type", selection: $settings.displayMeterType,
                          options: RadioSettings.meterTypeOptions,
                          label: "S-meter display type")

            SettingPicker("Background Color", selection: $settings.displayBgColor,
                          options: RadioSettings.bgColorOptions,
                          label: "Display background color")

            SettingPicker("Info Backlight", selection: $settings.infoBacklight,
                          options: RadioSettings.infoBacklightOptions,
                          label: "Backlight mode for APRS/D-STAR interrupt and scan stop notifications")

            LabeledContent("Power-On Message") {
                TextField("Up to 16 characters", text: $settings.powerOnMessage)
                    .frame(width: 160)
                    .onChange(of: settings.powerOnMessage) { _, v in
                        if v.count > 16 { settings.powerOnMessage = String(v.prefix(16)) }
                    }
            }
            .accessibilityLabel("Power-on message displayed when radio starts, up to 16 characters")

            Toggle("RX LED", isOn: $settings.ledControlRx)
                .accessibilityLabel("RX LED, lights when receiving a signal")

            Toggle("FM Radio LED", isOn: $settings.ledControlFmRadio)
                .accessibilityLabel("FM Radio LED, lights when FM radio is active")
        }
    }

    // MARK: - Audio

    private var audioSection: some View {
        Section("Audio") {
            SettingPicker("Audio Balance", selection: $settings.audioBalance,
                          options: RadioSettings.balanceOptions,
                          label: "Audio balance between A band and B band, in percent")

            Toggle("Beep", isOn: $settings.beep)

            SettingPicker("Beep Volume", selection: $settings.beepVolume,
                          options: RadioSettings.beepVolumeOptions,
                          label: "Beep volume level")
            .disabled(!settings.beep)

            SettingPicker("Voice Guidance", selection: $settings.voiceGuidance,
                          options: RadioSettings.voiceGuidanceOptions,
                          label: "Voice guidance mode")

            SettingPicker("Voice Guidance Speed", selection: $settings.voiceGuidanceSpeed,
                          options: RadioSettings.vgSpeedOptions,
                          label: "Voice guidance speed")

            SettingPicker("Voice Guidance Volume", selection: $settings.voiceGuidanceVolume,
                          options: RadioSettings.voiceGuidanceVolumeOptions,
                          label: "Voice guidance volume level, VOL Link tracks main volume, or fixed Level 1 through 7")

            Toggle("TX Audio Monitor", isOn: $settings.audioTxMonitor)

            SettingPicker("USB Audio Output Level", selection: $settings.usbAudioOutputLevel,
                          options: RadioSettings.usbAudioOutputLevelOptions,
                          label: "USB audio output level, fixed Level 1 through 7")

            SettingPicker("Recording Band", selection: $settings.audioRecordingBand,
                          options: RadioSettings.recordingBandOptions,
                          label: "Audio recording source band")

            SettingPicker("Recall Method", selection: $settings.recallMethod,
                          options: RadioSettings.recallOptions,
                          label: "Memory channel recall method")
        }
    }

    // MARK: - Equalizer

    @ViewBuilder private var equalizerSection: some View {
        Section("Receive Equalizer") {
            Toggle("RX Equalizer", isOn: $settings.rxEqualizer)
                .accessibilityLabel("Receive equalizer")
            ForEach(0..<5) { i in
                let band = RadioSettings.equalizerBands[i]
                SettingPicker("RX \(band)", selection: $settings.rxEqualizerLevels[i],
                              options: RadioSettings.rxEqualizerOptions, label: "Receive equalizer level at \(band)")
            }
        }
        Section("Transmit Equalizer") {
            Toggle("TX Equalizer (FM, NFM)", isOn: $settings.txEqualizerFM)
                .accessibilityLabel("Transmit equalizer for FM and narrow FM")
            Toggle("TX Equalizer (DV)", isOn: $settings.txEqualizerDV)
                .accessibilityLabel("Transmit equalizer for DV")
            ForEach(0..<4) { i in
                let band = RadioSettings.equalizerBands[i]
                SettingPicker("TX \(band)", selection: $settings.txEqualizerLevels[i],
                              options: RadioSettings.txEqualizerOptions, label: "Transmit equalizer level at \(band)")
            }
        }
    }

    // MARK: - GPS

    private var gpsSection: some View {
        Section("GPS") {
            Toggle("Built-in GPS", isOn: $settings.gpsEnabled)
            SettingPicker("Position Ambiguity", selection: $settings.positionAmbiguity,
                          options: RadioSettings.positionAmbiguityOptions,
                          label: "Position ambiguity, how many digits of your position are left out")
            SettingPicker("Operating Mode", selection: $settings.gpsOperatingMode,
                          options: RadioSettings.gpsOperatingModeOptions, label: "GPS operating mode")
            SettingPicker("GPS Battery Saver", selection: $settings.gpsBatterySaver,
                          options: RadioSettings.gpsBatterySaverOptions, label: "GPS battery saver time")
            Toggle("GPS PC Output", isOn: $settings.gpsPCOutput)
                .accessibilityLabel("GPS PC output, sends GPS data to the computer")
            ForEach(Array(RadioSettings.gpsOutputSentenceNames.enumerated()), id: \.offset) { bit, name in
                Toggle("PC Output \(name)", isOn: $settings.gpsOutputSentences[bit: bit])
                    .accessibilityLabel("Send \(name) to the computer")
            }
        }
    }

    private var positionSection: some View {
        Section {
            SettingPicker("Position in Use", selection: $settings.positionSelected,
                          options: RadioSettings.positionOptions,
                          label: "Position in use, what the radio sends as your position")
            ForEach(0..<5) { i in
                let name = "Position \(i + 1)"
                SettingTextField("\(name) Name", text: $settings.positions[i].name, maxLength: StoredPosition.nameLength,
                                 label: "\(name) name, up to \(StoredPosition.nameLength) characters")
                SettingEntryField(title: name, label: "\(name), latitude and longitude",
                                  hint: "", entry: .position, bytes: $settings.positions[i].position)
                SettingEntryField(title: "\(name) Altitude", label: "\(name) altitude in meters",
                                  hint: "", entry: .altitude, bytes: $settings.positions[i].altitude)
            }
        } header: {
            Text("My Position")
        } footer: {
            Text("Latitude and longitude in degrees, such as 40.6892, -74.0445. South and west are negative. Altitude is in meters.")
        }
    }

    private var trackLogSection: some View {
        Section("Track Log") {
            Toggle("Track Log", isOn: $settings.trackLog)
            SettingPicker("Record Method", selection: $settings.trackLogMethod,
                          options: RadioSettings.trackLogMethodOptions, label: "Track log record method")
            SettingNumberField("Interval (sec)", value: $settings.trackLogInterval, in: 2...1800,
                               label: "Track log interval in seconds")
            SettingNumberField("Distance", value: $settings.trackLogDistance, in: 1...999, decimals: 2,
                               label: "Track log distance, in the unit chosen under Units, Speed")
        }
    }

    // MARK: - Memory groups

    private var groupSection: some View {
        Section("Memory Groups") {
            ForEach(0..<GROUP_COUNT, id: \.self) { i in
                SettingTextField("Group \(i) Name", text: $settings.groupNames[i], maxLength: NAME_LENGTH,
                                 label: "Name of memory group \(i), up to \(NAME_LENGTH) characters")
                Toggle("Group \(i) in Group Link", isOn: Binding(
                    get: { settings.isGroupLinked(i) },
                    set: { settings.setGroup(i, linked: $0) }))
                    .accessibilityLabel("Group \(i) in group link, scans it together with the other linked groups")
            }
        }
    }

    // MARK: - Power / Bluetooth

    private var powerBluetoothSection: some View {
        Section("Power & Bluetooth") {
            SettingPicker("Battery Saver", selection: $settings.batterySaver,
                          options: RadioSettings.batterySaverOptions,
                          label: "Battery saver receiver shut-off interval")

            SettingPicker("Auto Power Off", selection: $settings.autoPowerOff,
                          options: RadioSettings.autoPowerOffOptions,
                          label: "Automatic power off timer")

            Toggle("Bluetooth Enable", isOn: $settings.btEnabled)
                .accessibilityLabel("Bluetooth radio enable")

            Toggle("Bluetooth Auto-Connect", isOn: $settings.btAutoConnect)
                .disabled(!settings.btEnabled)

            SettingTextField("Bluetooth Name", text: $settings.bluetoothName, maxLength: 19,
                             label: "The radio's Bluetooth name, up to 19 characters")

            SettingPicker("Battery Charging", selection: $settings.batteryCharging,
                          options: RadioSettings.battChargingOptions,
                          label: "Battery charging mode")
        }
    }

    // MARK: - PF Keys

    private var pfKeysSection: some View {
        Section("Programmable Keys") {
            SettingPicker("PF1 Key", selection: $settings.pf1Key,
                          options: RadioSettings.pfKeyOptions,
                          label: "PF1 programmable function key assignment")
            SettingPicker("PF2 Key", selection: $settings.pf2Key,
                          options: RadioSettings.pfKeyOptions,
                          label: "PF2 programmable function key assignment")
            SettingPicker("MIC PF1", selection: $settings.pf1MicKey,
                          options: RadioSettings.micKeyOptions,
                          label: "Microphone PF1 key assignment")
            SettingPicker("MIC PF2", selection: $settings.pf2MicKey,
                          options: RadioSettings.micKeyOptions,
                          label: "Microphone PF2 key assignment")
            SettingPicker("MIC PF3", selection: $settings.pf3MicKey,
                          options: RadioSettings.micKeyOptions,
                          label: "Microphone PF3 key assignment")
            SettingPicker("Cursor Shift", selection: $settings.cursorShift,
                          options: RadioSettings.cursorShiftOptions,
                          label: "Cursor shift, time before the cursor moves on when entering text")
        }
    }

    // MARK: - Lock

    private var lockSection: some View {
        Section("Lock") {
            Toggle("Key Lock Locks Keys", isOn: $settings.keyLockKeys)
                .accessibilityLabel("Key lock type, key lock")
            Toggle("Key Lock Locks Frequency", isOn: $settings.keyLockFrequency)
                .accessibilityLabel("Key lock type, frequency lock")
            Toggle("DTMF Lock", isOn: $settings.dtmfLock)
            Toggle("Mic Lock", isOn: $settings.micLock)
            Toggle("Volume Lock", isOn: $settings.volumeLock)
        }
    }

    // MARK: - Units

    private var unitsSection: some View {
        Section("Units & GPS") {
            SettingPicker("Speed", selection: $settings.speedUnit,
                          options: RadioSettings.speedUnitOptions,
                          label: "Speed and distance units")

            SettingPicker("Altitude", selection: $settings.altitudeUnit,
                          options: RadioSettings.altUnitOptions,
                          label: "Altitude and rain units")

            SettingPicker("Temperature", selection: $settings.tempUnit,
                          options: RadioSettings.tempUnitOptions,
                          label: "Temperature unit")

            SettingPicker("Lat/Long Format", selection: $settings.latLongUnit,
                          options: RadioSettings.latLonOptions,
                          label: "Latitude/longitude display format")

            SettingPicker("Grid Square Format", selection: $settings.gridSquare,
                          options: RadioSettings.gridSquareOptions,
                          label: "Grid square display format for GPS position")
        }
    }

    // MARK: - Interface

    private var interfaceSection: some View {
        Section("Interface") {
            SettingPicker("Language", selection: $settings.language,
                          options: RadioSettings.languageOptions,
                          label: "Display language")

            SettingPicker("Callsign Readout", selection: $settings.callsignReadout,
                          options: RadioSettings.callsignReadoutOptions,
                          label: "How alphabetic characters in callsigns are spoken by voice guidance")

            SettingPicker("Time Zone", selection: $settings.timeZone,
                          options: RadioSettings.timeZoneOptions, label: "Time zone")

            SettingTextField("Secret Access Code", text: $settings.secretAccessCode, maxLength: 3, rule: .digits,
                             label: "Secret access code for remote control, three digits")

            Toggle("FM Radio", isOn: $settings.fmRadioEnabled)

            SettingStepper("FM Radio Auto Mute Return", value: $settings.fmRadioAutoMute, in: 1...10, unit: "second",
                           label: "FM radio auto mute return time, how long until FM radio sound comes back after a signal")
        }
    }

    // MARK: - PC Interface

    private var pcInterfaceSection: some View {
        Section("PC Interface") {
            SettingPicker("USB Function", selection: $settings.usbFunction,
                          options: RadioSettings.usbFunctionOptions,
                          label: "USB port function, COM port with AF/IF output, or mass storage for microSD")

            SettingPicker("GPS Output Interface", selection: $settings.pcOutputGpsInterface,
                          options: RadioSettings.usbBtInterfaceOptions,
                          label: "GPS NMEA sentence output interface, USB or Bluetooth")

            SettingPicker("APRS Output Interface", selection: $settings.pcOutputAprsInterface,
                          options: RadioSettings.usbBtInterfaceOptions,
                          label: "APRS packet output interface, USB or Bluetooth")

            SettingPicker("KISS Interface", selection: $settings.kissInterface,
                          options: RadioSettings.usbBtInterfaceOptions,
                          label: "KISS TNC interface, USB or Bluetooth")

            SettingPicker("DV/DR Interface", selection: $settings.dvDrInterface,
                          options: RadioSettings.usbBtInterfaceOptions,
                          label: "D-STAR DV and DR data interface, USB or Bluetooth")

            SettingPicker("DV Gateway Interface", selection: $settings.dvGatewayInterface,
                          options: RadioSettings.usbBtInterfaceOptions,
                          label: "DV Gateway interface, used by Terminal Mode, USB or Bluetooth")
        }
    }

    // MARK: - TX Power

    private var txPowerSection: some View {
        Section("TX Power") {
            SettingPicker("A Band TX Power", selection: $settings.aBandTxPower,
                          options: RadioSettings.txPowerOptions,
                          label: "A band transmit power level")

            SettingPicker("B Band TX Power", selection: $settings.bBandTxPower,
                          options: RadioSettings.txPowerOptions,
                          label: "B band transmit power level")
        }
    }
}
