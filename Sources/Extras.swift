import AppKit
import SwiftUI
import UniformTypeIdentifiers
import Combine
import CoreAudio
import AudioToolbox
import CoreLocation
import IOBluetooth
import IOKit.pwr_mgt

// MARK: - Hub: ngumpulin model tambahan biar NotchView cukup observe satu objek

final class ExtrasHub: ObservableObject {
    let timer = TimerModel()
    let lyrics = LyricsModel()
    let weather = WeatherModel()
    let bluetooth = BluetoothMonitor()
    let clipboard = ClipboardModel()
    let controls = SystemControls()
    let downloads = DownloadMonitor()
    let apps = AppShortcuts()
    let tasks = TasksModel()
    private var bag: [AnyCancellable] = []

    init() {
        // Yang ngaruh ke aktivitas notch kecil diteruskan ke sini.
        for p in [timer.objectWillChange, lyrics.objectWillChange, downloads.objectWillChange] {
            p.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &bag)
        }
    }
}

func setting(_ key: String, default value: Bool = true) -> Bool {
    UserDefaults.standard.object(forKey: key) as? Bool ?? value
}

// MARK: - Timer & stopwatch

final class TimerModel: ObservableObject {
    enum Mode { case timer, stopwatch }

    @Published var mode: Mode = .timer
    @Published var minutes: Int = 5          // durasi pilihan
    @Published private(set) var running = false
    @Published private(set) var endDate: Date?          // timer
    @Published private(set) var pausedRemaining: Double? // timer dipause
    @Published private(set) var swStart: Date?          // stopwatch
    @Published private(set) var swAccum: Double = 0
    @Published private(set) var tick = Date()
    var onFinish: (() -> Void)?
    private var ticker: Timer?

    var isActive: Bool { running || pausedRemaining != nil || swAccum > 0 }

    var remaining: Double {
        if let e = endDate { return max(0, e.timeIntervalSince(tick)) }
        if let p = pausedRemaining { return p }
        return Double(minutes * 60)
    }

    var elapsed: Double {
        swAccum + (swStart.map { tick.timeIntervalSince($0) } ?? 0)
    }

    var display: String {
        let t = mode == .timer ? remaining : elapsed
        let s = Int(mode == .timer ? t.rounded(.up) : t)
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
    }

    var progress: Double {
        guard mode == .timer else { return 0 }
        let total = Double(minutes * 60)
        return total > 0 ? 1 - remaining / total : 0
    }

    func startPause() {
        switch mode {
        case .timer:
            if running {
                pausedRemaining = remaining; endDate = nil; running = false
            } else {
                endDate = Date().addingTimeInterval(pausedRemaining ?? Double(minutes * 60))
                pausedRemaining = nil; running = true
            }
        case .stopwatch:
            if running { swAccum = elapsed; swStart = nil; running = false }
            else { swStart = Date(); running = true }
        }
        tick = Date()
        updateTicker()
    }

    func reset() {
        running = false; endDate = nil; pausedRemaining = nil; swStart = nil; swAccum = 0
        tick = Date()
        updateTicker()
    }

    func setMode(_ m: Mode) { guard m != mode else { return }; reset(); mode = m }

    func preset(_ m: Int) { reset(); minutes = m }

    func adjust(_ delta: Int) {
        guard !running, pausedRemaining == nil else { return }
        minutes = max(1, min(180, minutes + delta))
    }

    private func updateTicker() {
        ticker?.invalidate(); ticker = nil
        guard running else { return }
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.step() }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    private func step() {
        tick = Date()
        if mode == .timer, let e = endDate, e <= tick {
            reset()
            NSSound(named: "Glass")?.play()
            onFinish?()
        }
    }
}

// MARK: - Lirik (LRCLIB, gratis tanpa key)

final class LyricsModel: ObservableObject {
    enum State: Equatable { case idle, loading, synced, plain, notFound }
    struct Line: Equatable { let time: Double; let text: String }

    @Published private(set) var state: State = .idle
    @Published private(set) var lines: [Line] = []
    @Published private(set) var plain: String = ""
    private var key = ""
    private var cache: [String: ([Line], String)] = [:]

    func load(title: String, artist: String, duration: Double) {
        let k = "\(title)|\(artist)"
        guard k != key else { return }
        key = k
        if let c = cache[k] { apply(c.0, c.1); return }
        lines = []; plain = ""; state = title.isEmpty ? .idle : .loading
        guard !title.isEmpty else { return }

        var comps = URLComponents(string: "https://lrclib.net/api/get")!
        comps.queryItems = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist),
            URLQueryItem(name: "duration", value: String(Int(duration.rounded()))),
        ]
        fetch(comps.url!, key: k) { [weak self] found in
            guard let self, !found else { return }
            // Coba cari longgar kalo yang persis gak ketemu.
            var s = URLComponents(string: "https://lrclib.net/api/search")!
            s.queryItems = [URLQueryItem(name: "track_name", value: title),
                            URLQueryItem(name: "artist_name", value: artist)]
            self.fetch(s.url!, key: k, list: true) { [weak self] found2 in
                if !found2, self?.key == k { self?.state = .notFound }
            }
        }
    }

    private func fetch(_ url: URL, key k: String, list: Bool = false, done: @escaping (Bool) -> Void) {
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("Lumen/1.0 (https://github.com/spicythur/lumen)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { data, _, _ in
            var synced = "", plain = ""
            if let data, let json = try? JSONSerialization.jsonObject(with: data) {
                let obj: [String: Any]?
                if list {
                    let arr = json as? [[String: Any]] ?? []
                    obj = arr.first { ($0["syncedLyrics"] as? String)?.isEmpty == false } ?? arr.first
                } else {
                    obj = json as? [String: Any]
                }
                synced = obj?["syncedLyrics"] as? String ?? ""
                plain = obj?["plainLyrics"] as? String ?? ""
            }
            let parsed = Self.parse(synced)
            DispatchQueue.main.async {
                guard self.key == k else { return }
                let found = !parsed.isEmpty || !plain.isEmpty
                if found { self.cache[k] = (parsed, plain); self.apply(parsed, plain) }
                done(found)
            }
        }.resume()
    }

    private func apply(_ l: [Line], _ p: String) {
        lines = l; plain = p
        state = !l.isEmpty ? .synced : (!p.isEmpty ? .plain : .notFound)
    }

    static func parse(_ lrc: String) -> [Line] {
        var out: [Line] = []
        for raw in lrc.split(separator: "\n") {
            let s = String(raw)
            guard s.hasPrefix("["), let close = s.firstIndex(of: "]") else { continue }
            let stamp = s[s.index(after: s.startIndex)..<close].split(separator: ":")
            guard stamp.count == 2, let m = Double(stamp[0]), let sec = Double(stamp[1]) else { continue }
            let text = s[s.index(after: close)...].trimmingCharacters(in: .whitespaces)
            out.append(Line(time: m * 60 + sec, text: text))
        }
        return out.sorted { $0.time < $1.time }
    }

    /// Indeks baris yang lagi dinyanyiin.
    func index(at position: Double) -> Int? {
        guard !lines.isEmpty else { return nil }
        var lo = 0, hi = lines.count - 1, ans: Int? = nil
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lines[mid].time <= position + 0.25 { ans = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        return ans
    }

    /// Seberapa jauh baris ke-i udah dinyanyiin (0...1), buat efek karaoke.
    func progress(_ i: Int?, at position: Double) -> Double {
        guard let i, lines.indices.contains(i) else { return 0 }
        let start = lines[i].time
        let end = i + 1 < lines.count ? lines[i + 1].time : start + 4
        // Baris biasanya selesai dinyanyiin sebelum baris berikutnya mulai.
        let span = max(0.6, (end - start) * 0.85)
        return max(0, min(1, (position + 0.25 - start) / span))
    }

    func text(_ i: Int?) -> String {
        guard let i, lines.indices.contains(i) else { return "" }
        return lines[i].text.isEmpty ? "♪" : lines[i].text
    }
}

// MARK: - Cuaca (Open-Meteo, gratis tanpa key)

final class WeatherModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var temp: Int?
    @Published private(set) var high: Int?
    @Published private(set) var low: Int?
    @Published private(set) var code = 0
    @Published private(set) var isDay = true
    @Published private(set) var city = ""
    @Published private(set) var auth: CLAuthorizationStatus
    private let manager = CLLocationManager()
    private var timer: Timer?
    private var lastCoord: CLLocationCoordinate2D?

    override init() {
        auth = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        if authorized { manager.requestLocation() }
        let t = Timer(timeInterval: 1800, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    var authorized: Bool { auth == .authorizedAlways || auth == .authorized }

    func requestAccess() {
        NSApp.activate(ignoringOtherApps: true)
        manager.requestWhenInUseAuthorization()
    }

    func refresh() {
        if authorized { manager.requestLocation() }
    }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        auth = m.authorizationStatus
        if authorized { m.requestLocation() }
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations locs: [CLLocation]) {
        guard let loc = locs.last else { return }
        lastCoord = loc.coordinate
        fetch(loc.coordinate)
        CLGeocoder().reverseGeocodeLocation(loc) { [weak self] marks, _ in
            DispatchQueue.main.async { self?.city = marks?.first?.locality ?? marks?.first?.subAdministrativeArea ?? "" }
        }
    }

    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        if let c = lastCoord { fetch(c) }
    }

    private func fetch(_ c: CLLocationCoordinate2D) {
        // Koordinat dibuletin ~1 km, cukup buat cuaca.
        let lat = String(format: "%.2f", c.latitude), lon = String(format: "%.2f", c.longitude)
        let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,weather_code,is_day&daily=temperature_2m_max,temperature_2m_min&forecast_days=1&timezone=auto")!
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data, let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let cur = j["current"] as? [String: Any] else { return }
            let daily = j["daily"] as? [String: Any]
            DispatchQueue.main.async {
                guard let self else { return }
                self.temp = (cur["temperature_2m"] as? Double).map { Int($0.rounded()) }
                self.code = cur["weather_code"] as? Int ?? 0
                self.isDay = (cur["is_day"] as? Int ?? 1) == 1
                self.high = ((daily?["temperature_2m_max"] as? [Double])?.first).map { Int($0.rounded()) }
                self.low = ((daily?["temperature_2m_min"] as? [Double])?.first).map { Int($0.rounded()) }
            }
        }.resume()
    }

    var symbol: String {
        switch code {
        case 0: return isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: return isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61...67, 80...82: return "cloud.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    var label: String {
        switch code {
        case 0: return "Cerah"
        case 1, 2: return "Cerah berawan"
        case 3: return "Berawan"
        case 45, 48: return "Berkabut"
        case 51...57: return "Gerimis"
        case 61...67, 80...82: return "Hujan"
        case 71...77, 85, 86: return "Salju"
        case 95...99: return "Badai petir"
        default: return "—"
        }
    }
}

// MARK: - Bluetooth & AirPods

struct BTDevice: Identifiable, Equatable {
    let id: String
    let name: String
    let icon: String
    let battery: Int?
    let left: Int?
    let right: Int?
    let caseLevel: Int?
}

final class BluetoothMonitor: NSObject, ObservableObject {
    @Published private(set) var devices: [BTDevice] = []
    var onConnect: ((BTDevice, Bool) -> Void)?   // (device, connected?)
    private var startedAt = Date()
    private var connectNote: IOBluetoothUserNotification?
    private var timer: Timer?

    func start() {
        startedAt = Date()
        connectNote = IOBluetoothDevice.register(forConnectNotifications: self,
                                                 selector: #selector(connected(_:device:)))
        refresh()
        let t = Timer(timeInterval: 30, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    @objc private func connected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        device.register(forDisconnectNotification: self, selector: #selector(disconnected(_:device:)))
        refresh()
        // Notif awal pas app baru nyala = perangkat yang emang udah nyambung; jangan dipamerin.
        guard Date().timeIntervalSince(startedAt) > 3 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            // Kasih jeda biar baterai AirPods sempet kebaca.
            self?.onConnect?(Self.describe(device), true)
        }
    }

    @objc private func disconnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        onConnect?(Self.describe(device), false)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.refresh() }
    }

    func refresh() {
        let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
        devices = paired.filter { $0.isConnected() }.map(Self.describe)
    }

    private static func level(_ d: IOBluetoothDevice, _ key: String) -> Int? {
        guard d.responds(to: NSSelectorFromString(key)),
              let v = (d.value(forKey: key) as? NSNumber)?.intValue, v > 0 else { return nil }
        return v
    }

    static func describe(_ d: IOBluetoothDevice) -> BTDevice {
        let name = d.name ?? "Perangkat Bluetooth"
        let lower = name.lowercased()
        let icon: String
        if lower.contains("airpods max") { icon = "airpodsmax" }
        else if lower.contains("airpods pro") { icon = "airpodspro" }
        else if lower.contains("airpods") { icon = "airpods" }
        else if lower.contains("keyboard") { icon = "keyboard.fill" }
        else if lower.contains("mouse") { icon = "magicmouse.fill" }
        else if lower.contains("trackpad") { icon = "rectangle.and.hand.point.up.left.fill" }
        else if d.deviceClassMajor == UInt32(kBluetoothDeviceClassMajorPeripheral) { icon = "keyboard.fill" }
        else if lower.contains("controller") || lower.contains("dualsense") { icon = "gamecontroller.fill" }
        else { icon = "headphones" }
        return BTDevice(id: d.addressString ?? name, name: name, icon: icon,
                        battery: level(d, "batteryPercentSingle") ?? level(d, "batteryPercentCombined"),
                        left: level(d, "batteryPercentLeft"),
                        right: level(d, "batteryPercentRight"),
                        caseLevel: level(d, "batteryPercentCase"))
    }
}

extension BTDevice {
    /// Baterai paling relevan buat ditampilin singkat.
    var summary: Int? {
        if let b = battery { return b }
        let buds = [left, right].compactMap { $0 }
        return buds.min()
    }
}

// MARK: - Riwayat clipboard (cuma di memori, gak disimpen ke disk)

struct ClipItem: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let date: Date
}

final class ClipboardModel: ObservableObject {
    @Published private(set) var items: [ClipItem] = []
    @Published var justCopied: UUID?
    private var lastChange = NSPasteboard.general.changeCount
    private var timer: Timer?
    private let maxItems = 30

    init() {
        let t = Timer(timeInterval: 0.6, repeats: true) { [weak self] _ in self?.poll() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChange else { return }
        lastChange = pb.changeCount
        guard setting("clipboard") else { return }
        // Hormatin app password manager yang nandain isinya rahasia/sementara.
        let types = Set((pb.types ?? []).map(\.rawValue))
        if types.contains("org.nspasteboard.ConcealedType") || types.contains("org.nspasteboard.TransientType")
            || types.contains("com.agilebits.onepassword") { return }
        guard let s = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return }
        items.removeAll { $0.text == s }
        items.insert(ClipItem(text: s, date: Date()), at: 0)
        if items.count > maxItems { items.removeLast(items.count - maxItems) }
    }

    func copy(_ item: ClipItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(item.text, forType: .string)
        lastChange = pb.changeCount
        items.removeAll { $0.id == item.id }
        let fresh = ClipItem(text: item.text, date: Date())
        items.insert(fresh, at: 0)
        justCopied = fresh.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            if self?.justCopied == fresh.id { self?.justCopied = nil }
        }
    }

    func remove(_ item: ClipItem) { items.removeAll { $0.id == item.id } }
    func clear() { items.removeAll() }
}

// MARK: - Kontrol sistem

final class SystemControls: ObservableObject {
    @Published var volume: Float = 0
    @Published var brightness: Float = 0
    @Published private(set) var hasBrightness = false
    @Published private(set) var keepAwake = false
    @Published private(set) var darkMode = false
    @Published var keyboard: Float = 0
    @Published private(set) var hasKeyboard = false
    private var kbClient: NSObject?
    private var kbID: UInt64 = 1
    private var assertion: IOPMAssertionID = 0

    private typealias GetB = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetB = @convention(c) (UInt32, Float) -> Int32
    private var getB: GetB?
    private var setB: SetB?
    private var display: CGDirectDisplayID = CGMainDisplayID()

    init() {
        if let h = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW) {
            if let g = dlsym(h, "DisplayServicesGetBrightness") { getB = unsafeBitCast(g, to: GetB.self) }
            if let s = dlsym(h, "DisplayServicesSetBrightness") { setB = unsafeBitCast(s, to: SetB.self) }
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: 8)
        var count: UInt32 = 0
        CGGetActiveDisplayList(8, &ids, &count)
        if let b = ids.prefix(Int(count)).first(where: { CGDisplayIsBuiltin($0) != 0 }) { display = b }
        setupKeyboard()
        sync()
    }

    // Lampu keyboard lewat CoreBrightness (framework privat, sama kayak yang dipake Control Center).
    private typealias KBGet = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias KBSet = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool

    private func setupKeyboard() {
        guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW) != nil,
              let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return }
        let client = cls.init()
        let idsSel = NSSelectorFromString("copyKeyboardBacklightIDs")
        if client.responds(to: idsSel),
           let ids = client.perform(idsSel)?.takeRetainedValue() as? [NSNumber], let first = ids.first {
            kbID = first.uint64Value
        }
        guard client.responds(to: NSSelectorFromString("brightnessForKeyboard:")),
              client.responds(to: NSSelectorFromString("setBrightness:forKeyboard:")) else { return }
        kbClient = client
        hasKeyboard = true
    }

    private func readKeyboard() -> Float? {
        guard let c = kbClient else { return nil }
        let sel = NSSelectorFromString("brightnessForKeyboard:")
        let f = unsafeBitCast(c.method(for: sel), to: KBGet.self)
        return f(c, sel, kbID)
    }

    func setKeyboard(_ v: Float) {
        keyboard = v
        guard let c = kbClient else { return }
        let sel = NSSelectorFromString("setBrightness:forKeyboard:")
        let f = unsafeBitCast(c.method(for: sel), to: KBSet.self)
        _ = f(c, sel, max(0, min(1, v)), kbID)
    }

    /// Ambil nilai terbaru tiap tab Kontrol dibuka.
    func sync() {
        volume = Self.readVolume() ?? volume
        var b: Float = 0
        if let g = getB, g(display, &b) == 0 { brightness = b; hasBrightness = true }
        darkMode = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        if let k = readKeyboard() { keyboard = k }
    }

    func setVolume(_ v: Float) {
        volume = v
        Self.writeVolume(v)
    }

    func setBrightness(_ v: Float) {
        brightness = v
        _ = setB?(display, max(0.02, v))
    }

    func toggleKeepAwake() {
        if keepAwake {
            IOPMAssertionRelease(assertion); keepAwake = false
        } else {
            let ok = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                                 IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                 "Lumen: menjaga layar tetap menyala" as CFString, &assertion)
            keepAwake = ok == kIOReturnSuccess
        }
    }

    func toggleDarkMode() {
        let src = "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode"
        DispatchQueue.global(qos: .userInitiated).async {
            var err: NSDictionary?
            NSAppleScript(source: src)?.executeAndReturnError(&err)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.sync() }
        }
        darkMode.toggle()
    }

    func sleepDisplay() { run("/usr/bin/pmset", ["displaysleepnow"]) }

    func lockScreen() {
        typealias Lock = @convention(c) () -> Void
        if let h = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_NOW),
           let s = dlsym(h, "SACLockScreenImmediate") {
            unsafeBitCast(s, to: Lock.self)()
        } else {
            sleepDisplay()
        }
    }

    func screenshot() { run("/usr/bin/screencapture", ["-iUc"]) }

    private func run(_ path: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try? p.run()
    }

    // CoreAudio
    private static var defaultAddr = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    private static var volAddr = AudioObjectPropertyAddress(
        mSelector: 0x766D_7663, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    private static var muteAddr = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)

    private static func device() -> AudioObjectID {
        var id = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &defaultAddr, 0, nil, &size, &id)
        return id
    }

    static func readVolume() -> Float? {
        var v: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        return AudioHardwareServiceGetPropertyData(device(), &volAddr, 0, nil, &size, &v) == noErr ? v : nil
    }

    static func writeVolume(_ v: Float) {
        let dev = device()
        var value = Float32(max(0, min(1, v)))
        AudioHardwareServiceSetPropertyData(dev, &volAddr, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
        var mute: UInt32 = value == 0 ? 1 : 0
        if AudioObjectHasProperty(dev, &muteAddr) {
            AudioObjectSetPropertyData(dev, &muteAddr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &mute)
        }
    }
}

// MARK: - Download yang lagi jalan (~/Downloads)

final class DownloadMonitor: ObservableObject {
    @Published private(set) var active: [String] = []
    var onFinished: ((String) -> Void)?
    private var timer: Timer?
    private let partial = ["crdownload", "download", "part", "opdownload", "partial"]

    func start() {
        let t = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in self?.scan() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func scan() {
        guard setting("downloads") else { if !active.isEmpty { active = [] }; return }
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        let now = names.filter { partial.contains(($0 as NSString).pathExtension.lowercased()) }
            .map { (($0 as NSString).deletingPathExtension as NSString).lastPathComponent }
            .sorted()
        guard now != active else { return }
        let finished = Set(active).subtracting(now)
        active = now
        if let f = finished.first { onFinished?(f) }
    }
}


// MARK: - Pintasan aplikasi

final class AppShortcuts: ObservableObject {
    @Published private(set) var apps: [URL] = []
    @Published private(set) var running: Set<String> = []
    private let key = "appShortcuts"
    static let maxApps = 8

    init() {
        let paths = UserDefaults.standard.stringArray(forKey: key) ?? []
        apps = paths.map { URL(fileURLWithPath: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
        let nc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.refreshRunning() }
        }
        refreshRunning()
    }

    private func save() { UserDefaults.standard.set(apps.map(\.path), forKey: key) }

    func refreshRunning() {
        running = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.standardizedFileURL.path })
    }

    func isRunning(_ url: URL) -> Bool { running.contains(url.standardizedFileURL.path) }

    func add(_ url: URL) {
        guard url.pathExtension == "app", !apps.contains(url), apps.count < Self.maxApps else { return }
        apps.append(url); save()
    }

    func remove(_ url: URL) { apps.removeAll { $0 == url }; save() }

    func move(_ url: URL, by delta: Int) {
        guard let i = apps.firstIndex(of: url) else { return }
        let j = max(0, min(apps.count - 1, i + delta))
        apps.swapAt(i, j); save()
    }

    func launch(_ url: URL) {
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    func pick() {
        NSApp.activate(ignoringOtherApps: true)
        let p = NSOpenPanel()
        p.allowedContentTypes = [.application]
        p.allowsMultipleSelection = true
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        p.prompt = "Tambahkan"
        p.message = "Pilih aplikasi yang mau ditaruh di notch"
        if p.runModal() == .OK { p.urls.forEach(add) }
    }
}
