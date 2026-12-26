import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Tema & warna aksen

enum AccentChoice: String, CaseIterable {
    // Semua nada kalem (pastel terang) biar kebaca di atas hitam tanpa nyolok.
    case biru, langit, tosca, mint, hijau, lime, kuning, oranye, koral, merah, pink, magenta, ungu, lavender, putih
    case sistem, custom

    static var presets: [AccentChoice] { allCases.filter { $0 != .sistem && $0 != .custom } }

    var label: String {
        switch self {
        case .sistem: return "Ikuti sistem"
        case .custom: return "Warna pilihanku"
        default: return rawValue.capitalized
        }
    }

    var nsColor: NSColor {
        func c(_ r: Double, _ g: Double, _ b: Double) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }
        switch self {
        case .biru: return c(0.56, 0.76, 1.0)
        case .langit: return c(0.50, 0.84, 0.98)
        case .tosca: return c(0.40, 0.86, 0.84)
        case .mint: return c(0.55, 0.92, 0.78)
        case .hijau: return c(0.55, 0.88, 0.60)
        case .lime: return c(0.78, 0.92, 0.45)
        case .kuning: return c(1.0, 0.86, 0.45)
        case .oranye: return c(1.0, 0.72, 0.48)
        case .koral: return c(1.0, 0.60, 0.55)
        case .merah: return c(1.0, 0.48, 0.48)
        case .pink: return c(1.0, 0.62, 0.78)
        case .magenta: return c(0.96, 0.55, 0.95)
        case .ungu: return c(0.74, 0.64, 1.0)
        case .lavender: return c(0.82, 0.78, 1.0)
        case .putih: return NSColor(white: 0.92, alpha: 1)
        case .sistem: return NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .systemBlue
        case .custom: return AccentChoice.customColor
        }
    }

    var color: Color { Color(nsColor: nsColor) }

    static var customColor: NSColor {
        let hex = UserDefaults.standard.string(forKey: "accentCustom") ?? "8FC2FF"
        let v = UInt32(hex, radix: 16) ?? 0x8FC2FF
        return NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                       blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    static func hex(_ c: NSColor) -> String {
        let s = c.usingColorSpace(.sRGB) ?? c
        return String(format: "%02X%02X%02X", Int(s.redComponent * 255), Int(s.greenComponent * 255), Int(s.blueComponent * 255))
    }
    static var current: AccentChoice {
        AccentChoice(rawValue: UserDefaults.standard.string(forKey: "accent") ?? "") ?? .biru
    }
}

enum NotchTheme: String, CaseIterable {
    case hitam, kaca, retro, bitmap
    var label: String {
        switch self {
        case .hitam: return "Hitam"
        case .kaca: return "Kaca (Liquid Glass)"
        case .retro: return "Retro (piringan hitam)"
        case .bitmap: return "Bitmap (piksel 8-bit)"
        }
    }
    /// Warna kuningan tema retro, dipakai sebagai aksen tetap.
    static let brass = Color(red: 0.86, green: 0.71, blue: 0.45)
    static let cream = Color(red: 0.96, green: 0.91, blue: 0.82)
    /// Hijau fosfor layar lama, aksen tetap tema Bitmap.
    static let phosphor = Color(red: 0.49, green: 1.0, blue: 0.48)
    static var isBitmap: Bool { current == .bitmap }
    static var current: NotchTheme {
        NotchTheme(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") ?? .hitam
    }
}

extension Font {
    /// Font UI Lumen. Di tema Retro semuanya jadi serif klasik (New York).
    static func lumen(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        switch NotchTheme.current {
        case .bitmap: return .custom("Pixelify Sans", size: size * 1.12).weight(weight) // font piksel
        case .retro: return .system(size: size, weight: weight, design: .serif)
        default: return .system(size: size, weight: weight, design: design)
        }
    }
}

var accent: Color {
    switch NotchTheme.current {
    case .retro: return NotchTheme.brass
    case .bitmap: return NotchTheme.phosphor
    default: return AccentChoice.current.color
    }
}

/// Blur di belakang window (desktop/app di bawahnya ikut kebaca), kayak material sistem.
struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        v.appearance = NSAppearance(named: .darkAqua)
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

/// Latar notch. Bagian atas selalu hitam pekat biar nyatu sama notch fisik;
/// tema kaca cuma berlaku di panel yang melebar.
struct NotchBackground: View {
    let shape: NotchShape
    let expanded: Bool
    let theme: NotchTheme
    let notchHeight: CGFloat

    var body: some View {
        ZStack {
            if theme == .kaca && expanded {
                BehindWindowBlur()
                    .overlay(Color.black.opacity(0.38))      // jaga kontras teks putih di wallpaper terang
                    .overlay(alignment: .top) {
                        LinearGradient(colors: [.black, .black.opacity(0)],
                                       startPoint: .top, endPoint: .bottom)
                            .frame(height: notchHeight + 22)
                    }
                    .clipShape(shape)
                    .overlay(
                        // Kilau tipis di pinggir bawah, ciri khas kaca.
                        shape.stroke(LinearGradient(colors: [.clear, .white.opacity(0.10), .white.opacity(0.28)],
                                                    startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    )
                    .transition(.opacity)
            } else if theme == .retro && expanded {
                // Kayu gelap hangat + garis kuningan tipis, bagian atas tetap hitam.
                shape.fill(LinearGradient(colors: [.black, Color(red: 0.13, green: 0.09, blue: 0.07),
                                                   Color(red: 0.17, green: 0.12, blue: 0.09)],
                                          startPoint: .top, endPoint: .bottom))
                    .overlay(shape.stroke(LinearGradient(colors: [.clear, NotchTheme.brass.opacity(0.35)],
                                                         startPoint: .top, endPoint: .bottom), lineWidth: 1))
                    .transition(.opacity)
            } else if theme == .bitmap && expanded {
                // Layar lama: hitam dengan grid titik piksel dan garis fosfor tipis.
                shape.fill(Color.black)
                    .overlay(
                        Canvas { ctx, size in
                            let step: CGFloat = 6
                            var y = notchHeight + 4
                            while y < size.height {
                                var x: CGFloat = 0
                                while x < size.width {
                                    ctx.fill(Path(CGRect(x: x, y: y, width: 1, height: 1)),
                                             with: .color(NotchTheme.phosphor.opacity(0.10)))
                                    x += step
                                }
                                y += step
                            }
                        }
                        .clipShape(shape)
                    )
                    .overlay(shape.stroke(LinearGradient(colors: [.clear, NotchTheme.phosphor.opacity(0.35)],
                                                         startPoint: .top, endPoint: .bottom), lineWidth: 1))
                    .transition(.opacity)
            } else {
                shape.fill(Color.black).transition(.opacity)
            }
        }
    }
}

// MARK: - Ikon yang ikut tema
// Retro: versi garis tipis (tanpa isi), seperti ukiran. Bitmap: ikon dipotong jadi titik-titik piksel.

struct Icon: View {
    let name: String
    init(_ name: String) { self.name = name }

    private var outlineName: String {
        let plain = name.replacingOccurrences(of: ".fill", with: "")
        return NSImage(systemSymbolName: plain, accessibilityDescription: nil) != nil ? plain : name
    }

    var body: some View {
        switch NotchTheme.current {
        case .retro:
            Image(systemName: outlineName).fontWeight(.light)
        case .bitmap:
            Image(systemName: name).fontWeight(.heavy)
                .mask(PixelGrid())
        default:
            Image(systemName: name)
        }
    }
}

/// Pola kotak kecil berjarak, dipakai sebagai topeng supaya ikon terlihat seperti dot-matrix.
struct PixelGrid: View {
    var cell: CGFloat = 2
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 0
            while y < size.height {
                var x: CGFloat = 0
                while x < size.width {
                    ctx.fill(Path(CGRect(x: x, y: y, width: cell * 0.8, height: cell * 0.8)), with: .color(.black))
                    x += cell
                }
                y += cell
            }
        }
    }
}

// MARK: - Motion tokens
// Masuk agak pelan & mantul tipis, keluar cepet tanpa mantul. Hormatin "Reduce Motion".

enum Motion {
    static var reduce: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    static var open: Animation { reduce ? .easeOut(duration: 0.2) : .spring(response: 0.38, dampingFraction: 0.84) }
    static var close: Animation { reduce ? .easeIn(duration: 0.15) : .spring(response: 0.28, dampingFraction: 1.0) }
    static var activityIn: Animation { reduce ? .easeOut(duration: 0.2) : .spring(response: 0.36, dampingFraction: 0.82) }
    static var activityOut: Animation { reduce ? .easeIn(duration: 0.15) : .spring(response: 0.3, dampingFraction: 1.0) }
    static var hover: Animation { reduce ? .easeOut(duration: 0.1) : .spring(response: 0.22, dampingFraction: 0.72) }
    static let fast = Animation.easeOut(duration: 0.12)
    static let swap = Animation.easeOut(duration: 0.18)
}

struct BlurFade: ViewModifier {
    let active: Bool
    func body(content: Content) -> some View {
        content
            .blur(radius: active ? 5 : 0)
            .opacity(active ? 0 : 1)
            .scaleEffect(active ? 0.92 : 1)
    }
}

extension AnyTransition {
    static var blurFade: AnyTransition {
        Motion.reduce ? .opacity : .modifier(active: BlurFade(active: true), identity: BlurFade(active: false))
    }
}

/// Muncul berurutan: header dulu, baru isi (stagger ~50ms).
struct StaggerIn: ViewModifier {
    let delay: Double
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .blur(radius: shown || Motion.reduce ? 0 : 4)
            .offset(y: shown || Motion.reduce ? 0 : -6)
            .onAppear {
                withAnimation(.easeOut(duration: 0.24).delay(delay)) { shown = true }
            }
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !Motion.reduce ? 0.88 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(Motion.fast, value: configuration.isPressed)
    }
}

extension Activity {
    /// Identitas jenis aktivitas (tanpa nilai), biar update volume gak ngulang transisi.
    var kind: String {
        switch self {
        case .none: return "none"
        case .music: return "music"
        case .peek: return "peek"
        case .hud(let k, _): return k == .brightness ? "hud-b" : "hud-v"
        case .charging: return "charge"
        case .lowBattery: return "low"
        case .lyrics: return "lyrics"
        case .timer: return "timer"
        case .timerDone: return "timerDone"
        case .bluetooth(let d, let on): return "bt-\(d.id)-\(on)"
        case .download: return "dl"
        case .downloadDone: return "dlDone"
        }
    }
}

// MARK: - Bentuk notch: ujung atas melengkung keluar, bawah membulat

struct NotchShape: Shape {
    var top: CGFloat
    var bottom: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(top, bottom) }
        set { top = newValue.first; bottom = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + top, y: r.minY + top),
                       control: CGPoint(x: r.minX + top, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + top, y: r.maxY - bottom))
        p.addQuadCurve(to: CGPoint(x: r.minX + top + bottom, y: r.maxY),
                       control: CGPoint(x: r.minX + top, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - top - bottom, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - top, y: r.maxY - bottom),
                       control: CGPoint(x: r.maxX - top, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - top, y: r.minY + top))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY),
                       control: CGPoint(x: r.maxX - top, y: r.minY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Root

struct NotchView: View {
    @ObservedObject var vm: NotchViewModel
    @ObservedObject var media: MediaController
    @ObservedObject var battery: BatteryMonitor
    @ObservedObject var camera: CameraController
    @ObservedObject var calendar: CalendarModel
    @ObservedObject var x: ExtrasHub

    var body: some View {
        let size = vm.currentSize
        let act = vm.activity
        let flare = vm.expanded ? NotchViewModel.flareOpen : NotchViewModel.flare
        let tall = act == .peek || act == .lyrics
        let bottom: CGFloat = vm.expanded ? 30 : (tall ? 18 : 12)

        ZStack(alignment: .top) {
            NotchBackground(shape: NotchShape(top: flare, bottom: bottom), expanded: vm.expanded,
                            theme: vm.theme, notchHeight: vm.notchSize.height)
                .shadow(color: .black.opacity(vm.expanded ? 0.4 : 0), radius: vm.expanded ? 18 : 4, y: vm.expanded ? 10 : 0)

            ZStack(alignment: .top) {
                if vm.expanded {
                    ExpandedView(vm: vm, media: media, battery: battery, camera: camera, calendar: calendar, x: x)
                        .padding(.horizontal, flare + 14)
                        // Retro: putih jadi krem hangat, nuansa kertas tua.
                        .colorMultiply(vm.theme == .retro ? NotchTheme.cream : .white)
                        // Isi masuk sendiri-sendiri (StaggerIn); keluarnya cepet duluan sebelum bentuk mengecil.
                        .transition(.asymmetric(insertion: .identity,
                                                removal: .opacity.animation(.easeIn(duration: 0.08))))
                } else {
                    CollapsedActivityView(activity: act, media: media, vm: vm)
                        .padding(.horizontal, flare)
                        .colorMultiply(vm.theme == .retro ? NotchTheme.cream : .white)
                        .transition(.opacity.animation(.easeOut(duration: 0.15).delay(0.1)))
                }
            }
            .frame(width: size.width, height: size.height, alignment: .top)
            // Isi gak pernah nongol keluar dari bentuk notch selama animasi.
            .clipShape(NotchShape(top: flare, bottom: bottom))
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .animation(act.kind == "none" ? Motion.activityOut : Motion.activityIn, value: act)
        .onDrop(of: [.fileURL], isTargeted: $vm.dropTargeted) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    if let url { DispatchQueue.main.async { vm.add(url) } }
                }
            }
            return true
        }
        .contextMenu {
            Button("Keluar Lumen") { NSApp.terminate(nil) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
        .tint(accent)
        .id("\(vm.accentChoice.rawValue)-\(vm.accentCustomHex)-\(vm.theme.rawValue)") // ganti aksen → gambar ulang semua
    }
}

// MARK: - Notch kecil: aktivitas di kiri-kanan notch

struct CollapsedActivityView: View {
    let activity: Activity
    @ObservedObject var media: MediaController
    @ObservedObject var vm: NotchViewModel

    private var h: CGFloat { vm.notchSize.height }

    var body: some View {
        ZStack {
            content
                .id(activity.kind)
                .transition(.blurFade)
        }
    }

    @ViewBuilder private var content: some View {
        switch activity {
        case .none:
            Color.clear.frame(height: h)

        case .music:
            wings(left: AnyView(art), right: AnyView(EqualizerView(active: media.isPlaying)), width: vm.wing)

        case .peek:
            VStack(spacing: 0) {
                wings(left: AnyView(art), right: AnyView(EqualizerView(active: media.isPlaying)), width: vm.wing)
                HStack(spacing: 6) {
                    Text(media.title).foregroundStyle(.white).fontWeight(.semibold)
                    Text("·").foregroundStyle(.white.opacity(0.3))
                    Text(media.artist).foregroundStyle(.white.opacity(0.55))
                }
                .font(.lumen(size: 12))
                .lineLimit(1)
                .padding(.horizontal, 18)
                .frame(height: NotchViewModel.peekExtra - 6)
                .modifier(StaggerIn(delay: 0.12)) // teks nyusul setelah notch turun
            }

        case let .hud(kind, value):
            wings(left: AnyView(hudIcon(kind, value)),
                  right: AnyView(HUDBar(value: value)), width: vm.hudWing)

        case let .charging(level):
            wings(left: AnyView(BounceIcon(name: "bolt.fill", color: .green, size: 13)),
                  right: AnyView(Text("\(level)%")
                                    .font(.lumen(size: 12, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(Color.green)),
                  width: vm.wing)

        case .lyrics:
            VStack(spacing: 0) {
                wings(left: AnyView(art), right: AnyView(EqualizerView(active: media.isPlaying)), width: vm.wing)
                LyricLineView(media: media, lyrics: vm.x.lyrics, size: 12, centered: true)
                    .padding(.horizontal, 18)
                    .frame(height: NotchViewModel.peekExtra - 6)
            }

        case let .timer(text):
            wings(left: AnyView(Icon( "timer").font(.lumen(size: 13, weight: .semibold)).foregroundStyle(accent)),
                  right: AnyView(Text(text).font(.lumen(size: 12, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(.white).contentTransition(.numericText(countsDown: true))),
                  width: vm.hudWing)

        case .timerDone:
            wings(left: AnyView(BounceIcon(name: "alarm.fill", color: accent, size: 13)),
                  right: AnyView(Text("Waktu habis").font(.lumen(size: 11, weight: .semibold)).foregroundStyle(accent)),
                  width: vm.hudWing)

        case let .bluetooth(d, on):
            wings(left: AnyView(BounceIcon(name: d.icon, color: on ? .white : .white.opacity(0.45), size: 13)),
                  right: AnyView(Group {
                      if on, let b = d.summary {
                          Text("\(b)%").foregroundStyle(b <= 20 ? Color.red : Color.green)
                      } else {
                          Text(on ? "Nyambung" : "Lepas").foregroundStyle(.white.opacity(on ? 0.85 : 0.45))
                      }
                  }.font(.lumen(size: 11, weight: .semibold).monospacedDigit())),
                  width: vm.hudWing)

        case let .download(count):
            wings(left: AnyView(Icon( "arrow.down.circle.fill")
                                    .font(.lumen(size: 14)).foregroundStyle(accent)
                                    .symbolEffect(.pulse, isActive: !Motion.reduce)),
                  right: AnyView(ProgressView().controlSize(.mini).tint(.white)
                                    .overlay(alignment: .topTrailing) {
                                        if count > 1 { Text("\(count)").font(.lumen(size: 8, weight: .bold)).offset(x: 8, y: -4) }
                                    }),
                  width: vm.wing)

        case .downloadDone:
            wings(left: AnyView(BounceIcon(name: "arrow.down.circle.fill", color: .green, size: 14)),
                  right: AnyView(Icon( "checkmark").font(.lumen(size: 12, weight: .bold)).foregroundStyle(Color.green)),
                  width: vm.hudWing)

        case let .lowBattery(level):
            wings(left: AnyView(BounceIcon(name: "battery.25percent", color: .red, size: 14)),
                  right: AnyView(Text("\(level)%")
                                    .font(.lumen(size: 12, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(Color.red)),
                  width: vm.wing)
        }
    }

    @ViewBuilder private var art: some View {
        if vm.theme == .retro {
            VinylView(media: media, label: false).frame(width: h - 10, height: h - 10)
        } else {
            ArtworkView(image: media.artwork, radius: 5).frame(width: h - 12, height: h - 12)
        }
    }

    private func wings(left: AnyView, right: AnyView, width: CGFloat) -> some View {
        HStack(spacing: 0) {
            left.frame(width: width)
            Spacer(minLength: 0)
            right.frame(width: width)
        }
        .frame(height: h)
    }

    private func hudIcon(_ kind: HUDKind, _ value: Float) -> some View {
        let name: String
        switch kind {
        case .brightness: name = value < 0.5 ? "sun.min.fill" : "sun.max.fill"
        case .volume(let muted):
            if muted || value == 0 { name = "speaker.slash.fill" }
            else if value < 0.33 { name = "speaker.wave.1.fill" }
            else if value < 0.66 { name = "speaker.wave.2.fill" }
            else { name = "speaker.wave.3.fill" }
        }
        return Icon( name)
            .font(.lumen(size: 13, weight: .medium))
            .foregroundStyle(.white.opacity(0.9))
            .contentTransition(.symbolEffect(.replace))
            .frame(width: 24)
    }
}

/// Ikon yang mantul sekali pas muncul — cukup buat narik perhatian, gak berisik.
struct BounceIcon: View {
    let name: String
    let color: Color
    let size: CGFloat
    @State private var trigger = 0
    var body: some View {
        Icon( name)
            .font(.lumen(size: size, weight: .semibold))
            .foregroundStyle(color)
            .symbolEffect(.bounce, value: trigger)
            .onAppear {
                guard !Motion.reduce else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { trigger += 1 }
            }
    }
}

struct HUDBar: View {
    let value: Float
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.18))
                Capsule().fill(.white).frame(width: g.size.width * CGFloat(max(0, min(1, value))))
            }
        }
        .frame(width: 46, height: 5)
        .animation(.easeOut(duration: 0.12), value: value)
    }
}

struct EqualizerView: View {
    let active: Bool

    private func barHeight(_ i: Int, _ t: Double) -> CGFloat {
        guard active else { return 3 }
        let speed: Double = 2.6 + Double(i) * 0.85
        let wave: Double = abs(sin(t * speed + Double(i) * 1.3))
        return CGFloat(4.0 + 10.0 * wave)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !active)) { ctx in
            let t: Double = ctx.date.timeIntervalSinceReferenceDate
            HStack(spacing: 2) {
                ForEach(0..<4, id: \.self) { i in
                    if NotchTheme.isBitmap {
                        // Bar bertingkat per 3 px, seperti meter game lama.
                        Rectangle().fill(accent).frame(width: 3, height: (barHeight(i, t) / 3).rounded() * 3)
                    } else {
                        Capsule().fill(accent).frame(width: 2.5, height: barHeight(i, t))
                    }
                }
            }
            .frame(height: 14)
        }
    }
}

// MARK: - Melebar

struct ExpandedView: View {
    @ObservedObject var vm: NotchViewModel
    @ObservedObject var media: MediaController
    @ObservedObject var battery: BatteryMonitor
    @ObservedObject var camera: CameraController
    @ObservedObject var calendar: CalendarModel
    @ObservedObject var x: ExtrasHub

    @Namespace private var tabNS

    private func select(_ t: NotchViewModel.Tab) { vm.select(t) }

    private func check(_ title: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if on { Label(title, systemImage: "checkmark") } else { Text(title) }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                if vm.isMini {
                    Text("Lumen mini")
                        .font(.lumen(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.35))
                } else {
                TabButton(icon: "house.fill", title: "Home", active: vm.tab == .home, ns: tabNS) { select(.home) }
                TabButton(icon: "tray.fill", title: "Shelf", active: vm.tab == .shelf,
                          badge: vm.files.count, ns: tabNS) { select(.shelf) }
                TabButton(icon: "square.grid.2x2.fill", title: "Apps", active: vm.tab == .apps, ns: tabNS) { select(.apps) }
                TabButton(icon: "timer", title: "Timer", active: vm.tab == .timer,
                          badge: x.timer.running ? 1 : 0, ns: tabNS) { select(.timer) }
                TabButton(icon: "doc.on.clipboard.fill", title: "Clip", active: vm.tab == .clip, ns: tabNS) { select(.clip) }
                TabButton(icon: "slider.horizontal.3", title: "Kontrol", active: vm.tab == .control, ns: tabNS) { select(.control) }
                }
                Spacer()
                if let level = battery.level {
                    BatteryView(level: level, charging: battery.charging)
                }
                Button { SettingsMenu.show(vm: vm) } label: {
                    Icon( "ellipsis")
                        .font(.lumen(size: 12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.5))
                        .frame(width: 26, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
            }
            .frame(height: vm.notchSize.height)
            .modifier(StaggerIn(delay: 0.04))

            ZStack(alignment: .leading) {
                if vm.isMini {
                    MiniView(media: media, lyrics: x.lyrics).transition(.blurFade)
                } else {
                switch vm.tab {
                case .home:
                    HomeView(vm: vm, media: media, camera: camera, calendar: calendar,
                             lyrics: x.lyrics, weather: x.weather)
                        .transition(.blurFade)
                case .shelf:
                    ShelfView(vm: vm)
                        .transition(.blurFade)
                case .apps:
                    AppsTab(apps: x.apps).transition(.blurFade)
                case .timer:
                    TimerTab(timer: x.timer).transition(.blurFade)
                case .clip:
                    ClipboardTab(clip: x.clipboard, enabled: vm.clipHistory).transition(.blurFade)
                case .control:
                    ControlTab(c: x.controls, bt: x.bluetooth).transition(.blurFade)
                }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .modifier(StaggerIn(delay: 0.09))
            .padding(.top, 6)
            .padding(.bottom, 16)
        }
    }
}

struct TabButton: View {
    let icon: String
    let title: String
    let active: Bool
    var badge: Int = 0
    let ns: Namespace.ID
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Icon( icon)
                    .font(.lumen(size: 11, weight: .semibold))
                if active {
                    // Tab aktif nyebutin namanya: gak perlu nebak arti ikon.
                    Text(title)
                        .font(.lumen(size: 11, weight: .semibold))
                        .fixedSize()
                        .transition(.blurFade)
                }
            }
            .foregroundStyle(.white.opacity(active ? 0.95 : (hover ? 0.75 : 0.42)))
            .padding(.horizontal, active ? 10 : 6)
            .frame(height: 24)
            .background {
                if active {
                    Capsule().fill(.white.opacity(0.12)).matchedGeometryEffect(id: "tab", in: ns)
                }
            }
            .overlay(alignment: .topTrailing) {
                if badge > 0 {
                    Circle().fill(accent).frame(width: 6, height: 6).offset(x: -3, y: 3)
                }
            }
            .contentShape(Capsule())
            .animation(Motion.fast, value: hover)
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
        .help(title)
    }
}

struct BatteryView: View {
    let level: Int
    let charging: Bool

    private var symbol: String {
        if charging { return "battery.100percent.bolt" }
        switch level {
        case 88...: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            Text("\(level)%")
                .font(.lumen(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.6))
            Icon( symbol)
                .font(.lumen(size: 13))
                .foregroundStyle(level <= 15 && !charging ? Color.red : .white.opacity(0.75))
        }
        .padding(.trailing, 2)
    }
}

// MARK: - Home: lagu + jam

struct HomeView: View {
    @ObservedObject var vm: NotchViewModel
    @ObservedObject var media: MediaController
    @ObservedObject var camera: CameraController
    @ObservedObject var calendar: CalendarModel
    @ObservedObject var lyrics: LyricsModel
    @ObservedObject var weather: WeatherModel

    var body: some View {
        HStack(spacing: 16) {
            NowPlayingView(media: media, lyrics: lyrics, showPanel: $vm.showLyricsPanel)
                .frame(maxWidth: .infinity, alignment: .leading)
            Rectangle().fill(.white.opacity(0.08)).frame(width: 1).padding(.vertical, 8)
            ZStack {
                if vm.showLyricsPanel && media.hasTrack {
                    LyricsPanel(media: media, lyrics: lyrics)
                        .transition(.blurFade)
                } else {
                    HStack(spacing: 16) {
                        CalendarWidget(calendar: calendar, weather: weather).frame(width: 178, alignment: .topLeading)
                        MirrorWidget(camera: camera).frame(width: 92)
                    }
                    .transition(.blurFade)
                }
            }
            .frame(width: 286, alignment: .topLeading)
            .animation(Motion.swap, value: vm.showLyricsPanel)
        }
    }
}

// MARK: - Kalender

struct CalendarWidget: View {
    @ObservedObject var calendar: CalendarModel
    @ObservedObject var weather: WeatherModel

    private static let locale = Locale(identifier: "id_ID")
    private static func fmt(_ f: String) -> DateFormatter {
        let d = DateFormatter(); d.locale = locale; d.dateFormat = f; return d
    }
    private static let dayNum = fmt("d")
    private static let weekday = fmt("EEEE")
    private static let month = fmt("MMMM")
    private static let hm = fmt("HH:mm")

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 8) {
                    Text(Self.dayNum.string(from: ctx.date))
                        .font(.lumen(size: 28, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Self.weekday.string(from: ctx.date))
                            .font(.lumen(size: 11, weight: .semibold))
                            .foregroundStyle(accent)
                        Text(Self.month.string(from: ctx.date))
                            .font(.lumen(size: 11))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    Spacer(minLength: 0)
                    WeatherBadge(weather: weather)
                }

                if !calendar.authorized {
                    if calendar.status == .notDetermined {
                        Button { calendar.requestAccess() } label: {
                            Label("Hubungkan kalender", systemImage: "calendar.badge.plus")
                                .font(.lumen(size: 11, weight: .medium))
                                .foregroundStyle(.white.opacity(0.85))
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(Capsule().fill(.white.opacity(0.1)))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text("Izin kalender belum dikasih. Buka Pengaturan Sistem → Privasi → Kalender.")
                            .font(.lumen(size: 10))
                            .foregroundStyle(.white.opacity(0.4))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else if calendar.events.isEmpty {
                    Text("Gak ada acara lagi hari ini")
                        .font(.lumen(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(calendar.events.prefix(3).enumerated()), id: \.offset) { _, ev in
                            HStack(spacing: 7) {
                                Capsule()
                                    .fill(Color(nsColor: ev.calendar?.color ?? .systemBlue))
                                    .frame(width: 3, height: 24)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(ev.title ?? "Tanpa judul")
                                        .font(.lumen(size: 11, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.9))
                                        .lineLimit(1)
                                    Text(ev.isAllDay ? "Seharian"
                                         : "\(Self.hm.string(from: ev.startDate))–\(Self.hm.string(from: ev.endDate))")
                                        .font(.lumen(size: 10).monospacedDigit())
                                        .foregroundStyle(.white.opacity(0.45))
                                }
                            }
                            .opacity(ev.startDate <= ctx.date && !ev.isAllDay ? 1 : 0.85)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Cermin

struct MirrorWidget: View {
    @ObservedObject var camera: CameraController
    @State private var hover = false

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().fill(.white.opacity(hover ? 0.1 : 0.06))
                if camera.running {
                    CameraPreview(camera: camera)
                        .scaleEffect(x: -1, y: 1)
                        .clipShape(Circle())
                        .transition(.opacity)
                } else {
                    Icon( camera.denied ? "video.slash.fill" : "web.camera.fill")
                        .font(.lumen(size: 19))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            .frame(width: 84, height: 84)
            .contentShape(Circle())
            .onTapGesture { withAnimation(.easeOut(duration: 0.2)) { camera.toggle() } }
            .onHover { hover = $0 }

            Text(camera.denied ? "Ditolak" : (camera.running ? "Matiin" : "Cermin"))
                .font(.lumen(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.4))
        }
    }
}

struct ArtworkView: View {
    let image: NSImage?
    var radius: CGFloat = 12

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(.white.opacity(0.07))
            if let image {
                Group {
                    if NotchTheme.isBitmap {
                        // Sampul jadi kotak-kotak piksel: kecilkan dulu, lalu besarkan tanpa penghalusan.
                        Image(nsImage: Pixelate.image(image, cells: radius < 8 ? 8 : 16))
                            .resizable().interpolation(.none).aspectRatio(contentMode: .fill)
                    } else {
                        Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                    }
                }
                    .id(ObjectIdentifier(image))
                    .transition(.opacity)
            } else {
                Icon( "music.note")
                    .font(.lumen(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.3))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: NotchTheme.isBitmap ? 2 : radius, style: .continuous))
        .animation(.easeOut(duration: 0.3), value: image.map(ObjectIdentifier.init))
    }
}

/// Versi piksel dari sampul album, disimpan supaya tidak dihitung ulang tiap gambar ulang.
enum Pixelate {
    private static var cache: [String: NSImage] = [:]

    static func image(_ src: NSImage, cells: Int) -> NSImage {
        let key = "\(ObjectIdentifier(src).hashValue)-\(cells)"
        if let hit = cache[key] { return hit }
        guard let cg = src.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let ctx = CGContext(data: nil, width: cells, height: cells, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return src }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cells, height: cells))
        guard let small = ctx.makeImage() else { return src }
        let out = NSImage(cgImage: small, size: NSSize(width: cells, height: cells))
        if cache.count > 20 { cache.removeAll() }
        cache[key] = out
        return out
    }
}

// MARK: - Tema retro: piringan hitam & lengan jarum

/// Piringan berputar 33⅓ rpm. Sudutnya ikut posisi lagu, jadi berhenti pas dijeda
/// dan lanjut dari titik yang sama.
struct VinylView: View {
    @ObservedObject var media: MediaController
    var label: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !media.isPlaying || Motion.reduce)) { ctx in
            let angle = media.currentPosition(at: ctx.date) * 200 // 33⅓ rpm = 200°/detik
            GeometryReader { g in
                let d = min(g.size.width, g.size.height)
                ZStack {
                    Circle().fill(Color(white: 0.06))
                    // Alur piringan
                    ForEach(0..<(label ? 7 : 3), id: \.self) { i in
                        Circle().stroke(.white.opacity(i % 2 == 0 ? 0.07 : 0.035), lineWidth: 0.6)
                            .padding(d * (0.06 + CGFloat(i) * (label ? 0.04 : 0.09)))
                    }
                    // Label tengah: sampul album, bulat
                    ZStack {
                        Circle().fill(NotchTheme.brass)
                        if let img = media.artwork {
                            Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                        }
                    }
                    .frame(width: d * 0.4, height: d * 0.4)
                    .clipShape(Circle())
                    Circle().fill(Color(white: 0.85)).frame(width: d * 0.04, height: d * 0.04) // lubang as
                }
                .rotationEffect(.degrees(angle))
                // Kilau cahaya tetap diam, biar putarannya kerasa.
                .overlay(
                    Circle().fill(AngularGradient(colors: [.clear, .white.opacity(0.10), .clear, .clear,
                                                           .white.opacity(0.07), .clear, .clear],
                                                  center: .center, angle: .degrees(-30)))
                )
                .overlay(Circle().stroke(.white.opacity(0.08), lineWidth: 0.5))
                .frame(width: d, height: d)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

/// Lengan jarum: turun ke piringan saat lagu jalan, naik ke samping saat dijeda.
struct Tonearm: View {
    let down: Bool

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let pivot = CGPoint(x: w - 7, y: 7)
            ZStack(alignment: .topLeading) {
                Path { p in
                    p.move(to: pivot)
                    p.addLine(to: CGPoint(x: w - 9, y: h * 0.62))
                    p.addLine(to: CGPoint(x: w * 0.42, y: h - 9))
                }
                .stroke(LinearGradient(colors: [Color(white: 0.9), Color(white: 0.6)],
                                       startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                // Kepala jarum
                RoundedRectangle(cornerRadius: 1.5).fill(NotchTheme.brass)
                    .frame(width: 9, height: 6)
                    .rotationEffect(.degrees(35))
                    .position(x: w * 0.38, y: h - 7)
                // Poros
                Circle().fill(Color(white: 0.75)).frame(width: 11, height: 11)
                    .overlay(Circle().fill(Color(white: 0.35)).frame(width: 4, height: 4))
                    .position(pivot)
            }
            .rotationEffect(.degrees(down ? 0 : -28), anchor: UnitPoint(x: pivot.x / w, y: pivot.y / h))
            .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
        }
        .animation(Motion.reduce ? .easeOut(duration: 0.2) : .spring(response: 0.7, dampingFraction: 0.8), value: down)
        .allowsHitTesting(false)
    }
}

struct NowPlayingView: View {
    @ObservedObject var media: MediaController
    @ObservedObject var lyrics: LyricsModel
    @Binding var showPanel: Bool
    private var retro: Bool { NotchTheme.current == .retro }

    var body: some View {
        HStack(spacing: 14) {
            Group {
                if retro {
                    VinylView(media: media, label: true)
                        .contentShape(Circle())
                        .onTapGesture { media.playPause() } // klik piringan = jeda / putar
                        .help(media.isPlaying ? "Jeda" : "Putar")
                        .overlay(alignment: .topTrailing) {
                        Tonearm(down: media.isPlaying && media.hasTrack).frame(width: 34, height: 74).offset(x: 12, y: -4)
                    }
                } else if NotchTheme.isBitmap {
                    ArtworkView(image: media.artwork)
                        .contentShape(Rectangle())
                        .onTapGesture { media.playPause() } // klik sampul = jeda / putar
                        .help(media.isPlaying ? "Jeda" : "Putar")
                } else {
                    ArtworkView(image: media.artwork)
                }
            }
                .frame(width: 92, height: 92)
                .opacity(media.hasTrack ? 1 : 0.6)

            VStack(alignment: .leading, spacing: 3) {
                if media.hasTrack {
                    Text(media.title)
                        .font(.lumen(size: retro ? 15 : 14, weight: .semibold, design: retro ? .serif : .default))
                        .foregroundStyle(retro ? NotchTheme.cream : .white)
                        .lineLimit(1)
                    Text(media.artist)
                        .font(.lumen(size: 12, design: retro ? .serif : .default))
                        .italic(retro)
                        .foregroundStyle(retro ? NotchTheme.cream.opacity(0.55) : .white.opacity(0.5))
                        .lineLimit(1)
                    if lyrics.state == .synced && !showPanel {
                        LyricLineView(media: media, lyrics: lyrics, size: 12)
                            .padding(.top, 7)
                    }
                    Spacer(minLength: 4)
                    ProgressRow(media: media)
                    ZStack {
                        // Kontrol utama tetep di tengah...
                        HStack(spacing: 6) {
                            ControlButton(icon: "backward.fill", size: 13) { media.previous() }
                            ControlButton(icon: media.isPlaying ? "pause.fill" : "play.fill", size: 19) { media.playPause() }
                            ControlButton(icon: "forward.fill", size: 13) { media.next() }
                        }
                        // ...tombol lirik nempel di ujung kanan baris, gak numpuk.
                        HStack {
                            Spacer(minLength: 0)
                            if lyrics.state == .synced || lyrics.state == .plain {
                                ControlButton(icon: showPanel ? "quote.bubble.fill" : "quote.bubble", size: 12) {
                                    showPanel.toggle()
                                }
                                .opacity(showPanel ? 1 : 0.6)
                                .help("Lirik")
                                .transition(.blurFade)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 2)
                } else {
                    Spacer()
                    Text("Lagi sepi nih")
                        .font(.lumen(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    Text(media.browserJSOff
                         ? "Mau lagu dari YouTube? Di Chrome buka View → Developer → Allow JavaScript from Apple Events."
                         : "Putar lagu di Spotify, Music, atau YouTube, nanti muncul di sini.")
                        .font(.lumen(size: 12))
                        .foregroundStyle(.white.opacity(0.45))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
            }
            .frame(height: 104)
        }
    }
}

struct ProgressRow: View {
    @ObservedObject var media: MediaController

    private func fmt(_ s: Double) -> String {
        let t = max(0, Int(s.rounded()))
        return String(format: "%d:%02d", t / 60, t % 60)
    }

    @State private var scrub: Double?
    @State private var hover = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            let live = media.duration > 0 ? min(1, media.currentPosition(at: ctx.date) / media.duration) : 0
            let frac = scrub ?? live
            let pos = frac * media.duration
            VStack(spacing: 4) {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        if NotchTheme.isBitmap {
                            Rectangle().fill(.white.opacity(0.12))
                            Rectangle().fill(accent).frame(width: (g.size.width * frac / 4).rounded(.down) * 4)
                        } else {
                            Capsule().fill(.white.opacity(0.12))
                            Capsule().fill(.white.opacity(0.85)).frame(width: g.size.width * frac)
                        }
                    }
                    .frame(height: hover || scrub != nil ? 6 : 4)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { v in scrub = max(0, min(1, v.location.x / g.size.width)) }
                        .onEnded { v in
                            let f = max(0, min(1, v.location.x / g.size.width))
                            media.seek(to: f * media.duration)
                            scrub = nil
                        })
                    .onHover { hover = $0 }
                    .animation(.easeOut(duration: 0.12), value: hover)
                }
                .frame(height: 10)
                HStack {
                    Text(fmt(pos))
                    Spacer()
                    Text("-" + fmt(media.duration - pos))
                }
                .font(.lumen(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.38))
            }
        }
    }
}

struct ControlButton: View {
    let icon: String
    let size: CGFloat
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Icon( icon)
                .font(.lumen(size: size))
                .foregroundStyle(.white.opacity(hover ? 1 : 0.85))
                .frame(width: 36, height: 28)
                .background(Circle().fill(.white.opacity(hover ? 0.1 : 0)).frame(width: 30, height: 30))
                .contentShape(Rectangle())
                .contentTransition(.symbolEffect(.replace))
                .animation(Motion.fast, value: hover)
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
    }
}

struct ClockView: View {
    private static let locale = Locale(identifier: "id_ID")
    private static let time: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f
    }()
    private static let day: DateFormatter = {
        let f = DateFormatter(); f.locale = locale; f.dateFormat = "EEEE"; return f
    }()
    private static let date: DateFormatter = {
        let f = DateFormatter(); f.locale = locale; f.dateFormat = "d MMMM"; return f
    }()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            VStack(alignment: .leading, spacing: 2) {
                Text(Self.time.string(from: ctx.date))
                    .font(.lumen(size: 36, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white)
                Text(Self.day.string(from: ctx.date))
                    .font(.lumen(size: 12, weight: .semibold))
                    .foregroundStyle(accent)
                Text(Self.date.string(from: ctx.date))
                    .font(.lumen(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
    }
}

// MARK: - Shelf: tempat naro file sementara

struct ShelfView: View {
    @ObservedObject var vm: NotchViewModel

    var body: some View {
        HStack(spacing: 10) {
            files
            AirDropZone(files: vm.files).frame(width: 110)
        }
    }

    private var files: some View {
        Group {
            if vm.files.isEmpty {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .foregroundStyle(vm.dropTargeted ? accent : .white.opacity(0.16))
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(accent.opacity(vm.dropTargeted ? 0.08 : 0)))
                    .overlay {
                        VStack(spacing: 6) {
                            Icon( "tray.and.arrow.down")
                                .font(.lumen(size: 20))
                                .foregroundStyle(vm.dropTargeted ? accent : .white.opacity(0.5))
                            Text("Simpen file sementara")
                                .font(.lumen(size: 13, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.85))
                            Text("Seret ke sini, nanti seret lagi ke app mana aja.")
                                .font(.lumen(size: 11))
                                .foregroundStyle(.white.opacity(0.4))
                        }
                    }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("\(vm.files.count) file")
                            .font(.lumen(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.45))
                        Spacer()
                        Button { Zipper.zip(vm.files) { if let z = $0 { vm.add(z) } } } label: {
                            Label("Kompres", systemImage: "archivebox")
                        }
                            .buttonStyle(PressStyle())
                            .font(.lumen(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.6))
                            .padding(.trailing, 8)
                        Button("Bersihin") { withAnimation { vm.files.removeAll() } }
                            .buttonStyle(PressStyle())
                            .font(.lumen(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(vm.files, id: \.self) { url in
                                FileTile(url: url, onZip: { Zipper.zip([url]) { if let z = $0 { vm.add(z) } } },
                                         onAdd: { vm.add($0) }) { vm.remove(url) }
                            }
                        }
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(vm.dropTargeted ? accent : .clear, lineWidth: 1.5))
            }
        }
    }
}

struct AirDropZone: View {
    let files: [URL]
    @State private var targeted = false
    @State private var hover = false

    var body: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(accent.opacity(targeted ? 0.22 : (hover ? 0.12 : 0.07)))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(accent.opacity(targeted ? 0.9 : 0.25), lineWidth: 1))
            .overlay {
                VStack(spacing: 6) {
                    Icon( "dot.radiowaves.left.and.right")
                        .font(.lumen(size: 20, weight: .medium))
                        .foregroundStyle(accent)
                        .symbolEffect(.variableColor.iterative, isActive: targeted)
                    Text("AirDrop")
                        .font(.lumen(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                    Text(files.isEmpty ? "Seret ke sini buat kirim" : "Ketuk buat kirim isi shelf")
                        .font(.lumen(size: 10))
                        .foregroundStyle(.white.opacity(0.45))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 16))
            .onHover { hover = $0 }
            .onTapGesture { AirDrop.send(files) }
            .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                var urls: [URL] = []
                let group = DispatchGroup()
                for p in providers {
                    group.enter()
                    _ = p.loadObject(ofClass: URL.self) { url, _ in
                        if let url { DispatchQueue.main.async { urls.append(url) } }
                        DispatchQueue.main.async { group.leave() }
                    }
                }
                group.notify(queue: .main) { AirDrop.send(urls) }
                return true
            }
    }
}

struct FileTile: View {
    let url: URL
    let onZip: () -> Void
    var onAdd: (URL) -> Void = { _ in }
    let onRemove: () -> Void
    @State private var hover = false

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 44, height: 44)
            Text(url.lastPathComponent)
                .font(.lumen(size: 10))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 70)
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(.white.opacity(hover ? 0.08 : 0)))
        .overlay(alignment: .topTrailing) {
            if hover {
                Button(action: onRemove) {
                    Icon( "xmark.circle.fill")
                        .font(.lumen(size: 13))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .buttonStyle(.plain)
                .offset(x: 2, y: -2)
            }
        }
        .onHover { hover = $0 }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .contextMenu {
            Button("Buka") { NSWorkspace.shared.open(url) }
            Button("Tampilkan di Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Button("Kompres jadi ZIP", action: onZip)
            if Converter.isImage(url) {
                Menu("Ubah format") {
                    ForEach(Converter.formats, id: \.ext) { f in
                        Button(f.label) { Converter.convert(url, to: f) { if let out = $0 { onAdd(out) } } }
                    }
                }
                Button("Perkecil (maks 1600 px)") { Converter.shrink(url) { if let out = $0 { onAdd(out) } } }
            }
            Button("Kirim lewat AirDrop") { AirDrop.send([url]) }
            Divider()
            Button("Hapus dari shelf", action: onRemove)
        }
    }
}


// MARK: - Menu pengaturan (NSMenu asli; menu SwiftUI gak nembak aksi di panel notch)

final class MenuAction: NSObject {
    let fn: () -> Void
    init(_ fn: @escaping () -> Void) { self.fn = fn }
    @objc func run() { fn() }
}

/// Pemilih warna bawaan macOS buat warna aksen custom.
final class ColorPicker: NSObject {
    static let shared = ColorPicker()
    private weak var vm: NotchViewModel?

    static func open(vm: NotchViewModel) {
        shared.vm = vm
        NSApp.activate(ignoringOtherApps: true)
        let p = NSColorPanel.shared
        p.showsAlpha = false
        p.color = AccentChoice.customColor
        p.setTarget(shared)
        p.setAction(#selector(changed(_:)))
        p.level = .floating
        p.makeKeyAndOrderFront(nil)
        vm.accentChoice = .custom
    }

    @objc func changed(_ panel: NSColorPanel) {
        let hex = AccentChoice.hex(panel.color)
        UserDefaults.standard.set(hex, forKey: "accentCustom")
        vm?.accentChoice = .custom
        vm?.accentCustomHex = hex
    }
}

enum SettingsMenu {
    /// Kasih bulatan warna kecil di samping nama warna.
    private static func swatch(_ it: NSMenuItem, _ color: NSColor) -> NSMenuItem {
        let size = NSSize(width: 12, height: 12)
        it.image = NSImage(size: size, flipped: false) { r in
            color.setFill()
            NSBezierPath(ovalIn: r.insetBy(dx: 0.5, dy: 0.5)).fill()
            return true
        }
        return it
    }

    private static func item(_ title: String, on: Bool = false, _ fn: @escaping () -> Void) -> NSMenuItem {
        let a = MenuAction(fn)
        let it = NSMenuItem(title: title, action: #selector(MenuAction.run), keyEquivalent: "")
        it.target = a
        it.representedObject = a // biar target-nya gak kebuang
        it.state = on ? .on : .off
        return it
    }

    private static func sub(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let m = NSMenu(title: title)
        items.forEach(m.addItem)
        it.submenu = m
        return it
    }

    static func show(vm: NotchViewModel) {
        let m = NSMenu()
        m.autoenablesItems = false
        m.addItem(item("Mode mini", on: vm.miniMode) { withAnimation(Motion.open) { vm.miniMode.toggle() } })
        m.addItem(sub("Tema", NotchTheme.allCases.map { t in
            item(t.label, on: vm.theme == t) { withAnimation(Motion.swap) { vm.theme = t } }
        }))
        var colors = AccentChoice.presets.map { a in
            swatch(item(a.label, on: vm.accentChoice == a) { vm.accentChoice = a }, a.nsColor)
        }
        colors.append(.separator())
        colors.append(swatch(item(AccentChoice.sistem.label, on: vm.accentChoice == .sistem) { vm.accentChoice = .sistem },
                             AccentChoice.sistem.nsColor))
        colors.append(swatch(item("Pilih warna sendiri…", on: vm.accentChoice == .custom) { ColorPicker.open(vm: vm) },
                             AccentChoice.customColor))
        let fixed = vm.theme == .retro || vm.theme == .bitmap
        let accentMenu = sub(fixed ? "Warna aksen (diatur tema \(vm.theme == .retro ? "Retro" : "Bitmap"))" : "Warna aksen", colors)
        accentMenu.isEnabled = !fixed
        m.addItem(accentMenu)
        m.addItem(.separator())
        m.addItem(item("HUD volume & kecerahan", on: vm.showHUD) { vm.showHUD.toggle() })
        m.addItem(item("Intip lagu baru", on: vm.peekTracks) { vm.peekTracks.toggle() })
        m.addItem(item("Animasi ngecas", on: vm.showCharging) { vm.showCharging.toggle() })
        m.addItem(item("Lirik di bawah notch", on: vm.lyricsUnderNotch) { vm.lyricsUnderNotch.toggle() })
        m.addItem(item("Notif Bluetooth", on: vm.btNotify) { vm.btNotify.toggle() })
        m.addItem(item("Pantau download", on: vm.watchDownloads) { vm.watchDownloads.toggle() })
        m.addItem(item("Riwayat clipboard", on: vm.clipHistory) { vm.clipHistory.toggle() })
        m.addItem(.separator())
        m.addItem(item("Buka saat login", on: vm.launchAtLogin) { vm.toggleLaunchAtLogin() })
        m.addItem(.separator())
        m.addItem(item("Keluar Lumen") { NSApp.terminate(nil) })
        m.appearance = NSAppearance(named: .darkAqua)
        m.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
}
