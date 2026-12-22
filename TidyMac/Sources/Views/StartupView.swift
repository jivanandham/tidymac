import SwiftUI

struct StartupView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var search = ""

    private static let groups: [(kind: String, title: String, hint: String)] = [
        ("User Agent", "Yours", "Start when you log in"),
        ("System Agent", "For every user", "Need an administrator to change"),
        ("System Daemon", "Background services", "Start with the Mac; need an administrator to change"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Startup items", subtitle: "Programs that start by themselves") {
                Button("Open Login Items…") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .help("Apps that open at login are managed by macOS")
                RefreshButton(isLoading: viewModel.startup.isLoading, label: "Reload startup items") {
                    viewModel.loadStartupItems()
                }
            }
            Divider()
            if let error = viewModel.startupError {
                NoticeBar(.warning, error)
            }
            LoadableContent(state: viewModel.startup, loading: "Reading startup items…", retry: viewModel.loadStartupItems) { items in
                let shown = search.isEmpty ? items : items.filter {
                    $0.label.localizedCaseInsensitiveContains(search) || $0.displayName.localizedCaseInsensitiveContains(search)
                }
                if items.isEmpty {
                    EmptyState(title: "Nothing starts by itself", icon: "bolt.circle",
                               message: "No launch agents or background services are installed.")
                } else if shown.isEmpty {
                    EmptyState(title: "No match", icon: "magnifyingglass", message: "No startup item contains “\(search)”.")
                } else {
                    List {
                        ForEach(Self.groups, id: \.kind) { group in
                            let members = shown.filter { $0.kind == group.kind }
                            if !members.isEmpty {
                                Section {
                                    ForEach(members) { StartupItemRow(item: $0, viewModel: viewModel) }
                                } header: {
                                    HStack {
                                        Text(group.title).fontWeight(.semibold)
                                        Text(group.hint).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(.inset)
                }
            }
        }
        .searchable(text: $search, prompt: "Search startup items")
        .onAppear { if viewModel.startup.isIdle { viewModel.loadStartupItems() } }
    }
}

private struct StartupItemRow: View {
    let item: StartupItemInfo
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.displayName).fontWeight(.medium)
                    if item.programMissing {
                        Tag("Program is gone", color: TidyTheme.amber)
                            .help("The app was probably deleted. This item does nothing and can be turned off.")
                    }
                }
                if item.label != item.displayName {
                    Text(item.label).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
            .help(item.program ?? item.label)
            Spacer()
            ShowInFinderButton(path: item.filePath)
            if viewModel.togglingStartup.contains(item.id) {
                ProgressView().controlSize(.small)
            }
            if item.canToggle {
                Toggle(item.displayName, isOn: Binding(
                    get: { item.enabled },
                    set: { viewModel.toggleStartupItem(item, enable: $0) }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
                .disabled(viewModel.togglingStartup.contains(item.id))
            } else {
                Text(item.enabled ? "On" : "Off")
                    .foregroundStyle(.secondary)
                    .help("Only an administrator can change this item")
            }
        }
        .padding(.vertical, 3)
    }
}
