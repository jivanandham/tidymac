import SwiftUI

// Building blocks shared by every page, so loading, empty and error states look
// and behave the same everywhere.

/// Title, one line of context, and the page's actions on the right.
struct PageHeader<Actions: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title)
                    .fontWeight(.bold)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 12)
            actions
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }
}

/// Refresh button that turns into a spinner while loading, without moving the header.
struct RefreshButton: View {
    let isLoading: Bool
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if isLoading {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: "arrow.clockwise")
            }
        }
        .frame(minWidth: 32)
        .disabled(isLoading)
        .help("\(label) (⌘R)")
        .accessibilityLabel(isLoading ? "Loading" : label)
    }
}

struct LoadingState: View {
    let message: String
    var onCancel: (() -> Void)?

    var body: some View {
        VStack(spacing: 14) {
            ProgressView()
            Text(message).foregroundStyle(.secondary)
            if let onCancel = onCancel {
                Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct EmptyState<Actions: View>: View {
    let title: String
    let icon: String
    let message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: icon)
        } description: {
            Text(message)
        } actions: {
            actions
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension EmptyState where Actions == EmptyView {
    init(title: String, icon: String, message: String) {
        self.init(title: title, icon: icon, message: message) { EmptyView() }
    }
}

/// One line about a problem or hint, at the place it concerns.
struct NoticeBar<Actions: View>: View {
    enum Kind {
        case info, warning
        var icon: String { self == .info ? "info.circle.fill" : "exclamationmark.triangle.fill" }
        var color: Color { self == .info ? TidyTheme.sapphire : TidyTheme.amber }
    }

    let kind: Kind
    let message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: kind.icon)
                .foregroundStyle(kind.color)
                .accessibilityLabel(kind == .warning ? "Warning" : "Note")
            Text(message)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                // Without a floor, measuring the window's minimum size wraps the
                // message one word per line, and the page claims over 1000 pt of
                // height: macOS then shifts the whole window up under the title bar.
                .frame(minWidth: 280, alignment: .leading)
            Spacer(minLength: 8)
            actions
        }
        .controlSize(.small)
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
        .background(kind.color.opacity(0.1))
    }
}

extension NoticeBar where Actions == EmptyView {
    init(_ kind: Kind, _ message: String) {
        self.init(kind: kind, message: message) { EmptyView() }
    }
}

/// Shows whichever state a `Loadable` is in. A failed refresh keeps the old content
/// on screen with a notice above it.
struct LoadableContent<Value, Content: View>: View {
    let state: Loadable<Value>
    let loading: String
    var onCancel: (() -> Void)?
    let retry: () -> Void
    @ViewBuilder var content: (Value) -> Content

    var body: some View {
        if let value = state.value {
            VStack(spacing: 0) {
                if let error = state.error {
                    NoticeBar(kind: .warning, message: "Couldn't refresh: \(error)") {
                        Button("Try again", action: retry)
                    }
                }
                content(value)
            }
        } else if let error = state.error {
            EmptyState(title: "That didn't work", icon: "exclamationmark.triangle", message: error) {
                Button("Try again", action: retry)
            }
        } else {
            LoadingState(message: loading, onCancel: onCancel)
        }
    }
}

/// A figure with its name.
struct Stat: View {
    let value: String
    let label: String
    var icon: String?
    var color: Color = TidyTheme.sapphire

    var body: some View {
        HStack(spacing: 10) {
            if let icon = icon {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(color)
                    .frame(width: 24)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.title3)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value)")
    }
}

/// Small word on a tinted capsule. The word carries the meaning, not the colour.
struct Tag: View {
    let text: String
    var color: Color = .secondary

    init(_ text: String, color: Color = .secondary) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(.caption2)
            .fontWeight(.medium)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.18), in: Capsule())
    }
}

/// Name above its full path, shortened in the middle.
struct PathLabel: View {
    let path: String
    var name: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name ?? (path as NSString).lastPathComponent).lineLimit(1)
            Text((path as NSString).abbreviatingWithTildeInPath)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .help(path)
    }
}

struct ShowInFinderButton: View {
    let path: String

    var body: some View {
        Button {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        } label: {
            Image(systemName: "arrow.up.forward.app")
        }
        .buttonStyle(.borderless)
        .help("Show in Finder")
        .accessibilityLabel("Show \((path as NSString).lastPathComponent) in Finder")
    }
}

/// Checkbox for membership in a selection.
struct SelectionBox<ID: Hashable>: View {
    let id: ID
    let name: String
    @Binding var selection: Set<ID>

    var body: some View {
        Toggle(name, isOn: Binding(
            get: { selection.contains(id) },
            set: { on in if on { selection.insert(id) } else { selection.remove(id) } }
        ))
        .toggleStyle(.checkbox)
        .labelsHidden()
        .accessibilityLabel(name)
    }
}

/// Selection summary and the page's main action, fixed to the bottom edge.
struct ActionBar<Actions: View>: View {
    let summary: String
    let detail: String
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(summary).fontWeight(.medium).monospacedDigit()
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                actions
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
        .background(.bar)
    }
}

/// Real app icon, cached because lists ask for it on every redraw.
struct AppIcon: View {
    let path: String
    var size: CGFloat = 32

    private static let cache = NSCache<NSString, NSImage>()

    private var image: NSImage {
        if let cached = Self.cache.object(forKey: path as NSString) { return cached }
        let icon = NSWorkspace.shared.icon(forFile: path)
        Self.cache.setObject(icon, forKey: path as NSString)
        return icon
    }

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct FullDiskAccessNotice: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        if !viewModel.hasFullDiskAccess {
            NoticeBar(
                kind: .info,
                message: "macOS hides some folders from TidyMac, such as Safari and Mail data. Allow Full Disk Access to include them."
            ) {
                Button("Open System Settings") { viewModel.openFullDiskAccessSettings() }
            }
        }
    }
}

struct ProfilePicker: View {
    @ObservedObject var viewModel: AppViewModel
    @Binding var selection: String

    private var names: [String] {
        let known = viewModel.profiles.map { $0.name }
        let all = known.isEmpty ? ["quick", "developer", "creative", "deep"] : known
        return all.contains(selection) ? all : all + [selection]
    }

    var body: some View {
        Picker("Profile", selection: $selection) {
            ForEach(names, id: \.self) { Text(ProfileInfo.title(for: $0)).tag($0) }
        }
    }
}

/// Result of any action: what happened, what didn't, and the way back.
struct OutcomeSheet: View {
    let outcome: Outcome
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 40))
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(outcome.title)
                .font(.title2)
                .fontWeight(.semibold)
                .multilineTextAlignment(.center)
            if let message = outcome.message {
                Text(message)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            if !outcome.rows.isEmpty {
                VStack(spacing: 6) {
                    ForEach(outcome.rows) { row in
                        HStack {
                            Text(row.label)
                            Spacer()
                            Text(row.value).fontWeight(.medium).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .card(padding: 12)
            }
            if !outcome.details.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(outcome.details) { section in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(section.title).font(.callout).fontWeight(.semibold)
                                ForEach(Array(section.lines.prefix(50).enumerated()), id: \.offset) { _, line in
                                    Text(line).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                                }
                                if section.lines.count > 50 {
                                    Text("and \(section.lines.count - 50) more").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 180)
            }
            HStack {
                if outcome.needsFullDiskAccess && !viewModel.hasFullDiskAccess {
                    Button("Allow Full Disk Access…") { viewModel.openFullDiskAccessSettings() }
                }
                Spacer()
                if let session = outcome.undoSessionId {
                    Button("Undo") {
                        dismiss()
                        viewModel.undoSession(id: session)
                    }
                }
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460)
    }

    private var icon: String {
        switch outcome.tone {
        case .success: return "checkmark.circle.fill"
        case .partial: return "exclamationmark.triangle.fill"
        case .failure: return "xmark.octagon.fill"
        }
    }

    private var color: Color {
        switch outcome.tone {
        case .success: return TidyTheme.emerald
        case .partial: return TidyTheme.amber
        case .failure: return TidyTheme.coral
        }
    }
}
