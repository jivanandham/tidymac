import SwiftUI

/// Leftovers of apps that are no longer installed.
struct LeftoversView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var selected: Set<String> = []
    @State private var confirm = false

    private var selectedGroups: [OrphanGroupInfo] {
        (viewModel.orphans.value ?? []).filter { selected.contains($0.id) }
    }

    private var selectedSize: UInt64 {
        selectedGroups.reduce(UInt64(0)) { $0 + $1.totalSize }
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Leftovers", subtitle: "Data of apps that are no longer installed") {
                RefreshButton(isLoading: viewModel.orphans.isLoading, label: "Look again") { viewModel.loadOrphans() }
            }
            Divider()
            LoadableContent(state: viewModel.orphans, loading: "Looking for leftovers…", retry: viewModel.loadOrphans) { groups in
                if groups.isEmpty {
                    EmptyState(title: "No leftovers", icon: "checkmark.seal",
                               message: "Every app folder belongs to an installed app, or was used in the last 30 days.")
                } else {
                    list(groups)
                }
            }
        }
        .onAppear { if viewModel.orphans.isIdle { viewModel.loadOrphans() } }
        .confirmationDialog("Remove the leftovers of \(counted(selectedGroups.count, "app"))?", isPresented: $confirm) {
            Button("Move to undo area") {
                viewModel.cleanOrphans(paths: selectedGroups.flatMap { $0.files.map { $0.path } })
                selected = []
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can put them back from History for \(viewModel.undoWindow).")
        }
    }

    private func list(_ groups: [OrphanGroupInfo]) -> some View {
        VStack(spacing: 0) {
            NoticeBar(.info, "Listed when untouched for 30 days and no installed app has the same identifier or maker. Reinstalling an app later starts it fresh.")
            List(groups) { group in
                DisclosureGroup {
                    ForEach(group.files) { AssociatedFileRow(file: $0) }
                } label: {
                    HStack(spacing: 10) {
                        SelectionBox(id: group.id, name: group.displayName, selection: $selected)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(group.displayName).fontWeight(.medium)
                            Text(group.bundleId).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(group.totalSizeFormatted).monospacedDigit()
                            Text(counted(group.files.count, "item")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 3)
                }
            }
            .listStyle(.inset)
            ActionBar(summary: selectedGroups.isEmpty ? "Nothing selected" : "\(formatBytes(selectedSize)) selected",
                      detail: "\(selectedGroups.count) of \(counted(groups.count, "app"))") {
                Button(selectedGroups.count == groups.count ? "Select none" : "Select all") {
                    selected = selectedGroups.count == groups.count ? [] : Set(groups.map { $0.id })
                }
                Button("Remove selected…") { confirm = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(selectedGroups.isEmpty || viewModel.activity != nil)
            }
        }
    }
}

extension OrphanGroupInfo {
    /// `com.vendor.SomeApp` → "SomeApp"
    var displayName: String {
        let last = bundleId.split(separator: ".").last.map(String.init) ?? bundleId
        return last.prefix(1).uppercased() + last.dropFirst()
    }
}
