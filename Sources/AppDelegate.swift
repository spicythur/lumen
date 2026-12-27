import CoreText
import AppKit
import SwiftUI

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    // Jangan biarin AppKit ngedorong window ke bawah menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panel: NotchPanel!
    private let media = MediaController()
    private let battery = BatteryMonitor()
    private let camera = CameraController()
    private let calendar = CalendarModel()
    private let hudMonitor = SystemHUDMonitor()
    private let extras = ExtrasHub()
    private lazy var vm = NotchViewModel(media: media, camera: camera, extras: extras)
    private var timer: Timer?
    private var enterDate: Date?
    private var leaveDate: Date?
    private var menuOpen = false
    private let pinned = CommandLine.arguments.contains("--expanded")

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let url = Bundle.main.url(forResource: "PixelifySans", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) // font tema Bitmap
        }
        let root = NotchView(vm: vm, media: media, battery: battery, camera: camera, calendar: calendar, x: extras)
        let host = FirstMouseHostingView(rootView: root)
        host.sizingOptions = []

        panel = NotchPanel(contentRect: .zero,
                           styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = false
        panel.ignoresMouseEvents = true
        panel.contentView = host
        layout()
        panel.orderFrontRegardless()

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(layout),
                       name: NSApplication.didChangeScreenParametersNotification, object: nil)
        // Klik di luar notch saat mengetik: berhenti mode mengetik supaya notch bisa menutup lagi.
        nc.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
            self?.vm.typing = false
        }
        nc.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            self?.menuOpen = true
        }
        nc.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            self?.menuOpen = false
            self?.leaveDate = nil
        }

        media.onTrackChange = { [weak self] in self?.vm.peekTrack() }
        battery.onPlug = { [weak self] in self?.vm.flashCharging($0) }
        battery.onLow = { [weak self] in self?.vm.flashLowBattery($0) }
        hudMonitor.onChange = { [weak self] kind, value in self?.vm.showHUD(kind, value) }
        hudMonitor.start()

        media.onNewTrack = { [weak self] title, artist, dur in self?.extras.lyrics.load(title: title, artist: artist, duration: dur) }
        // Lagu yang udah keputer sebelum hook ini kepasang juga dicariin liriknya.
        if media.hasTrack { extras.lyrics.load(title: media.title, artist: media.artist, duration: media.duration) }
        extras.timer.onFinish = { [weak self] in self?.vm.flashTimerDone() }
        extras.bluetooth.onConnect = { [weak self] d, on in self?.vm.flashBluetooth(d, on) }
        extras.bluetooth.start()
        extras.downloads.onFinished = { [weak self] name in self?.vm.flashDownloadDone(name) }
        extras.downloads.start()

        if pinned { vm.expand() }


        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private var screen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
    }

    @objc private func layout() {
        guard let s = screen else { return }
        vm.notchSize = Self.notchSize(for: s)
        // Ukuran panel = ukuran terbesar (mode penuh), biar ganti mode gak perlu resize window.
        let w = NotchViewModel.fullWidth + 80
        let h = vm.notchSize.height + NotchViewModel.fullBody + 60
        let f = s.frame
        panel.setFrame(NSRect(x: f.midX - w / 2, y: f.maxY - h, width: w, height: h), display: true)
    }

    static func notchSize(for s: NSScreen) -> CGSize {
        let top = s.safeAreaInsets.top
        if top > 0, let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea {
            return CGSize(width: s.frame.width - l.width - r.width, height: top)
        }
        // Mac tanpa notch: bikin "notch" virtual setinggi menu bar.
        let menuBar = s.frame.maxY - s.visibleFrame.maxY
        return CGSize(width: 180, height: max(menuBar, 24))
    }

    private func tick() {
        guard let s = screen else { return }
        let p = NSEvent.mouseLocation
        let size = vm.currentSize
        let f = s.frame
        let rect = CGRect(x: f.midX - size.width / 2, y: f.maxY - size.height,
                          width: size.width, height: size.height)
        let inside = p.x >= rect.minX && p.x <= rect.maxX && p.y >= rect.minY && p.y <= rect.maxY + 1

        panel.ignoresMouseEvents = !inside

        if inside {
            leaveDate = nil
            if !vm.expanded {
                vm.setHovering(true)
                if let d = enterDate {
                    if Date().timeIntervalSince(d) > 0.12 { vm.expand() }
                } else {
                    enterDate = Date()
                }
            }
        } else {
            enterDate = nil
            vm.setHovering(false)
            guard vm.expanded, !pinned, !vm.dropTargeted, !menuOpen, !vm.typing else { return }
            if let d = leaveDate {
                if Date().timeIntervalSince(d) > 0.35 { vm.collapse(); leaveDate = nil }
            } else {
                leaveDate = Date()
            }
        }
    }
}
