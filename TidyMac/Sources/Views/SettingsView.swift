import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        TabView {
            GeneralSettings(viewModel: viewModel)
                .tabItem { Label("General", systemImage: "gearshape") }
            CleaningSettings(viewModel: viewModel)
                .tabItem { Label("Cleaning", systemImage: "sparkles") }
            ExclusionSettings(viewModel: viewModel)
                .tabItem { Label("Exclusions", systemImage: "hand.raised") }
            ScheduleSettings(viewModel: viewModel)
                .tabItem { Label("Schedule", systemImage: "clock") }
            AboutSettings()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 540, height: 440)
        .onAppear {
            // The file may have been edited, or changed with `tidymac config set`.
            viewModel.loadConfig()
            viewModel.loadSchedule()
        }
    }
}

/// Settings live in the core's config file, so the CLI and scheduled reports follow
/// them too. Shows why when that file can't be read or a value is refused.
private struct ConfigError: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        if let error = viewModel.config.error {
            Section {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
                    .textSelection(.enabled)
            }
        }
    }
}

private struct GeneralSettings: View {
    @ObservedObject var viewModel: AppViewModel
    @AppStorage(AccentChoice.storageKey) private var accent = AccentChoice.emerald.rawValue
    @AppStorage("showMenuBarExtra") private var showMenuBarExtra = true

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Accent colour", selection: $accent) {
                    ForEach(AccentChoice.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Toggle("Show TidyMac in the menu bar", isOn: $showMenuBarExtra)
            }
            Section("Full Disk Access") {
                LabeledContent("Status") {
                    Label(viewModel.hasFullDiskAccess ? "Allowed" : "Not allowed",
                          systemImage: viewModel.hasFullDiskAccess ? "checkmark.circle.fill" : "minus.circle")
                }
                Text("macOS hides data of Safari, Mail and sandboxed apps from TidyMac until you allow Full Disk Access in System Settings.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Open System Settings") { viewModel.openFullDiskAccessSettings() }
            }
        }
        .formStyle(.grouped)
    }
}

private struct CleaningSettings: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        Form {
            ConfigError(viewModel: viewModel)
            if let config = viewModel.config.value {
                Section("Scanning") {
                    ProfilePicker(viewModel: viewModel, selection: Binding(
                        get: { config.defaultProfile },
                        set: { name in
                            viewModel.updateConfig(["default_profile": name]) { viewModel.selectedProfile = $0.defaultProfile }
                        }
                    ))
                    Toggle("Use my own limits instead of the profile's", isOn: Binding(
                        get: { config.useCustomThresholds },
                        set: { viewModel.updateConfig(["use_custom_thresholds": $0]) }
                    ))
                    if config.useCustomThresholds {
                        NumberSetting(title: "Projects are old after", unit: "days", value: config.staleDays, range: 1...3650) {
                            viewModel.updateConfig(["stale_days": $0])
                        }
                        NumberSetting(title: "Files are large from", unit: "MB", value: config.largeFileThresholdMB, range: 1...1_000_000) {
                            viewModel.updateConfig(["large_file_threshold_mb": $0])
                        }
                    }
                }
                Section("Undo area") {
                    NumberSetting(title: "Keep cleaned files for", unit: "days", value: config.retentionDays, range: 1...365) {
                        viewModel.updateConfig(["staging_retention_days": $0])
                    }
                    Toggle("Delete them for good after that", isOn: Binding(
                        get: { config.autoPurgeExpired },
                        set: { viewModel.updateConfig(["auto_purge_expired": $0]) }
                    ))
                    Text("Happens when TidyMac opens. The number of days applies to future cleans.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else if viewModel.config.error == nil {
                ProgressView()
            }
        }
        .formStyle(.grouped)
    }
}

/// A whole number that is saved on Return or when the field loses focus.
private struct NumberSetting: View {
    let title: String
    let unit: String
    let value: Int
    let range: ClosedRange<Int>
    let onSave: (Int) -> Void

    @State private var draft = 0
    @FocusState private var focused: Bool

    private var isValid: Bool { range.contains(draft) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(title) {
                HStack(spacing: 6) {
                    TextField(title, value: $draft, format: .number)
                        .labelsHidden()
                        .multilineTextAlignment(.trailing)
                        .frame(width: 80)
                        .focused($focused)
                        .onSubmit(save)
                    Text(unit).foregroundStyle(.secondary)
                }
            }
            if !isValid {
                Text("Enter a number from \(range.lowerBound) to \(range.upperBound.formatted())")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .onAppear { draft = value }
        .onChange(of: value) { _, new in draft = new }
        .onChange(of: focused) { _, isFocused in if !isFocused { save() } }
    }

    private func save() {
        if isValid && draft != value { onSave(draft) }
    }
}

private struct ExclusionSettings: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var selection: Set<String> = []

    private var paths: [String] { viewModel.config.value?.excludePaths ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Scans skip these folders and everything inside them.").foregroundStyle(.secondary)
            if let error = viewModel.config.error {
                NoticeBar(.warning, error)
            }
            List(paths, id: \.self, selection: $selection) { path in
                Text((path as NSString).abbreviatingWithTildeInPath).lineLimit(1).truncationMode(.middle)
            }
            .listStyle(.bordered)
            .overlay {
                if paths.isEmpty { Text("No folders excluded").foregroundStyle(.secondary) }
            }
            .onDeleteCommand(perform: remove)
            HStack {
                Button("Add folder…") {
                    if let url = viewModel.chooseFolder(prompt: "Exclude"), !paths.contains(url.path) {
                        save(paths + [url.path])
                    }
                }
                Button("Remove selected", action: remove).disabled(selection.isEmpty)
            }
            .disabled(viewModel.config.value == nil)
        }
        .padding(20)
    }

    private func remove() {
        save(paths.filter { !selection.contains($0) })
        selection = []
    }

    private func save(_ paths: [String]) {
        viewModel.updateConfig(["exclude_paths": paths])
    }
}

private struct ScheduleSettings: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var profile = "quick"
    @State private var interval = "weekly"

    private var installed: Bool { viewModel.schedule?.installed == true }

    var body: some View {
        Form {
            Section("Regular report") {
                Text("TidyMac can check regularly how much could be cleaned and show it in the menu bar. It never deletes anything by itself.")
                    .foregroundStyle(.secondary)
                ProfilePicker(viewModel: viewModel, selection: $profile)
                Picker("Run every", selection: $interval) {
                    Text("Day").tag("daily")
                    Text("Week").tag("weekly")
                    Text("Month").tag("monthly")
                }
                HStack {
                    Button(installed ? "Update schedule" : "Turn on reports") {
                        viewModel.installSchedule(profile: profile, interval: interval)
                    }
                    if installed {
                        Button("Turn off reports") { viewModel.removeSchedule() }
                    }
                }
                if let error = viewModel.scheduleError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .symbolRenderingMode(.multicolor)
                        .textSelection(.enabled)
                }
            }
            if let info = viewModel.schedule, info.installed || info.latestReport != nil {
                Section("Status") {
                    if info.installed {
                        LabeledContent("Reports", value: "On, \(info.interval ?? "") with \(ProfileInfo.title(for: info.profile ?? ""))")
                    }
                    if let report = info.latestReport {
                        LabeledContent("Latest", value: [
                            "\(formatBytes(report.totalReclaimable)) could be cleaned",
                            Dates.parse(report.timestamp).map(Dates.relative),
                        ].compactMap { $0 }.joined(separator: ", "))
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: adopt)
        .onChange(of: viewModel.schedule?.profile) { _, _ in adopt() }
    }

    private func adopt() {
        if let current = viewModel.schedule?.profile { profile = current }
        if let current = viewModel.schedule?.interval { interval = current }
    }
}

private struct AboutSettings: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "leaf.fill")
                .font(.system(size: 44))
                .foregroundStyle(TidyTheme.emerald)
                .accessibilityHidden(true)
            Text("TidyMac").font(.title).fontWeight(.bold)
            Text("Version \(TidyMacBridge.shared.version())").foregroundStyle(.secondary).textSelection(.enabled)
            Text("Works entirely on your Mac: no network, no tracking.\nOpen source under the MIT licence.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            if let url = URL(string: "https://github.com/jivanandham/tidymac") {
                Link("View source on GitHub", destination: url)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
