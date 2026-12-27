import AppKit
import EventKit
import SwiftUI

// MARK: - Tugas hari ini (dari app Pengingat / Reminders)
// Lewat EventKit, jadi ikut tersinkron ke iPhone lewat iCloud tanpa akun tambahan.

final class TasksModel: ObservableObject {
    private let store = EKEventStore()
    @Published var today: [EKReminder] = []        // jatuh tempo hari ini atau terlambat
    @Published var undated: [EKReminder] = []      // tanpa tanggal (cadangan kalau hari ini kosong)
    @Published var justDone: Set<String> = []      // dicentang barusan, dicoret sebentar sebelum hilang
    @Published var status = EKEventStore.authorizationStatus(for: .reminder)

    var authorized: Bool { status == .fullAccess }
    var overdueCount: Int { today.filter { isOverdue($0) }.count }

    init() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            self?.reload()
        }
        reload()
    }

    func requestAccess() {
        NSApp.activate(ignoringOtherApps: true)
        store.requestFullAccessToReminders { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.status = EKEventStore.authorizationStatus(for: .reminder)
                self?.reload()
            }
        }
    }

    func reload() {
        status = EKEventStore.authorizationStatus(for: .reminder)
        guard authorized else { today = []; undated = []; return }
        let cal = Calendar.current
        let endOfToday = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date()))
        let due = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: endOfToday, calendars: nil)
        store.fetchReminders(matching: due) { [weak self] r in
            let list = (r ?? []).sorted { (self?.dueDate($0) ?? .distantPast) < (self?.dueDate($1) ?? .distantPast) }
            DispatchQueue.main.async { self?.today = list }
        }
        let all = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        store.fetchReminders(matching: all) { [weak self] r in
            let list = (r ?? []).filter { $0.dueDateComponents == nil }
                .sorted { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) }
            DispatchQueue.main.async { self?.undated = Array(list.prefix(12)) }
        }
    }

    func dueDate(_ r: EKReminder) -> Date? { r.dueDateComponents.flatMap { Calendar.current.date(from: $0) } }

    func isOverdue(_ r: EKReminder) -> Bool {
        guard let d = dueDate(r) else { return false }
        let hasTime = r.dueDateComponents?.hour != nil
        return hasTime ? d < Date() : d < Calendar.current.startOfDay(for: Date())
    }

    /// Label waktu kecil: "Terlambat", "09.30", atau kosong.
    func dueLabel(_ r: EKReminder) -> String? {
        if isOverdue(r) { return "Terlambat" }
        guard let c = r.dueDateComponents, let h = c.hour else { return nil }
        return String(format: "%02d.%02d", h, c.minute ?? 0)
    }

    func toggle(_ r: EKReminder) {
        let id = r.calendarItemIdentifier
        r.isCompleted = true
        try? store.save(r, commit: true)
        withAnimation(.easeOut(duration: 0.2)) { _ = justDone.insert(id) }
        // Biarkan tercoret sebentar supaya terasa "selesai", baru hilang dari daftar.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            withAnimation(.easeOut(duration: 0.25)) {
                self?.today.removeAll { $0.calendarItemIdentifier == id }
                self?.undated.removeAll { $0.calendarItemIdentifier == id }
                _ = self?.justDone.remove(id)
            }
        }
    }

    func undo(_ r: EKReminder) {
        r.isCompleted = false
        try? store.save(r, commit: true)
        withAnimation(.easeOut(duration: 0.2)) { _ = justDone.remove(r.calendarItemIdentifier) }
    }

    /// Tugas baru masuk ke daftar default Pengingat, jatuh tempo hari ini.
    func add(_ title: String) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let list = store.defaultCalendarForNewReminders() else { return }
        let r = EKReminder(eventStore: store)
        r.title = t
        r.calendar = list
        r.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        try? store.save(r, commit: true)
        reload()
    }

    func openApp() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Reminders.app"))
    }
}

struct TasksTab: View {
    @ObservedObject var tasks: TasksModel
    @ObservedObject var vm: NotchViewModel
    @State private var draft = ""
    @FocusState private var focused: Bool

    private var items: [EKReminder] { tasks.today.isEmpty ? tasks.undated : tasks.today }

    var body: some View {
        if !tasks.authorized {
            VStack(alignment: .leading, spacing: 8) {
                Text("Tugas dari app Pengingat").font(.lumen(size: 14, weight: .semibold)).foregroundStyle(.white)
                Text("Lihat dan centang tugas hari ini langsung dari notch. Tetap tersinkron ke iPhone lewat iCloud.")
                    .font(.lumen(size: 12)).foregroundStyle(.white.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
                Button { tasks.requestAccess() } label: {
                    Label("Hubungkan Pengingat", systemImage: "checklist")
                        .font(.lumen(size: 12, weight: .semibold))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Capsule().fill(accent.opacity(0.18)))
                        .foregroundStyle(accent)
                }
                .buttonStyle(PressStyle())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .top, spacing: 18) {
                summary.frame(width: 190, alignment: .topLeading)
                Rectangle().fill(.white.opacity(0.08)).frame(width: 1).padding(.vertical, 4)
                list
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(tasks.today.count)").font(.lumen(size: 30, weight: .bold).monospacedDigit()).foregroundStyle(.white)
                Text(tasks.today.isEmpty ? "tugas hari ini" : "tugas hari ini").font(.lumen(size: 12)).foregroundStyle(.white.opacity(0.5))
            }
            Group {
                if tasks.overdueCount > 0 {
                    Text("\(tasks.overdueCount) terlambat").foregroundStyle(Color(red: 1, green: 0.55, blue: 0.5))
                } else if tasks.today.isEmpty {
                    Text("Hari ini kosong, santai dulu.").foregroundStyle(.white.opacity(0.45))
                } else {
                    Text("Semangat, satu per satu.").foregroundStyle(.white.opacity(0.45))
                }
            }
            .font(.lumen(size: 11))
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Icon("plus").font(.lumen(size: 10, weight: .bold)).foregroundStyle(accent)
                TextField("Tambah tugas…", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.lumen(size: 12))
                    .foregroundStyle(.white)
                    .focused($focused)
                    .onSubmit { tasks.add(draft); draft = "" }
                    .onExitCommand { draft = ""; focused = false }
            }
            .padding(.horizontal, 10).frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(focused ? 0.12 : 0.07)))
            .onChange(of: focused) { _, f in vm.typing = f }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(tasks.today.isEmpty ? (items.isEmpty ? "" : "Tanpa tanggal") : "Hari ini")
                    .font(.lumen(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.35)).textCase(.uppercase)
                Spacer()
                Button("Buka Pengingat") { tasks.openApp() }
                    .buttonStyle(.plain).font(.lumen(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.4))
            }
            if items.isEmpty {
                Text("Belum ada tugas. Tulis di kolom kiri, tekan Enter.")
                    .font(.lumen(size: 12)).foregroundStyle(.white.opacity(0.4))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 2) {
                        ForEach(items, id: \.calendarItemIdentifier) { r in row(r) }
                    }
                }
            }
        }
    }

    private func row(_ r: EKReminder) -> some View {
        let done = tasks.justDone.contains(r.calendarItemIdentifier)
        let color = Color(cgColor: r.calendar.cgColor)
        return Button { done ? tasks.undo(r) : tasks.toggle(r) } label: {
            HStack(spacing: 9) {
                ZStack {
                    Circle().stroke(color.opacity(0.9), lineWidth: 1.4).frame(width: 14, height: 14)
                    if done { Circle().fill(color).frame(width: 9, height: 9).transition(.scale) }
                }
                Text(r.title ?? "").font(.lumen(size: 12))
                    .strikethrough(done).foregroundStyle(.white.opacity(done ? 0.4 : 0.9)).lineLimit(1)
                Spacer(minLength: 6)
                if let label = tasks.dueLabel(r) {
                    Text(label).font(.lumen(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(label == "Terlambat" ? Color(red: 1, green: 0.55, blue: 0.5) : .white.opacity(0.4))
                }
            }
            .padding(.horizontal, 8).frame(height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowHover())
        .focusable(false)
    }
}

/// Latar tipis saat kursor di atas baris.
struct RowHover: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoverBg(pressed: configuration.isPressed) { configuration.label }
    }
    private struct HoverBg<C: View>: View {
        let pressed: Bool
        @ViewBuilder let content: () -> C
        @State private var hover = false
        var body: some View {
            content()
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.white.opacity(pressed ? 0.12 : hover ? 0.06 : 0)))
                .onHover { hover = $0 }
        }
    }
}
