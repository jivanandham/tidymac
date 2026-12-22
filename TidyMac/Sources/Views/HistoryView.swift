import SwiftUI

struct HistoryView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var confirmPurge = false
    @State private var sessionToUndo: UndoSession?

    private var staged: UInt64 { viewModel.staging?.totalSize ?? 0 }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "History", subtitle: "What you cleaned, and the way back") {
                Button("Empty undo area…") { confirmPurge = true }
                    .disabled(viewModel.activity != nil || (viewModel.staging?.sessionCount ?? 0) == 0)
                RefreshButton(isLoading: viewModel.history.isLoading, label: "Reload history") { viewModel.loadHistory() }
            }
            Divider()
            if staged > 0 {
                NoticeBar(.info, "\(formatBytes(staged)) still on disk in the undo area. Each clean is kept for \(viewModel.undoWindow).")
            }
            LoadableContent(state: viewModel.history, loading: "Loading history…", retry: viewModel.loadHistory) { sessions in
                if sessions.isEmpty {
                    EmptyState(title: "Nothing cleaned yet", icon: "clock.arrow.circlepath",
                               message: "Every clean is listed here so you can undo it.") {
                        Button("Go to Scan & clean") { viewModel.selectedTab = .scan }
                    }
                } else {
                    List(sessions) { session in
                        SessionRow(session: session, disabled: viewModel.activity != nil) { sessionToUndo = session }
                    }
                    .listStyle(.inset)
                }
            }
        }
        .onAppear { viewModel.loadHistory() }
        .confirmationDialog(
            "Undo this clean?",
            isPresented: Binding(get: { sessionToUndo != nil }, set: { if !$0 { sessionToUndo = nil } }),
            presenting: sessionToUndo
        ) { session in
            Button("Put \(counted(session.totalFiles, "item")) back") { viewModel.undoSession(id: session.sessionId) }
            Button("Cancel", role: .cancel) {}
        } message: { session in
            Text("\(session.totalBytesFormatted) goes back to where it was. Newer files with the same name are not overwritten.")
        }
        .confirmationDialog("Empty the undo area?", isPresented: $confirmPurge) {
            if let expired = viewModel.staging, expired.expiredCount > 0, expired.expiredCount < expired.sessionCount {
                Button("Delete only expired cleans (\(formatBytes(expired.expiredSize)))") { viewModel.purgeStaging(all: false) }
            }
            Button("Delete everything (\(formatBytes(staged)))", role: .destructive) { viewModel.purgeStaging(all: true) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Frees the space now. The files are gone for good and can't be put back.")
        }
    }
}

private struct SessionRow: View {
    let session: UndoSession
    let disabled: Bool
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.secondary)
                .frame(width: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(session.totalBytesFormatted) from \(counted(session.totalFiles, "item"))").fontWeight(.medium)
                Text([session.date.map { $0.formatted(date: .abbreviated, time: .shortened) }, ProfileInfo.title(for: session.profile)]
                    .compactMap { $0 }.joined(separator: ", "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(status).foregroundStyle(.secondary)
            if session.canUndo {
                Button("Undo…", action: onUndo).disabled(disabled)
            }
        }
        .padding(.vertical, 5)
        .help("Session \(session.sessionId)")
    }

    private var status: String {
        if session.restored { return "Put back" }
        if session.mode == "hard_delete" { return "Deleted permanently" }
        if session.isExpired { return "Undo window over" }
        return session.expires.map { "Kept until \($0.formatted(date: .abbreviated, time: .omitted))" } ?? "Can be undone"
    }

    private var icon: String {
        if session.restored { return "arrow.uturn.backward.circle" }
        if session.mode == "hard_delete" { return "trash" }
        if session.isExpired { return "clock.badge.xmark" }
        return "archivebox"
    }
}
