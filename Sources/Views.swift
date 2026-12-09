import SwiftUI
import AppKit

enum AppTab: String, CaseIterable {
    case boost = "Boost", clean = "Clean", startup = "Startup", update = "Update"
    var icon: String {
        switch self {
        case .boost: return "bolt.fill"
        case .clean: return "sparkles"
        case .startup: return "power"
        case .update: return "arrow.down.circle.fill"
        }
    }
    var tint: Color {
        switch self {
        case .boost: return .indigo
        case .clean: return .cyan
        case .startup: return .orange
        case .update: return .green
        }
    }
}

struct RootView: View {
    @StateObject private var cleaner = Cleaner()
    @StateObject private var startup = Startup()
    @StateObject private var updater = Updater()
    @State private var tab: AppTab = .boost

    var body: some View {
        ZStack {
            VisualEffect().ignoresSafeArea()
            LinearGradient(colors: [tab.tint.opacity(0.28), .purple.opacity(0.14)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea().animation(.easeInOut(duration: 0.5), value: tab)
            VStack(spacing: 0) {
                Group {
                    switch tab {
                    case .boost: BoostView()
                    case .clean: CleanView()
                    case .startup: StartupView()
                    case .update: UpdateView()
                    }
                }
                .padding(.top, 34).transition(.opacity)
                Spacer(minLength: 0)
                TabBar(tab: $tab)
            }
        }
        .environmentObject(cleaner).environmentObject(startup).environmentObject(updater)
        .background(WindowStyler())
        .frame(width: 420, height: 720)
        .preferredColorScheme(.dark)
    }
}

struct TabBar: View {
    @Binding var tab: AppTab
    @Namespace private var ns
    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases, id: \.self) { t in
                Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { tab = t } } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon).font(.system(size: 16, weight: .semibold))
                        Text(t.rawValue).font(.system(size: 10, weight: .medium))
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                    .foregroundStyle(tab == t ? Color.white : Color.secondary)
                    .background {
                        if tab == t {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(t.tint.opacity(0.55)).matchedGeometryEffect(id: "sel", in: ns)
                        }
                    }
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
        .padding(6)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.16)))
        .padding(EdgeInsets(top: 8, leading: 20, bottom: 16, trailing: 20))
    }
}

struct PageHeader: View {
    let title: String, sub: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 26, weight: .bold, design: .rounded))
            Text(sub).font(.callout).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Pill: ButtonStyle {
    var tint: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
            .padding(.vertical, 13).frame(maxWidth: .infinity)
            .background(LinearGradient(colors: [tint, tint.opacity(0.65)], startPoint: .top, endPoint: .bottom), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.3)))
            .shadow(color: tint.opacity(0.45), radius: 12, y: 4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct IconChip: View {
    let name: String, tint: Color
    var body: some View {
        Image(systemName: name).font(.system(size: 13, weight: .semibold)).frame(width: 30, height: 30)
            .background(tint.opacity(0.25), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

// MARK: Clean

struct CleanView: View {
    @EnvironmentObject var c: Cleaner
    @State private var spin = false
    var busy: Bool { c.scanning || c.cleaning }
    var total: Int64 { c.items.filter(\.on).reduce(0) { $0 + $1.bytes } }

    var body: some View {
        VStack(spacing: 14) {
            PageHeader(title: "Clean", sub: "Caches, logs and leftovers")
            Glass {
                HStack(spacing: 18) {
                    ZStack {
                        Circle().stroke(.white.opacity(0.1), lineWidth: 9)
                        Circle().trim(from: 0, to: busy ? 0.25 : 1)
                            .stroke(LinearGradient(colors: [.cyan, .blue], startPoint: .top, endPoint: .bottom),
                                    style: StrokeStyle(lineWidth: 9, lineCap: .round))
                            .rotationEffect(.degrees(spin ? 360 : 0))
                        Image(systemName: "sparkles").font(.title2)
                    }.frame(width: 76, height: 76)
                    VStack(alignment: .leading, spacing: 3) {
                        Caption(text: busy ? "WORKING…" : "READY TO CLEAN")
                        Text(fmt(total)).font(.system(size: 30, weight: .bold, design: .rounded))
                            .contentTransition(.numericText()).animation(.easeOut, value: total)
                        if let f = c.lastFreed, !busy {
                            Text("Freed \(fmt(f)) last run").font(.caption).foregroundStyle(.green)
                        }
                    }
                    Spacer()
                }
            }
            Glass {
                VStack(spacing: 12) {
                    ForEach($c.items) { $it in
                        HStack(spacing: 12) {
                            IconChip(name: it.icon, tint: .cyan)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(it.title)
                                Text(fmt(it.bytes)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("", isOn: $it.on).toggleStyle(.switch).labelsHidden().controlSize(.small)
                        }
                    }
                }
            }
            Button { Task { await c.clean() } } label: { Label("Clean \(fmt(total))", systemImage: "wand.and.stars") }
                .buttonStyle(Pill(tint: .cyan)).disabled(busy || total == 0).opacity(busy || total == 0 ? 0.5 : 1)
            Button("Rescan") { Task { await c.scan() } }.buttonStyle(.plain).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 22)
        .onChange(of: busy) { b in
            if b { withAnimation(.linear(duration: 1).repeatForever(autoreverses: false)) { spin = true } }
            else { withAnimation(nil) { spin = false } }
        }
    }
}

// MARK: Startup

struct StartupView: View {
    @EnvironmentObject var s: Startup
    var body: some View {
        VStack(spacing: 14) {
            PageHeader(title: "Startup", sub: "Background tasks and login items")
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    Glass {
                        VStack(alignment: .leading, spacing: 12) {
                            Caption(text: "BACKGROUND TASKS (\(s.agents.count))")
                            if s.agents.isEmpty { Text("No third-party launch agents").font(.callout).foregroundStyle(.secondary) }
                            ForEach(s.agents) { a in
                                HStack(spacing: 12) {
                                    IconChip(name: "gearshape.2", tint: .orange)
                                    VStack(alignment: .leading, spacing: 1) {
                                        HStack(spacing: 5) {
                                            Text(a.name).lineLimit(1)
                                            if a.running { Circle().fill(.green).frame(width: 6, height: 6) }
                                        }
                                        Text(a.scope).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Toggle("", isOn: Binding(get: { a.enabled }, set: { _ in Task { await s.toggle(a) } }))
                                        .toggleStyle(.switch).labelsHidden().controlSize(.small)
                                }
                            }
                        }
                    }
                    Glass {
                        VStack(alignment: .leading, spacing: 12) {
                            Caption(text: "LOGIN ITEMS (\(s.logins.count))")
                            if s.loginsBlocked {
                                Text("Allow Focus Boost under Privacy & Security → Automation to list these.")
                                    .font(.callout).foregroundStyle(.secondary)
                            } else if s.logins.isEmpty { Text("None").font(.callout).foregroundStyle(.secondary) }
                            ForEach(s.logins, id: \.self) { n in
                                HStack {
                                    IconChip(name: "person.crop.circle", tint: .orange); Text(n); Spacer()
                                    Button("Remove") { Task { await s.removeLogin(n) } }.buttonStyle(.borderless).font(.caption)
                                }
                            }
                            Divider().opacity(0.3)
                            Toggle("Open Focus Boost at login", isOn: Binding(get: { s.launchAtLogin }, set: { s.setLaunchAtLogin($0) }))
                                .toggleStyle(.switch).controlSize(.small)
                            Button("Open Login Items settings…") {
                                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!)
                            }.buttonStyle(.borderless).font(.caption)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 22).task { await s.load() }
    }
}

// MARK: Update

struct UpdateView: View {
    @EnvironmentObject var u: Updater
    var info: (String, String, String, Color) {
        switch u.state {
        case .idle: return ("arrow.triangle.2.circlepath", "Check for updates", "macOS \(u.version)", .blue)
        case .checking: return ("magnifyingglass", "Checking…", "Contacting Apple", .blue)
        case .upToDate: return ("checkmark.seal.fill", "You're up to date", "macOS \(u.version)", .green)
        case .available: return ("arrow.down.circle.fill", "\(u.items.count) update\(u.items.count == 1 ? "" : "s") available", "Ready to install", .orange)
        case .installing: return ("arrow.triangle.2.circlepath", "Installing…", "Keep your Mac awake and plugged in", .blue)
        case .done(let m): return ("checkmark.circle.fill", m, "", .green)
        case .failed(let m): return ("exclamationmark.triangle.fill", "Something went wrong", m, .red)
        }
    }
    var busy: Bool { if case .checking = u.state { return true }; if case .installing = u.state { return true }; return false }
    var canInstall: Bool { if case .available = u.state { return true }; return false }

    var body: some View {
        VStack(spacing: 14) {
            PageHeader(title: "Update", sub: "Keep macOS current in one tap")
            Glass {
                VStack(spacing: 10) {
                    ZStack {
                        if busy { ProgressView().controlSize(.large) }
                        else { Image(systemName: info.0).symbolRenderingMode(.hierarchical).font(.system(size: 40)).foregroundStyle(info.3) }
                    }.frame(height: 56)
                    Text(info.1).font(.system(size: 20, weight: .semibold, design: .rounded))
                    Text(info.2).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity)
            }
            if !u.items.isEmpty {
                Glass {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(u.items) { i in
                            HStack(spacing: 12) {
                                IconChip(name: "shippingbox", tint: .green)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(i.name).lineLimit(2)
                                    Text([i.size, i.restart ? "Restart required" : ""].filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            Button {
                Task { if canInstall { await u.install() } else { await u.check() } }
            } label: {
                Label(canInstall ? "Install all updates" : "Check for updates",
                      systemImage: canInstall ? "arrow.down.circle" : "arrow.clockwise")
            }
            .buttonStyle(Pill(tint: .green)).disabled(busy).opacity(busy ? 0.5 : 1)
            Button("Open Software Update…") { u.openSettings() }.buttonStyle(.plain).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 22).task { await u.check() }
    }
}
