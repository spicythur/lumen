import AppKit
import SwiftUI
import CoreAudio
import AudioToolbox
import AVFoundation
import EventKit

// MARK: - Volume & kecerahan → HUD di notch

enum HUDKind: Equatable {
    case volume(muted: Bool)
    case brightness
}

final class SystemHUDMonitor {
    var onChange: ((HUDKind, Float) -> Void)?

    private var device = AudioObjectID(0)
    private var block: AudioObjectPropertyListenerBlock?
    private var lastVol: Float = -1
    private var lastMuted = false

    private var mainVolAddr = AudioObjectPropertyAddress(
        mSelector: 0x766D_7663, // 'vmvc' = VirtualMainVolume
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain)
    private var scalarAddr = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyVolumeScalar,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: 1)
    private var muteAddr = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain)
    private var defaultAddr = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)

    private typealias GetBrightness = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private var getBrightness: GetBrightness?
    private var display: CGDirectDisplayID = CGMainDisplayID()
    private var lastBrightness: Float = -1
    private var timer: Timer?

    func start() {
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defaultAddr, .main) { [weak self] _, _ in
            self?.attach()
        }
        attach()

        if let h = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW),
           let sym = dlsym(h, "DisplayServicesGetBrightness") {
            getBrightness = unsafeBitCast(sym, to: GetBrightness.self)
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: 8)
        var count: UInt32 = 0
        CGGetActiveDisplayList(8, &ids, &count)
        if let builtin = ids.prefix(Int(count)).first(where: { CGDisplayIsBuiltin($0) != 0 }) { display = builtin }
        lastBrightness = readBrightness() ?? -1

        let t = Timer(timeInterval: 0.15, repeats: true) { [weak self] _ in self?.pollBrightness() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func defaultDevice() -> AudioObjectID {
        var id = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &defaultAddr, 0, nil, &size, &id)
        return id
    }

    private func attach() {
        if device != 0, let b = block {
            AudioObjectRemovePropertyListenerBlock(device, &mainVolAddr, .main, b)
            AudioObjectRemovePropertyListenerBlock(device, &scalarAddr, .main, b)
            AudioObjectRemovePropertyListenerBlock(device, &muteAddr, .main, b)
        }
        device = defaultDevice()
        guard device != 0 else { return }
        let b: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.volumeChanged() }
        block = b
        AudioObjectAddPropertyListenerBlock(device, &mainVolAddr, .main, b)
        AudioObjectAddPropertyListenerBlock(device, &scalarAddr, .main, b)
        AudioObjectAddPropertyListenerBlock(device, &muteAddr, .main, b)
        (lastVol, lastMuted) = readVolume() // patokan awal, gak munculin HUD
    }

    private func readVolume() -> (Float, Bool) {
        var v: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        var status = AudioHardwareServiceGetPropertyData(device, &mainVolAddr, 0, nil, &size, &v)
        if status != noErr {
            size = UInt32(MemoryLayout<Float32>.size)
            status = AudioObjectGetPropertyData(device, &scalarAddr, 0, nil, &size, &v)
        }
        var m: UInt32 = 0
        if AudioObjectHasProperty(device, &muteAddr) {
            size = UInt32(MemoryLayout<UInt32>.size)
            AudioObjectGetPropertyData(device, &muteAddr, 0, nil, &size, &m)
        }
        return (v, m != 0)
    }

    private func volumeChanged() {
        let (v, m) = readVolume()
        if abs(v - lastVol) > 0.001 || m != lastMuted {
            onChange?(.volume(muted: m), m ? 0 : v)
        }
        lastVol = v
        lastMuted = m
    }

    private func readBrightness() -> Float? {
        guard let f = getBrightness else { return nil }
        var b: Float = 0
        return f(display, &b) == 0 ? b : nil
    }

    private func pollBrightness() {
        guard let b = readBrightness() else { return }
        // Tombol kecerahan loncat ~6%; perubahan auto-brightness jauh lebih halus.
        if lastBrightness >= 0, abs(b - lastBrightness) >= 0.02 {
            onChange?(.brightness, b)
        }
        lastBrightness = b
    }
}

// MARK: - Kalender hari ini

final class CalendarModel: ObservableObject {
    private let store = EKEventStore()
    @Published var events: [EKEvent] = []
    @Published var status = EKEventStore.authorizationStatus(for: .event)
    private var timer: Timer?

    var authorized: Bool { status == .fullAccess }

    init() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            self?.reload()
        }
        let t = Timer(timeInterval: 120, repeats: true) { [weak self] _ in self?.reload() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        reload()
    }

    func requestAccess() {
        NSApp.activate(ignoringOtherApps: true)
        store.requestFullAccessToEvents { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.status = EKEventStore.authorizationStatus(for: .event)
                self?.reload()
            }
        }
    }

    func reload() {
        status = EKEventStore.authorizationStatus(for: .event)
        guard authorized else { events = []; return }
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        guard let end = cal.date(byAdding: .day, value: 1, to: start) else { return }
        let pred = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let now = Date()
        events = store.events(matching: pred)
            .filter { $0.endDate > now }
            .sorted { ($0.isAllDay ? 0 : 1, $0.startDate) < ($1.isAllDay ? 0 : 1, $1.startDate) }
    }
}

// MARK: - Cermin (kamera)

final class CameraController: ObservableObject {
    let session = AVCaptureSession()
    /// Satu lapisan pratinjau untuk seumur aplikasi, dipasang ulang ke view yang sedang tampil.
    let previewLayer: AVCaptureVideoPreviewLayer
    @Published var running = false
    @Published var denied = false
    private let queue = DispatchQueue(label: "lumen.camera")
    private var observers: [NSObjectProtocol] = []

    init() {
        previewLayer = AVCaptureVideoPreviewLayer(session: session)
        previewLayer.videoGravity = .resizeAspectFill
        let nc = NotificationCenter.default
        // Kamera bisa berhenti sendiri (dipakai aplikasi lain, dicabut, error). Samakan status tombolnya.
        for name in [AVCaptureSession.didStopRunningNotification, AVCaptureSession.wasInterruptedNotification] {
            observers.append(nc.addObserver(forName: name, object: session, queue: .main) { [weak self] _ in
                guard let self else { return }
                if !self.session.isRunning { self.running = false }
            })
        }
        observers.append(nc.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: .main) { [weak self] _ in
            self?.running = false
        })
    }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }

    func toggle() { running ? stop() : start() }

    func start() {
        AVCaptureDevice.requestAccess(for: .video) { ok in
            DispatchQueue.main.async {
                guard ok else { self.denied = true; return }
                self.denied = false
                self.queue.async {
                    let ready = self.configure()
                    if ready && !self.session.isRunning { self.session.startRunning() }
                    let on = self.session.isRunning
                    DispatchQueue.main.async { self.running = on }
                }
            }
        }
    }

    func stop() {
        running = false
        queue.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    /// Pasang kamera sebagai input. Diulang kalau input lama hilang (kamera dicabut/berganti).
    private func configure() -> Bool {
        let alive = session.inputs.contains { ($0 as? AVCaptureDeviceInput)?.device.isConnected == true }
        if alive { return true }
        session.beginConfiguration()
        session.inputs.forEach(session.removeInput)
        defer { session.commitConfiguration() }
        guard let dev = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: dev),
              session.canAddInput(input) else { return false }
        session.sessionPreset = .medium
        session.addInput(input)
        return true
    }
}

struct CameraPreview: NSViewRepresentable {
    let camera: CameraController

    final class Host: NSView {
        var preview: AVCaptureVideoPreviewLayer?
        override func layout() {
            super.layout()
            CATransaction.begin(); CATransaction.setDisableActions(true)
            preview?.frame = bounds
            CATransaction.commit()
        }
    }

    func makeNSView(context: Context) -> Host {
        let v = Host()
        v.wantsLayer = true
        attach(to: v)
        return v
    }

    func updateNSView(_ v: Host, context: Context) {
        if camera.previewLayer.superlayer !== v.layer { attach(to: v) }
    }

    private func attach(to v: Host) {
        let l = camera.previewLayer
        l.removeFromSuperlayer()
        l.frame = v.bounds
        v.layer?.addSublayer(l)
        v.preview = l
    }
}

// MARK: - AirDrop

enum AirDrop {
    static func send(_ urls: [URL]) {
        guard !urls.isEmpty, let svc = NSSharingService(named: .sendViaAirDrop) else { return }
        NSApp.activate(ignoringOtherApps: true)
        svc.perform(withItems: urls)
    }
}
