import SwiftUI

struct AppsView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var search = ""
    @State private var sort = AppSort.size
    @State private var selection: AppInfo.ID?

    enum AppSort: String, CaseIterable, Identifiable {
        case size = "Size"
        case name = "Name"
        case lastOpened = "Least recently opened"
        var id: String { rawValue }

        func sorted(_ apps: [AppInfo]) -> [AppInfo] {
            switch self {
            case .size: return apps.sorted { $0.totalSize > $1.totalSize }
            case .name: return apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            case .lastOpened:
                // Unknown dates say nothing about use, so they go last.
                return apps.sorted { ($0.lastOpenedDate ?? .distantFuture) < ($1.lastOpenedDate ?? .distantFuture) }
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Applications", subtitle: "Uninstall apps together with the data they leave behind") {
                Picker("Sort by", selection: $sort) {
                    ForEach(AppSort.allCases) { Text($0.rawValue).tag($0) }
                }
                .fixedSize()
                RefreshButton(isLoading: viewModel.apps.isLoading, label: "Reload applications") { viewModel.loadApps() }
            }
            Divider()
            FullDiskAccessNotice(viewModel: viewModel)
            LoadableContent(state: viewModel.apps, loading: "Measuring applications…", retry: viewModel.loadApps) { apps in
                let shown = sort.sorted(search.isEmpty ? apps : apps.filter {
                    $0.name.localizedCaseInsensitiveContains(search)
                        || ($0.bundleId ?? "").localizedCaseInsensitiveContains(search)
                })
                HSplitView {
                    Group {
                        if shown.isEmpty {
                            EmptyState(title: "No match", icon: "magnifyingglass", message: "No application contains “\(search)”.")
                        } else {
                            List(shown, selection: $selection) { AppRow(app: $0) }
                                .listStyle(.inset)
                        }
                    }
                    .frame(minWidth: 320, idealWidth: 420, maxWidth: .infinity, maxHeight: .infinity)

                    Group {
                        if let app = apps.first(where: { $0.id == selection }) {
                            AppDetailView(app: app, viewModel: viewModel).id(app.id)
                        } else {
                            EmptyState(title: "Choose an application", icon: "square.stack.3d.up",
                                       message: "\(counted(apps.count, "application")), \(formatBytes(apps.reduce(UInt64(0)) { $0 + $1.totalSize })) in total")
                        }
                    }
                    .frame(minWidth: 340, idealWidth: 440, maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .searchable(text: $search, prompt: "Search applications")
        .onAppear { if viewModel.apps.isIdle { viewModel.loadApps() } }
    }
}

extension AppInfo {
    var lastOpenedDate: Date? { Dates.parse(lastOpened) }
}

private struct AppRow: View {
    let app: AppInfo

    var body: some View {
        HStack(spacing: 10) {
            AppIcon(path: app.path)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.name).fontWeight(.medium).lineLimit(1)
                Text(app.lastOpenedDate.map { "Opened \(Dates.relative($0))" } ?? app.source)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(app.totalSizeFormatted).monospacedDigit().foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }
}

private struct AppDetailView: View {
    let app: AppInfo
    @ObservedObject var viewModel: AppViewModel
    @State private var confirmCaches = false
    @State private var showUninstall = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    AppIcon(path: app.path, size: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.name).font(.title2).fontWeight(.semibold)
                        Text([app.version.map { "Version \($0)" }, app.source].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    ShowInFinderButton(path: app.path)
                }

                HStack(spacing: 24) {
                    Stat(value: app.appSizeFormatted, label: "Application")
                    Stat(value: app.leftoversFormatted, label: "Its data")
                    if let date = app.lastOpenedDate {
                        Stat(value: Dates.relative(date), label: "Last opened")
                    }
                }

                if app.isApple {
                    Label("Part of macOS, so it stays", systemImage: "apple.logo").foregroundStyle(.secondary)
                } else {
                    HStack {
                        Button("Uninstall…") {
                            viewModel.loadInstallInfo(app: app)
                            showUninstall = true
                        }
                        .buttonStyle(.borderedProminent)
                        if app.regenerableSize > 0 {
                            Button("Clear caches (\(formatBytes(app.regenerableSize)))…") { confirmCaches = true }
                                .help("Keeps settings and documents")
                        }
                    }
                    .disabled(viewModel.activity != nil)
                }

                if !app.associatedFiles.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Data").font(.headline)
                        ForEach(app.associatedFiles) { AssociatedFileRow(file: $0) }
                    }
                }

                if let id = app.bundleId {
                    LabeledContent("Identifier", value: id)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            .padding(20)
        }
        .confirmationDialog("Clear the caches of \(app.name)?", isPresented: $confirmCaches) {
            Button("Clear caches") { viewModel.cleanAppCaches(app: app) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Removes caches, logs, crash reports and remembered window positions. Settings, documents and the app stay. Files the running app uses are skipped.")
        }
        .sheet(isPresented: $showUninstall) {
            UninstallSheet(app: app, viewModel: viewModel)
        }
    }
}

struct AssociatedFileRow: View {
    let file: AssociatedFileInfo

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(file.kind)
                    if file.needsConfirmation {
                        Tag("Only the name matches", color: TidyTheme.amber)
                    }
                }
                Text((file.path as NSString).abbreviatingWithTildeInPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(file.path)
            }
            Spacer()
            Text(file.sizeFormatted).foregroundStyle(.secondary).monospacedDigit()
            ShowInFinderButton(path: file.path)
        }
        .padding(.vertical, 2)
    }

    private var icon: String {
        switch file.kind {
        case "Cache": return "archivebox"
        case "App Support": return "folder"
        case "Preferences": return "gearshape"
        case "Saved State": return "macwindow"
        case "Container", "Group Container": return "shippingbox"
        case "Logs", "Crash Reports": return "doc.text"
        case "Cookies", "HTTP Storage", "WebKit Data": return "globe"
        case "Launch Agent": return "bolt.circle"
        default: return "doc"
        }
    }
}

/// Review exactly what an uninstall removes before doing it.
private struct UninstallSheet: View {
    let app: AppInfo
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<String> = []

    private var info: InstallInfoResult? { viewModel.installInfo[app.path] }

    private var files: [AssociatedFileInfo] {
        let known = Set(app.associatedFiles.map { $0.path })
        return app.associatedFiles + (info?.brewZap ?? []).filter { !known.contains($0.path) }
    }

    private var selectedSize: UInt64 {
        files.filter { selected.contains($0.path) }.reduce(app.appSize) { $0 + $1.size }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                AppIcon(path: app.path, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Uninstall \(app.name)?").font(.title2).fontWeight(.semibold)
                    Text("Goes to the undo area. You can put it back for \(viewModel.undoWindow).")
                        .foregroundStyle(.secondary)
                }
            }

            List {
                Section("Application") {
                    HStack {
                        PathLabel(path: app.path)
                        Spacer()
                        Text(app.appSizeFormatted).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                if !files.isEmpty {
                    Section("Its data") {
                        ForEach(files) { file in
                            HStack {
                                SelectionBox(id: file.path, name: file.kind, selection: $selected)
                                AssociatedFileRow(file: file)
                            }
                        }
                    }
                }
                if let info = info, info.brewCask != nil || !info.receipts.isEmpty {
                    Section("Installer") {
                        if let cask = info.brewCask {
                            Text("Installed with Homebrew. To make Homebrew forget it, run: brew uninstall --cask \(cask)")
                                .font(.caption).textSelection(.enabled)
                        }
                        ForEach(info.receipts) { receipt in
                            Text("Package \(receipt.pkgId) installed \(counted(receipt.fileCount, "file")). To forget its receipt, run: \(receipt.forgetCommand)")
                                .font(.caption).textSelection(.enabled)
                        }
                    }
                }
            }
            .frame(minHeight: 260)

            if files.contains(where: { $0.needsConfirmation }) {
                Text("Items that only match by name start unticked. Tick them if they belong to \(app.name).")
                    .font(.caption).foregroundStyle(.secondary)
            }

            HStack {
                Text("\(formatBytes(selectedSize)) selected").foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Uninstall \(app.name)") {
                    let includeNames = files.contains { $0.needsConfirmation && selected.contains($0.path) }
                    viewModel.uninstallApp(app: app, includeNameMatches: includeNames, onlyPaths: Array(selected))
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 620, height: 560)
        .onAppear { selectCertain(files) }
        .onChange(of: info?.brewZap.count ?? 0) { _, _ in selectCertain(info?.brewZap ?? []) }
    }

    private func selectCertain(_ files: [AssociatedFileInfo]) {
        selected.formUnion(files.filter { !$0.needsConfirmation }.map { $0.path })
    }
}
