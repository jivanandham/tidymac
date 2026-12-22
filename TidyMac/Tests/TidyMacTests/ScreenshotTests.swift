import SwiftUI
import XCTest
@testable import TidyMacApp

/// Renders every page with real data from this Mac to `$TIDYMAC_SCREENSHOTS`, to look
/// at a change without clicking through the app. Skipped unless that's set.
/// Only reads: no page changes anything by being shown.
@MainActor
final class ScreenshotTests: XCTestCase {

    func testRenderPages() async throws {
        guard let folder = ProcessInfo.processInfo.environment["TIDYMAC_SCREENSHOTS"] else {
            throw XCTSkip("Set TIDYMAC_SCREENSHOTS to a folder to render the pages")
        }
        let output = URL(fileURLWithPath: folder, isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        let model = AppViewModel()
        model.runScan()
        try await wait(seconds: 90) { !model.scan.isLoading && !model.categories.isLoading }

        for item in SidebarItem.allCases {
            model.selectedTab = item
            if item == .diskMap { model.openDiskMap() }
            try await render(ContentView(viewModel: model), size: CGSize(width: 1120, height: 740)) {
                try await self.wait(seconds: 150) {
                    ![model.apps.isLoading, model.orphans.isLoading, model.diskTree.isLoading, model.startup.isLoading,
                      model.privacy.isLoading, model.docker.isLoading, model.history.isLoading].contains(true)
                }
            }.write(to: output.appendingPathComponent("\(item).png"))
        }
        // On its own: a window capture leaves out the sidebar's translucent material.
        try await render(SidebarView(viewModel: model), size: CGSize(width: 220, height: 600)) {}
            .write(to: output.appendingPathComponent("sidebar.png"))
        try await render(SettingsView(viewModel: model), size: CGSize(width: 540, height: 440)) {}
            .write(to: output.appendingPathComponent("settings.png"))
        let outcome = Outcome(clean: try XCTUnwrap(CleanResult(from: [
            "mode": "soft_delete", "files_removed": 12, "bytes_staged": UInt64(3_200_000_000), "session_id": "example",
            "expires_at": "2030-01-01T00:00:00Z", "skipped": [["path": "/tmp/busy", "reason": "in use"]],
        ])))
        try await render(OutcomeSheet(outcome: outcome, viewModel: model), size: CGSize(width: 460, height: 460)) {}
            .write(to: output.appendingPathComponent("outcome.png"))
    }

    private func wait(seconds: Double, until done: () -> Bool) async throws {
        let end = Date().addingTimeInterval(seconds)
        while !done() && Date() < end { try await Task.sleep(nanoseconds: 100_000_000) }
    }

    /// In a real (off-screen) window, because lists and controls are AppKit views.
    private func render<V: View>(_ view: V, size: CGSize, settle: () async throws -> Void) async throws -> Data {
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -4000, y: 0), size: size),
                              styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: view.appAccent().frame(width: size.width, height: size.height))
        window.contentView = host
        window.orderFrontRegardless()
        try await Task.sleep(nanoseconds: 700_000_000)
        try await settle()
        try await Task.sleep(nanoseconds: 700_000_000)
        host.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        window.close()
        return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    }
}
