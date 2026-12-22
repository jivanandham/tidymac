import SwiftUI

enum SidebarItem: String, CaseIterable, Identifiable {
    case dashboard = "Overview"
    case scan = "Scan & clean"
    case leftovers = "Leftovers"
    case duplicates = "Duplicates"
    case docker = "Docker"
    case diskMap = "Disk map"
    case apps = "Applications"
    case startup = "Startup items"
    case privacy = "Privacy"
    case history = "History"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .dashboard: return "gauge.with.dots.needle.33percent"
        case .scan: return "sparkles"
        case .leftovers: return "puzzlepiece.extension"
        case .duplicates: return "doc.on.doc"
        case .docker: return "shippingbox"
        case .diskMap: return "square.grid.3x3.square"
        case .apps: return "square.stack.3d.up"
        case .startup: return "bolt.circle"
        case .privacy: return "lock.shield"
        case .history: return "clock.arrow.circlepath"
        }
    }

    /// Sidebar order; also the order of ⌘1…⌘9, ⌘0.
    static let sections: [(title: String?, items: [SidebarItem])] = [
        (nil, [.dashboard]),
        ("Clean up", [.scan, .leftovers, .duplicates, .docker]),
        ("Explore", [.diskMap, .apps]),
        ("System", [.startup, .privacy]),
        ("Undo", [.history]),
    ]

    var shortcut: KeyEquivalent {
        let index = SidebarItem.sections.flatMap { $0.items }.firstIndex(of: self) ?? 0
        return KeyEquivalent(Character("\((index + 1) % 10)"))
    }
}

struct ContentView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        NavigationSplitView {
            SidebarView(viewModel: viewModel)
                .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
        } detail: {
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .overlay(alignment: .bottom) { activityBanner }
        }
        .navigationTitle(viewModel.selectedTab.rawValue)
        .sheet(item: $viewModel.outcome) { OutcomeSheet(outcome: $0, viewModel: viewModel) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // The user may just have come back from System Settings.
            viewModel.checkFullDiskAccess()
        }
    }

    @ViewBuilder
    private var page: some View {
        switch viewModel.selectedTab {
        case .dashboard: DashboardView(viewModel: viewModel)
        case .scan: ScanView(viewModel: viewModel)
        case .diskMap: DiskMapView(viewModel: viewModel)
        case .apps: AppsView(viewModel: viewModel)
        case .leftovers: LeftoversView(viewModel: viewModel)
        case .duplicates: DuplicatesView(viewModel: viewModel)
        case .startup: StartupView(viewModel: viewModel)
        case .privacy: PrivacyView(viewModel: viewModel)
        case .docker: DockerView(viewModel: viewModel)
        case .history: HistoryView(viewModel: viewModel)
        }
    }

    @ViewBuilder
    private var activityBanner: some View {
        if let activity = viewModel.activity {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text(activity)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .shadow(radius: 8, y: 2)
            .padding(.bottom, 64)
            .accessibilityElement(children: .combine)
        }
    }
}

struct SidebarView: View {
    @ObservedObject var viewModel: AppViewModel
    private let version = TidyMacBridge.shared.version()

    /// A list may deselect; a page is always shown.
    private var selection: Binding<SidebarItem?> {
        Binding(
            get: { viewModel.selectedTab },
            set: { if let item = $0 { viewModel.selectedTab = item } }
        )
    }

    var body: some View {
        List(selection: selection) {
            ForEach(Array(SidebarItem.sections.enumerated()), id: \.offset) { _, section in
                if let title = section.title {
                    Section(title) { rows(section.items) }
                } else {
                    rows(section.items)
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 6) {
                Image(systemName: "leaf.fill").foregroundStyle(TidyTheme.emerald).accessibilityHidden(true)
                Text("TidyMac \(version)")
                Spacer()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }

    private func rows(_ items: [SidebarItem]) -> some View {
        ForEach(items) { item in
            Label(item.rawValue, systemImage: item.icon)
                .badge(badge(for: item))
                .tag(item)
        }
    }

    private func badge(for item: SidebarItem) -> Text? {
        switch item {
        case .scan:
            guard let scan = viewModel.scan.value, scan.totalReclaimable > 0 else { return nil }
            return Text(scan.totalReclaimableFormatted)
        case .leftovers:
            guard let groups = viewModel.orphans.value, !groups.isEmpty else { return nil }
            return Text("\(groups.count)")
        case .startup:
            let missing = (viewModel.startup.value ?? []).filter { $0.programMissing && $0.enabled }.count
            return missing > 0 ? Text("\(missing)") : nil
        case .history:
            guard let staging = viewModel.staging, staging.totalSize > 0 else { return nil }
            return Text(formatBytes(staging.totalSize))
        default:
            return nil
        }
    }
}
