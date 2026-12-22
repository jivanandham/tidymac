import SwiftUI

/// Find duplicate files and remove extra copies (always keeping one).
struct DuplicatesView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var selected: Set<String> = []
    @State private var confirm = false

    private var folderText: String {
        let folder = viewModel.dupFolder
        if folder.path == FileManager.default.homeDirectoryForCurrentUser.path { return "In your home folder" }
        return "In \((folder.path as NSString).abbreviatingWithTildeInPath)"
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Duplicates", subtitle: folderText) {
                Toggle("Similar photos", isOn: $viewModel.includeSimilarPhotos)
                    .toggleStyle(.checkbox)
                    .help("Also find photos that look alike. Takes longer; they are never selected for you.")
                Button("Choose folder…") { viewModel.chooseDuplicateFolder() }
                Button("Find duplicates") { viewModel.findDuplicates() }
                    .buttonStyle(.borderedProminent)
            }
            .disabled(viewModel.duplicates.isLoading)
            Divider()
            if viewModel.duplicates.isIdle {
                EmptyState(title: "Find files you have twice", icon: "doc.on.doc",
                           message: "Files are compared by content, not by name. One copy always stays.")
            } else {
                LoadableContent(
                    state: viewModel.duplicates,
                    loading: "Comparing files…",
                    onCancel: { viewModel.cancel(.duplicates) },
                    retry: viewModel.findDuplicates
                ) { result in
                    if result.exactGroups.isEmpty && result.similarGroups.isEmpty {
                        EmptyState(title: "No duplicates", icon: "checkmark.seal",
                                   message: "All \(counted(result.filesScanned, "file")) are different.")
                    } else {
                        results(result)
                    }
                }
            }
        }
        .onChange(of: viewModel.duplicates.isLoading) { _, _ in selected = [] }
    }

    private func results(_ result: DupResult) -> some View {
        let groups = result.exactGroups + result.similarGroups
        let removable = DupSelection.removable(groups, selected: selected)
        let size = groups.flatMap { $0.members }.filter { removable.contains($0.path) }.reduce(UInt64(0)) { $0 + $1.sizeBytes }
        let complete = DupSelection.fullySelected(groups, selected: selected)

        return VStack(spacing: 0) {
            HStack {
                Text("\(result.totalWastedFormatted) in extra copies, \(counted(groups.count, "group"))")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Select extra copies") {
                    selected = Set(result.exactGroups.flatMap { $0.members.dropFirst().map { $0.path } })
                }
                .help("Keeps the first file of every group")
                Button("Select none") { selected = [] }.disabled(selected.isEmpty)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)

            if complete > 0 {
                NoticeBar(.warning, "Every copy is selected in \(counted(complete, "group")). Those are left alone, so untick the copy you want to keep.")
            }

            List(groups) { group in
                Section {
                    ForEach(group.members) { member in
                        HStack(spacing: 10) {
                            SelectionBox(id: member.path, name: member.path, selection: $selected)
                            PathLabel(path: member.path)
                            Spacer()
                            if member.similarity < 1 {
                                Tag("\(Int(member.similarity * 100))% alike")
                            }
                            Text(member.sizeFormatted).foregroundStyle(.secondary).monospacedDigit()
                            ShowInFinderButton(path: member.path)
                        }
                    }
                } header: {
                    HStack {
                        Text(group.matchType)
                        Spacer()
                        Text("\(group.wastedFormatted) extra").monospacedDigit()
                    }
                }
            }
            .listStyle(.inset)

            ActionBar(summary: removable.isEmpty ? "Nothing selected" : "\(formatBytes(size)) selected",
                      detail: counted(removable.count, "copy", "copies")) {
                Button("Remove copies…") { confirm = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(removable.isEmpty || viewModel.activity != nil)
            }
        }
        .confirmationDialog("Remove \(counted(removable.count, "copy", "copies"))?", isPresented: $confirm) {
            Button("Move to undo area") {
                viewModel.removeFiles(removable, label: "duplicates") { viewModel.findDuplicates() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("One copy of every file stays. You can put the others back from History for \(viewModel.undoWindow).")
        }
    }
}

/// The rule that one copy always survives.
enum DupSelection {
    /// Selected paths, leaving out groups in which every copy is selected.
    static func removable(_ groups: [DupGroup], selected: Set<String>) -> [String] {
        groups.flatMap { group -> [String] in
            let chosen = group.members.map { $0.path }.filter { selected.contains($0) }
            return chosen.count == group.members.count ? [] : chosen
        }
    }

    static func fullySelected(_ groups: [DupGroup], selected: Set<String>) -> Int {
        groups.filter { group in group.members.allSatisfy { selected.contains($0.path) } }.count
    }
}
