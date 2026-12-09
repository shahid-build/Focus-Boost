import SwiftUI
import AppKit
import Darwin

// MARK: - Low-level helpers

struct Proc { let pid: pid_t; let ppid: pid_t; let mb: Double }

private let PRIO_DARWIN_PROCESS_: Int32 = 4
private let PRIO_DARWIN_BG_: Int32 = 0x1000

func listProcs() -> [Proc] {
    let n0 = proc_listallpids(nil, 0)
    guard n0 > 0 else { return [] }
    var pids = [pid_t](repeating: 0, count: Int(n0) + 64)
    let got = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
    guard got > 0 else { return [] }
    let me = getuid()
    var out: [Proc] = []
    for pid in pids.prefix(Int(got)) where pid > 0 {
        var info = proc_bsdinfo()
        let sz = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, sz) == sz, info.pbi_uid == me else { continue }
        var usage = rusage_info_current()
        let ok = withUnsafeMutablePointer(to: &usage) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_CURRENT, $0)
            }
        }
        let mb = ok == 0 ? Double(usage.ri_phys_footprint) / 1_048_576 : 0
        out.append(Proc(pid: pid, ppid: pid_t(info.pbi_ppid), mb: mb))
    }
    return out
}

func memoryUsage() -> (used: Double, total: Double) {
    let total = Double(ProcessInfo.processInfo.physicalMemory)
    var size = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
    var stats = vm_statistics64()
    let r = withUnsafeMutablePointer(to: &stats) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
            host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &size)
        }
    }
    guard r == KERN_SUCCESS else { return (0, total) }
    let page = Double(getpagesize())
    let used = Double(stats.active_count + stats.wire_count + stats.compressor_page_count) * page
    return (used, total)
}

// MARK: - Engine

struct SqueezedApp: Identifiable { let id: String; let name: String; let mb: Double; let icon: NSImage? }

@MainActor
final class Engine: ObservableObject {
    static let shared = Engine()
    static let defaultProtected: Set<String> = [
        "com.apple.finder", "com.apple.Music", "com.spotify.client", "us.zoom.xos",
        "com.microsoft.teams2", "com.apple.FaceTime", "com.tinyspeck.slackmacgap",
        "com.apple.systempreferences", "com.apple.ActivityMonitor", "com.apple.Terminal"]

    @Published var enabled = true { didSet { if !enabled { restoreAll() } } }
    @Published var thresholdMB: Double = 300
    @Published var fgName = "—"
    @Published var fgMB: Double = 0
    @Published var fgIcon: NSImage?
    @Published var squeezed: [SqueezedApp] = []
    @Published var usedGB = 0.0
    @Published var totalGB = 1.0
    @Published var protected: Set<String> {
        didSet { UserDefaults.standard.set(Array(protected), forKey: "protected") }
    }
    private var throttled = Set<pid_t>()

    init() {
        protected = Set(UserDefaults.standard.stringArray(forKey: "protected") ?? Array(Engine.defaultProtected))
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        tick()
    }

    func restoreAll() {
        for pid in throttled { _ = setpriority(PRIO_DARWIN_PROCESS_, id_t(pid), 0) }
        throttled.removeAll()
        squeezed = []
    }

    func tick() {
        let (u, t) = memoryUsage()
        usedGB = u / 1e9; totalGB = max(t / 1e9, 1)
        guard let front = NSWorkspace.shared.frontmostApplication else { return }
        fgName = front.localizedName ?? "—"
        fgIcon = front.icon

        let procs = listProcs()
        var byPid: [pid_t: Proc] = [:]
        var kids: [pid_t: [pid_t]] = [:]
        for p in procs { byPid[p.pid] = p; kids[p.ppid, default: []].append(p.pid) }
        func group(_ root: pid_t) -> [pid_t] {
            var out = [root]; var i = 0
            while i < out.count { out += kids[out[i]] ?? []; i += 1 }
            return out
        }
        func mb(_ g: [pid_t]) -> Double { g.reduce(0) { $0 + (byPid[$1]?.mb ?? 0) } }

        let fgGroup = Set(group(front.processIdentifier))
        fgMB = mb(Array(fgGroup))

        var want = Set<pid_t>()
        var list: [SqueezedApp] = []
        if enabled {
            for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
                let bid = app.bundleIdentifier ?? ""
                let pid = app.processIdentifier
                guard !fgGroup.contains(pid), bid != Bundle.main.bundleIdentifier,
                      !protected.contains(bid) else { continue }
                let g = group(pid)
                let size = mb(g)
                guard size >= thresholdMB else { continue }
                want.formUnion(g)
                list.append(SqueezedApp(id: bid, name: app.localizedName ?? bid, mb: size, icon: app.icon))
            }
        }
        for pid in want.subtracting(throttled) { _ = setpriority(PRIO_DARWIN_PROCESS_, id_t(pid), PRIO_DARWIN_BG_) }
        for pid in throttled.subtracting(want) { _ = setpriority(PRIO_DARWIN_PROCESS_, id_t(pid), 0) }
        throttled = want
        squeezed = list.sorted { $0.mb > $1.mb }
    }
}

// MARK: - Shared glass components

struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow; v.blendingMode = .behindWindow; v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

struct WindowStyler: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async {
            guard let w = v.window else { return }
            w.isOpaque = false; w.backgroundColor = .clear
            w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.styleMask.insert(.fullSizeContentView)
        }
        return v
    }
    func updateNSView(_ v: NSView, context: Context) {}
}

struct Glass<Content: View>: View {
    let content: Content
    init(@ViewBuilder _ content: () -> Content) { self.content = content() }
    var body: some View {
        content.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.white.opacity(0.16), lineWidth: 1))
    }
}

struct Caption: View {
    let text: String
    var body: some View { Text(text).font(.system(size: 11, weight: .medium)).tracking(0.8).foregroundStyle(.secondary) }
}

// MARK: - Boost tab

struct BoostView: View {
    @EnvironmentObject var e: Engine
    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Focus Boost").font(.system(size: 26, weight: .bold, design: .rounded))
                Spacer()
                Toggle("", isOn: $e.enabled).toggleStyle(.switch).labelsHidden()
            }
            Glass {
                HStack(spacing: 12) {
                    if let i = e.fgIcon { Image(nsImage: i).resizable().frame(width: 40, height: 40) }
                    VStack(alignment: .leading, spacing: 2) {
                        Caption(text: "FOREGROUND · PRIORITISED")
                        Text(e.fgName).font(.system(size: 19, weight: .semibold))
                        Text("\(Int(e.fgMB)) MB in use").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Glass {
                VStack(alignment: .leading, spacing: 8) {
                    Caption(text: "SYSTEM MEMORY")
                    Text(String(format: "%.1f / %.1f GB", e.usedGB, e.totalGB))
                        .font(.system(size: 20, weight: .semibold))
                    ProgressView(value: min(e.usedGB / e.totalGB, 1)).tint(.indigo)
                }
            }
            Glass {
                VStack(alignment: .leading, spacing: 6) {
                    Caption(text: "SQUEEZE BACKGROUND APPS OVER \(Int(e.thresholdMB)) MB")
                    Slider(value: $e.thresholdMB, in: 100...2000, step: 50)
                }
            }
            Glass {
                VStack(alignment: .leading, spacing: 8) {
                    Caption(text: e.enabled ? "BACKGROUND · LOW PRIORITY (\(e.squeezed.count))" : "BOOST MODE OFF")
                    if e.squeezed.isEmpty {
                        Text("Nothing to squeeze right now").font(.callout).foregroundStyle(.secondary)
                    }
                    ForEach(e.squeezed.prefix(5)) { a in
                        HStack {
                            if let i = a.icon { Image(nsImage: i).resizable().frame(width: 20, height: 20) }
                            Text(a.name).lineLimit(1)
                            Spacer()
                            Text("\(Int(a.mb)) MB").foregroundStyle(.secondary).font(.caption)
                            Button("Protect") { e.protected.insert(a.id) }
                                .buttonStyle(.borderless).font(.caption)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 22)
    }
}

// MARK: - App

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillTerminate(_ notification: Notification) { Engine.shared.restoreAll() }
}

@main
@MainActor
struct FocusBoostApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var engine = Engine.shared

    var body: some Scene {
        WindowGroup { RootView().environmentObject(engine) }
            .windowStyle(.hiddenTitleBar)
            .windowResizability(.contentSize)
        MenuBarExtra("Focus Boost", systemImage: "bolt.circle.fill") {
            Toggle("Boost mode", isOn: $engine.enabled)
            Divider()
            Button("Quit Focus Boost") { NSApplication.shared.terminate(nil) }
        }
    }
}
