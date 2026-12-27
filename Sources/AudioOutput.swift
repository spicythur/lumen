import AppKit
import CoreAudio

// MARK: - Output suara: daftar perangkat & pindah output (speaker, AirPods, AirPlay, …)

struct OutputDevice: Identifiable, Equatable {
    let id: AudioDeviceID
    let name: String
    let transport: UInt32

    /// Ikon sesuai jenis perangkat.
    var icon: String {
        switch transport {
        case kAudioDeviceTransportTypeBuiltIn: return "laptopcomputer"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            let n = name.lowercased()
            if n.contains("airpods max") { return "airpodsmax" }
            if n.contains("airpods pro") { return "airpodspro" }
            if n.contains("airpods") { return "airpods" }
            if n.contains("beats") { return "beats.headphones" }
            return "headphones"
        case kAudioDeviceTransportTypeAirPlay: return "airplayaudio"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: return "tv"
        case kAudioDeviceTransportTypeUSB: return "hifispeaker"
        default: return "speaker.wave.2"
        }
    }
}

enum AudioOutput {
    private static func address(_ sel: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static var devices: [OutputDevice] {
        var addr = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            guard hasOutput(id) else { return nil }
            let name = string(id, kAudioObjectPropertyName) ?? "Perangkat"
            let transport = uint(id, kAudioDevicePropertyTransportType) ?? 0
            // Lewati perangkat virtual buatan app (agregat, dsb.).
            if transport == kAudioDeviceTransportTypeAggregate || transport == kAudioDeviceTransportTypeVirtual { return nil }
            return OutputDevice(id: id, name: name, transport: transport)
        }
    }

    static var current: OutputDevice? {
        var addr = address(kAudioHardwarePropertyDefaultOutputDevice)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id) == noErr else { return nil }
        return OutputDevice(id: id, name: string(id, kAudioObjectPropertyName) ?? "Perangkat",
                            transport: uint(id, kAudioDevicePropertyTransportType) ?? 0)
    }

    static func select(_ d: OutputDevice) {
        var id = d.id
        for sel in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDefaultSystemOutputDevice] {
            var addr = address(sel)
            AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil,
                                       UInt32(MemoryLayout<AudioDeviceID>.size), &id)
        }
    }

    private static func hasOutput(_ id: AudioDeviceID) -> Bool {
        var addr = address(kAudioDevicePropertyStreams, kAudioDevicePropertyScopeOutput)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr && size > 0
    }

    private static func string(_ id: AudioDeviceID, _ sel: AudioObjectPropertySelector) -> String? {
        var addr = address(sel)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr, let v = value else { return nil }
        return v.takeRetainedValue() as String
    }

    private static func uint(_ id: AudioDeviceID, _ sel: AudioObjectPropertySelector) -> UInt32? {
        var addr = address(sel)
        var v: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &v) == noErr ? v : nil
    }

    /// Menu pilihan output, muncul di posisi kursor.
    static func showMenu(onPick: @escaping () -> Void) {
        let m = NSMenu()
        m.autoenablesItems = false
        let header = NSMenuItem(title: "Putar suara lewat", action: nil, keyEquivalent: "")
        header.isEnabled = false
        m.addItem(header)
        let cur = current?.id
        for d in devices {
            let a = MenuAction { select(d); onPick() }
            let it = NSMenuItem(title: d.name, action: #selector(MenuAction.run), keyEquivalent: "")
            it.target = a
            it.representedObject = a
            it.state = d.id == cur ? .on : .off
            it.image = NSImage(systemSymbolName: d.icon, accessibilityDescription: nil)
            m.addItem(it)
        }
        m.addItem(.separator())
        let more = MenuAction {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")!)
        }
        let it = NSMenuItem(title: "Pengaturan Suara…", action: #selector(MenuAction.run), keyEquivalent: "")
        it.target = more
        it.representedObject = more
        m.addItem(it)
        m.appearance = NSAppearance(named: .darkAqua)
        m.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
}
