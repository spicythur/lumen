import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Lirik

/// Isi karaoke: bagian yang udah dinyanyiin putih penuh, sisanya redup.
func karaoke(_ frac: Double, dim: Double = 0.32) -> LinearGradient {
    let f = max(0, min(1, frac))
    return LinearGradient(stops: [
        .init(color: .white, location: f),
        .init(color: .white.opacity(dim), location: min(1, f + 0.06)),
    ], startPoint: .leading, endPoint: .trailing)
}

/// Karaoke per kata: aman walau liriknya turun ke baris kedua.
/// Kata yang udah lewat putih, kata yang lagi dinyanyiin agak terang, sisanya redup.
func karaokeText(_ line: String, frac: Double, dim: Double = 0.32) -> Text {
    let words = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
    let total = max(1, words.reduce(0) { $0 + $1.count })
    let target = max(0, min(1, frac)) * Double(total)
    var acc = 0
    var out = Text("")
    for (i, w) in words.enumerated() {
        let start = acc
        acc += w.count
        let color: Color = Double(acc) <= target ? .white
            : (Double(start) < target ? .white.opacity(0.72) : .white.opacity(dim))
        out = out + Text(i == 0 ? w : " " + w).foregroundStyle(color)
    }
    return out
}

/// Satu baris lirik yang lagi jalan, dengan efek karaoke.
struct LyricLineView: View {
    @ObservedObject var media: MediaController
    @ObservedObject var lyrics: LyricsModel
    var size: CGFloat = 12
    var centered = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !media.isPlaying)) { ctx in
            let pos = media.currentPosition(at: ctx.date)
            let i = lyrics.index(at: pos)
            let frac = Motion.reduce ? 1 : lyrics.progress(i, at: pos)
            ZStack(alignment: centered ? .center : .leading) {
                karaokeText(i == nil ? "♪" : lyrics.text(i), frac: frac)
                    .font(.lumen(size: size, weight: .semibold))
                    .lineLimit(1)
                    .id(i ?? -1)
                    .transition(.blurFade)
            }
            .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
            .animation(Motion.swap, value: i)
        }
    }
}

/// Panel lirik ala Apple Music: daftar yang ngegulir, baris aktif tebel & terang.
struct LyricsPanel: View {
    @ObservedObject var media: MediaController
    @ObservedObject var lyrics: LyricsModel

    var body: some View {
        switch lyrics.state {
        case .synced:
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !media.isPlaying)) { ctx in
                let pos = media.currentPosition(at: ctx.date)
                let cur = lyrics.index(at: pos) ?? -1
                let frac = Motion.reduce ? 1 : lyrics.progress(cur, at: pos)
                let window = Array(max(-1, cur - 1)...min(lyrics.lines.count - 1, cur + 4))

                VStack(alignment: .leading, spacing: 9) {
                    ForEach(window, id: \.self) { j in
                        let d = abs(j - cur)
                        Group {
                            if j == cur {
                                karaokeText(lyrics.text(j), frac: frac, dim: 0.4)
                            } else {
                                Text(j < 0 ? "♪" : lyrics.text(j))
                                    .foregroundStyle(.white.opacity(j < cur ? 0.2 : 0.38))
                            }
                        }
                            .font(.lumen(size: 15, weight: .bold))
                            .blur(radius: j == cur || Motion.reduce ? 0 : CGFloat(min(d, 3)) * 0.7)
                            .scaleEffect(j == cur ? 1 : 0.96, anchor: .leading)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .transition(.opacity)
                    }
                }
                .padding(.top, 14)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                // Tinggi dikunci: lirik panjang dipotong di dalam panel, bukan ngedorong layout.
                .frame(height: 126, alignment: .topLeading)
                .animation(Motion.reduce ? .easeOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.9), value: cur)
                .mask(LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.14),
                    .init(color: .black, location: 0.72),
                    .init(color: .clear, location: 1),
                ], startPoint: .top, endPoint: .bottom))
                .clipped()
            }
        case .plain:
            ScrollView(showsIndicators: false) {
                Text(lyrics.plain)
                    .font(.lumen(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineSpacing(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .loading:
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        default:
            VStack(spacing: 6) {
                Icon( "quote.bubble").font(.lumen(size: 18)).foregroundStyle(.white.opacity(0.35))
                Text("Lirik lagu ini belum ada").font(.lumen(size: 11)).foregroundStyle(.white.opacity(0.45))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - Cuaca

struct WeatherBadge: View {
    @ObservedObject var weather: WeatherModel

    var body: some View {
        if weather.authorized, let t = weather.temp {
            VStack(alignment: .trailing, spacing: 1) {
                HStack(spacing: 4) {
                    Icon( weather.symbol)
                        .symbolRenderingMode(.multicolor)
                        .font(.lumen(size: 14))
                    Text("\(t)°")
                        .font(.lumen(size: 15, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)
                }
                Text(weather.label)
                    .font(.lumen(size: 9))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
            }
            .help([weather.city, weather.high.map { "↑\($0)°" }, weather.low.map { "↓\($0)°" }]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "  "))
        } else if weather.auth == .notDetermined {
            Button { weather.requestAccess() } label: {
                Icon( "cloud.sun")
                    .font(.lumen(size: 13))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(.white.opacity(0.08)))
            }
            .buttonStyle(PressStyle())
            .help("Nyalain cuaca (butuh izin lokasi)")
        }
    }
}

// MARK: - Timer & stopwatch

struct TimerTab: View {
    @ObservedObject var timer: TimerModel
    private let presets = [1, 5, 10, 15, 25, 45]

    var body: some View {
        HStack(spacing: 22) {
            // Cincin progres
            ZStack {
                Circle().stroke(.white.opacity(0.08), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: timer.mode == .timer ? max(0.001, 1 - timer.progress) : 1)
                    .stroke(timer.running ? (timer.mode == .timer ? accent : .white.opacity(0.6))
                                          : (timer.isActive ? accent.opacity(0.45) : .white.opacity(0.22)),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.25), value: timer.progress)
                Text(timer.display)
                    .font(.lumen(size: 22, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(countsDown: timer.mode == .timer))
                    .animation(Motion.fast, value: timer.display)
            }
            .frame(width: 104, height: 104)
            .animation(Motion.swap, value: timer.running)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 4) {
                    Chip(title: "Timer", active: timer.mode == .timer) { timer.setMode(.timer) }
                    Chip(title: "Stopwatch", active: timer.mode == .stopwatch) { timer.setMode(.stopwatch) }
                }

                if timer.mode == .timer {
                    HStack(spacing: 4) {
                        ForEach(presets, id: \.self) { m in
                            Chip(title: "\(m)m", active: timer.minutes == m && !timer.isActive, subtle: true) { timer.preset(m) }
                        }
                        Rectangle().fill(.white.opacity(0.1)).frame(width: 1, height: 16).padding(.horizontal, 4)
                        RoundIcon(icon: "minus") { timer.adjust(-1) }
                        RoundIcon(icon: "plus") { timer.adjust(1) }
                    }
                    .disabled(timer.running)
                    .opacity(timer.running ? 0.4 : 1)
                } else {
                    Text("Ketuk mulai buat ngitung waktu.")
                        .font(.lumen(size: 11))
                        .foregroundStyle(.white.opacity(0.4))
                        .frame(height: 24)
                }

                HStack(spacing: 8) {
                    Button(action: timer.startPause) {
                        Label(timer.running ? "Jeda" : (timer.isActive ? "Lanjut" : "Mulai"),
                              systemImage: timer.running ? "pause.fill" : "play.fill")
                            .font(.lumen(size: 12, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 16).frame(height: 30)
                            .background(Capsule().fill(accent))
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .buttonStyle(PressStyle())

                    if timer.isActive {
                        Button(action: timer.reset) {
                            Text("Reset")
                                .font(.lumen(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.8))
                                .padding(.horizontal, 14).frame(height: 30)
                                .background(Capsule().fill(.white.opacity(0.1)))
                        }
                        .buttonStyle(PressStyle())
                        .transition(.blurFade)
                    }
                }
                .animation(Motion.swap, value: timer.isActive)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 6)
    }
}

struct Chip: View {
    let title: String
    let active: Bool
    var subtle = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.lumen(size: 11, weight: active ? .semibold : .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(active ? 0.95 : 0.55))
                .padding(.horizontal, subtle ? 8 : 12).frame(height: 24)
                .background(Capsule().fill(.white.opacity(active ? 0.16 : (hover ? 0.08 : 0.04))))
                .animation(Motion.fast, value: hover)
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
    }
}

struct RoundIcon: View {
    let icon: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Icon( icon)
                .font(.lumen(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.75))
                .frame(width: 24, height: 24)
                .background(Circle().fill(.white.opacity(0.08)))
        }
        .buttonStyle(PressStyle())
    }
}

// MARK: - Clipboard

struct ClipboardTab: View {
    @ObservedObject var clip: ClipboardModel
    let enabled: Bool

    private static let rel: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter(); f.locale = Locale(identifier: "id_ID"); f.unitsStyle = .short; return f
    }()

    var body: some View {
        if !enabled {
            empty("Riwayat clipboard lagi dimatiin", "Nyalain lagi lewat menu ••• di kanan atas.")
        } else if clip.items.isEmpty {
            empty("Belum ada yang di-copy", "Teks yang kamu salin akan muncul di sini. Kata sandi tidak ikut disimpan.")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("\(clip.items.count) item · ilang pas app ditutup")
                        .font(.lumen(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.4))
                    Spacer()
                    Button("Hapus semua") { withAnimation(Motion.swap) { clip.clear() } }
                        .buttonStyle(PressStyle())
                        .font(.lumen(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 2) {
                        ForEach(clip.items) { item in
                            ClipRow(item: item, copied: clip.justCopied == item.id,
                                    time: Self.rel.localizedString(for: item.date, relativeTo: Date()),
                                    onCopy: { withAnimation(Motion.swap) { clip.copy(item) } },
                                    onRemove: { withAnimation(Motion.swap) { clip.remove(item) } })
                        }
                    }
                }
            }
        }
    }

    private func empty(_ title: String, _ sub: String) -> some View {
        VStack(spacing: 6) {
            Icon( "doc.on.clipboard").font(.lumen(size: 20)).foregroundStyle(.white.opacity(0.4))
            Text(title).font(.lumen(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
            Text(sub).font(.lumen(size: 11)).foregroundStyle(.white.opacity(0.4))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ClipRow: View {
    let item: ClipItem
    let copied: Bool
    let time: String
    let onCopy: () -> Void
    let onRemove: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(spacing: 8) {
            Text(item.text.replacingOccurrences(of: "\n", with: " "))
                .font(.lumen(size: 12))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
            Spacer(minLength: 8)
            if copied {
                Label("Tersalin", systemImage: "checkmark")
                    .font(.lumen(size: 10, weight: .semibold))
                    .foregroundStyle(Color.green)
                    .transition(.blurFade)
            } else if hover {
                Button(action: onRemove) {
                    Icon( "xmark").font(.lumen(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                }
                .buttonStyle(PressStyle())
            } else {
                Text(time).font(.lumen(size: 10)).foregroundStyle(.white.opacity(0.3))
            }
        }
        .padding(.horizontal, 10).frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(hover ? 0.08 : 0.03)))
        .contentShape(Rectangle())
        .onTapGesture(perform: onCopy)
        .onHover { hover = $0 }
        .animation(Motion.fast, value: hover)
        .help("Klik buat copy lagi")
    }
}

// MARK: - Kontrol (ala Control Center: tiga kartu sejajar)

struct ControlCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title)
            content
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.055)))
    }
}

struct ControlTab: View {
    @ObservedObject var c: SystemControls
    @ObservedObject var bt: BluetoothMonitor

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ControlCard(title: "Suara & layar") {
                VStack(spacing: 12) {
                    SliderRow(icon: c.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                              value: c.volume) { c.setVolume($0) }
                    if c.hasBrightness {
                        SliderRow(icon: "sun.max.fill", value: c.brightness) { c.setBrightness($0) }
                    }
                    if c.hasKeyboard {
                        SliderRow(icon: "keyboard", value: c.keyboard) { c.setKeyboard($0) }
                    }
                }
            }
            .frame(width: 222)

            ControlCard(title: "Pintasan") {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    QuickTile(icon: "cup.and.saucer.fill", title: "Tetap nyala", on: c.keepAwake, action: c.toggleKeepAwake)
                    QuickTile(icon: "moon.fill", title: "Mode gelap", on: c.darkMode, action: c.toggleDarkMode)
                    QuickTile(icon: "camera.viewfinder", title: "Screenshot", action: c.screenshot)
                    QuickTile(icon: "lock.fill", title: "Kunci layar", action: c.lockScreen)
                }
            }
            .frame(width: 220)

            ControlCard(title: "Bluetooth") {
                if bt.devices.isEmpty {
                    Text("Belum ada perangkat yang tersambung")
                        .font(.lumen(size: 11))
                        .foregroundStyle(.white.opacity(0.4))
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(bt.devices.prefix(3)) { d in DeviceRow(d: d) }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// Baris slider tipis: ikon – bar – angka. Lebih kalem dari slider tebel.
struct SliderRow: View {
    let icon: String
    let value: Float
    let onChange: (Float) -> Void
    @State private var active = false

    var body: some View {
        HStack(spacing: 10) {
            Icon( icon)
                .font(.lumen(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: 16)
                .contentTransition(.symbolEffect(.replace))
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.12))
                    Capsule().fill(.white.opacity(0.9))
                        .frame(width: g.size.width * CGFloat(max(0, min(1, value))))
                }
                .frame(height: active ? 8 : 6)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        active = true
                        onChange(Float(max(0, min(1, v.location.x / g.size.width))))
                    }
                    .onEnded { _ in active = false })
                .onHover { if !$0 { active = false } }
            }
            .frame(height: 18)
            .animation(Motion.fast, value: active)
            Text("\(Int((value * 100).rounded()))")
                .font(.lumen(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.45))
                .frame(width: 22, alignment: .trailing)
        }
    }
}

/// Tombol pintasan: ikon bulat + nama di sebelahnya (kayak tile Control Center).
struct QuickTile: View {
    let icon: String
    let title: String
    var on = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Icon( icon)
                    .font(.lumen(size: 11, weight: .semibold))
                    .foregroundStyle(on ? Color.black : .white.opacity(0.85))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(on ? accent : .white.opacity(0.1)))
                Text(title)
                    .font(.lumen(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .padding(5)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(hover ? 0.07 : 0)))
            .contentShape(RoundedRectangle(cornerRadius: 10))
            .animation(Motion.fast, value: hover)
            .animation(Motion.fast, value: on)
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
    }
}

struct DeviceRow: View {
    let d: BTDevice
    private var battSymbol: String {
        guard let b = d.summary else { return "" }
        switch b {
        case 88...: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }
    var body: some View {
        HStack(spacing: 8) {
            Icon( d.icon)
                .font(.lumen(size: 12))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 18)
            Text(d.name)
                .font(.lumen(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
            Spacer(minLength: 4)
            if let b = d.summary {
                HStack(spacing: 3) {
                    Text("\(b)%").font(.lumen(size: 10, weight: .medium).monospacedDigit())
                    Icon( battSymbol).font(.lumen(size: 11))
                }
                .foregroundStyle(b <= 20 ? Color.red : .white.opacity(0.5))
            }
        }
        .help([d.left.map { "Kiri \($0)%" }, d.right.map { "Kanan \($0)%" }, d.caseLevel.map { "Case \($0)%" }]
            .compactMap { $0 }.joined(separator: " · "))
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.lumen(size: 10, weight: .semibold))
            .foregroundStyle(.white.opacity(0.4))
    }
}

struct QuickButton: View {
    let icon: String
    let title: String
    var on = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Icon( icon)
                    .font(.lumen(size: 13, weight: .medium))
                    .foregroundStyle(on ? .black : .white.opacity(0.85))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(on ? accent : .white.opacity(hover ? 0.16 : 0.1)))
                Text(title)
                    .font(.lumen(size: 9, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
            .frame(width: 58)
            .animation(Motion.fast, value: on)
            .animation(Motion.fast, value: hover)
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
    }
}

// MARK: - Kompres ZIP

enum Zipper {
    static func zip(_ urls: [URL], done: @escaping (URL?) -> Void) {
        guard !urls.isEmpty else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let fm = FileManager.default
            let downloads = fm.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
            var source: URL
            var dest: URL
            var temp: URL?
            if urls.count == 1 {
                source = urls[0]
                let dir = fm.isWritableFile(atPath: source.deletingLastPathComponent().path)
                    ? source.deletingLastPathComponent() : downloads
                dest = dir.appendingPathComponent(source.deletingPathExtension().lastPathComponent + ".zip")
            } else {
                // Gabungin ke folder sementara (APFS clone, instan & gak makan tempat).
                let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"
                let name = "Lumen-\(f.string(from: Date()))"
                let t = fm.temporaryDirectory.appendingPathComponent(name)
                try? fm.createDirectory(at: t, withIntermediateDirectories: true)
                for u in urls { try? fm.copyItem(at: u, to: t.appendingPathComponent(u.lastPathComponent)) }
                source = t; temp = t
                dest = downloads.appendingPathComponent(name + ".zip")
            }
            var n = 2
            let base = dest.deletingPathExtension().lastPathComponent
            while fm.fileExists(atPath: dest.path) {
                dest = dest.deletingLastPathComponent().appendingPathComponent("\(base) \(n).zip"); n += 1
            }
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            p.arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", source.path, dest.path]
            try? p.run()
            p.waitUntilExit()
            if let temp { try? fm.removeItem(at: temp) }
            let ok = p.terminationStatus == 0
            DispatchQueue.main.async {
                if ok { NSSound(named: "Pop")?.play() }
                done(ok ? dest : nil)
            }
        }
    }
}

// MARK: - Mode mini (ringkas, cuma lagu)

/// Kartu musik ringkas (fokus lagu & mode mini): sampul kecil, judul, progres satu baris,
/// kontrol di tengah, dan tombol output suara.
struct FocusCard: View {
    @ObservedObject var vm: NotchViewModel
    @ObservedObject var media: MediaController
    @ObservedObject var lyrics: LyricsModel

    var body: some View {
        if media.hasTrack {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    art.frame(width: 46, height: 46)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(media.title).font(.lumen(size: 13, weight: .semibold))
                            .foregroundStyle(NotchTheme.current == .retro ? NotchTheme.cream : .white).lineLimit(1)
                        if lyrics.state == .synced {
                            LyricLineView(media: media, lyrics: lyrics, size: 11)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .frame(height: 15)
                                .clipped()
                        } else {
                            Text(media.artist).font(.lumen(size: 11)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 46)
                    EqualizerView(active: media.isPlaying)
                }
                ProgressRow(media: media, inline: true).padding(.top, 9)
                ZStack {
                    HStack(spacing: 8) {
                        ControlButton(icon: "backward.fill", size: 13) { media.previous() }
                        ControlButton(icon: media.isPlaying ? "pause.fill" : "play.fill", size: 19) { media.playPause() }
                        ControlButton(icon: "forward.fill", size: 13) { media.next() }
                    }
                    HStack {
                        Spacer(minLength: 0)
                        OutputButton()
                    }
                }
                .padding(.top, 2)
            }
        } else {
            HStack(spacing: 10) {
                Icon("music.note").font(.lumen(size: 16)).foregroundStyle(.white.opacity(0.35))
                Text("Lagi sepi nih. Putar lagu di Spotify atau Music.")
                    .font(.lumen(size: 12)).foregroundStyle(.white.opacity(0.5))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder private var art: some View {
        switch NotchTheme.current {
        case .retro: VinylView(media: media, label: true)
                .contentShape(Circle()).onTapGesture { media.playPause() }
        default: ArtworkView(image: media.artwork, radius: 9)
        }
    }
}

/// Tombol output suara: ikonnya ikut perangkat aktif, klik untuk pindah.
struct OutputButton: View {
    @State private var icon = AudioOutput.current?.icon ?? "speaker.wave.2"
    @State private var name = AudioOutput.current?.name ?? ""

    var body: some View {
        ControlButton(icon: icon, size: 12) {
            AudioOutput.showMenu { refresh() }
        }
        .opacity(0.75)
        .help(name.isEmpty ? "Output suara" : "Output: \(name)")
        .onAppear(perform: refresh)
    }

    private func refresh() {
        icon = AudioOutput.current?.icon ?? "speaker.wave.2"
        name = AudioOutput.current?.name ?? ""
    }
}

// MARK: - Konversi gambar (pakai `sips` bawaan macOS)

enum Converter {
    struct Format { let label: String; let ext: String; let sips: String }
    static let formats = [
        Format(label: "JPEG", ext: "jpg", sips: "jpeg"),
        Format(label: "PNG", ext: "png", sips: "png"),
        Format(label: "HEIC", ext: "heic", sips: "heic"),
        Format(label: "PDF", ext: "pdf", sips: "pdf"),
    ]

    static func isImage(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.contentTypeKey]).contentType)?.conforms(to: .image) ?? false
    }

    static func convert(_ url: URL, to f: Format, done: @escaping (URL?) -> Void) {
        let out = freeURL(url.deletingPathExtension().appendingPathExtension(f.ext))
        run(["-s", "format", f.sips, url.path, "--out", out.path], out: out, done: done)
    }

    static func shrink(_ url: URL, done: @escaping (URL?) -> Void) {
        let base = url.deletingPathExtension().lastPathComponent + " kecil"
        let out = freeURL(url.deletingLastPathComponent().appendingPathComponent(base).appendingPathExtension(url.pathExtension))
        run(["-Z", "1600", url.path, "--out", out.path], out: out, done: done)
    }

    /// Kalo foldernya gak bisa ditulis, taro di Downloads; jangan pernah nimpa file yang udah ada.
    private static func freeURL(_ wanted: URL) -> URL {
        let fm = FileManager.default
        var dir = wanted.deletingLastPathComponent()
        if !fm.isWritableFile(atPath: dir.path) { dir = fm.homeDirectoryForCurrentUser.appendingPathComponent("Downloads") }
        let base = wanted.deletingPathExtension().lastPathComponent, ext = wanted.pathExtension
        var u = dir.appendingPathComponent(base).appendingPathExtension(ext)
        var n = 2
        while fm.fileExists(atPath: u.path) { u = dir.appendingPathComponent("\(base) \(n)").appendingPathExtension(ext); n += 1 }
        return u
    }

    private static func run(_ args: [String], out: URL, done: @escaping (URL?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
            p.arguments = args
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            try? p.run()
            p.waitUntilExit()
            let ok = p.terminationStatus == 0 && FileManager.default.fileExists(atPath: out.path)
            DispatchQueue.main.async {
                if ok { NSSound(named: "Pop")?.play() }
                done(ok ? out : nil)
            }
        }
    }
}


// MARK: - Apps (pintasan aplikasi)

struct AppsTab: View {
    @ObservedObject var apps: AppShortcuts
    @State private var targeted = false

    var body: some View {
        Group {
            if apps.apps.isEmpty {
                VStack(spacing: 8) {
                    Icon( "square.grid.2x2").font(.lumen(size: 20)).foregroundStyle(.white.opacity(0.4))
                    Text("Taruh aplikasi favoritmu di sini")
                        .font(.lumen(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                    Text("Seret aplikasi dari Finder atau Dock, atau")
                        .font(.lumen(size: 11)).foregroundStyle(.white.opacity(0.4))
                    Button { apps.pick() } label: {
                        Label("Pilih aplikasi", systemImage: "plus")
                            .font(.lumen(size: 11, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 12).frame(height: 26)
                            .background(Capsule().fill(accent))
                    }
                    .buttonStyle(PressStyle())
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 6) {
                    ForEach(apps.apps, id: \.self) { url in
                        AppTile(url: url, running: apps.isRunning(url),
                                onOpen: { apps.launch(url) },
                                onLeft: { withAnimation(Motion.swap) { apps.move(url, by: -1) } },
                                onRight: { withAnimation(Motion.swap) { apps.move(url, by: 1) } },
                                onRemove: { withAnimation(Motion.swap) { apps.remove(url) } })
                            .transition(.blurFade)
                    }
                    if apps.apps.count < AppShortcuts.maxApps {
                        Button { apps.pick() } label: {
                            VStack(spacing: 6) {
                                Icon( "plus")
                                    .font(.lumen(size: 14, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.6))
                                    .frame(width: 46, height: 46)
                                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                                        .foregroundStyle(.white.opacity(0.25)))
                                Text("Tambah").font(.lumen(size: 10)).foregroundStyle(.white.opacity(0.45))
                            }
                            .frame(width: 66)
                        }
                        .buttonStyle(PressStyle())
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxHeight: .infinity)
            }
        }
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(accent.opacity(targeted ? 0.8 : 0), lineWidth: 1.5))
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    if let url { DispatchQueue.main.async { withAnimation(Motion.swap) { apps.add(url) } } }
                }
            }
            return true
        }
    }
}

struct AppTile: View {
    let url: URL
    let running: Bool
    let onOpen: () -> Void
    let onLeft: () -> Void
    let onRight: () -> Void
    let onRemove: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: onOpen) {
            VStack(spacing: 5) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .frame(width: 46, height: 46)
                    .scaleEffect(hover && !Motion.reduce ? 1.06 : 1)
                Text(url.deletingPathExtension().lastPathComponent)
                    .font(.lumen(size: 10))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
                // Titik kecil = aplikasinya lagi jalan (kayak Dock).
                Circle().fill(.white.opacity(running ? 0.7 : 0)).frame(width: 3, height: 3)
            }
            .frame(width: 66)
            .animation(Motion.hover, value: hover)
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
        .help("Buka \(url.deletingPathExtension().lastPathComponent)")
        .contextMenu {
            Button("Buka", action: onOpen)
            Button("Geser ke kiri", action: onLeft)
            Button("Geser ke kanan", action: onRight)
            Button("Tampilkan di Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Divider()
            Button("Hapus dari pintasan", action: onRemove)
        }
    }
}
