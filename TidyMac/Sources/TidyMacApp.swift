import SwiftUI
#if canImport(Sparkle)
import Sparkle
#endif

@main
struct TidyMacApp: App {
    static let mainWindow = "main"

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    /// One model shared by the main window, the menu bar extra and Settings.
    @StateObject private var model = AppViewModel()
    @AppStorage("showMenuBarExtra") private var showMenuBarExtra = true

    #if canImport(Sparkle)
    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil
    )
    #endif

    var body: some Scene {
        Window("TidyMac", id: Self.mainWindow) {
            ContentView(viewModel: model)
                .frame(minWidth: 920, minHeight: 600)
                .appAccent()
        }
        .windowToolbarStyle(.unified)
        // Keep the window at least as big as the content's minimum size;
        // otherwise a smaller window clips the top and bottom of every page.
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1120, height: 740)
        .commands {
            #if canImport(Sparkle)
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { updaterController.checkForUpdates(nil) }
            }
            #endif
            CommandMenu("Go") {
                ForEach(SidebarItem.sections.flatMap { $0.items }) { item in
                    Button(item.rawValue) { model.selectedTab = item }
                        .keyboardShortcut(item.shortcut)
                }
                Divider()
                Button("Refresh page") { model.refreshCurrentPage() }
                    .keyboardShortcut("r")
            }
        }

        Settings {
            SettingsView(viewModel: model)
                .appAccent()
        }

        MenuBarExtra("TidyMac", systemImage: "leaf", isInserted: $showMenuBarExtra) {
            MenuBarContent(viewModel: model)
                .appAccent()
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        // Local file logging only: TidyMac makes no network connections.
        TidyMacBridge.shared.initObservability(verbose: false)
    }

    /// The menu bar item keeps working without the window.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

/// Popover in the menu bar: free space, last scheduled report, quick actions.
struct MenuBarContent: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let volume = viewModel.volume {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(formatBytes(volume.available)) available").font(.headline)
                    ProgressView(value: volume.usedFraction)
                        .accessibilityLabel("Disk")
                        .accessibilityValue("\(volume.usedPercentage)% used")
                    Text("of \(formatBytes(volume.total))").font(.caption).foregroundStyle(.secondary)
                }
            }
            if let report = viewModel.schedule?.latestReport {
                Text("\(formatBytes(report.totalReclaimable)) could be cleaned, says the last scheduled report")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    show(.scan)
                    viewModel.runScan()
                } label: {
                    Label("Scan now", systemImage: "sparkles")
                }
                .disabled(viewModel.scan.isLoading || viewModel.activity != nil)
                Button { show(.diskMap) } label: { Label("Open disk map", systemImage: "square.grid.3x3.square") }
                Button { show(nil) } label: { Label("Open TidyMac", systemImage: "macwindow") }
            }
            Divider()
            Button("Quit TidyMac") { NSApp.terminate(nil) }
        }
        .buttonStyle(.plain)
        .padding(14)
        .frame(width: 260, alignment: .leading)
        .onAppear {
            viewModel.refreshTotals()
            viewModel.loadSchedule()
        }
    }

    private func show(_ page: SidebarItem?) {
        if let page = page { viewModel.selectedTab = page }
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: TidyMacApp.mainWindow)
    }
}
