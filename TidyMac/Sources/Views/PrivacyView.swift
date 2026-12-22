import SwiftUI

struct PrivacyView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var caches = true
    @State private var browserCookies = false
    @State private var appCookies = false
    @State private var confirm = false

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Privacy", subtitle: "What browsers and apps remember about you") {
                RefreshButton(isLoading: viewModel.privacy.isLoading, label: "Check again") { viewModel.loadPrivacy() }
            }
            Divider()
            FullDiskAccessNotice(viewModel: viewModel)
            LoadableContent(state: viewModel.privacy, loading: "Checking browsers and apps…", retry: viewModel.loadPrivacy) { result in
                if result.browserProfiles.isEmpty && result.trackingApps.isEmpty {
                    EmptyState(title: "Nothing found", icon: "lock.shield", message: "No browser data or known trackers on this Mac.")
                } else {
                    ScrollView { content(result).padding(20) }
                }
            }
        }
        .onAppear { if viewModel.privacy.isIdle { viewModel.loadPrivacy() } }
        .confirmationDialog("Clean privacy data?", isPresented: $confirm) {
            Button("Move to undo area") {
                viewModel.cleanPrivacy(caches: caches, browserCookies: browserCookies, appCookies: appCookies)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Quit your browsers first: running ones are skipped. You can put everything back from History for \(viewModel.undoWindow).")
        }
    }

    private func content(_ result: PrivacyResult) -> some View {
        VStack(spacing: 16) {
            HStack(spacing: 32) {
                Stat(value: result.totalPrivacyDataFormatted, label: "Stored in total", icon: "lock.shield")
                Stat(value: "\(result.cookieLocationsCount)", label: "Places with cookies", icon: "circle.grid.cross")
                Stat(value: "\(result.trackingApps.count)", label: "Apps that track use", icon: "eye")
                Spacer(minLength: 0)
            }
            .card()

            if !result.browserProfiles.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Browsers").font(.headline)
                    Grid(alignment: .trailing, horizontalSpacing: 24, verticalSpacing: 8) {
                        GridRow {
                            Text("Browser").gridColumnAlignment(.leading)
                            Text("Cookies")
                            Text("History")
                            Text("Cache")
                            Text("Total")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        Divider()
                        ForEach(result.browserProfiles) { browser in
                            GridRow {
                                HStack(spacing: 6) {
                                    Text(browser.browser).fontWeight(.medium)
                                    if browser.running { Tag("Open", color: TidyTheme.amber).help("Quit it to clean its data") }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Text(browser.cookiesSizeFormatted)
                                Text(formatBytes(browser.historySize))
                                Text(browser.cacheSizeFormatted)
                                Text(browser.totalSizeFormatted).fontWeight(.medium)
                            }
                            .monospacedDigit()
                        }
                    }
                }
                .card()
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Clean").font(.headline)
                Toggle("Browser caches", isOn: $caches)
                Toggle("Browser cookies (signs you out of websites)", isOn: $browserCookies)
                Toggle("App cookies (signs you out of some apps)", isOn: $appCookies)
                Text("Browsing history is never touched.").font(.caption).foregroundStyle(.secondary)
                Button("Clean privacy data…") { confirm = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.activity != nil || !(caches || browserCookies || appCookies))
            }
            .toggleStyle(.checkbox)
            .card()

            if !result.trackingApps.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Apps that track use").font(.headline)
                    ForEach(result.trackingApps) { app in
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(app.name)
                                Text(app.kind).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(app.dataSizeFormatted).foregroundStyle(.secondary).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .card()
            }
        }
    }
}
