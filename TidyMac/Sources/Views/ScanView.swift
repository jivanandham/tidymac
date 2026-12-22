import SwiftUI

struct ScanView: View {
    @ObservedObject var viewModel: AppViewModel

    private var subtitle: String {
        let description = viewModel.profiles.first { $0.name == viewModel.selectedProfile }?.description ?? ""
        return description.isEmpty ? "Find files you can do without" : description
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Scan & clean", subtitle: subtitle) {
                ProfilePicker(viewModel: viewModel, selection: $viewModel.selectedProfile)
                    .fixedSize()
                    .disabled(viewModel.scan.isLoading)
                Button(viewModel.scan.value == nil ? "Scan" : "Scan again") { viewModel.runScan() }
                    .disabled(viewModel.scan.isLoading || viewModel.activity != nil)
                    .help("Scan with this profile (⌘R)")
            }
            Divider()
            FullDiskAccessNotice(viewModel: viewModel)

            if viewModel.scan.isLoading {
                ScanProgressView(viewModel: viewModel)
            } else if let result = viewModel.scan.value {
                if result.items.isEmpty {
                    EmptyState(title: "Nothing to clean", icon: "checkmark.seal",
                               message: "This profile found nothing worth removing. A deeper profile may find more.")
                } else {
                    ScanResultsView(viewModel: viewModel, result: result)
                }
            } else if let error = viewModel.scan.error {
                EmptyState(title: "The scan didn't finish", icon: "exclamationmark.triangle", message: error) {
                    Button("Scan again") { viewModel.runScan() }
                }
            } else {
                EmptyState(title: "Ready to scan", icon: "sparkles",
                           message: "Scanning only looks. You choose what goes, and can undo it for \(viewModel.undoWindow).") {
                    Button("Scan now") { viewModel.runScan() }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
    }
}

// MARK: - Progress

private struct ScanProgressView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        let progress = viewModel.scanProgress
        VStack(spacing: 14) {
            Text(formatBytes(progress?.bytesFound ?? 0))
                .font(.system(size: 40, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.default, value: progress?.bytesFound)
            Text("found so far").foregroundStyle(.secondary)

            if let progress = progress, progress.total > 0 {
                ProgressView(value: progress.fraction)
                    .accessibilityLabel("Scan progress")
            } else {
                ProgressView().progressViewStyle(.linear)
            }

            HStack {
                Text(progress?.phase.isEmpty == false ? "Checking \(progress?.phase ?? "")" : "Starting…")
                    .lineLimit(1)
                Spacer()
                if let start = viewModel.scanStarted {
                    Text(start, style: .timer).monospacedDigit()
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)

            Button("Stop scan") { viewModel.cancel(.scan) }
                .keyboardShortcut(.cancelAction)
                .padding(.top, 6)
        }
        .frame(width: 380)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Results

private enum ScanSort: String, CaseIterable, Identifiable {
    case size = "Size"
    case name = "Name"
    var id: String { rawValue }
}

private struct ScanResultsView: View {
    @ObservedObject var viewModel: AppViewModel
    let result: ScanResult
    @State private var search = ""
    @State private var sort = ScanSort.size
    @State private var confirmClean = false

    private var visible: [ScanItem] {
        let found = search.isEmpty ? result.items : result.items.filter { item in
            item.name.localizedCaseInsensitiveContains(search)
                || item.category.localizedCaseInsensitiveContains(search)
                || item.entries.contains { $0.path.localizedCaseInsensitiveContains(search) }
        }
        switch sort {
        case .size: return found.sorted { $0.sizeBytes > $1.sizeBytes }
        case .name: return found.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }

    var body: some View {
        let items = visible
        VStack(spacing: 0) {
            HStack(spacing: 24) {
                Stat(value: result.totalReclaimableFormatted, label: "Can be cleaned", icon: "externaldrive", color: TidyTheme.amber)
                Stat(value: result.totalFiles.formatted(), label: "Files", icon: "doc.on.doc")
                Spacer()
                Picker("Sort by", selection: $sort) {
                    ForEach(ScanSort.allCases) { Text($0.rawValue).tag($0) }
                }
                .fixedSize()
                Menu("Select") {
                    Button("Everything marked safe") { viewModel.selectSafeItems(of: result) }
                    Button("Everything") {
                        viewModel.selectedItems = Set(result.items.filter { $0.cleanable }.map { $0.id })
                    }
                    Button("Nothing") { viewModel.selectedItems = [] }
                }
                .fixedSize()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)

            if items.isEmpty {
                EmptyState(title: "No match", icon: "magnifyingglass", message: "Nothing in these results contains “\(search)”.") {
                    Button("Clear search") { search = "" }
                }
            } else {
                List {
                    section("Safe to remove", "Rebuilt automatically when needed", items.filter { $0.safety == "Safe" && !$0.reviewOnly })
                    section("Have a look first", "Usually fine, but worth checking", items.filter { $0.safety != "Safe" && !$0.reviewOnly })
                    section("Large files", "Your own files: remove them one by one", items.filter { $0.reviewOnly })
                    if !result.errors.isEmpty {
                        Section("Not everything could be checked") {
                            ForEach(Array(result.errors.enumerated()), id: \.offset) { _, line in
                                Text(line).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }

            ActionBar(summary: viewModel.selectedItems.isEmpty ? "Nothing selected" : "\(formatBytes(viewModel.selectedBytes)) selected",
                      detail: counted(viewModel.selectedFileCount, "item")) {
                Button("Clean selected…") { confirmClean = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.activity != nil || viewModel.selectedFileCount == 0)
            }
        }
        .searchable(text: $search, prompt: "Search results")
        .confirmationDialog("Clean \(counted(viewModel.selectedFileCount, "item")) (\(formatBytes(viewModel.selectedBytes)))?",
                            isPresented: $confirmClean) {
            Button("Move to undo area") { viewModel.runClean(permanently: false) }
            Button("Delete permanently", role: .destructive) { viewModel.runClean(permanently: true) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(confirmMessage)
        }
    }

    private var confirmMessage: String {
        var text = "In the undo area they can be put back for \(viewModel.undoWindow); the space is freed after that. Deleting permanently frees it now."
        if viewModel.selectionIncludesTools {
            text += "\n\nSome of the selection is cleaned by its own tool (such as simctl or docker) and can't be undone either way."
        }
        return text
    }

    @ViewBuilder
    private func section(_ title: String, _ hint: String, _ items: [ScanItem]) -> some View {
        if !items.isEmpty {
            Section {
                ForEach(items) { ScanItemRow(item: $0, viewModel: viewModel) }
            } header: {
                HStack {
                    Text(title).fontWeight(.semibold)
                    Text(hint).foregroundStyle(.secondary)
                    Spacer()
                    Text(formatBytes(items.reduce(UInt64(0)) { $0 + $1.sizeBytes })).monospacedDigit()
                }
            }
        }
    }
}

private struct ScanItemRow: View {
    let item: ScanItem
    @ObservedObject var viewModel: AppViewModel
    @State private var expanded = false

    var body: some View {
        if item.entries.isEmpty {
            summary
        } else {
            DisclosureGroup(isExpanded: $expanded) {
                ForEach(item.entries) { EntryRow(entry: $0, item: item, viewModel: viewModel) }
                if item.entryCount > item.entries.count {
                    Text("and \(counted(item.entryCount - item.entries.count, "smaller item"))")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } label: {
                summary
            }
        }
    }

    private var summary: some View {
        HStack(spacing: 12) {
            if item.cleanable {
                SelectionBox(id: item.id, name: item.name, selection: $viewModel.selectedItems)
            }
            Image(systemName: item.icon)
                .foregroundStyle(.secondary)
                .frame(width: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.name).fontWeight(.medium)
                    if item.safety == "Dangerous" { Tag("Careful", color: TidyTheme.coral) }
                }
                Text(item.reason).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                if let tool = item.toolAction {
                    Label("Runs “\(tool)”, can't be undone", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                }
                if item.hasSharedBlocks {
                    Text("Frees about \(item.reclaimableFormatted); the rest is shared with copies elsewhere")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(item.sizeFormatted).fontWeight(.medium).monospacedDigit()
                Text(counted(item.entryCount, "item")).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct EntryRow: View {
    let entry: ScanEntry
    let item: ScanItem
    @ObservedObject var viewModel: AppViewModel
    @State private var confirmRemove = false

    /// Ticked unless excluded; pointless while the whole item isn't selected.
    private var included: Binding<Bool> {
        Binding(
            get: { viewModel.selectedItems.contains(item.id) && !viewModel.excludedEntries.contains(entry.path) },
            set: { on in
                if !on {
                    viewModel.excludedEntries.insert(entry.path)
                    return
                }
                viewModel.excludedEntries.remove(entry.path)
                if !viewModel.selectedItems.contains(item.id) {
                    // Picking one entry of an unselected item means only that entry.
                    viewModel.excludedEntries.formUnion(item.entries.map { $0.path }.filter { $0 != entry.path })
                    viewModel.selectedItems.insert(item.id)
                }
            }
        )
    }

    /// Entries beyond the listed ones can't be excluded, so single picks need the full list.
    private var canPick: Bool {
        viewModel.selectedItems.contains(item.id) || item.entryCount == item.entries.count
    }

    var body: some View {
        HStack(spacing: 10) {
            if item.cleanable {
                Toggle(entry.name, isOn: included)
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .disabled(!canPick)
            }
            PathLabel(path: entry.path, name: entry.name)
            Spacer()
            Text(entry.sizeFormatted).foregroundStyle(.secondary).monospacedDigit()
            ShowInFinderButton(path: entry.path)
            if item.reviewOnly {
                Button("Remove…") { confirmRemove = true }
                    .controlSize(.small)
                    .disabled(viewModel.activity != nil)
            }
        }
        .confirmationDialog("Remove “\(entry.name)” (\(entry.sizeFormatted))?", isPresented: $confirmRemove) {
            Button("Move to undo area") { viewModel.removeFiles([entry.path], label: "large file") }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can put it back from History for \(viewModel.undoWindow).")
        }
    }
}
