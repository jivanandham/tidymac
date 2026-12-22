import SwiftUI

/// Disk map (squarified treemap) plus the "System Data" explainer.
struct DiskMapView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var hovered: String?
    @State private var showSystemData = false

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Disk map", subtitle: "Bigger tiles take more space. Click a folder to look inside.") {
                Button("What is System Data?") {
                    showSystemData = true
                    viewModel.loadSystemData()
                }
                Button("Choose folder…") {
                    if let url = viewModel.chooseFolder(prompt: "Map") { viewModel.openDiskMap(path: url.path) }
                }
                .disabled(viewModel.diskTree.isLoading)
                RefreshButton(isLoading: viewModel.diskTree.isLoading, label: "Measure again") { viewModel.refreshCurrentPage() }
            }
            Divider()
            if viewModel.diskTree.isIdle {
                EmptyState(title: "See where your space went", icon: "square.grid.3x3.square",
                           message: "Measuring a home folder can take a minute.") {
                    Button("Map home folder") { viewModel.openDiskMap() }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                LoadableContent(
                    state: viewModel.diskTree,
                    loading: "Measuring folders…",
                    onCancel: { viewModel.cancel(.diskMap) },
                    retry: viewModel.reloadDiskMap
                ) { tree in
                    map(tree)
                }
            }
        }
        .sheet(isPresented: $showSystemData) {
            SystemDataSheet(viewModel: viewModel)
        }
    }

    private func map(_ tree: DiskNode) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(Array(viewModel.diskMapTrail.enumerated()), id: \.offset) { index, path in
                    Button(folderName(path)) { viewModel.drillUp(to: index) }
                        .buttonStyle(.link)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                }
                Text(folderName(tree.path)).fontWeight(.semibold)
                Text(formatBytes(tree.size)).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                if viewModel.diskTree.isLoading {
                    Text("Measuring…").foregroundStyle(.secondary)
                    Button("Cancel") { viewModel.cancel(.diskMap) }.controlSize(.small)
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .help(tree.path)

            if tree.children.isEmpty {
                EmptyState(title: "Nothing in here", icon: "folder", message: "This folder is empty, or macOS doesn't let TidyMac look inside.")
            } else {
                HSplitView {
                    TreemapView(nodes: tree.children, hovered: $hovered) { viewModel.drillDown(into: $0) }
                        .padding(12)
                        .frame(minWidth: 340, maxWidth: .infinity)
                    List(tree.children) { row($0, total: tree.size) }
                        .listStyle(.inset)
                        .frame(minWidth: 260, idealWidth: 300, maxWidth: 420)
                }
                .disabled(viewModel.diskTree.isLoading)
            }
        }
    }

    private func row(_ node: DiskNode, total: UInt64) -> some View {
        Button { viewModel.drillDown(into: node) } label: {
            HStack(spacing: 8) {
                Image(systemName: node.isOther ? "ellipsis.circle" : (node.isDir ? "folder" : "doc"))
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(node.name).lineLimit(1)
                    if node.reclaimable + 1_048_576 < node.size {
                        Text("\(formatBytes(node.reclaimable)) of it is not shared with copies")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Text(formatBytes(node.size)).foregroundStyle(.secondary).monospacedDigit()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in hovered = inside ? node.id : (hovered == node.id ? nil : hovered) }
        .contextMenu { if !node.isOther { Button("Show in Finder") { viewModel.showInFinder(node.path) } } }
        .listRowBackground(hovered == node.id ? TidyTheme.sapphire.opacity(0.12) : Color.clear)
        .accessibilityHint(node.isDir && !node.isOther ? "Opens the folder" : "")
    }

    private func folderName(_ path: String) -> String {
        path == NSHomeDirectory() ? "Home" : (path == "/" ? "Macintosh HD" : (path as NSString).lastPathComponent)
    }
}

// MARK: - Treemap

struct TreemapTile: Identifiable {
    var id: String { node.id }
    let node: DiskNode
    let rect: CGRect
}

/// Squarified treemap layout (Bruls, Huizing & van Wijk).
enum Treemap {
    static func layout(_ nodes: [DiskNode], in bounds: CGRect) -> [TreemapTile] {
        let items = nodes.filter { $0.size > 0 }.sorted { $0.size > $1.size }
        let total = items.reduce(0.0) { $0 + Double($1.size) }
        guard total > 0, bounds.width > 0, bounds.height > 0 else { return [] }
        let scale = Double(bounds.width * bounds.height) / total
        var remaining: [(DiskNode, Double)] = items.map { ($0, Double($0.size) * scale) }
        var rect = bounds
        var tiles: [TreemapTile] = []

        while !remaining.isEmpty {
            let side = Double(min(rect.width, rect.height))
            var row: [(DiskNode, Double)] = []
            var index = 0
            while index < remaining.count {
                let candidate = row + [remaining[index]]
                if row.isEmpty || worst(candidate, side) <= worst(row, side) {
                    row = candidate
                    index += 1
                } else {
                    break
                }
            }
            let rowArea = row.reduce(0.0) { $0 + $1.1 }
            if rect.width >= rect.height {
                let w = CGFloat(rowArea / Double(rect.height))
                var y = rect.minY
                for (node, area) in row {
                    let h = CGFloat(area) / max(w, 0.0001)
                    tiles.append(TreemapTile(node: node, rect: CGRect(x: rect.minX, y: y, width: w, height: h)))
                    y += h
                }
                rect = CGRect(x: rect.minX + w, y: rect.minY, width: max(0, rect.width - w), height: rect.height)
            } else {
                let h = CGFloat(rowArea / Double(rect.width))
                var x = rect.minX
                for (node, area) in row {
                    let w = CGFloat(area) / max(h, 0.0001)
                    tiles.append(TreemapTile(node: node, rect: CGRect(x: x, y: rect.minY, width: w, height: h)))
                    x += w
                }
                rect = CGRect(x: rect.minX, y: rect.minY + h, width: rect.width, height: max(0, rect.height - h))
            }
            remaining.removeFirst(row.count)
        }
        return tiles
    }

    /// Worst aspect ratio in a row laid along a side of length `side`.
    static func worst(_ row: [(DiskNode, Double)], _ side: Double) -> Double {
        let areas = row.map { $0.1 }
        guard let maxA = areas.max(), let minA = areas.min(), minA > 0, side > 0 else { return .infinity }
        let sum = areas.reduce(0, +)
        let s2 = sum * sum
        let w2 = side * side
        return max(w2 * maxA / s2, s2 / (w2 * minA))
    }
}

struct TreemapView: View {
    let nodes: [DiskNode]
    @Binding var hovered: String?
    let onOpen: (DiskNode) -> Void


    var body: some View {
        GeometryReader { geo in
            let tiles = Treemap.layout(nodes, in: CGRect(origin: .zero, size: geo.size))
            ZStack(alignment: .topLeading) {
                ForEach(Array(tiles.enumerated()), id: \.element.id) { idx, tile in
                    let color = tile.node.isOther ? Color.gray : TidyTheme.series[idx % TidyTheme.series.count]
                    RoundedRectangle(cornerRadius: 4)
                        .fill(color.opacity(hovered == tile.id ? 0.6 : 0.38))
                        .overlay(alignment: .topLeading) {
                            if tile.rect.width > 70 && tile.rect.height > 34 {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(tile.node.name).font(.caption).fontWeight(.semibold).lineLimit(1)
                                    Text(formatBytes(tile.node.size))
                                        .font(.caption2)
                                }
                                .foregroundStyle(.primary)
                                .padding(6)
                            }
                        }
                        .frame(width: max(0, tile.rect.width - 2), height: max(0, tile.rect.height - 2))
                        .offset(x: tile.rect.minX + 1, y: tile.rect.minY + 1)
                        .onHover { inside in hovered = inside ? tile.id : (hovered == tile.id ? nil : hovered) }
                        .onTapGesture { onOpen(tile.node) }
                        .help("\(tile.node.name): \(formatBytes(tile.node.size))")
                        .contextMenu {
                            if !tile.node.isOther {
                                Button("Show in Finder") {
                                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: tile.node.path)])
                                }
                            }
                        }
                }
            }
        }
        .frame(minWidth: 300, minHeight: 300)
    }
}

// MARK: - System Data

struct SystemDataSheet: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What is System Data?").font(.title2).fontWeight(.semibold)
            Text("Storage settings lump the items below together. macOS frees some of them by itself when space runs low; counting those, \(viewModel.freeSpaceIncludingPurgeable) is free.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            LoadableContent(state: viewModel.systemData, loading: "Measuring…", retry: viewModel.loadSystemData) { info in
                List {
                    ForEach(info.entries) { entry in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(entry.name).fontWeight(.medium)
                                if entry.tidymacCanClean { Tag("TidyMac can clean this", color: TidyTheme.emerald) }
                                Spacer()
                                Text(entry.size.map(formatBytes) ?? "Unknown").foregroundStyle(.secondary).monospacedDigit()
                            }
                            Text(entry.description).font(.caption).foregroundStyle(.secondary)
                            Text(entry.advice).font(.caption)
                        }
                        .padding(.vertical, 3)
                    }
                    ForEach(info.notes, id: \.self) { note in
                        Label(note, systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .listStyle(.inset)
            }

            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 620, height: 600)
    }
}
