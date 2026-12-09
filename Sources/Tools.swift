import Foundation
import AppKit
import ServiceManagement

func sh(_ path: String, _ args: [String]) async -> (Int32, String) {
    await Task.detached { () -> (Int32, String) in
        let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.arguments = args
        let pipe = Pipe(); p.standardOutput = pipe; p.standardError = pipe
        do { try p.run() } catch { return (-1, "\(error)") }
        let d = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        return (p.terminationStatus, String(decoding: d, as: UTF8.self))
    }.value
}
func fmt(_ b: Int64) -> String { ByteCountFormatter.string(fromByteCount: b, countStyle: .file) }

func dirSize(_ url: URL) -> Int64 {
    guard let en = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey],
                                                  options: [], errorHandler: { _, _ in true }) else { return 0 }
    var t: Int64 = 0
    for case let f as URL in en {
        t += Int64((try? f.resourceValues(forKeys: [.totalFileAllocatedSizeKey]).totalFileAllocatedSize) ?? 0)
    }
    return t
}

// MARK: - Cleaner

struct CleanItem: Identifiable {
    let id: String; let title: String; let icon: String; let url: URL
    var bytes: Int64 = 0; var on: Bool
}

@MainActor final class Cleaner: ObservableObject {
    @Published var items: [CleanItem]
    @Published var scanning = false
    @Published var cleaning = false
    @Published var lastFreed: Int64?

    init() {
        let h = FileManager.default.homeDirectoryForCurrentUser
        func L(_ p: String) -> URL { h.appendingPathComponent(p) }
        items = [
            .init(id: "caches", title: "App caches", icon: "internaldrive", url: L("Library/Caches"), on: true),
            .init(id: "logs", title: "Logs & crash reports", icon: "doc.text", url: L("Library/Logs"), on: true),
            .init(id: "state", title: "Saved app states", icon: "rectangle.stack", url: L("Library/Saved Application State"), on: true),
            .init(id: "xcode", title: "Xcode build data", icon: "hammer", url: L("Library/Developer/Xcode/DerivedData"), on: true),
            .init(id: "trash", title: "Trash (off by default)", icon: "trash", url: L(".Trash"), on: false)]
        Task { await scan() }
    }

    func scan() async {
        scanning = true
        let urls = items.map(\.url)
        let sizes = await Task.detached { urls.map(dirSize) }.value
        for i in items.indices { items[i].bytes = sizes[i] }
        scanning = false
    }

    func clean() async {
        cleaning = true
        let sel = items.filter(\.on)
        let before = sel.reduce(0) { $0 + $1.bytes }
        let dirs = sel.map(\.url); let me = Bundle.main.bundleIdentifier ?? ""
        await Task.detached {
            let fm = FileManager.default
            for d in dirs {
                for c in (try? fm.contentsOfDirectory(at: d, includingPropertiesForKeys: nil)) ?? []
                where c.lastPathComponent != me { try? fm.removeItem(at: c) }
            }
        }.value
        await scan()
        lastFreed = max(0, before - items.filter(\.on).reduce(0) { $0 + $1.bytes })
        cleaning = false
    }
}

// MARK: - Startup items

struct LaunchItem: Identifiable { let id: String; let name: String; let scope: String; let path: String; let enabled: Bool; let running: Bool }

@MainActor final class Startup: ObservableObject {
    @Published var agents: [LaunchItem] = []
    @Published var logins: [String] = []
    @Published var loginsBlocked = false
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled
    private let lc = "/bin/launchctl"

    func load() async {
        let uid = getuid()
        let (_, list) = await sh(lc, ["list"])
        let (_, dis) = await sh(lc, ["print-disabled", "gui/\(uid)"])
        var running: [String: Bool] = [:]
        for line in list.split(separator: "\n").dropFirst() {
            let c = line.split(separator: "\t"); if c.count >= 3 { running[String(c[2])] = c[0] != "-" }
        }
        var disabled = Set<String>()
        for line in dis.split(separator: "\n") where line.contains("=> disabled") || line.contains("=> true") {
            let q = line.split(separator: "\""); if q.count > 1 { disabled.insert(String(q[1])) }
        }
        var out: [LaunchItem] = []
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        for (dir, scope) in [("\(home)/Library/LaunchAgents", "You"), ("/Library/LaunchAgents", "All users")] {
            for f in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where f.hasSuffix(".plist") {
                let path = "\(dir)/\(f)"
                guard let d = NSDictionary(contentsOfFile: path) as? [String: Any] else { continue }
                let label = d["Label"] as? String ?? String(f.dropLast(6))
                if label.hasPrefix("com.apple.") { continue }
                let prog = (d["Program"] as? String) ?? (d["ProgramArguments"] as? [String])?.first ?? ""
                let name: String
                if let app = prog.split(separator: "/").first(where: { $0.hasSuffix(".app") }) { name = String(app.dropLast(4)) }
                else { name = label.split(separator: ".").suffix(2).joined(separator: " ") }
                out.append(LaunchItem(id: label, name: name, scope: scope, path: path,
                                      enabled: !disabled.contains(label), running: running[label] ?? false))
            }
        }
        agents = out.sorted { $0.name.lowercased() < $1.name.lowercased() }
        let (code, names) = await sh("/usr/bin/osascript", ["-e", "tell application \"System Events\" to get the name of every login item"])
        loginsBlocked = code != 0
        logins = code == 0 ? names.trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: ", ").filter { !$0.isEmpty } : []
    }

    func toggle(_ a: LaunchItem) async {
        let dom = "gui/\(getuid())"
        if a.enabled { _ = await sh(lc, ["disable", "\(dom)/\(a.id)"]); _ = await sh(lc, ["bootout", "\(dom)/\(a.id)"]) }
        else { _ = await sh(lc, ["enable", "\(dom)/\(a.id)"]); _ = await sh(lc, ["bootstrap", dom, a.path]) }
        await load()
    }

    func removeLogin(_ name: String) async {
        let n = name.replacingOccurrences(of: "\"", with: "\\\"")
        _ = await sh("/usr/bin/osascript", ["-e", "tell application \"System Events\" to delete login item \"\(n)\""])
        await load()
    }

    func setLaunchAtLogin(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch {}
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

// MARK: - System update

struct UpdateItem: Identifiable { let id = UUID(); let name: String; let size: String; let restart: Bool }
enum UpState { case idle, checking, upToDate, available, installing, done(String), failed(String) }

@MainActor final class Updater: ObservableObject {
    @Published var state: UpState = .idle
    @Published var items: [UpdateItem] = []
    let version = ProcessInfo.processInfo.operatingSystemVersionString

    func check() async {
        state = .checking
        let (code, out) = await sh("/usr/sbin/softwareupdate", ["-l"])
        items = parse(out)
        state = code != 0 ? .failed("Couldn't reach Apple's update servers") : (items.isEmpty ? .upToDate : .available)
    }

    func parse(_ out: String) -> [UpdateItem] {
        var res: [UpdateItem] = []; var cur = ""
        for raw in out.split(separator: "\n") {
            let l = raw.trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("* ") { cur = String(l.dropFirst(2)).replacingOccurrences(of: "Label: ", with: "") }
            else if l.hasPrefix("Title:") {
                let f = l.components(separatedBy: ", ")
                let title = String(f[0].dropFirst(7))
                let size = f.first(where: { $0.hasPrefix("Size:") }).map { String($0.dropFirst(6)) } ?? ""
                res.append(UpdateItem(name: title.isEmpty ? cur : title, size: size, restart: l.contains("Action: restart")))
            }
        }
        return res
    }

    func install() async {
        state = .installing
        let script = "do shell script \"/usr/sbin/softwareupdate -ia --agree-to-license 2>&1\" with administrator privileges"
        let (code, out) = await sh("/usr/bin/osascript", ["-e", script])
        if code == 0 { state = .done(out.lowercased().contains("restart") ? "Installed — restart to finish" : "All updates installed") }
        else { state = .failed(out.contains("-128") ? "Cancelled" : "Install failed — try System Settings") }
    }

    func openSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Software-Update-Settings.extension")!)
    }
}
