import SwiftUI

/// Something loaded from the core. Keeps the last good value while it reloads or
/// after a failure, so a page never goes blank because a refresh went wrong.
struct Loadable<Value> {
    private(set) var value: Value?
    private(set) var isLoading = false
    private(set) var error: String?

    /// Nothing was ever requested.
    var isIdle: Bool { value == nil && !isLoading && error == nil }

    mutating func begin() {
        isLoading = true
        error = nil
    }

    mutating func finish(_ reply: Result<Value, CoreError>) {
        isLoading = false
        switch reply {
        case .success(let value): self.value = value
        case .failure(let failure): error = failure.isCancelled ? nil : failure.message
        }
    }

    mutating func reset() { self = Loadable() }
}

/// Result of an action, shown in one shared sheet whatever page it started from.
struct Outcome: Identifiable {
    enum Tone { case success, partial, failure }
    struct Row: Identifiable {
        var id: String { label }
        let label: String
        let value: String
    }
    struct Details: Identifiable {
        var id: String { title }
        let title: String
        let lines: [String]
    }

    let id = UUID()
    var tone: Tone
    var title: String
    var message: String?
    var rows: [Row] = []
    var details: [Details] = []
    /// Session that can be put back straight from the sheet.
    var undoSessionId: String?
    /// Something was skipped because macOS protects it.
    var needsFullDiskAccess = false

    static func failure(_ title: String, _ error: CoreError) -> Outcome {
        Outcome(tone: .failure, title: title, message: error.message)
    }

    private static func details(_ pairs: [(String, [String])]) -> [Details] {
        pairs.filter { !$0.1.isEmpty }.map { Details(title: "\($0.0) (\($0.1.count))", lines: $0.1) }
    }

    init(tone: Tone, title: String, message: String? = nil) {
        self.tone = tone
        self.title = title
        self.message = message
    }

    init(clean r: CleanResult) {
        self.init(tone: r.errors.isEmpty ? .success : .partial, title: "")
        let staged = r.isSoftDelete && r.bytesStaged > 0
        if r.filesRemoved == 0 && r.toolActions.isEmpty {
            tone = r.errors.isEmpty && r.skipped.isEmpty ? .success : .partial
            title = "Nothing was removed"
        } else if staged {
            title = "\(r.bytesStagedFormatted) moved to the undo area"
            message = "The space is freed when the undo window ends, or when you empty the undo area in History."
        } else {
            title = "\(r.bytesFreedFormatted) freed"
        }
        rows = [Row(label: "Items", value: r.filesRemoved.formatted())]
        if staged && r.bytesFreed > 0 {
            rows.append(Row(label: "Freed right away", value: r.bytesFreedFormatted))
        }
        if staged, let date = Dates.parse(r.expiresAt) {
            rows.append(Row(label: "Can be undone until", value: date.formatted(date: .long, time: .omitted)))
        }
        let skipped = r.skipped.map { "\(($0.path as NSString).abbreviatingWithTildeInPath): \($0.reason)" }
        details = Outcome.details([
            ("Errors", r.errors),
            ("Skipped", skipped),
            ("Warnings", r.warnings),
            ("Cleaned by their own tool, can't be undone", r.toolActions),
        ])
        undoSessionId = r.isSoftDelete && r.filesRemoved > 0 ? r.sessionId : nil
        needsFullDiskAccess = Outcome.mentionsPrivacy(r.errors + skipped)
    }

    init(app r: AppCleanResult, verb: String) {
        self.init(tone: r.errors.isEmpty ? .success : .partial, title: "")
        let staged = r.sessionId != nil
        title = r.filesRemoved == 0 ? "Nothing was removed" : "\(r.appName) \(verb)"
        rows = [
            Row(label: "Items", value: r.filesRemoved.formatted()),
            Row(label: staged ? "Moved to the undo area" : "Freed",
                value: staged ? r.bytesStagedFormatted : r.bytesFreedFormatted),
        ]
        details = Outcome.details([("Errors", r.errors), ("Skipped", r.skipped)])
        undoSessionId = r.filesRemoved > 0 ? r.sessionId : nil
        needsFullDiskAccess = Outcome.mentionsPrivacy(r.errors + r.skipped)
    }

    init(undo r: UndoResult) {
        let complete = r.remaining == 0 && r.errors.isEmpty
        self.init(tone: complete ? .success : .partial,
                  title: "\(counted(r.restoredCount, "item")) put back",
                  message: r.remaining > 0
                      ? "\(counted(r.remaining, "item")) couldn't be put back and stay in the undo area. Fix the cause below, then undo the session again from History."
                      : nil)
        rows = [Row(label: "Size", value: r.restoredBytesFormatted)]
        details = Outcome.details([("Errors", r.errors)])
        needsFullDiskAccess = Outcome.mentionsPrivacy(r.errors)
    }

    init(purge r: PurgeResult) {
        self.init(tone: r.errors.isEmpty ? .success : .partial,
                  title: r.purgedSessions == 0 && r.errors.isEmpty
                      ? "The undo area had nothing to delete" : "\(formatBytes(r.bytesFreed)) freed")
        rows = [Row(label: "Sessions deleted", value: "\(r.purgedSessions)")]
        details = Outcome.details([("Errors", r.errors)])
    }

    init(docker r: DockerPruneInfo) {
        self.init(tone: r.errors.isEmpty ? .success : .partial, title: "\(formatBytes(r.bytesFreed)) freed in Docker")
        rows = [
            Row(label: "Containers", value: "\(r.containersRemoved)"),
            Row(label: "Images", value: "\(r.imagesRemoved)"),
            Row(label: "Volumes", value: "\(r.volumesRemoved)"),
        ]
        details = Outcome.details([("Errors", r.errors)])
    }

    private static func mentionsPrivacy(_ lines: [String]) -> Bool {
        lines.contains { line in
            ["privacy", "Full Disk Access", "Operation not permitted"].contains { line.localizedCaseInsensitiveContains($0) }
        }
    }
}

@MainActor
final class AppViewModel: ObservableObject {
    // MARK: - State

    @Published var selectedTab: SidebarItem = .dashboard
    @Published private(set) var hasFullDiskAccess = false

    /// Result of the last action; presented by ContentView.
    @Published var outcome: Outcome?
    /// What is being changed on disk right now, or nil. One change at a time.
    @Published private(set) var activity: String?

    @Published private(set) var volume: VolumeUsage?
    @Published private(set) var categories = Loadable<[DiskCategory]>()
    @Published private(set) var staging: StagingStatus?

    @Published private(set) var scan = Loadable<ScanResult>()
    @Published private(set) var scanProgress: ScanProgressInfo?
    @Published private(set) var scanStarted: Date?
    @Published private(set) var lastScanDate: Date?
    @Published var selectedProfile = "quick"
    /// Selected item ids (indices) of the current scan.
    @Published var selectedItems: Set<Int> = []
    /// Entries the user unticked inside selected items.
    @Published var excludedEntries: Set<String> = []

    @Published private(set) var apps = Loadable<[AppInfo]>()
    @Published private(set) var installInfo: [String: InstallInfoResult] = [:]
    @Published private(set) var orphans = Loadable<[OrphanGroupInfo]>()
    @Published private(set) var duplicates = Loadable<DupResult>()
    @Published var dupFolder: URL = FileManager.default.homeDirectoryForCurrentUser
    /// Also group photos that only look alike.
    @Published var includeSimilarPhotos = false
    @Published private(set) var diskTree = Loadable<DiskNode>()
    /// Folders above the one shown, outermost first.
    @Published private(set) var diskMapTrail: [String] = []
    @Published private(set) var systemData = Loadable<SystemDataInfo>()
    @Published private(set) var privacy = Loadable<PrivacyResult>()
    @Published private(set) var docker = Loadable<DockerResult>()
    @Published private(set) var startup = Loadable<[StartupItemInfo]>()
    /// Startup items being switched.
    @Published private(set) var togglingStartup: Set<String> = []
    @Published var startupError: String?
    @Published private(set) var history = Loadable<[UndoSession]>()

    @Published private(set) var config = Loadable<CoreConfig>()
    @Published private(set) var profiles: [ProfileInfo] = []
    @Published private(set) var schedule: ScheduleInfo?
    @Published private(set) var scheduleError: String?

    private let bridge = TidyMacBridge.shared
    private var progressTask: Task<Void, Never>?

    init() {
        let stored = UserDefaults.standard.double(forKey: "lastScanDate")
        lastScanDate = stored > 0 ? Date(timeIntervalSince1970: stored) : nil
        checkFullDiskAccess()
        loadConfig(isLaunch: true)
        loadProfiles()
        refreshStorage()
        loadSchedule()
    }

    // MARK: - Plumbing

    /// Run a blocking core call off the main thread and hand its result back on it.
    private func background<T>(
        _ work: @escaping @Sendable (TidyMacBridge) -> T,
        then: @escaping @MainActor (T) -> Void
    ) {
        let bridge = self.bridge
        DispatchQueue.global(qos: .userInitiated).async {
            let value = work(bridge)
            Task { @MainActor in then(value) }
        }
    }

    private func load<T>(
        _ path: ReferenceWritableKeyPath<AppViewModel, Loadable<T>>,
        _ work: @escaping @Sendable (TidyMacBridge) -> Result<T, CoreError>,
        then: (@MainActor (T) -> Void)? = nil
    ) {
        guard !self[keyPath: path].isLoading else { return }
        self[keyPath: path].begin()
        background(work) { [weak self] reply in
            self?[keyPath: path].finish(reply)
            if case .success(let value) = reply { then?(value) }
        }
    }

    /// Run something that changes the disk, then report it in the shared sheet.
    private func perform<T>(
        _ activity: String,
        failure title: String,
        _ work: @escaping @Sendable (TidyMacBridge) -> Result<T, CoreError>,
        outcome make: @escaping (T) -> Outcome,
        then: (@MainActor () -> Void)? = nil
    ) {
        guard self.activity == nil else { return }
        self.activity = activity
        background(work) { [weak self] reply in
            guard let self = self else { return }
            self.activity = nil
            switch reply {
            case .success(let value):
                self.outcome = make(value)
                then?()
            case .failure(let error):
                self.outcome = .failure(title, error)
            }
            self.refreshTotals()
        }
    }

    // MARK: - Storage

    /// Disk totals and undo-area size: instant, so run after every change.
    func refreshTotals() {
        background({ ($0.volumeUsage(), $0.stagingStatus()) }) { [weak self] volume, staging in
            if case .success(let v) = volume { self?.volume = v }
            if case .success(let s) = staging { self?.staging = s }
        }
        if !history.isIdle { loadHistory() }
    }

    /// Totals plus the folder breakdown, which takes a while.
    func refreshStorage() {
        refreshTotals()
        load(\.categories, { $0.storageCategories() })
    }

    // MARK: - Scan & clean

    private var selectedCleanableItems: [ScanItem] {
        (scan.value?.items ?? []).filter { selectedItems.contains($0.id) && $0.cleanable }
    }

    var selectedFileCount: Int {
        selectedCleanableItems.reduce(0) { total, item in
            total + item.entryCount - item.entries.filter { excludedEntries.contains($0.path) }.count
        }
    }

    var selectedBytes: UInt64 {
        selectedCleanableItems.reduce(UInt64(0)) { total, item in
            let excluded = item.entries.filter { excludedEntries.contains($0.path) }.reduce(UInt64(0)) { $0 + $1.sizeBytes }
            return total + (item.sizeBytes > excluded ? item.sizeBytes - excluded : 0)
        }
    }

    var selectionIncludesTools: Bool {
        selectedCleanableItems.contains { $0.toolAction != nil }
    }

    func runScan(profile: String? = nil) {
        if let profile = profile { selectedProfile = profile }
        guard !scan.isLoading, activity == nil else { return }
        scan.reset()
        selectedItems = []
        excludedEntries = []
        scanProgress = nil
        scanStarted = Date()
        let name = selectedProfile
        load(\.scan, { $0.scan(profile: name) }) { [weak self] result in
            guard let self = self else { return }
            self.selectSafeItems(of: result)
            let now = Date()
            self.lastScanDate = now
            UserDefaults.standard.set(now.timeIntervalSince1970, forKey: "lastScanDate")
        }
        progressTask?.cancel()
        progressTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 200_000_000)
                guard let self = self, self.scan.isLoading else { return }
                let progress = self.bridge.scanProgress()
                if progress != self.scanProgress { self.scanProgress = progress }
            }
        }
    }

    func cancel(_ operation: CancellableOperation) {
        bridge.cancel(operation)
    }

    func selectSafeItems(of result: ScanResult) {
        selectedItems = Set(result.items.filter { $0.safety == "Safe" && $0.cleanable }.map { $0.id })
    }

    /// Clean exactly what the user reviewed: the selected items of the current
    /// scan, minus unticked entries. The core rejects stale scans.
    func runClean(permanently: Bool) {
        guard let scan = scan.value else { return }
        let ids = selectedCleanableItems.map { $0.id }
        guard !ids.isEmpty else { return }
        let excluded = Array(excludedEntries)
        perform(
            permanently ? "Deleting \(formatBytes(selectedBytes))…" : "Moving \(formatBytes(selectedBytes)) to the undo area…",
            failure: "Nothing was cleaned",
            { $0.clean(profile: scan.profile, mode: permanently ? "hard" : "soft", scanId: scan.scanId, itemIds: ids, excludePaths: excluded) },
            outcome: { Outcome(clean: $0) },
            then: { [weak self] in
                // The core forgets a scan once it has been cleaned.
                self?.scan.reset()
                self?.selectedItems = []
                self?.excludedEntries = []
            }
        )
    }

    /// Remove hand-picked files (large files, duplicates). Undoable.
    func removeFiles(_ paths: [String], label: String, then: (@MainActor () -> Void)? = nil) {
        guard !paths.isEmpty else { return }
        perform("Moving \(counted(paths.count, "file")) to the undo area…", failure: "Nothing was removed",
                { $0.deletePaths(paths, label: label) }, outcome: { Outcome(clean: $0) }, then: then)
    }

    // MARK: - Apps

    func loadApps() {
        load(\.apps, { $0.appsList() })
    }

    /// Clear caches/logs/saved state of an installed app (keeps settings and data).
    func cleanAppCaches(app: AppInfo) {
        perform("Clearing caches of \(app.name)…", failure: "\(app.name) was not changed",
                { $0.appCleanLeftovers(identifier: app.identifier) },
                outcome: { Outcome(app: $0, verb: "caches cleared") },
                then: { [weak self] in self?.loadApps() })
    }

    /// Uninstall an app (bundle + chosen data). Goes to the undo area.
    func uninstallApp(app: AppInfo, includeNameMatches: Bool, onlyPaths: [String]) {
        perform("Uninstalling \(app.name)…", failure: "\(app.name) was not uninstalled",
                { $0.uninstallApp(identifier: app.identifier, includeNameMatches: includeNameMatches, onlyPaths: onlyPaths) },
                outcome: { Outcome(app: $0, verb: "uninstalled") },
                then: { [weak self] in self?.loadApps() })
    }

    func loadInstallInfo(app: AppInfo) {
        guard installInfo[app.path] == nil else { return }
        background({ $0.appInstallInfo(path: app.path) }) { [weak self] reply in
            if case .success(let info) = reply { self?.installInfo[app.path] = info }
        }
    }

    func loadOrphans() {
        load(\.orphans, { $0.orphans() })
    }

    func cleanOrphans(paths: [String]) {
        guard !paths.isEmpty else { return }
        perform("Moving leftovers to the undo area…", failure: "Nothing was removed",
                { $0.cleanOrphans(paths: paths) }, outcome: { Outcome(clean: $0) },
                then: { [weak self] in self?.loadOrphans() })
    }

    // MARK: - Duplicates

    func findDuplicates() {
        guard !duplicates.isLoading else { return }
        duplicates.reset()
        let path = dupFolder.path
        let perceptual = includeSimilarPhotos
        load(\.duplicates, { $0.duplicates(path: path, perceptual: perceptual) })
    }

    func chooseDuplicateFolder() {
        if let url = chooseFolder(prompt: "Choose") {
            dupFolder = url
            duplicates.reset()
        }
    }

    /// Ask for one folder; nil if the user backs out.
    func chooseFolder(prompt: String) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = prompt
        return panel.runModal() == .OK ? panel.url : nil
    }

    // MARK: - Disk map

    /// Show `path` (nil: home folder) as a new starting point.
    func openDiskMap(path: String? = nil) {
        guard !diskTree.isLoading else { return }
        diskMapTrail = []
        load(\.diskTree, { $0.diskTree(path: path) })
    }

    func drillDown(into node: DiskNode) {
        guard node.isDir, !node.isOther, !diskTree.isLoading, let current = diskTree.value?.path else { return }
        load(\.diskTree, { $0.diskTree(path: node.path) }) { [weak self] _ in
            self?.diskMapTrail.append(current)
        }
    }

    /// Go back to the folder at `index` of the trail.
    func drillUp(to index: Int) {
        guard diskMapTrail.indices.contains(index), !diskTree.isLoading else { return }
        let path = diskMapTrail[index]
        load(\.diskTree, { $0.diskTree(path: path) }) { [weak self] _ in
            self?.diskMapTrail.removeSubrange(index...)
        }
    }

    func reloadDiskMap() {
        let path = diskTree.value?.path
        load(\.diskTree, { $0.diskTree(path: path) })
    }

    func loadSystemData() {
        load(\.systemData, { $0.systemData() })
    }

    /// Free space as Finder counts it, including what macOS can purge by itself.
    var freeSpaceIncludingPurgeable: String {
        let url = FileManager.default.homeDirectoryForCurrentUser
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let bytes = values?.volumeAvailableCapacityForImportantUsage else { return "unknown" }
        return formatBytes(UInt64(clamping: bytes))
    }

    // MARK: - Privacy & Docker

    func loadPrivacy() {
        load(\.privacy, { $0.privacyScan() })
    }

    func cleanPrivacy(caches: Bool, browserCookies: Bool, appCookies: Bool) {
        perform("Moving browser data to the undo area…", failure: "Nothing was cleaned",
                { $0.privacyClean(caches: caches, browserCookies: browserCookies, appCookies: appCookies) },
                outcome: { Outcome(clean: $0) },
                then: { [weak self] in self?.loadPrivacy() })
    }

    func loadDocker() {
        load(\.docker, { $0.dockerUsage() })
    }

    func pruneDocker(includeVolumes: Bool) {
        perform("Cleaning Docker…", failure: "Docker was not cleaned",
                { $0.dockerPrune(includeVolumes: includeVolumes) }, outcome: { Outcome(docker: $0) },
                then: { [weak self] in self?.loadDocker() })
    }

    // MARK: - Startup items

    func loadStartupItems() {
        startupError = nil
        load(\.startup, { $0.startupList() })
    }

    func toggleStartupItem(_ item: StartupItemInfo, enable: Bool) {
        startupError = nil
        togglingStartup.insert(item.id)
        background({ ($0.toggleStartupItem(label: item.label, enable: enable), $0.startupList()) }) { [weak self] reply, list in
            self?.togglingStartup.remove(item.id)
            self?.startup.finish(list)
            if case .failure(let error) = reply {
                self?.startupError = "\(item.displayName) could not be turned \(enable ? "on" : "off"): \(error.message)"
            }
        }
    }

    // MARK: - History

    func loadHistory() {
        load(\.history, { $0.undoList() })
    }

    func undoSession(id: String) {
        perform("Putting items back…", failure: "Nothing was put back",
                { $0.undoSession(id: id) }, outcome: { Outcome(undo: $0) },
                then: { [weak self] in if self?.apps.isIdle == false { self?.loadApps() } })
    }

    func purgeStaging(all: Bool) {
        perform("Emptying the undo area…", failure: "The undo area was not emptied",
                { $0.purge(all: all) }, outcome: { Outcome(purge: $0) })
    }

    // MARK: - Settings

    /// How long cleaned items can be put back, for use in sentences.
    var undoWindow: String { counted(config.value?.retentionDays ?? 7, "day") }

    func loadConfig(isLaunch: Bool = false) {
        load(\.config, { $0.config() }) { [weak self] config in
            guard let self = self, isLaunch else { return }
            self.selectedProfile = config.defaultProfile
            self.migrateOldSettings()
            if config.autoPurgeExpired { self.purgeExpiredQuietly() }
        }
    }

    /// Up to 1.1 Settings kept these in UserDefaults, where the core never saw them.
    private func migrateOldSettings() {
        let defaults = UserDefaults.standard
        var changes: [String: Any] = [:]
        if let profile = defaults.string(forKey: "defaultProfile") { changes["default_profile"] = profile }
        let days = Int(defaults.double(forKey: "retentionDays"))
        if days > 0 { changes["staging_retention_days"] = days }
        guard !changes.isEmpty else { return }
        updateConfig(changes) { [weak self] config in
            self?.selectedProfile = config.defaultProfile
            ["defaultProfile", "retentionDays", "staleDays", "showLargeFiles", "largeFileThresholdMB"]
                .forEach(defaults.removeObject(forKey:))
        }
    }

    /// Expired sessions can't be undone any more; they only take up space.
    private func purgeExpiredQuietly() {
        background({ $0.purge(all: false) }) { [weak self] _ in self?.refreshTotals() }
    }

    func updateConfig(_ changes: [String: Any], then: (@MainActor (CoreConfig) -> Void)? = nil) {
        background({ $0.setConfig(changes) }) { [weak self] reply in
            self?.config.finish(reply)
            if case .success(let config) = reply { then?(config) }
        }
    }

    func loadProfiles() {
        background({ $0.profilesList() }) { [weak self] reply in
            guard let self = self, case .success(let profiles) = reply else { return }
            self.profiles = profiles
            // A custom profile may have been deleted since it was picked.
            if !profiles.isEmpty, !profiles.contains(where: { $0.name == self.selectedProfile }) {
                self.selectedProfile = "quick"
            }
        }
    }

    func loadSchedule() {
        background({ $0.scheduleStatus() }) { [weak self] reply in
            if case .success(let info) = reply { self?.schedule = info }
        }
    }

    func installSchedule(profile: String, interval: String) {
        changeSchedule { $0.installSchedule(profile: profile, interval: interval) }
    }

    func removeSchedule() {
        changeSchedule { $0.removeSchedule() }
    }

    private func changeSchedule(_ change: @escaping @Sendable (TidyMacBridge) -> Result<Void, CoreError>) {
        scheduleError = nil
        background({ (change($0), $0.scheduleStatus()) }) { [weak self] reply, status in
            if case .failure(let error) = reply { self?.scheduleError = error.message }
            if case .success(let info) = status { self?.schedule = info }
        }
    }

    // MARK: - Navigation & permissions

    /// ⌘R: reload whatever page is shown.
    func refreshCurrentPage() {
        switch selectedTab {
        case .dashboard: refreshStorage()
        case .scan: runScan()
        case .diskMap: diskTree.isIdle ? openDiskMap() : reloadDiskMap()
        case .apps: loadApps()
        case .leftovers: loadOrphans()
        case .duplicates: findDuplicates()
        case .startup: loadStartupItems()
        case .privacy: loadPrivacy()
        case .docker: loadDocker()
        case .history: loadHistory()
        }
    }

    /// The core probes a file that's readable only with Full Disk Access.
    func checkFullDiskAccess() {
        let granted = bridge.hasFullDiskAccess()
        if granted != hasFullDiskAccess { hasFullDiskAccess = granted }
    }

    func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    func showInFinder(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }
}
