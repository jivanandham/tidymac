import SwiftUI

struct DashboardView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Overview", subtitle: "What fills your disk, and what can go") {
                RefreshButton(isLoading: viewModel.categories.isLoading, label: "Measure again") {
                    viewModel.refreshStorage()
                }
            }
            Divider()
            FullDiskAccessNotice(viewModel: viewModel)
            ScrollView {
                VStack(spacing: 16) {
                    StorageCard(viewModel: viewModel)
                    HStack(alignment: .top, spacing: 16) {
                        ScanCard(viewModel: viewModel)
                        UndoAreaCard(viewModel: viewModel)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    ShortcutsCard(viewModel: viewModel)
                }
                .padding(20)
            }
        }
    }
}

// MARK: - Storage

struct StorageSegment: Identifiable, Equatable {
    var id: String { name }
    let name: String
    let size: UInt64
    let color: Color
    var path: String?

    /// The biggest folders by size, the rest summed up, and what the folders don't
    /// explain (macOS, other users, snapshots). Together they equal `used`.
    static func breakdown(used: UInt64, categories: [DiskCategory], limit: Int = 6) -> [StorageSegment] {
        let sorted = categories.filter { $0.size > 0 }.sorted { $0.size > $1.size }
        var segments: [StorageSegment] = []
        var explained: UInt64 = 0
        for (index, category) in sorted.prefix(limit).enumerated() {
            segments.append(StorageSegment(
                name: category.name, size: category.size,
                color: TidyTheme.series[index % TidyTheme.series.count], path: category.path
            ))
            explained += category.size
        }
        let rest = sorted.dropFirst(limit).reduce(UInt64(0)) { $0 + $1.size }
        if rest > 0 {
            segments.append(StorageSegment(name: "Other folders", size: rest, color: Color.gray.opacity(0.85)))
            explained += rest
        }
        if used > explained {
            segments.append(StorageSegment(name: "macOS and the rest", size: used - explained, color: Color.primary.opacity(0.3)))
        }
        return segments
    }
}

private struct StorageCard: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let volume = viewModel.volume {
                let segments = StorageSegment.breakdown(used: volume.used, categories: viewModel.categories.value ?? [])
                HStack(alignment: .firstTextBaseline) {
                    Text("\(formatBytes(volume.available)) available")
                        .font(.title2)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                    Text("of \(formatBytes(volume.total))").foregroundStyle(.secondary)
                    Spacer()
                    Text("\(volume.usedPercentage)% used")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    if volume.usedFraction > 0.9 {
                        Label("Almost full", systemImage: "exclamationmark.triangle.fill")
                            .symbolRenderingMode(.multicolor)
                            .help("macOS needs free space for updates and virtual memory.")
                    }
                }
                StorageBar(segments: segments, total: volume.total)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Storage")
                    .accessibilityValue("\(volume.usedPercentage)% used")

                if viewModel.categories.value != nil {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 16)], alignment: .leading, spacing: 8) {
                        ForEach(segments) { segment in
                            StorageLegendRow(segment: segment) { path in
                                viewModel.selectedTab = .diskMap
                                viewModel.openDiskMap(path: path)
                            }
                        }
                        StorageLegendRow(segment: StorageSegment(
                            name: "Available", size: volume.available, color: StorageBar.trackColor
                        )) { _ in }
                    }
                } else if let error = viewModel.categories.error {
                    HStack {
                        Text("Folder sizes are missing: \(error)").foregroundStyle(.secondary)
                        Button("Try again") { viewModel.refreshStorage() }
                    }
                } else {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Measuring folders…").foregroundStyle(.secondary)
                    }
                }
            } else {
                LoadingState(message: "Reading the disk…").frame(height: 120)
            }
        }
        .card()
    }
}

struct StorageBar: View {
    /// The empty part of the bar: free space. Also its swatch in the legend.
    static let trackColor = Color.primary.opacity(0.08)

    let segments: [StorageSegment]
    let total: UInt64

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(segments) { segment in
                    Rectangle()
                        .fill(segment.color)
                        .frame(width: max(2, width(segment.size, in: geo.size.width)))
                        .help("\(segment.name): \(formatBytes(segment.size))")
                }
                Spacer(minLength: 0)
            }
            .frame(width: geo.size.width, alignment: .leading)
            .background(Self.trackColor)
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .frame(height: 22)
    }

    private func width(_ size: UInt64, in available: CGFloat) -> CGFloat {
        guard total > 0 else { return 0 }
        let gaps = CGFloat(segments.count) * 2
        return max(0, available - gaps) * CGFloat(Double(size) / Double(total))
    }
}

private struct StorageLegendRow: View {
    let segment: StorageSegment
    let onOpen: (String) -> Void

    var body: some View {
        if let path = segment.path {
            Button { onOpen(path) } label: { row }
                .buttonStyle(.plain)
                .help("Open \(segment.name) in the disk map")
                .contextMenu {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                    }
                }
        } else {
            row
        }
    }

    private var row: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 3).fill(segment.color).frame(width: 11, height: 11)
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.primary.opacity(0.25), lineWidth: 0.5))
            Text(segment.name).lineLimit(1)
            Spacer(minLength: 4)
            Text(formatBytes(segment.size)).foregroundStyle(.secondary).monospacedDigit()
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Cards

private struct ScanCard: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Clean up").font(.headline)
            if viewModel.scan.isLoading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Scanning…").foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button("Show progress") { viewModel.selectedTab = .scan }
            } else if let scan = viewModel.scan.value {
                Text(scan.totalReclaimable > 0
                    ? "\(scan.totalReclaimableFormatted) can be cleaned"
                    : "Nothing to clean right now")
                    .font(.title3).fontWeight(.semibold)
                Text("Found by the \(ProfileInfo.title(for: scan.profile).lowercased()) profile")
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Button("Review results") { viewModel.selectedTab = .scan }
                    .buttonStyle(.borderedProminent)
            } else {
                Text("Find caches, logs, build output and old project files. You review everything before it goes.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let date = viewModel.lastScanDate {
                    Text("Last scan \(Dates.relative(date))").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                HStack {
                    ProfilePicker(viewModel: viewModel, selection: $viewModel.selectedProfile)
                        .labelsHidden()
                        .fixedSize()
                        .accessibilityLabel("Profile")
                    Button("Scan now") {
                        viewModel.selectedTab = .scan
                        viewModel.runScan()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.activity != nil)
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .card()
    }
}

private struct UndoAreaCard: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Undo area").font(.headline)
            if let staging = viewModel.staging, staging.sessionCount > 0 {
                Text("\(formatBytes(staging.totalSize)) kept so you can change your mind")
                    .font(.title3).fontWeight(.semibold)
                Text("From \(counted(staging.sessionCount, "clean")). The space is freed after \(viewModel.undoWindow).")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Empty. What you clean waits here for \(viewModel.undoWindow) before it's deleted for good.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button("Open history") { viewModel.selectedTab = .history }
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .card()
    }
}

private struct ShortcutsCard: View {
    @ObservedObject var viewModel: AppViewModel

    private let items: [(page: SidebarItem, hint: String)] = [
        (.apps, "Uninstall apps fully"),
        (.leftovers, "Data of apps you deleted"),
        (.duplicates, "Files you have twice"),
        (.startup, "What runs when you log in"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Look closer").font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 12)], spacing: 12) {
                ForEach(items, id: \.page) { item in
                    Button { viewModel.selectedTab = item.page } label: {
                        HStack(spacing: 10) {
                            Image(systemName: item.page.icon).font(.title3).frame(width: 26)
                                .foregroundStyle(.tint)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.page.rawValue).fontWeight(.medium)
                                Text(item.hint).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .background(TidyTheme.cardBackground, in: RoundedRectangle(cornerRadius: 8))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .card()
    }
}
