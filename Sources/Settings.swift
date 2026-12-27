import AppKit
import SwiftUI

// MARK: - Jendela Pengaturan (menggantikan menu ⋯)

final class SettingsWindow {
    private static var window: NSWindow?

    static func show(vm: NotchViewModel) {
        NSApp.activate(ignoringOtherApps: true)
        if let w = window { w.makeKeyAndOrderFront(nil); return }
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 540),
                         styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.title = "Pengaturan Lumen"
        w.titlebarAppearsTransparent = true
        w.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: SettingsView(vm: vm))
        host.sizingOptions = [.minSize] // jendela tidak boleh lebih kecil dari isinya (biar tidak terpotong)
        w.contentView = host
        w.center()
        w.makeKeyAndOrderFront(nil)
        window = w
    }
}

struct SettingsView: View {
    @ObservedObject var vm: NotchViewModel

    enum Section: String, CaseIterable, Identifiable {
        case umum = "Umum", tampilan = "Tampilan", lagu = "Lagu", notifikasi = "Notifikasi", tentang = "Tentang"
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .umum: return "gearshape"
            case .tampilan: return "paintpalette"
            case .lagu: return "music.note"
            case .notifikasi: return "bell.badge"
            case .tentang: return "info.circle"
            }
        }
    }
    @State private var section: Section? = .tampilan

    var body: some View {
        NavigationSplitView {
            List(Section.allCases, selection: $section) { s in
                Label(s.rawValue, systemImage: s.icon).tag(s)
            }
            .navigationSplitViewColumnWidth(180)
        } detail: {
            Form { detail }
                .formStyle(.grouped)
                .navigationTitle(section?.rawValue ?? "")
        }
        .frame(minWidth: 820, minHeight: 540)
        .tint(Color(nsColor: AccentChoice.current.nsColor))
    }

    @ViewBuilder private var detail: some View {
        switch section ?? .umum {
        case .umum:
            SwiftUI.Section {
                Toggle("Buka saat login", isOn: Binding(get: { vm.launchAtLogin }, set: { _ in vm.toggleLaunchAtLogin() }))
            }
            SwiftUI.Section {
                Toggle(isOn: $vm.focusMusic) {
                    Text("Fokus lagu")
                    Text("Saat ada lagu, notch membuka kartu musik ringkas dulu. Dasbor lengkap tinggal satu klik.")
                }
                Toggle(isOn: Binding(get: { vm.miniMode }, set: { v in withAnimation(Motion.open) { vm.miniMode = v } })) {
                    Text("Mode mini")
                    Text("Notch selalu ringkas, tanpa tab dan widget.")
                }
            } header: { Text("Notch") }
            SwiftUI.Section {
                Toggle("Riwayat clipboard", isOn: $vm.clipHistory)
                Toggle("Pantau folder Downloads", isOn: $vm.watchDownloads)
            } header: { Text("Alat") }

        case .tampilan:
            SwiftUI.Section {
                HStack(spacing: 12) {
                    ForEach(NotchTheme.allCases, id: \.self) { t in
                        ThemeCard(theme: t, selected: vm.theme == t) {
                            withAnimation(Motion.swap) { vm.theme = t }
                        }
                    }
                }
                .padding(.vertical, 6)
            } header: { Text("Tema") }
            SwiftUI.Section {
                if vm.theme == .retro || vm.theme == .bitmap {
                    Text("Tema \(vm.theme == .retro ? "Retro" : "Bitmap") memakai warnanya sendiri, jadi warna aksen tidak dipakai.")
                        .foregroundStyle(.secondary)
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(26), spacing: 10), count: 9), alignment: .leading, spacing: 10) {
                        ForEach(AccentChoice.presets, id: \.self) { a in
                            Swatch(color: a.color, selected: vm.accentChoice == a, help: a.label) { vm.accentChoice = a }
                        }
                        Swatch(color: AccentChoice.sistem.color, selected: vm.accentChoice == .sistem, help: "Ikuti sistem") {
                            vm.accentChoice = .sistem
                        }
                    }
                    .padding(.vertical, 4)
                    Toggle(isOn: Binding(get: { vm.accentChoice == .sampul },
                                         set: { on in vm.accentChoice = on ? .sampul : .biru })) {
                        Text("Ikuti sampul lagu")
                        Text("Warna aksen berganti mengikuti sampul lagu yang sedang diputar.")
                    }
                    SwiftUI.ColorPicker("Warna pilihanku", selection: Binding(
                        get: { Color(nsColor: AccentChoice.customColor) },
                        set: { c in
                            let hex = AccentChoice.hex(NSColor(c))
                            UserDefaults.standard.set(hex, forKey: "accentCustom")
                            vm.accentCustomHex = hex
                            vm.accentChoice = .custom
                        }), supportsOpacity: false)
                }
            } header: { Text("Warna aksen") }

        case .lagu:
            SwiftUI.Section {
                Toggle("Intip lagu baru di notch", isOn: $vm.peekTracks)
                Toggle("Lirik berjalan di bawah notch", isOn: $vm.lyricsUnderNotch)
            }
            SwiftUI.Section {
                OutputPicker()
            } header: { Text("Output suara") }

        case .notifikasi:
            SwiftUI.Section {
                Toggle("HUD volume & kecerahan", isOn: $vm.showHUD)
                Toggle("Animasi saat mengecas", isOn: $vm.showCharging)
                Toggle("Perangkat Bluetooth tersambung", isOn: $vm.btNotify)
            } header: { Text("Tampilkan di notch") }

        case .tentang:
            SwiftUI.Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Lumen").font(.title2.weight(.semibold))
                        Text("Versi \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–")")
                            .foregroundStyle(.secondary)
                        Text("Notch MacBook yang akhirnya berguna. Gratis & open source.").foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            SwiftUI.Section {
                Link("Situs Lumen", destination: URL(string: "https://lumen.portofathur.my.id")!)
                Link("Kode sumber di GitHub", destination: URL(string: "https://github.com/spicythur/lumen")!)
                Button("Keluar Lumen", role: .destructive) { NSApp.terminate(nil) }
            }
        }
    }
}

/// Kartu tema dengan pratinjau kecil notch-nya.
struct ThemeCard: View {
    let theme: NotchTheme
    let selected: Bool
    let action: () -> Void

    private var name: String {
        switch theme {
        case .hitam: return "Hitam"
        case .kaca: return "Kaca"
        case .retro: return "Retro"
        case .bitmap: return "Bitmap"
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                ZStack(alignment: .top) {
                    LinearGradient(colors: [Color(red: 0.36, green: 0.52, blue: 0.70), Color(red: 0.75, green: 0.62, blue: 0.80)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    preview.frame(width: 96, height: 40)
                }
                .frame(width: 112, height: 68)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(selected ? Color.accentColor : .primary.opacity(0.12), lineWidth: selected ? 2.5 : 1))
                Text(name).font(.callout.weight(selected ? .semibold : .regular))
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var preview: some View {
        let shape = NotchShape(top: 5, bottom: 10)
        switch theme {
        case .hitam:
            ZStack(alignment: .bottomLeading) {
                shape.fill(.black)
                row(.white)
            }
        case .kaca:
            ZStack(alignment: .bottomLeading) {
                shape.fill(.ultraThinMaterial).overlay(shape.fill(LinearGradient(colors: [.white.opacity(0.32), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom))).overlay(shape.stroke(.white.opacity(0.6), lineWidth: 0.6))
                row(.white)
            }
        case .retro:
            ZStack(alignment: .bottomLeading) {
                shape.fill(LinearGradient(colors: [.black, Color(red: 0.2, green: 0.14, blue: 0.1)], startPoint: .top, endPoint: .bottom))
                HStack(spacing: 6) {
                    Circle().fill(Color(white: 0.08)).overlay(Circle().fill(NotchTheme.brass).padding(5))
                        .frame(width: 18, height: 18)
                    VStack(alignment: .leading, spacing: 3) {
                        Capsule().fill(NotchTheme.cream).frame(width: 34, height: 3)
                        Capsule().fill(NotchTheme.brass.opacity(0.7)).frame(width: 22, height: 3)
                    }
                }
                .padding(.leading, 12).padding(.bottom, 6)
            }
        case .bitmap:
            ZStack(alignment: .bottomLeading) {
                shape.fill(.black)
                HStack(alignment: .bottom, spacing: 2) {
                    ForEach([3, 5, 7, 4, 6, 2], id: \.self) { h in
                        VStack(spacing: 1) {
                            ForEach(0..<h, id: \.self) { _ in Rectangle().fill(NotchTheme.phosphor).frame(width: 3, height: 2) }
                        }
                    }
                }
                .padding(.leading, 14).padding(.bottom, 6)
            }
        }
    }

    private func row(_ c: Color) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3).fill(c.opacity(0.35)).frame(width: 16, height: 16)
            VStack(alignment: .leading, spacing: 3) {
                Capsule().fill(c.opacity(0.9)).frame(width: 34, height: 3)
                Capsule().fill(c.opacity(0.45)).frame(width: 22, height: 3)
            }
        }
        .padding(.leading, 12).padding(.bottom, 6)
    }
}

struct Swatch: View {
    let color: Color
    let selected: Bool
    let help: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Circle().fill(color).frame(width: 22, height: 22)
                .overlay(Circle().stroke(.primary.opacity(selected ? 0.9 : 0), lineWidth: 2).padding(-3))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// Pilihan output suara di pengaturan.
struct OutputPicker: View {
    @State private var devices = AudioOutput.devices
    @State private var current = AudioOutput.current?.id ?? 0

    var body: some View {
        Picker("Putar suara lewat", selection: Binding(get: { current }, set: { id in
            if let d = devices.first(where: { $0.id == id }) { AudioOutput.select(d) }
            current = AudioOutput.current?.id ?? id
        })) {
            ForEach(devices) { d in Label(d.name, systemImage: d.icon).tag(d.id) }
        }
        .onAppear {
            devices = AudioOutput.devices
            current = AudioOutput.current?.id ?? 0
        }
    }
}
