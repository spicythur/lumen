import AppKit
import SwiftUI
import IOKit.ps
import ServiceManagement

// MARK: - Notch state

enum Activity: Equatable {
    case none, music, peek, lyrics
    case hud(HUDKind, Float)
    case charging(Int)
    case lowBattery(Int)
    case timer(String)
    case timerDone
    case bluetooth(BTDevice, Bool)
    case download(Int)
    case downloadDone(String)
}

struct HUDState: Equatable { var kind: HUDKind; var value: Float }

final class NotchViewModel: ObservableObject {
    enum Tab: CaseIterable { case home, shelf, tasks, apps, timer, clip, control }

    @Published var expanded = false
    @Published var tab: Tab = .home
    @Published var files: [URL] = []
    @Published var notchSize = CGSize(width: 185, height: 32)
    @Published var dropTargeted = false {
        didSet {
            if dropTargeted {
                tab = .shelf
                expand()
            }
        }
    }

    // Aktivitas kecil di samping notch
    @Published var hud: HUDState?
    @Published var chargeFlash: Int?
    @Published var lowFlash: Int?
    @Published var peeking = false
    @Published var hovering = false   // kursor nempel di notch, sebelum kebuka
    @Published var timerDone = false
    @Published var btFlash: (BTDevice, Bool)? = nil
    @Published var downloadDone: String?
    @Published var showLyricsPanel = false
    private var timers: [String: DispatchWorkItem] = [:]

    // Pengaturan
    @Published var showHUD = UserDefaults.standard.object(forKey: "showHUD") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showHUD, forKey: "showHUD") }
    }
    @Published var peekTracks = UserDefaults.standard.object(forKey: "peekTracks") as? Bool ?? true {
        didSet { UserDefaults.standard.set(peekTracks, forKey: "peekTracks") }
    }
    @Published var showCharging = UserDefaults.standard.object(forKey: "showCharging") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showCharging, forKey: "showCharging") }
    }

    @Published var lyricsUnderNotch = setting("lyricsUnderNotch", default: false) {
        didSet { UserDefaults.standard.set(lyricsUnderNotch, forKey: "lyricsUnderNotch") }
    }
    @Published var btNotify = setting("btNotify") {
        didSet { UserDefaults.standard.set(btNotify, forKey: "btNotify") }
    }
    @Published var watchDownloads = setting("downloads") {
        didSet { UserDefaults.standard.set(watchDownloads, forKey: "downloads") }
    }
    @Published var theme = NotchTheme.current {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: "theme") }
    }
    @Published var accentChoice = AccentChoice.current {
        didSet { UserDefaults.standard.set(accentChoice.rawValue, forKey: "accent") }
    }
    @Published var accentCustomHex = UserDefaults.standard.string(forKey: "accentCustom") ?? "8FC2FF"
    /// Hex warna sampul saat ini; dipakai aksen "Ikuti sampul lagu".
    @Published var coverHex = ""
    func updateCoverAccent(_ img: NSImage?) {
        guard let img, let c = AccentChoice.vibrant(from: img) else { return }
        let hex = AccentChoice.hex(c)
        guard hex != coverHex else { return }
        AccentChoice.coverColor = c
        withAnimation(.easeInOut(duration: 0.4)) { coverHex = hex }
    }
    @Published var miniMode = setting("miniMode", default: false) {
        didSet { UserDefaults.standard.set(miniMode, forKey: "miniMode") }
    }
    /// Mode mini, kecuali lagi nerima file (biar shelf tetep kepake).
    var isMini: Bool { miniMode && !dropTargeted }
    /// Fokus lagu: kalau ada lagu, notch cuma membuka kartu musik ringkas dulu.
    @Published var focusMusic = setting("focusMusic") {
        didSet { UserDefaults.standard.set(focusMusic, forKey: "focusMusic") }
    }
    /// Pengguna minta dasbor lengkap dari kartu musik (reset tiap notch menutup).
    @Published var showFull = false
    /// Sedang mengetik di notch (tambah tugas): jangan menutup saat kursor keluar.
    @Published var typing = false
    var isFocus: Bool { focusMusic && media.hasTrack && !showFull && !dropTargeted && !miniMode }
    /// Tampilan ringkas: mode mini atau fokus lagu.
    var isCompact: Bool { isMini || isFocus }
    @Published var clipHistory = setting("clipboard") {
        didSet { UserDefaults.standard.set(clipHistory, forKey: "clipboard") }
    }

    let media: MediaController
    let camera: CameraController
    let x: ExtrasHub
    init(media: MediaController, camera: CameraController, extras: ExtrasHub) {
        self.media = media
        self.camera = camera
        self.x = extras
    }

    static let flare: CGFloat = 6          // lengkungan atas waktu kecil
    static let flareOpen: CGFloat = 14     // lengkungan atas waktu melebar

    var wing: CGFloat { notchSize.height + 6 }
    var hudWing: CGFloat { 72 }
    static let peekExtra: CGFloat = 30

    /// Urutan prioritas: notif sesaat dulu, baru status yang lagi jalan.
    var activity: Activity {
        if let h = hud { return .hud(h.kind, h.value) }
        if let c = chargeFlash { return .charging(c) }
        if let l = lowFlash { return .lowBattery(l) }
        if timerDone { return .timerDone }
        if let b = btFlash { return .bluetooth(b.0, b.1) }
        if let d = downloadDone { return .downloadDone(d) }
        if peeking && media.hasTrack { return .peek }
        if lyricsUnderNotch && media.isPlaying && x.lyrics.state == .synced { return .lyrics }
        if !x.downloads.active.isEmpty { return .download(x.downloads.active.count) }
        if x.timer.running { return .timer(x.timer.display) }
        if media.hasTrack && media.isPlaying { return .music }
        return .none
    }

    static let fullWidth: CGFloat = 680
    static let fullBody: CGFloat = 150
    var expandedSize: CGSize {
        isCompact ? CGSize(width: 380, height: notchSize.height + 122)
               : CGSize(width: Self.fullWidth, height: notchSize.height + Self.fullBody)
    }

    var collapsedSize: CGSize {
        let n = notchSize
        let f = Self.flare * 2
        switch activity {
        case .none:
            // Pas di-hover, notch "napas" dikit biar kerasa ada yang bakal kebuka.
            let bump: CGFloat = hovering ? 1 : 0
            return CGSize(width: n.width + f + 14 * bump, height: n.height + 3 * bump)
        case .hud, .timer, .bluetooth, .timerDone, .downloadDone:
            return CGSize(width: n.width + hudWing * 2 + f, height: n.height)
        case .peek: return CGSize(width: max(n.width + wing * 2, 380) + f, height: n.height + Self.peekExtra)
        case .lyrics: return CGSize(width: max(n.width + wing * 2, 440) + f, height: n.height + Self.peekExtra)
        default: return CGSize(width: n.width + wing * 2 + f, height: n.height)
        }
    }

    var currentSize: CGSize { expanded ? expandedSize : collapsedSize }

    func expand() {
        guard !expanded else { return }
        peeking = false
        withAnimation(Motion.open) { expanded = true; hovering = false }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    func collapse() {
        guard expanded else { return }
        camera.stop()
        typing = false
        withAnimation(Motion.close) { expanded = false; showFull = false }
    }

    private func flash(_ key: String, for seconds: Double, set: () -> Void, clear: @escaping () -> Void) {
        timers[key]?.cancel()
        withAnimation(Motion.activityIn) { set() }
        let work = DispatchWorkItem {
            withAnimation(Motion.activityOut) { clear() }
        }
        timers[key] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    func showHUD(_ kind: HUDKind, _ value: Float) {
        guard showHUD, !expanded else { return }
        let state = HUDState(kind: kind, value: value)
        if hud != nil {
            hud = state // update tanpa animasi pegas biar bar-nya responsif
            flash("hud", for: 1.6, set: {}, clear: { self.hud = nil })
        } else {
            flash("hud", for: 1.6, set: { self.hud = state }, clear: { self.hud = nil })
        }
    }

    func flashCharging(_ level: Int) {
        guard showCharging else { return }
        flash("charge", for: 3, set: { self.chargeFlash = level }, clear: { self.chargeFlash = nil })
    }

    func flashLowBattery(_ level: Int) {
        flash("low", for: 4, set: { self.lowFlash = level }, clear: { self.lowFlash = nil })
    }

    func peekTrack() {
        guard peekTracks, !expanded else { return }
        flash("peek", for: 3.2, set: { self.peeking = true }, clear: { self.peeking = false })
    }

    func flashTimerDone() {
        flash("timerDone", for: 5, set: { self.timerDone = true }, clear: { self.timerDone = false })
    }

    func flashBluetooth(_ d: BTDevice, _ connected: Bool) {
        guard btNotify, !expanded else { return }
        flash("bt", for: 3.5, set: { self.btFlash = (d, connected) }, clear: { self.btFlash = nil })
    }

    func flashDownloadDone(_ name: String) {
        guard !expanded else { return }
        flash("dl", for: 3, set: { self.downloadDone = name }, clear: { self.downloadDone = nil })
    }

    func select(_ t: Tab) {
        withAnimation(Motion.swap) { tab = t }
        if t == .control { x.controls.sync(); x.bluetooth.refresh() }
    }

    func setHovering(_ on: Bool) {
        guard hovering != on, !expanded || !on else { return }
        withAnimation(on ? Motion.hover : Motion.activityOut) { hovering = on }
    }

    func add(_ url: URL) {
        guard !files.contains(url) else { return }
        withAnimation(.easeOut(duration: 0.2)) { files.append(url) }
    }

    func remove(_ url: URL) {
        withAnimation(.easeOut(duration: 0.2)) { files.removeAll { $0 == url } }
    }

    // Buka otomatis saat login
    var launchAtLogin: Bool { SMAppService.mainApp.status == .enabled }
    func toggleLaunchAtLogin() {
        if launchAtLogin { try? SMAppService.mainApp.unregister() }
        else { try? SMAppService.mainApp.register() }
        objectWillChange.send()
    }
}

// MARK: - Now playing (Spotify, Music, & YouTube/browser lewat AppleScript)

final class MediaController: ObservableObject {
    enum Source: Equatable {
        case spotify, music
        case browser(String) // bundle id Chrome/Brave/Edge
        var bundleID: String {
            switch self {
            case .spotify: return "com.spotify.client"
            case .music: return "com.apple.Music"
            case .browser(let id): return id
            }
        }
        var isBrowser: Bool { if case .browser = self { return true }; return false }
    }

    @Published var source: Source?
    @Published var title = ""
    @Published var artist = ""
    @Published var isPlaying = false
    @Published var duration: Double = 0
    @Published var artwork: NSImage?
    @Published private(set) var position: Double = 0
    /// Chrome belum ngizinin "JavaScript dari Apple Events" → kasih petunjuk di UI.
    @Published var browserJSOff = false
    private var positionDate = Date()

    private var lastTrackKey = ""
    private var timer: Timer?
    var onTrackChange: (() -> Void)?
    var onNewTrack: ((String, String, Double) -> Void)?
    @Published var automationDenied = false
    private var scripts: [String: NSAppleScript] = [:]
    private var lastError = ""
    private var lastLogged = ""

    var hasTrack: Bool { source != nil && !title.isEmpty }

    init() {
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.poll() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        DispatchQueue.main.async { self.poll() }
    }

    func currentPosition(at date: Date) -> Double {
        guard isPlaying else { return position }
        return min(duration, position + date.timeIntervalSince(positionDate))
    }

    private static let spotifyScript = """
    tell application id "com.spotify.client"
        set pState to player state as string
        if pState is "stopped" then return "stopped"
        set t to current track
        return pState & "||" & (name of t) & "||" & (artist of t) & "||" & ((duration of t) / 1000) & "||" & player position & "||" & (artwork url of t)
    end tell
    """

    private static let musicScript = """
    tell application id "com.apple.Music"
        set pState to player state as string
        if pState is "stopped" then return "stopped"
        set t to current track
        return pState & "||" & (name of t) & "||" & (artist of t) & "||" & (duration of t) & "||" & player position & "||"
    end tell
    """

    private static let musicArtScript = """
    tell application id "com.apple.Music" to tell artwork 1 of current track to return raw data
    """

    // MARK: Browser (YouTube, YouTube Music, SoundCloud)

    static let browsers = ["com.google.Chrome", "com.brave.Browser", "com.microsoft.edgemac"]

    private static let findMedia = "[...document.querySelectorAll('video,audio')].find(e=>e.duration>0)"

    /// Baca status media di tab: pakai Media Session (judul/artis/cover yang sama kayak di Control Center).
    private static let probeJS = """
    (()=>{const v=\(findMedia);if(!v)return '';const m=navigator.mediaSession&&navigator.mediaSession.metadata;\
    const a=m&&m.artwork&&m.artwork.length?m.artwork[m.artwork.length-1].src:'';\
    return [v.paused?'paused':'playing',(m&&m.title)||document.title.replace(/ - YouTube$/,''),(m&&m.artist)||'',\
    isFinite(v.duration)?v.duration:0,v.currentTime,a].join('||')})()
    """

    private static func escape(_ js: String) -> String {
        js.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    private static let mediaURLTest = #"(u contains "youtube.com/watch" or u contains "music.youtube.com" or u contains "soundcloud.com")"#

    /// Cari tab media: yang lagi main diutamain, kalau gak ada ambil yang dijeda.
    private static func browserProbe(_ id: String) -> String {
        """
        tell application id "\(id)"
            set fallback to ""
            repeat with w in windows
                repeat with t in tabs of w
                    set u to URL of t
                    if \(mediaURLTest) then
                        set r to execute t javascript "\(escape(probeJS))"
                        if r is missing value then set r to ""
                        if r starts with "playing" then return r
                        if fallback is "" then set fallback to r
                    end if
                end repeat
            end repeat
            return fallback
        end tell
        """
    }

    /// Jalanin aksi di tab yang sama dengan yang ditampilin.
    private static func browserAction(_ id: String, _ action: String) -> String {
        """
        tell application id "\(id)"
            set tgt to missing value
            repeat with w in windows
                repeat with t in tabs of w
                    set u to URL of t
                    if \(mediaURLTest) then
                        set r to execute t javascript "\(escape(probeJS))"
                        if r is missing value then set r to ""
                        if r starts with "playing" then
                            set tgt to t
                            exit repeat
                        end if
                        if r is not "" and tgt is missing value then set tgt to t
                    end if
                end repeat
            end repeat
            if tgt is not missing value then execute tgt javascript "\(escape(action))"
        end tell
        """
    }

    private func isRunning(_ id: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
    }

    @discardableResult
    private func run(_ source: String) -> NSAppleEventDescriptor? {
        let script: NSAppleScript
        if let cached = scripts[source] { script = cached }
        else {
            guard let s = NSAppleScript(source: source) else { return nil }
            scripts[source] = s
            script = s
        }
        var err: NSDictionary?
        let result = script.executeAndReturnError(&err)
        if let err {
            let code = err[NSAppleScript.errorNumber] as? Int ?? 0
            let text = (err[NSAppleScript.errorMessage] as? String) ?? ""
            lastError = text
            let msg = "AppleScript error \(code): \(text)"
            if msg != lastLogged { // jangan nyampah log tiap detik
                lastLogged = msg
                let line = "\(Date()) \(msg)\n"
                let logURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Lumen.log")
                if let h = try? FileHandle(forWritingTo: logURL) { h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close() }
                else { try? line.write(to: logURL, atomically: true, encoding: .utf8) }
            }
            if code == -1743 { automationDenied = true } // user/macOS nolak izin Automation
            return nil
        }
        lastError = ""
        if automationDenied { automationDenied = false }
        return result
    }

    private func num(_ s: String) -> Double {
        Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    private func split(_ r: String?) -> [String]? {
        guard let r else { return nil }
        let p = r.components(separatedBy: "||")
        return p.count >= 6 ? p : nil
    }

    func poll() {
        var found: [(Source, [String])] = []
        // Cuma ngobrol sama app yang udah jalan, biar gak kebuka sendiri.
        if isRunning(Source.spotify.bundleID), let p = split(run(Self.spotifyScript)?.stringValue) { found.append((.spotify, p)) }
        if isRunning(Source.music.bundleID), let p = split(run(Self.musicScript)?.stringValue) { found.append((.music, p)) }

        // Browser dicek cuma kalau Spotify/Music gak lagi main (hemat).
        if !found.contains(where: { $0.1[0] == "playing" }) {
            var jsOff = false
            for id in Self.browsers where isRunning(id) {
                if let p = split(run(Self.browserProbe(id))?.stringValue) {
                    found.append((.browser(id), p))
                    if p[0] == "playing" { break }
                } else if lastError.localizedCaseInsensitiveContains("JavaScript") {
                    jsOff = true
                }
            }
            if browserJSOff != jsOff { browserJSOff = jsOff }
        }

        guard let (src, p) = found.first(where: { $0.1[0] == "playing" }) ?? found.first else {
            if source != nil {
                source = nil; title = ""; artist = ""; isPlaying = false; artwork = nil; lastTrackKey = ""
            }
            return
        }

        let playing = p[0] == "playing"
        if source != src { source = src }
        if title != p[1] { title = p[1] }
        if artist != p[2] { artist = p[2] }
        if isPlaying != playing { isPlaying = playing }
        duration = num(p[3])
        position = num(p[4])
        positionDate = Date()

        let key = "\(src)|\(p[1])|\(p[2])"
        if key != lastTrackKey {
            onNewTrack?(p[1], p[2], num(p[3]))
            if !lastTrackKey.isEmpty && playing { onTrackChange?() }
            lastTrackKey = key
            artwork = nil
            loadArtwork(src: src, url: p[5], key: key)
        }
    }

    private func loadArtwork(src: Source, url: String, key: String) {
        if src == .music {
            if let data = run(Self.musicArtScript)?.data, let img = NSImage(data: data) { artwork = img }
            return
        }
        guard let u = URL(string: url), u.scheme?.hasPrefix("http") == true else { return }
        URLSession.shared.dataTask(with: u) { [weak self] data, _, _ in
            guard let data, let img = NSImage(data: data) else { return }
            DispatchQueue.main.async {
                guard let self, self.lastTrackKey == key else { return }
                self.artwork = img
            }
        }.resume()
    }

    private func send(_ command: String, js: String) {
        guard let s = source else { return }
        if case .browser(let id) = s {
            run(Self.browserAction(id, js))
        } else {
            run("tell application id \"\(s.bundleID)\" to \(command)")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.poll() }
    }

    private static func onMedia(_ body: String) -> String {
        "(()=>{const v=\(findMedia);\(body)})()"
    }

    func playPause() {
        position = currentPosition(at: Date()); positionDate = Date()
        isPlaying.toggle()
        send("playpause", js: Self.onMedia("if(v){v.paused?v.play():v.pause()}"))
    }
    func next() {
        send("next track", js: Self.onMedia(
            "const b=document.querySelector('.ytp-next-button,.next-button,.skipControl__next');if(b)b.click();"))
    }
    func previous() {
        send("previous track", js: Self.onMedia(
            "const b=document.querySelector('.ytp-prev-button,.previous-button,.skipControl__previous');" +
            "if(v&&v.currentTime>3){v.currentTime=0}else if(b){b.click()}else if(v){v.currentTime=0}"))
    }
    func seek(to seconds: Double) {
        let t = max(0, min(duration, seconds))
        position = t; positionDate = Date()
        send(String(format: "set player position to %.2f", t),
             js: Self.onMedia(String(format: "if(v)v.currentTime=%.2f", t)))
    }
}

// MARK: - Baterai

final class BatteryMonitor: ObservableObject {
    @Published var level: Int?
    @Published var charging = false
    private var timer: Timer?
    var onPlug: ((Int) -> Void)?
    var onLow: ((Int) -> Void)?
    private var warnedLow = false

    init() {
        read()
        let t = Timer(timeInterval: 3, repeats: true) { [weak self] _ in self?.read() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func read() {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  let cur = d[kIOPSCurrentCapacityKey] as? Int else { continue }
            let max = d[kIOPSMaxCapacityKey] as? Int ?? 100
            let newLevel = max > 0 ? cur * 100 / max : cur
            let onAC = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let nowCharging = (d[kIOPSIsChargingKey] as? Bool ?? false) || onAC
            let wasCharging = charging
            let first = level == nil
            if level != newLevel { level = newLevel }
            if charging != nowCharging { charging = nowCharging }
            if !first && nowCharging && !wasCharging { onPlug?(newLevel) }
            if nowCharging || newLevel > 20 { warnedLow = false }
            else if !warnedLow && !first { warnedLow = true; onLow?(newLevel) }
            return
        }
    }
}
