import Foundation

// MARK: - FFI Function Declarations

// These map to the C functions exported by the Rust library
@_silgen_name("tidymac_free_string")
func tidymac_free_string(_ ptr: UnsafeMutablePointer<CChar>?)

@_silgen_name("tidymac_startup_list")
func tidymac_startup_list() -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_startup_toggle")
func tidymac_startup_toggle(_ label: UnsafePointer<CChar>?, _ enable: Bool) -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_scan")
func tidymac_scan(_ profile: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_disk_usage")
func tidymac_disk_usage() -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_apps_list")
func tidymac_apps_list() -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_app_clean_leftovers")
func tidymac_app_clean_leftovers(_ appIdentifier: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_clean")
func tidymac_clean(_ profile: UnsafePointer<CChar>?, _ mode: UnsafePointer<CChar>?, _ selectionJson: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_privacy_scan")
func tidymac_privacy_scan() -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_docker_usage")
func tidymac_docker_usage() -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_undo_list")
func tidymac_undo_list() -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_undo_session")
func tidymac_undo_session(_ sessionId: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_profiles_list")
func tidymac_profiles_list() -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_version")
func tidymac_version() -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_cancel")
func tidymac_cancel(_ operation: UnsafePointer<CChar>?)

@_silgen_name("tidymac_scan_progress")
func tidymac_scan_progress() -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_config_get")
func tidymac_config_get() -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_config_set")
func tidymac_config_set(_ changesJson: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_volume_usage")
func tidymac_volume_usage() -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_staging_status")
func tidymac_staging_status() -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_docker_prune")
func tidymac_docker_prune(_ includeVolumes: Bool) -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_init_observability")
func tidymac_init_observability(_ verbose: Bool)

@_silgen_name("tidymac_has_full_disk_access")
func tidymac_has_full_disk_access() -> Bool

@_silgen_name("tidymac_delete_paths")
func tidymac_delete_paths(_ requestJson: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_disk_tree")
func tidymac_disk_tree(_ path: UnsafePointer<CChar>?, _ maxDepth: UInt32, _ maxChildren: UInt32) -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_system_data")
func tidymac_system_data() -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_app_uninstall")
func tidymac_app_uninstall(_ requestJson: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_app_install_info")
func tidymac_app_install_info(_ appPath: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_orphans_scan")
func tidymac_orphans_scan() -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_orphans_clean")
func tidymac_orphans_clean(_ requestJson: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_duplicates")
func tidymac_duplicates(_ requestJson: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_privacy_clean")
func tidymac_privacy_clean(_ requestJson: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_purge")
func tidymac_purge(_ which: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_schedule_status")
func tidymac_schedule_status() -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_schedule_install")
func tidymac_schedule_install(_ requestJson: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?

@_silgen_name("tidymac_schedule_remove")
func tidymac_schedule_remove() -> UnsafeMutablePointer<CChar>?

// MARK: - Swift Bridge

/// An error message from the Rust core, already worded for people.
struct CoreError: LocalizedError, Equatable {
    let message: String
    var errorDescription: String? { message }
    /// The user stopped the operation; not worth reporting.
    var isCancelled: Bool { message == "CANCELLED" }
}

/// Long operations that can be stopped while they run.
enum CancellableOperation: String {
    case scan
    case diskMap = "disk_map"
    case duplicates
}

/// Calls into the Rust core. Every call blocks, so use it off the main thread
/// (`AppViewModel.background`); only `scanProgress`, `cancel` and `version` are instant.
final class TidyMacBridge: @unchecked Sendable {
    static let shared = TidyMacBridge()

    private init() {}

    typealias Object = [String: Any]
    typealias Reply<T> = Result<T, CoreError>

    // MARK: Decoding

    private func json(_ ptr: UnsafeMutablePointer<CChar>?) -> Any? {
        guard let ptr = ptr else { return nil }
        defer { tidymac_free_string(ptr) }
        return try? JSONSerialization.jsonObject(with: Data(String(cString: ptr).utf8))
    }

    private func object(_ ptr: UnsafeMutablePointer<CChar>?) -> Reply<Object> {
        guard let dict = json(ptr) as? Object else {
            return .failure(CoreError(message: "TidyMac's core gave no answer. Try again."))
        }
        if let error = dict["error"] as? String { return .failure(CoreError(message: error)) }
        return .success(dict)
    }

    private func object<T>(_ ptr: UnsafeMutablePointer<CChar>?, as make: (Object) -> T?) -> Reply<T> {
        object(ptr).flatMap { dict in
            guard let value = make(dict) else {
                return .failure(CoreError(message: "TidyMac's core gave an unexpected answer."))
            }
            return .success(value)
        }
    }

    private func list<T>(_ ptr: UnsafeMutablePointer<CChar>?, as make: (Object) -> T?) -> Reply<[T]> {
        let value = json(ptr)
        if let array = value as? [Object] { return .success(array.compactMap(make)) }
        let message = (value as? Object)?["error"] as? String
        return .failure(CoreError(message: message ?? "TidyMac's core gave no answer. Try again."))
    }

    private func call(
        _ request: Object,
        _ function: (UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?
    ) -> UnsafeMutablePointer<CChar>? {
        guard let data = try? JSONSerialization.data(withJSONObject: request),
              let text = String(data: data, encoding: .utf8) else { return nil }
        return text.withCString { function($0) }
    }

    // MARK: Scan & clean

    func scan(profile: String) -> Reply<ScanResult> {
        object(profile.withCString { tidymac_scan($0) }, as: ScanResult.init)
    }

    func scanProgress() -> ScanProgressInfo? {
        guard let dict = json(tidymac_scan_progress()) as? Object else { return nil }
        return ScanProgressInfo(from: dict)
    }

    func cancel(_ operation: CancellableOperation) {
        operation.rawValue.withCString { tidymac_cancel($0) }
    }

    /// Clean items of the scan identified by `scanId`. Only entries from that scan
    /// are touched; `excludePaths` are entries the user unticked.
    func clean(profile: String, mode: String, scanId: String, itemIds: [Int], excludePaths: [String]) -> Reply<CleanResult> {
        let selection: Object = ["scan_id": scanId, "items": itemIds, "exclude_paths": excludePaths]
        return object(call(selection) { selectionPtr in
            profile.withCString { p in mode.withCString { m in tidymac_clean(p, m, selectionPtr) } }
        }, as: CleanResult.init)
    }

    /// Remove individually chosen files (duplicates, large files). Soft delete by default.
    func deletePaths(_ paths: [String], mode: String = "soft", label: String) -> Reply<CleanResult> {
        object(call(["paths": paths, "mode": mode, "label": label], tidymac_delete_paths), as: CleanResult.init)
    }

    func hasFullDiskAccess() -> Bool {
        tidymac_has_full_disk_access()
    }

    // MARK: Storage

    /// Totals of the startup disk (instant).
    func volumeUsage() -> Reply<VolumeUsage> {
        object(tidymac_volume_usage(), as: VolumeUsage.init)
    }

    /// Sizes of the main folders (walks them, slow).
    func storageCategories() -> Reply<[DiskCategory]> {
        object(tidymac_disk_usage()) { ($0["categories"] as? [Object] ?? []).compactMap(DiskCategory.init) }
    }

    func diskTree(path: String?, depth: UInt32 = 3, maxChildren: UInt32 = 30) -> Reply<DiskNode> {
        guard let path = path else { return object(tidymac_disk_tree(nil, depth, maxChildren), as: DiskNode.init) }
        return object(path.withCString { tidymac_disk_tree($0, depth, maxChildren) }, as: DiskNode.init)
    }

    func systemData() -> Reply<SystemDataInfo> {
        object(tidymac_system_data(), as: SystemDataInfo.init)
    }

    // MARK: Apps

    func appsList() -> Reply<[AppInfo]> {
        list(tidymac_apps_list(), as: AppInfo.init)
    }

    /// Clear regenerable data (caches, logs…) of an installed app. `identifier` is its bundle id or path.
    func appCleanLeftovers(identifier: String) -> Reply<AppCleanResult> {
        object(identifier.withCString { tidymac_app_clean_leftovers($0) }, as: AppCleanResult.init)
    }

    func uninstallApp(identifier: String, includeNameMatches: Bool, onlyPaths: [String]) -> Reply<AppCleanResult> {
        let request: Object = [
            "app": identifier,
            "mode": "soft",
            "include_name_matches": includeNameMatches,
            "include_brew_zap": true,
            "only_paths": onlyPaths,
        ]
        return object(call(request, tidymac_app_uninstall), as: AppCleanResult.init)
    }

    func appInstallInfo(path: String) -> Reply<InstallInfoResult> {
        object(path.withCString { tidymac_app_install_info($0) }, as: InstallInfoResult.init)
    }

    func orphans() -> Reply<[OrphanGroupInfo]> {
        list(tidymac_orphans_scan(), as: OrphanGroupInfo.init)
    }

    func cleanOrphans(paths: [String]) -> Reply<CleanResult> {
        object(call(["paths": paths, "mode": "soft"], tidymac_orphans_clean), as: CleanResult.init)
    }

    // MARK: Duplicates & privacy

    func duplicates(path: String, perceptual: Bool, threshold: Double = 0.9, minSize: Int = 1024) -> Reply<DupResult> {
        let request: Object = ["path": path, "perceptual": perceptual, "threshold": threshold, "min_size": minSize]
        return object(call(request, tidymac_duplicates), as: DupResult.init)
    }

    func privacyScan() -> Reply<PrivacyResult> {
        object(tidymac_privacy_scan(), as: PrivacyResult.init)
    }

    func privacyClean(caches: Bool, browserCookies: Bool, appCookies: Bool) -> Reply<CleanResult> {
        let request: Object = [
            "caches": caches, "browser_cookies": browserCookies, "app_cookies": appCookies, "mode": "soft",
        ]
        return object(call(request, tidymac_privacy_clean), as: CleanResult.init)
    }

    // MARK: Docker

    func dockerUsage() -> Reply<DockerResult> {
        object(tidymac_docker_usage(), as: DockerResult.init)
    }

    /// Not undoable. Volumes hold data (databases, uploads), so they're opt-in.
    func dockerPrune(includeVolumes: Bool) -> Reply<DockerPruneInfo> {
        object(tidymac_docker_prune(includeVolumes), as: DockerPruneInfo.init)
    }

    // MARK: Undo area

    func undoList() -> Reply<[UndoSession]> {
        list(tidymac_undo_list(), as: UndoSession.init)
    }

    func undoSession(id: String) -> Reply<UndoResult> {
        object(id.withCString { tidymac_undo_session($0) }, as: UndoResult.init)
    }

    func stagingStatus() -> Reply<StagingStatus> {
        object(tidymac_staging_status(), as: StagingStatus.init)
    }

    /// Permanently delete what's in the undo area: everything, or only expired sessions.
    func purge(all: Bool) -> Reply<PurgeResult> {
        object((all ? "all" : "expired").withCString { tidymac_purge($0) }, as: PurgeResult.init)
    }

    // MARK: Startup items

    func startupList() -> Reply<[StartupItemInfo]> {
        list(tidymac_startup_list(), as: StartupItemInfo.init)
    }

    func toggleStartupItem(label: String, enable: Bool) -> Reply<Void> {
        object(label.withCString { tidymac_startup_toggle($0, enable) }).map { _ in }
    }

    // MARK: Settings, profiles, schedule

    func config() -> Reply<CoreConfig> {
        object(tidymac_config_get(), as: CoreConfig.init)
    }

    /// Validated and saved all or nothing; returns the resulting configuration.
    func setConfig(_ changes: Object) -> Reply<CoreConfig> {
        object(call(changes, tidymac_config_set), as: CoreConfig.init)
    }

    func profilesList() -> Reply<[ProfileInfo]> {
        list(tidymac_profiles_list(), as: ProfileInfo.init)
    }

    func scheduleStatus() -> Reply<ScheduleInfo> {
        object(tidymac_schedule_status(), as: ScheduleInfo.init)
    }

    /// Install a scheduled report using the CLI bundled in the app (Contents/Resources/bin/tidymac).
    func installSchedule(profile: String, interval: String) -> Reply<Void> {
        var request: Object = ["profile": profile, "interval": interval]
        if let cli = Bundle.main.url(forResource: "tidymac", withExtension: nil, subdirectory: "bin") {
            request["binary"] = cli.path
        }
        return object(call(request, tidymac_schedule_install)).map { _ in }
    }

    func removeSchedule() -> Reply<Void> {
        object(tidymac_schedule_remove()).map { _ in }
    }

    // MARK: Misc

    func version() -> String {
        guard let ptr = tidymac_version() else { return "unknown" }
        defer { tidymac_free_string(ptr) }
        return String(cString: ptr)
    }

    func initObservability(verbose: Bool) {
        tidymac_init_observability(verbose)
    }
}

// MARK: - Formatting

/// Sizes the way Finder shows them.
func formatBytes(_ bytes: UInt64) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .file)
}

/// "1 file", "3 files"
func counted(_ count: Int, _ singular: String, _ plural: String? = nil) -> String {
    "\(count.formatted()) \(count == 1 ? singular : plural ?? singular + "s")"
}

enum Dates {
    private static let iso = ISO8601DateFormatter()
    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .full
        return f
    }()

    /// The core writes up to nine fractional digits, which the formatter can't read.
    static func parse(_ text: String?) -> Date? {
        guard let text = text else { return nil }
        return iso.date(from: text.replacingOccurrences(of: "\\.[0-9]+", with: "", options: .regularExpression))
    }

    static func relative(_ date: Date) -> String {
        relativeFormatter.localizedString(for: date, relativeTo: Date())
    }
}

// MARK: - Core state

struct ScanProgressInfo: Equatable {
    let active: Bool
    let completed: Int
    let total: Int
    let bytesFound: UInt64
    let phase: String

    var fraction: Double { total > 0 ? min(1, Double(completed) / Double(total)) : 0 }

    init?(from dict: [String: Any]) {
        guard let active = dict["active"] as? Bool else { return nil }
        self.active = active
        self.completed = dict["completed"] as? Int ?? 0
        self.total = dict["total"] as? Int ?? 0
        self.bytesFound = dict["bytes_found"] as? UInt64 ?? 0
        self.phase = dict["phase"] as? String ?? ""
    }
}

/// `~/.tidymac/config.toml`, shared by the app, the CLI and scheduled reports.
struct CoreConfig: Equatable {
    var defaultProfile: String
    var retentionDays: Int
    var largeFileThresholdMB: Int
    var staleDays: Int
    var useCustomThresholds: Bool
    var autoPurgeExpired: Bool
    var excludePaths: [String]

    init?(from dict: [String: Any]) {
        guard let retention = dict["staging_retention_days"] as? Int else { return nil }
        let profile = dict["default_profile"] as? String ?? "quick"
        self.defaultProfile = profile == "quick_sweep" ? "quick" : profile == "deep_clean" ? "deep" : profile
        self.retentionDays = retention
        self.largeFileThresholdMB = dict["large_file_threshold_mb"] as? Int ?? 500
        self.staleDays = dict["stale_days"] as? Int ?? 30
        self.useCustomThresholds = dict["use_custom_thresholds"] as? Bool ?? false
        self.autoPurgeExpired = dict["auto_purge_expired"] as? Bool ?? true
        self.excludePaths = dict["exclude_paths"] as? [String] ?? []
    }
}

struct StagingStatus: Equatable {
    let totalSize: UInt64
    let sessionCount: Int
    let expiredCount: Int
    let expiredSize: UInt64

    init?(from dict: [String: Any]) {
        guard let size = dict["total_size"] as? UInt64 else { return nil }
        self.totalSize = size
        self.sessionCount = dict["session_count"] as? Int ?? 0
        self.expiredCount = dict["expired_count"] as? Int ?? 0
        self.expiredSize = dict["expired_size"] as? UInt64 ?? 0
    }
}

struct PurgeResult {
    let purgedSessions: Int
    let bytesFreed: UInt64
    let errors: [String]

    init?(from dict: [String: Any]) {
        self.purgedSessions = dict["purged_sessions"] as? Int ?? 0
        self.bytesFreed = dict["bytes_freed"] as? UInt64 ?? 0
        self.errors = dict["errors"] as? [String] ?? []
    }
}

struct VolumeUsage: Equatable {
    let total: UInt64
    let used: UInt64
    let available: UInt64

    var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
    var usedPercentage: Int { Int((usedFraction * 100).rounded()) }

    init?(from dict: [String: Any]) {
        guard let total = dict["total_capacity"] as? UInt64, total > 0 else { return nil }
        self.total = total
        self.used = dict["used"] as? UInt64 ?? 0
        self.available = dict["available"] as? UInt64 ?? 0
    }
}

struct StartupItemInfo: Identifiable, Hashable {
    var id: String { filePath }
    let label: String
    let kind: String
    let program: String?
    let enabled: Bool
    let filePath: String
    let runAtLoad: Bool
    /// System items need administrator rights, which TidyMac never asks for.
    let canToggle: Bool
    /// The program it starts no longer exists, usually after an app was deleted.
    let programMissing: Bool

    /// The program's name, unless that's a general macOS tool (`/usr/bin/defaults`,
    /// `/bin/sh`), which says nothing about the item.
    var displayName: String {
        let tools = ["/bin/", "/sbin/", "/usr/bin/", "/usr/sbin/"]
        guard let program = program, !program.isEmpty, !tools.contains(where: program.hasPrefix) else { return label }
        if let range = program.range(of: ".app/") {
            return (String(program[..<range.lowerBound]) as NSString).lastPathComponent
        }
        return (program as NSString).lastPathComponent
    }

    init?(from dict: [String: Any]) {
        guard let label = dict["label"] as? String else { return nil }
        self.label = label
        self.kind = dict["kind"] as? String ?? ""
        self.program = dict["program"] as? String
        self.enabled = dict["enabled"] as? Bool ?? false
        self.filePath = dict["file_path"] as? String ?? label
        self.runAtLoad = dict["run_at_load"] as? Bool ?? false
        self.canToggle = dict["can_toggle"] as? Bool ?? false
        self.programMissing = dict["program_missing"] as? Bool ?? false
    }
}

// MARK: - Data Models

struct ScanResult {
    let scanId: String
    let profile: String
    let durationSecs: Double
    let totalReclaimable: UInt64
    var totalReclaimableFormatted: String { formatBytes(totalReclaimable) }
    let totalFiles: Int
    let items: [ScanItem]
    let errors: [String]

    init?(from dict: [String: Any]) {
        guard let profile = dict["profile"] as? String else { return nil }
        self.scanId = dict["scan_id"] as? String ?? ""
        self.profile = profile
        self.durationSecs = dict["duration_secs"] as? Double ?? 0
        self.totalReclaimable = dict["total_reclaimable"] as? UInt64 ?? 0
        self.totalFiles = dict["total_files"] as? Int ?? 0
        self.errors = dict["errors"] as? [String] ?? []
        self.items = (dict["items"] as? [[String: Any]] ?? []).compactMap { ScanItem(from: $0) }
    }
}

struct ScanEntry: Identifiable, Hashable {
    var id: String { path }
    let path: String
    let sizeBytes: UInt64
    var sizeFormatted: String { formatBytes(sizeBytes) }
    let modified: String?

    init?(from dict: [String: Any]) {
        guard let path = dict["path"] as? String else { return nil }
        self.path = path
        self.sizeBytes = dict["size_bytes"] as? UInt64 ?? 0
        self.modified = dict["modified"] as? String
    }

    var name: String { (path as NSString).lastPathComponent }
}

struct ScanItem: Identifiable {
    /// Index of the item in its scan (stable for that scan_id).
    let id: Int
    let name: String
    let category: String
    let path: String
    let sizeBytes: UInt64
    var sizeFormatted: String { formatBytes(sizeBytes) }
    let reclaimableBytes: UInt64
    var reclaimableFormatted: String { formatBytes(reclaimableBytes) }
    let fileCount: Int
    let entryCount: Int
    let safety: String
    let reason: String
    let reviewOnly: Bool
    let cleanable: Bool
    let toolAction: String?
    let entries: [ScanEntry]

    var icon: String {
        if category.contains("Dev:") { return "wrench.and.screwdriver" }
        if category.contains("Cache") { return "folder" }
        if category.contains("Log") { return "doc.text" }
        if category.contains("Temp") { return "trash" }
        if category.contains("Crash") { return "exclamationmark.triangle" }
        if category.contains("Large") { return "doc.zipper" }
        return "folder"
    }

    /// True when APFS clones make the real savings noticeably smaller than the size.
    var hasSharedBlocks: Bool { reclaimableBytes + 1_048_576 < sizeBytes }

    init?(from dict: [String: Any]) {
        guard let name = dict["name"] as? String else { return nil }
        self.id = dict["id"] as? Int ?? -1
        self.name = name
        self.category = dict["category"] as? String ?? ""
        self.path = dict["path"] as? String ?? ""
        self.sizeBytes = dict["size_bytes"] as? UInt64 ?? 0
        self.reclaimableBytes = dict["reclaimable_bytes"] as? UInt64 ?? self.sizeBytes
        self.fileCount = dict["file_count"] as? Int ?? 0
        self.entryCount = dict["entry_count"] as? Int ?? 0
        self.safety = dict["safety"] as? String ?? "Caution"
        self.reason = dict["reason"] as? String ?? ""
        self.reviewOnly = dict["review_only"] as? Bool ?? false
        self.cleanable = dict["cleanable"] as? Bool ?? true
        self.toolAction = dict["tool_action"] as? String
        self.entries = (dict["entries"] as? [[String: Any]] ?? []).compactMap { ScanEntry(from: $0) }
    }
}

struct DiskCategory: Identifiable {
    var id: String { path + name }
    let name: String
    let path: String
    let size: UInt64
    var sizeFormatted: String { formatBytes(size) }

    init?(from dict: [String: Any]) {
        guard let name = dict["name"] as? String else { return nil }
        self.name = name
        self.path = dict["path"] as? String ?? ""
        self.size = dict["size"] as? UInt64 ?? 0
    }
}

struct AppInfo: Identifiable, Hashable {
    static func == (lhs: AppInfo, rhs: AppInfo) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    var id: String { path }
    let name: String
    let bundleId: String?
    let version: String?
    let path: String
    let isApple: Bool
    let appSize: UInt64
    var appSizeFormatted: String { formatBytes(appSize) }
    let totalSize: UInt64
    var totalSizeFormatted: String { formatBytes(totalSize) }
    let leftoversSize: UInt64
    var leftoversFormatted: String { formatBytes(leftoversSize) }
    let source: String
    let lastOpened: String?
    let associatedFiles: [AssociatedFileInfo]

    /// Identifier passed to the core: bundle id when known, else the bundle path.
    var identifier: String { bundleId ?? path }

    var regenerableSize: UInt64 {
        associatedFiles.filter { $0.regenerable }.reduce(0) { $0 + $1.size }
    }

    init?(from dict: [String: Any]) {
        guard let name = dict["name"] as? String else { return nil }
        self.name = name
        self.bundleId = dict["bundle_id"] as? String
        self.version = dict["version"] as? String
        self.path = dict["path"] as? String ?? ""
        self.isApple = dict["is_apple"] as? Bool ?? false
        self.appSize = dict["app_size"] as? UInt64 ?? 0
        self.totalSize = dict["total_size"] as? UInt64 ?? 0
        self.leftoversSize = dict["leftovers_size"] as? UInt64 ?? 0
        self.source = dict["source"] as? String ?? ""
        self.lastOpened = dict["last_opened"] as? String
        self.associatedFiles = (dict["associated_files"] as? [[String: Any]] ?? []).compactMap { AssociatedFileInfo(from: $0) }
    }
}

struct AssociatedFileInfo: Identifiable, Hashable {
    var id: String { path }
    let path: String
    let size: UInt64
    var sizeFormatted: String { formatBytes(size) }
    let kind: String
    let matchedBy: String
    let needsConfirmation: Bool
    let regenerable: Bool

    init?(from dict: [String: Any]) {
        self.path = dict["path"] as? String ?? ""
        self.size = dict["size"] as? UInt64 ?? 0
        self.kind = dict["kind"] as? String ?? ""
        self.matchedBy = dict["matched_by"] as? String ?? ""
        self.needsConfirmation = dict["needs_confirmation"] as? Bool ?? false
        self.regenerable = dict["regenerable"] as? Bool ?? false
    }
}

struct SkippedInfo: Identifiable, Hashable {
    var id: String { path + reason }
    let path: String
    let reason: String
}

struct CleanResult {
    let mode: String
    let filesRemoved: Int
    let bytesFreed: UInt64
    var bytesFreedFormatted: String { formatBytes(bytesFreed) }
    let bytesStaged: UInt64
    var bytesStagedFormatted: String { formatBytes(bytesStaged) }
    let sessionId: String?
    let expiresAt: String?
    let errors: [String]
    let warnings: [String]
    let toolActions: [String]
    let skipped: [SkippedInfo]

    var isSoftDelete: Bool { mode == "soft_delete" }

    init?(from dict: [String: Any]) {
        self.mode = dict["mode"] as? String ?? ""
        self.filesRemoved = dict["files_removed"] as? Int ?? 0
        self.bytesFreed = dict["bytes_freed"] as? UInt64 ?? 0
        self.bytesStaged = dict["bytes_staged"] as? UInt64 ?? 0
        self.sessionId = dict["session_id"] as? String
        self.expiresAt = dict["expires_at"] as? String
        self.errors = dict["errors"] as? [String] ?? []
        self.warnings = dict["warnings"] as? [String] ?? []
        self.toolActions = dict["tool_actions"] as? [String] ?? []
        self.skipped = (dict["skipped"] as? [[String: Any]] ?? []).compactMap {
            guard let p = $0["path"] as? String else { return nil }
            return SkippedInfo(path: p, reason: $0["reason"] as? String ?? "")
        }
    }
}

struct PrivacyResult {
    let browserProfiles: [BrowserProfileInfo]
    let trackingApps: [TrackingAppInfo]
    let totalPrivacyDataSize: UInt64
    var totalPrivacyDataFormatted: String { formatBytes(totalPrivacyDataSize) }
    let cookieLocationsCount: Int

    init?(from dict: [String: Any]) {
        self.totalPrivacyDataSize = dict["total_privacy_data_size"] as? UInt64 ?? 0
        self.cookieLocationsCount = dict["cookie_locations_count"] as? Int ?? 0

        if let profiles = dict["browser_profiles"] as? [[String: Any]] {
            self.browserProfiles = profiles.compactMap { BrowserProfileInfo(from: $0) }
        } else {
            self.browserProfiles = []
        }

        if let apps = dict["tracking_apps"] as? [[String: Any]] {
            self.trackingApps = apps.compactMap { TrackingAppInfo(from: $0) }
        } else {
            self.trackingApps = []
        }
    }
}

struct BrowserProfileInfo: Identifiable {
    let id = UUID()
    let browser: String
    let running: Bool
    let cookiesSize: UInt64
    var cookiesSizeFormatted: String { formatBytes(cookiesSize) }
    let historySize: UInt64
    let cacheSize: UInt64
    var cacheSizeFormatted: String { formatBytes(cacheSize) }
    let totalSize: UInt64
    var totalSizeFormatted: String { formatBytes(totalSize) }

    init?(from dict: [String: Any]) {
        guard let browser = dict["browser"] as? String else { return nil }
        self.browser = browser
        self.running = dict["running"] as? Bool ?? false
        self.cookiesSize = dict["cookies_size"] as? UInt64 ?? 0
        self.historySize = dict["history_size"] as? UInt64 ?? 0
        self.cacheSize = dict["cache_size"] as? UInt64 ?? 0
        self.totalSize = dict["total_size"] as? UInt64 ?? 0
    }
}

struct TrackingAppInfo: Identifiable {
    let id = UUID()
    let name: String
    let kind: String
    let dataSize: UInt64
    var dataSizeFormatted: String { formatBytes(dataSize) }

    init?(from dict: [String: Any]) {
        guard let name = dict["name"] as? String else { return nil }
        self.name = name
        self.kind = dict["kind"] as? String ?? ""
        self.dataSize = dict["data_size"] as? UInt64 ?? 0
    }
}

struct DockerPart: Identifiable {
    var id: String { name }
    let name: String
    let icon: String
    let count: Int?
    let size: UInt64
}

struct DockerResult {
    let parts: [DockerPart]
    let installed: Bool
    let running: Bool
    let totalSize: UInt64
    var totalSizeFormatted: String { formatBytes(totalSize) }
    let reclaimable: UInt64
    var reclaimableFormatted: String { formatBytes(reclaimable) }

    init?(from dict: [String: Any]) {
        self.installed = dict["installed"] as? Bool ?? false
        self.running = dict["running"] as? Bool ?? false
        self.totalSize = dict["total_size"] as? UInt64 ?? 0
        self.reclaimable = dict["reclaimable"] as? UInt64 ?? 0
        func part(_ key: String, _ name: String, _ icon: String) -> DockerPart {
            let d = dict[key] as? [String: Any] ?? [:]
            return DockerPart(name: name, icon: icon, count: d["count"] as? Int, size: d["size"] as? UInt64 ?? 0)
        }
        self.parts = [
            part("images", "Images", "square.stack.3d.up"),
            part("containers", "Containers", "shippingbox"),
            part("volumes", "Volumes", "cylinder"),
            part("build_cache", "Build cache", "hammer"),
        ]
    }
}

struct DockerPruneInfo {
    let containersRemoved: Int
    let imagesRemoved: Int
    let volumesRemoved: Int
    let bytesFreed: UInt64
    let errors: [String]

    init?(from dict: [String: Any]) {
        self.containersRemoved = dict["containers_removed"] as? Int ?? 0
        self.imagesRemoved = dict["images_removed"] as? Int ?? 0
        self.volumesRemoved = dict["volumes_removed"] as? Int ?? 0
        self.bytesFreed = dict["bytes_freed"] as? UInt64 ?? 0
        self.errors = dict["errors"] as? [String] ?? []
    }
}

struct UndoSession: Identifiable {
    var id: String { sessionId }
    let sessionId: String
    let profile: String
    let date: Date?
    let expires: Date?
    /// What the session still occupies on disk.
    let stagedSize: UInt64
    let mode: String
    let totalFiles: Int
    let totalBytes: UInt64
    var totalBytesFormatted: String { formatBytes(totalBytes) }
    let restored: Bool
    let isExpired: Bool

    /// Also after the undo window, as long as the files haven't been deleted.
    var canUndo: Bool { mode == "soft_delete" && !restored && stagedSize > 0 }

    init?(from dict: [String: Any]) {
        guard let sid = dict["session_id"] as? String else { return nil }
        self.sessionId = sid
        self.profile = dict["profile"] as? String ?? ""
        self.date = Dates.parse(dict["timestamp"] as? String)
        self.expires = Dates.parse(dict["expires_at"] as? String)
        self.stagedSize = dict["staged_size"] as? UInt64 ?? 0
        self.mode = dict["mode"] as? String ?? ""
        self.totalFiles = dict["total_files"] as? Int ?? 0
        self.totalBytes = dict["total_bytes"] as? UInt64 ?? 0
        self.restored = dict["restored"] as? Bool ?? false
        self.isExpired = dict["is_expired"] as? Bool ?? false
    }
}

struct UndoResult {
    let sessionId: String
    let restoredCount: Int
    let restoredBytes: UInt64
    var restoredBytesFormatted: String { formatBytes(restoredBytes) }
    /// Items that couldn't be put back; they stay in the undo area.
    let remaining: Int
    let errors: [String]

    init?(from dict: [String: Any]) {
        self.sessionId = dict["session_id"] as? String ?? ""
        self.remaining = dict["remaining"] as? Int ?? 0
        self.restoredCount = dict["restored_count"] as? Int ?? 0
        self.restoredBytes = dict["restored_bytes"] as? UInt64 ?? 0
        self.errors = dict["errors"] as? [String] ?? []
    }
}

struct ProfileInfo: Identifiable {
    var id: String { name }
    let name: String
    let description: String
    let aggression: String

    init?(from dict: [String: Any]) {
        guard let name = dict["name"] as? String else { return nil }
        self.name = name
        self.description = dict["description"] as? String ?? ""
        self.aggression = dict["aggression"] as? String ?? ""
    }

    var title: String { ProfileInfo.title(for: name) }

    static func title(for name: String) -> String {
        switch name {
        case "quick", "quick_sweep": return "Quick sweep"
        case "deep", "deep_clean": return "Deep clean"
        default:
            let words = name.replacingOccurrences(of: "_", with: " ")
            return words.prefix(1).uppercased() + words.dropFirst()
        }
    }
}

struct AppCleanResult {
    let appName: String
    let filesRemoved: Int
    let bytesFreed: UInt64
    var bytesFreedFormatted: String { formatBytes(bytesFreed) }
    let bytesStaged: UInt64
    var bytesStagedFormatted: String { formatBytes(bytesStaged) }
    let sessionId: String?
    let removedPaths: [String]
    let skipped: [String]
    let errors: [String]

    init?(from dict: [String: Any]) {
        self.appName = dict["app_name"] as? String ?? ""
        self.filesRemoved = dict["files_removed"] as? Int ?? 0
        self.bytesFreed = dict["bytes_freed"] as? UInt64 ?? 0
        self.bytesStaged = dict["bytes_staged"] as? UInt64 ?? 0
        self.sessionId = dict["session_id"] as? String
        self.removedPaths = dict["removed_paths"] as? [String] ?? []
        self.skipped = dict["skipped"] as? [String] ?? []
        self.errors = dict["errors"] as? [String] ?? []
    }
}

// MARK: - Install info / orphans

struct ReceiptInfo: Identifiable {
    var id: String { pkgId }
    let pkgId: String
    let version: String?
    let fileCount: Int
    let forgetCommand: String
}

struct InstallInfoResult {
    let receipts: [ReceiptInfo]
    let brewCask: String?
    let brewZap: [AssociatedFileInfo]

    init?(from dict: [String: Any]) {
        self.brewCask = dict["brew_cask"] as? String
        self.brewZap = (dict["brew_zap"] as? [[String: Any]] ?? []).compactMap { AssociatedFileInfo(from: $0) }
        self.receipts = (dict["receipts"] as? [[String: Any]] ?? []).compactMap {
            guard let id = $0["pkg_id"] as? String else { return nil }
            return ReceiptInfo(
                pkgId: id,
                version: $0["version"] as? String,
                fileCount: $0["file_count"] as? Int ?? 0,
                forgetCommand: $0["forget_command"] as? String ?? ""
            )
        }
    }
}

struct OrphanGroupInfo: Identifiable {
    var id: String { bundleId }
    let bundleId: String
    let totalSize: UInt64
    var totalSizeFormatted: String { formatBytes(totalSize) }
    let files: [AssociatedFileInfo]

    init?(from dict: [String: Any]) {
        guard let id = dict["bundle_id"] as? String else { return nil }
        self.bundleId = id
        self.totalSize = dict["total_size"] as? UInt64 ?? 0
        self.files = (dict["files"] as? [[String: Any]] ?? []).compactMap { AssociatedFileInfo(from: $0) }
    }
}

// MARK: - Duplicates

struct DupMember: Identifiable, Hashable {
    var id: String { path }
    let path: String
    let sizeBytes: UInt64
    var sizeFormatted: String { formatBytes(sizeBytes) }
    let similarity: Double
}

struct DupGroup: Identifiable {
    let id = UUID()
    let matchType: String
    let wastedBytes: UInt64
    var wastedFormatted: String { formatBytes(wastedBytes) }
    let members: [DupMember]

    init?(from dict: [String: Any]) {
        self.matchType = dict["match_type"] as? String ?? ""
        self.wastedBytes = dict["wasted_bytes"] as? UInt64 ?? 0
        self.members = (dict["members"] as? [[String: Any]] ?? []).compactMap {
            guard let p = $0["path"] as? String else { return nil }
            return DupMember(
                path: p,
                sizeBytes: $0["size_bytes"] as? UInt64 ?? 0,
                similarity: $0["similarity"] as? Double ?? 1
            )
        }
        if members.count < 2 { return nil }
    }
}

struct DupResult {
    let filesScanned: Int
    let totalWasted: UInt64
    var totalWastedFormatted: String { formatBytes(totalWasted) }
    let exactGroups: [DupGroup]
    let similarGroups: [DupGroup]

    init?(from dict: [String: Any]) {
        self.filesScanned = dict["files_scanned"] as? Int ?? 0
        self.totalWasted = dict["total_wasted"] as? UInt64 ?? 0
        self.exactGroups = (dict["exact_groups"] as? [[String: Any]] ?? []).compactMap { DupGroup(from: $0) }
        self.similarGroups = (dict["similar_groups"] as? [[String: Any]] ?? []).compactMap { DupGroup(from: $0) }
    }
}

// MARK: - Disk map / System Data / Schedule

struct DiskNode: Identifiable {
    let id: String
    let name: String
    let path: String
    let size: UInt64
    let reclaimable: UInt64
    let files: Int
    let isDir: Bool
    let isOther: Bool
    let children: [DiskNode]

    /// At least 5 % (and 1 MB) also belongs to APFS clones or hard links elsewhere.
    var isLargelyShared: Bool {
        let shared = size > reclaimable ? size - reclaimable : 0
        return shared >= max(1_048_576, size / 20)
    }

    init?(from dict: [String: Any]) {
        guard let name = dict["name"] as? String else { return nil }
        self.name = name
        self.path = dict["path"] as? String ?? ""
        self.size = dict["size"] as? UInt64 ?? 0
        self.reclaimable = dict["reclaimable"] as? UInt64 ?? self.size
        self.files = dict["files"] as? Int ?? 0
        self.isDir = dict["is_dir"] as? Bool ?? false
        self.isOther = dict["is_other"] as? Bool ?? false
        self.id = path + (isOther ? "#other" : "") + "|" + name
        self.children = (dict["children"] as? [[String: Any]] ?? []).compactMap { DiskNode(from: $0) }
    }
}

struct SystemDataEntryInfo: Identifiable {
    var id: String { name }
    let name: String
    let description: String
    let size: UInt64?
    let advice: String
    let tidymacCanClean: Bool
}

struct SystemDataInfo {
    let entries: [SystemDataEntryInfo]
    let notes: [String]
    let snapshotCount: Int

    init?(from dict: [String: Any]) {
        self.notes = dict["notes"] as? [String] ?? []
        self.snapshotCount = (dict["local_snapshots"] as? [String] ?? []).count
        self.entries = (dict["entries"] as? [[String: Any]] ?? []).compactMap {
            guard let n = $0["name"] as? String else { return nil }
            return SystemDataEntryInfo(
                name: n,
                description: $0["description"] as? String ?? "",
                size: $0["size"] as? UInt64,
                advice: $0["advice"] as? String ?? "",
                tidymacCanClean: $0["tidymac_can_clean"] as? Bool ?? false
            )
        }
    }
}

struct ReportInfo {
    let timestamp: String
    let profile: String
    let totalReclaimable: UInt64
}

struct ScheduleInfo {
    let installed: Bool
    let profile: String?
    let interval: String?
    let latestReport: ReportInfo?

    init?(from dict: [String: Any]) {
        self.installed = dict["installed"] as? Bool ?? false
        self.profile = dict["profile"] as? String
        self.interval = dict["interval"] as? String
        if let r = dict["latest_report"] as? [String: Any] {
            self.latestReport = ReportInfo(
                timestamp: r["timestamp"] as? String ?? "",
                profile: r["profile"] as? String ?? "",
                totalReclaimable: r["total_reclaimable"] as? UInt64 ?? 0
            )
        } else {
            self.latestReport = nil
        }
    }
}
