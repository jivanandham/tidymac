import SwiftUI

enum TidyTheme {
    static let emerald = Color(hue: 0.42, saturation: 0.72, brightness: 0.68)
    static let teal = Color(hue: 0.48, saturation: 0.65, brightness: 0.75)
    static let sapphire = Color(hue: 0.58, saturation: 0.70, brightness: 0.72)
    static let coral = Color(hue: 0.03, saturation: 0.65, brightness: 0.90)
    static let amber = Color(hue: 0.10, saturation: 0.75, brightness: 0.92)
    static let lavender = Color(hue: 0.73, saturation: 0.45, brightness: 0.78)
    static let rose = Color(hue: 0.95, saturation: 0.55, brightness: 0.85)

    /// Order for parts of a whole (storage bar, disk map). Neighbours differ clearly.
    static let series: [Color] = [sapphire, amber, teal, lavender, coral, emerald, rose]

    static let cardBackground = Color.primary.opacity(0.04)
    static let cardBorder = Color.primary.opacity(0.08)
    static let cornerRadius: CGFloat = 12
}

/// Accent colour chosen in Settings; `system` follows macOS.
enum AccentChoice: String, CaseIterable, Identifiable {
    case system, emerald, teal, sapphire, coral, amber, lavender, rose

    static let storageKey = "accentColor"

    var id: String { rawValue }
    var title: String { self == .system ? "Same as macOS" : rawValue.capitalized }

    var color: Color? {
        switch self {
        case .system: return nil
        case .emerald: return TidyTheme.emerald
        case .teal: return TidyTheme.teal
        case .sapphire: return TidyTheme.sapphire
        case .coral: return TidyTheme.coral
        case .amber: return TidyTheme.amber
        case .lavender: return TidyTheme.lavender
        case .rose: return TidyTheme.rose
        }
    }
}

private struct AppAccent: ViewModifier {
    @AppStorage(AccentChoice.storageKey) private var choice = AccentChoice.emerald.rawValue

    func body(content: Content) -> some View {
        content.tint((AccentChoice(rawValue: choice) ?? .emerald).color)
    }
}

extension View {
    /// Tint a window with the colour chosen in Settings.
    func appAccent() -> some View { modifier(AppAccent()) }

    func card(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(TidyTheme.cardBackground, in: RoundedRectangle(cornerRadius: TidyTheme.cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: TidyTheme.cornerRadius)
                    .stroke(TidyTheme.cardBorder, lineWidth: 0.5)
            )
    }
}
