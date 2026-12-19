// TOA UI components v1.4 · 17 Dec 2026 · SwiftUI (iPhone, iPad, Mac)
// Needs ToaColor.swift from 26_Design_Tokens. Same rules as toa-components.css.
//
//   Button("نشر العرض", systemImage: "paperplane") { … }.buttonStyle(.toa(.main))
//   Button("إضافة عميل", systemImage: "plus") { … }.buttonStyle(.toa(.primary))
//   Button("تعديل", systemImage: "pencil") { … }.buttonStyle(.toa(.secondary))
//   Button("حذف", systemImage: "trash", role: .destructive) { … }.buttonStyle(.toa(.danger))
//   Text("الحملات").toaSelected(isOn)            // gold on green
//   ToaRowDivider()                              // hairline between rows, inset from the start edge
//   RootView().toaDark(.charcoal)                // app uses the charcoal dark (default .green)
//   Every Button and Link gets a .toa style or .buttonStyle(.plain): never leave the system
//   style, or iOS draws its own tinted glass behind it (gold halo in dark mode).
//   Fonts: four roles, never the system font. Cairo for the brand and controls, IBM Plex Sans Arabic for
//   readable product text, Montserrat for the official Latin and standalone numbers, IBM Plex Mono for code.
//   The app bundles the seven files from 09_Typography/Fonts and calls ToaFonts.register() once at launch
//   (ToaFont.cairo / .plex / .mono / .montserrat, all with relativeTo for Dynamic Type).
//   Sizes are roles from the typography table in toa-tokens.json: 14 small, 15 button/navigation.
//
//   v1.3 adds the pieces every list screen needs:
//   Text("العملاء").toaHeading()                                   // page title: green on light, ivory on dark
//   ToaSignature()                                                 // gold signature under the title (drawn from the start edge)
//   ContentView().toaPage()                                        // page colour + DataTrace tile (asset TOA-DataTrace-Tile)
//   VStack { ToaListRow("اسم العميل", subtitle: "الرياض", icon: "person.2.fill") { ToaBadge("نشط", status: .active) }
//            ToaRowDivider() … }.toaCard()
//   ToaEmptyState(icon: "person.2.fill", title: "لا يوجد عملاء", message: "جرّب حالة أخرى من الفلتر.") { Button("مسح الفلتر") { … }.buttonStyle(.toa(.secondary)) }
//   VStack { … }.toaContentWidth()                                 // at most ToaLayout.contentMax (1200) wide, centred
//   Icons: "plus" = add, "line.3.horizontal.decrease" = filter (the same meanings as 25_UI_Icons).
import SwiftUI
import CoreText
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

public enum ToaFont {
    /// IBM Plex Sans Arabic weights. Medium and SemiBold register as their own families inside the font file,
    /// so call the real PostScript name: `.weight()` would synthesise a fake weight for them.
    /// Product surfaces only (apps and web apps); brand documents stay on Cairo and Montserrat.
    public enum PlexWeight: String, CaseIterable, Sendable {
        case regular = "IBMPlexSansArabic"
        case medium = "IBMPlexSansArabic-Medm"
        case semiBold = "IBMPlexSansArabic-SmBld"
        case bold = "IBMPlexSansArabic-Bold"
    }

    /// Cairo at a role size that scales with Dynamic Type. Never use the system font in a TOA app.
    /// Brand and controls: page titles, buttons, tabs, chips, badges, field labels, window and sheet titles.
    public static func cairo(_ size: CGFloat, _ weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        Font.custom("Cairo", size: size, relativeTo: style).weight(weight)
    }
    /// IBM Plex Sans Arabic for readable text on product surfaces. Each weight uses its real PostScript name.
    public static func plex(_ size: CGFloat, _ weight: PlexWeight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        Font.custom(weight.rawValue, size: size, relativeTo: style)
    }
    /// IBM Plex Mono for code inside products only (code blocks, inline code, commands), weight 400.
    public static let monoPostScriptName = "IBMPlexMono"
    public static func mono(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        Font.custom(monoPostScriptName, size: size, relativeTo: style)
    }
    /// Montserrat for the official Latin, and for standalone numbers, identifiers and links in an interface.
    public static func montserrat(_ size: CGFloat, _ weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        Font.custom("Montserrat", size: size, relativeTo: style).weight(weight)
    }

    #if canImport(UIKit)
    /// UIKit counterpart for text views (UITextView, MFMailCompose), with the real PostScript names and Dynamic Type.
    public static func plexUIFont(_ size: CGFloat, _ weight: PlexWeight = .regular, relativeTo style: UIFont.TextStyle = .body, maximumPointSize: CGFloat? = nil) -> UIFont {
        let base = UIFont(name: weight.rawValue, size: size) ?? UIFont.preferredFont(forTextStyle: style)
        return scaled(base, style: style, maximumPointSize: maximumPointSize)
    }
    public static func monoUIFont(_ size: CGFloat, relativeTo style: UIFont.TextStyle = .body, maximumPointSize: CGFloat? = nil) -> UIFont {
        let base = UIFont(name: monoPostScriptName, size: size) ?? UIFont.preferredFont(forTextStyle: style)
        return scaled(base, style: style, maximumPointSize: maximumPointSize)
    }
    private static func scaled(_ base: UIFont, style: UIFont.TextStyle, maximumPointSize: CGFloat?) -> UIFont {
        let metrics = UIFontMetrics(forTextStyle: style)
        return maximumPointSize.map { metrics.scaledFont(for: base, maximumPointSize: $0) } ?? metrics.scaledFont(for: base)
    }
    #elseif canImport(AppKit)
    /// AppKit counterpart for text views on the Mac (no Dynamic Type there).
    public static func plexNSFont(_ size: CGFloat, _ weight: PlexWeight = .regular) -> NSFont {
        NSFont(name: weight.rawValue, size: size) ?? NSFont.systemFont(ofSize: size)
    }
    public static func monoNSFont(_ size: CGFloat) -> NSFont {
        NSFont(name: monoPostScriptName, size: size) ?? NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
    }
    #endif
}

/// Registers the bundled font files once at launch. Cairo and Montserrat use their family names; the IBM Plex
/// faces use their real PostScript names, because Medium and SemiBold are separate families inside the file.
public enum ToaFonts {
    public static let cairoFamily = "Cairo"
    public static let montserratFamily = "Montserrat"
    public static let plexFamily = "IBM Plex Sans Arabic"
    public static let monoFamily = "IBM Plex Mono"
    /// Resource names (extension .ttf) the app must bundle, from 09_Typography/Fonts.
    public static let files = ["Cairo[slnt,wght]", "Montserrat[wght]",
                               "IBMPlexSansArabic-Regular", "IBMPlexSansArabic-Medium",
                               "IBMPlexSansArabic-SemiBold", "IBMPlexSansArabic-Bold",
                               "IBMPlexMono-Regular"]

    /// Returns true when every file is found and registered (already registered counts as done).
    @discardableResult
    public static func register(bundle: Bundle = .main) -> Bool {
        var allDone = true
        for name in files {
            guard let url = bundle.url(forResource: name, withExtension: "ttf") else { allDone = false; continue }
            var error: Unmanaged<CFError>?
            if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
                let code = error.map { CFErrorGetCode($0.takeRetainedValue()) }
                if code != CTFontManagerError.alreadyRegistered.rawValue { allDone = false }
            }
        }
        return allDone
    }
}

public enum ToaButtonKind { case main, primary, secondary, danger }

/// Which official dark the app uses (v1.5): .green (default) or .charcoal.
/// Set once at the root: `.toaDark(.charcoal)`. Light mode is the same for both.
public enum ToaDark: Sendable { case green, charcoal }

private struct ToaDarkKey: EnvironmentKey { static let defaultValue: ToaDark = .green }
public extension EnvironmentValues {
    var toaDark: ToaDark {
        get { self[ToaDarkKey.self] }
        set { self[ToaDarkKey.self] = newValue }
    }
}

/// Role colours for the chosen dark (same names as ToaColor / ToaCharcoal).
public struct ToaRoles {
    public let dark: ToaDark
    public var page: Color { dark == .charcoal ? ToaCharcoal.surfaceSunken : ToaColor.surfaceSunken }
    public var card: Color { dark == .charcoal ? ToaCharcoal.background : ToaColor.background }
    public var raised: Color { dark == .charcoal ? ToaCharcoal.surface : ToaColor.surface }
    public var border: Color { dark == .charcoal ? ToaCharcoal.border : ToaColor.border }
    public var textPrimary: Color { dark == .charcoal ? ToaCharcoal.textPrimary : ToaColor.textPrimary }
    public var textSecondary: Color { dark == .charcoal ? ToaCharcoal.textSecondary : ToaColor.textSecondary }
    /// DataTrace opacity on the page: 0.6 on light and green dark, 0.3 on charcoal dark.
    public func dataTraceOpacity(_ scheme: ColorScheme) -> Double { dark == .charcoal && scheme == .dark ? 0.3 : 0.6 }
}

public struct ToaButtonStyle: ButtonStyle {
    public var kind: ToaButtonKind
    public var small = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.toaDark) private var toaDark

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ToaFont.cairo(small ? 14 : 15, kind == .main ? .bold : .semibold))
            .padding(.horizontal, small ? 14 : 22)
            .frame(minHeight: small ? 34 : 44)
            .foregroundStyle(foreground)
            .background(Capsule().fill(background))
            .overlay(Capsule().strokeBorder(border, lineWidth: 1.5))
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
            .contentShape(Capsule())
    }

    private var background: Color {
        switch kind {
        case .main: return ToaColor.brandGold
        case .primary: return scheme == .dark ? ToaColor.Green.s700 : ToaColor.brandUiGreen
        case .secondary, .danger: return .clear
        }
    }
    private var foreground: Color {
        switch kind {
        case .main: return ToaColor.brandUiGreen
        case .primary: return scheme == .dark ? ToaColor.brandIvory : .white
        case .secondary: return ToaRoles(dark: toaDark).textPrimary
        case .danger: return ToaColor.error
        }
    }
    private var border: Color {
        switch kind {
        case .main, .primary: return .clear
        case .secondary: return ToaRoles(dark: toaDark).border
        case .danger: return ToaColor.error
        }
    }
}

public extension ButtonStyle where Self == ToaButtonStyle {
    static func toa(_ kind: ToaButtonKind, small: Bool = false) -> ToaButtonStyle {
        ToaButtonStyle(kind: kind, small: small)
    }
}

/// Selected state for chips, tabs and list rows: gold text on green.
public struct ToaSelected: ViewModifier {
    var isOn: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.toaDark) private var toaDark
    public func body(content: Content) -> some View {
        content
            .font(ToaFont.cairo(14, .semibold))
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .foregroundStyle(isOn ? ToaColor.Gold.s200 : ToaRoles(dark: toaDark).textSecondary)
            .background(Capsule().fill(isOn ? (scheme == .dark ? ToaColor.Green.s800 : ToaColor.brandUiGreen) : ToaRoles(dark: toaDark).raised))
            .overlay(Capsule().strokeBorder(isOn ? .clear : ToaRoles(dark: toaDark).border, lineWidth: 1))
    }
}

/// Hairline between rows inside a card: starts under the row text (inset from the
/// start edge), runs to the end edge, same inset in every card. Uses the dark's border.
public struct ToaRowDivider: View {
    public var inset: CGFloat = 16
    @Environment(\.toaDark) private var toaDark
    public init(inset: CGFloat = 16) { self.inset = inset }
    public var body: some View {
        Rectangle().fill(ToaRoles(dark: toaDark).border).frame(height: 1)
            .padding(.leading, inset)   // leading = start edge (right in Arabic RTL)
    }
}

public extension View {
    func toaSelected(_ isOn: Bool) -> some View { modifier(ToaSelected(isOn: isOn)) }
    /// Choose the app's dark once at the root: `.toaDark(.charcoal)`.
    func toaDark(_ dark: ToaDark) -> some View { environment(\.toaDark, dark) }
}

// MARK: - v1.3 · heading, page, content width, card

/// Page title: Cairo 900, green on light and the ivory text colour on both darks (the same rule as `.toa-heading`).
public struct ToaHeading: ViewModifier {
    var desktop: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.toaDark) private var toaDark
    public func body(content: Content) -> some View {
        content
            .font(ToaFont.cairo(desktop ? 52 : 34, .black, relativeTo: .largeTitle))
            .foregroundStyle(scheme == .dark ? ToaRoles(dark: toaDark).textPrimary : ToaColor.brandUiGreen)
    }
}

/// The page: its colour plus the official DataTrace tile behind everything.
public struct ToaPage: ViewModifier {
    @Environment(\.toaDark) private var toaDark
    public func body(content: Content) -> some View {
        content.background {
            ZStack {
                ToaRoles(dark: toaDark).page
                ToaDataTrace()
            }.ignoresSafeArea()
        }
    }
}

/// Card surface: card colour, hairline border, radius 16, shadow level 1 (none in dark).
public struct ToaCardSurface: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.toaDark) private var toaDark
    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: ToaLayout.Radius.card, style: .continuous)
        let roles = ToaRoles(dark: toaDark)
        return content
            .background(shape.fill(roles.card))
            .overlay(shape.strokeBorder(roles.border, lineWidth: 1))
            .shadow(color: scheme == .dark ? .clear : ToaShadow.level1.color, radius: ToaShadow.level1.radius, x: 0, y: ToaShadow.level1.y)
    }
}

public extension View {
    /// Page title (32 on phone, `desktop: true` for 52).
    func toaHeading(desktop: Bool = false) -> some View { modifier(ToaHeading(desktop: desktop)) }
    /// Page colour with the DataTrace tile. Add the `TOA-DataTrace-Tile` image set to the app's asset catalog first.
    func toaPage() -> some View { modifier(ToaPage()) }
    func toaCard() -> some View { modifier(ToaCardSurface()) }
    /// Content at most `ToaLayout.contentMax` (1200) wide, centred in the space it is given.
    func toaContentWidth() -> some View { frame(maxWidth: ToaLayout.contentMax).frame(maxWidth: .infinity) }
}


// MARK: - App shell (v3.1): the approved app header, first shipped in TOA Network

/// The approved app header for every TOA app on iPhone, iPad and Mac (identity v3.1).
///
/// A green card (`brandUiGreen`, radius 16) inside the page: the official symbol in its **WhiteGold** version
/// (the Original version loses its green parts on green), the app name, the gold signature, a one-line
/// description in IBM Plex Sans Arabic 12.5 at 68% ivory, and an optional trailing control (the settings
/// button is 32×32, radius 9, ivory border at 22%). Put the main tabs inside it with `ToaSegmented(.onGreen)`.
///
/// ```swift
/// ToaAppHeader(symbol: "TOASymbolWhiteGold", title: "TOA Network", subtitle: "…", onSettings: { … }) {
///     ToaSegmented(items: Tab.allCases, selection: $tab, style: .onGreen) { $0.title }
/// }
/// ```
public struct ToaAppHeader<Tabs: View>: View {
    private let symbol: String
    private let title: String
    private let subtitle: String
    private let onSettings: (() -> Void)?
    private let tabs: () -> Tabs

    public init(symbol: String, title: String, subtitle: String,
                onSettings: (() -> Void)? = nil,
                @ViewBuilder tabs: @escaping () -> Tabs) {
        self.symbol = symbol; self.title = title; self.subtitle = subtitle
        self.onSettings = onSettings; self.tabs = tabs
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                Image(symbol)
                    .resizable().scaledToFit()
                    .frame(height: 30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .font(ToaFont.cairo(20, .bold, relativeTo: .title3))
                        .foregroundStyle(ToaColor.brandIvory)
                    ToaSignature(.drawn)
                        .frame(width: 96)
                }
                Spacer(minLength: 8)
                if let onSettings {
                    Button(action: onSettings) {
                        Image(systemName: "gearshape")
                            .resizable().scaledToFit()
                            .frame(width: 15, height: 15)
                            .foregroundStyle(ToaColor.brandIvory)
                            .frame(width: 32, height: 32)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.clear))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(ToaColor.brandIvory.opacity(0.22), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("الإعدادات")
                }
            }
            Text(verbatim: subtitle)
                .font(ToaFont.plex(12.5, .regular, relativeTo: .caption))
                .foregroundStyle(ToaColor.brandIvory.opacity(0.68))
                .fixedSize(horizontal: false, vertical: true)
            tabs()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.card, style: .continuous).fill(ToaColor.brandUiGreen))
    }
}

/// The one segmented control, with the two official styles.
/// `.standard` follows `--toa-selected-*` (green fill, gold-200 text in light; green 800 in dark).
/// `.onGreen` is the app header style: ivory container at 8% with a 22% ivory border, the selected item is
/// gold with UI-green text, and the rest is ivory. Gold is a fill here, never text on ivory.
public struct ToaSegmented<Item: Hashable>: View {
    public enum Style { case standard, onGreen }
    private let items: [Item]
    private let title: (Item) -> String
    @Binding private var selection: Item
    private let style: Style
    @Environment(\.colorScheme) private var scheme
    @Environment(\.toaDark) private var toaDark

    public init(items: [Item], selection: Binding<Item>, style: Style = .standard,
                title: @escaping (Item) -> String = { String(describing: $0) }) {
        self.items = items; self._selection = selection; self.style = style; self.title = title
    }

    public var body: some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.self) { item in
                let isOn = item == selection
                Button { selection = item } label: {
                    Text(verbatim: title(item))
                        .font(ToaFont.cairo(14, .semibold))
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .frame(minHeight: style == .onGreen ? 44 : 34)
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(foreground(isOn))
                        .background(Capsule().fill(isOn ? selectedFill : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? [.isSelected] : [])
            }
        }
        .padding(3)
        .frame(maxWidth: .infinity)
        .background(Capsule().fill(container))
        .overlay(Capsule().strokeBorder(border, lineWidth: 1))
    }

    private var container: Color {
        switch style {
        case .onGreen: return ToaColor.brandIvory.opacity(0.08)
        case .standard: return ToaColor.surfaceSunken
        }
    }
    private var border: Color {
        switch style {
        case .onGreen: return ToaColor.brandIvory.opacity(0.22)
        case .standard: return ToaRoles(dark: toaDark).border
        }
    }
    private var selectedFill: Color {
        switch style {
        case .onGreen: return ToaColor.brandGold
        case .standard: return scheme == .dark ? ToaColor.Green.s800 : ToaColor.brandUiGreen
        }
    }
    private func foreground(_ isOn: Bool) -> Color {
        switch style {
        case .onGreen: return isOn ? ToaColor.brandUiGreen : ToaColor.brandIvory
        case .standard: return isOn ? ToaColor.Gold.s200 : ToaRoles(dark: toaDark).textSecondary
        }
    }
}

// MARK: - DataTrace

/// The official DataTrace tile (10_Backgrounds_Patterns) as a tiled layer. The image set `TOA-DataTrace-Tile` lives in
/// 27_UI_Components/Assets.xcassets: copy it into the app's asset catalog (or add that catalog as it is).
/// Light and green dark use the tile at 0.6, charcoal dark at 0.3 (`ToaRoles.dataTraceOpacity`).
public struct ToaDataTrace: View {
    public static let assetName = "TOA-DataTrace-Tile"
    public var bundle: Bundle?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.toaDark) private var toaDark
    public init(bundle: Bundle? = nil) { self.bundle = bundle }
    public var body: some View {
        Image(Self.assetName, bundle: bundle)
            .resizable(resizingMode: .tile)
            .opacity(ToaRoles(dark: toaDark).dataTraceOpacity(scheme))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .ignoresSafeArea()
    }
}

// MARK: - Gold signature

/// The official signature path (29_Visual_Language/toa-signature.svg, viewBox 300 × 60), same numbers as the file.
struct ToaSignatureShape: Shape {
    static let coords: [CGFloat] = [10, 40, 80, 40, 90, 14, 160, 14, 230, 14, 240, 40, 290, 40]
    nonisolated func path(in rect: CGRect) -> Path {
        let c = Self.coords
        let sx = rect.width / 300, sy = rect.height / 60
        func p(_ i: Int) -> CGPoint { CGPoint(x: rect.minX + c[i] * sx, y: rect.minY + c[i + 1] * sy) }
        var path = Path()
        path.move(to: p(0))
        path.addCurve(to: p(6), control1: p(2), control2: p(4))
        path.addCurve(to: p(12), control1: p(8), control2: p(10))
        return path
    }
}

public enum ToaSignatureState {
    /// The canonical static form: fully drawn with the light head at its end.
    case drawn
    /// Draw once (2.6 s), then hold the drawn form. Falls back to `.drawn` when Reduce Motion is on.
    case drawing
}

/// One gold signature under the page title. Drawn from the start edge: right to left in Arabic.
public struct ToaSignature: View {
    public var state: ToaSignatureState
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public init(_ state: ToaSignatureState = .drawn) { self.state = state }

    static let cycle = 2.6, drawEnd = 2.6

    static func phase(at t: Double) -> (trim: CGFloat, head: Bool) {
        func ease(_ x: Double) -> CGFloat { CGFloat(x < 0.5 ? 2 * x * x : 1 - pow(-2 * x + 2, 2) / 2) }
        if t < drawEnd { return (ease(t / drawEnd), true) }
        return (1, true)
    }

    public var body: some View {
        let animates = state == .drawing && !reduceMotion
        let startedAt = Date.timeIntervalSinceReferenceDate
        return TimelineView(.animation(paused: !animates)) { context in
            let t = animates ? min(context.date.timeIntervalSinceReferenceDate - startedAt, Self.cycle) : Self.cycle
            let ph = Self.phase(at: t)
            ToaSignatureArt(trim: ph.trim, head: ph.head)
        }
        .aspectRatio(5, contentMode: .fit)
        .scaleEffect(x: direction == .rightToLeft ? -1 : 1, y: 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct ToaSignatureArt: View {
    var trim: CGFloat
    var head: Bool
    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width / 300
            let rect = CGRect(origin: .zero, size: geo.size)
            let tip = ToaSignatureShape().path(in: rect).trimmedPath(from: 0, to: max(trim, 0.0001)).currentPoint
            ZStack {
                ToaSignatureShape()
                    .trim(from: 0, to: trim)
                    .stroke(ToaColor.brandGold, style: StrokeStyle(lineWidth: 5 * s, lineCap: .round, lineJoin: .round))
                    .shadow(color: ToaColor.glow, radius: 6 * s)
                    .opacity(trim > 0 ? 1 : 0)
                if head, trim > 0, let tip {
                    Circle().fill(ToaColor.glow).frame(width: 14 * s, height: 14 * s).position(tip)
                }
            }
        }
    }
}

// MARK: - Status badge

public enum ToaBadgeKind { case neutral, success, warning, error, info }

/// One rule for every product: active = success, pending = warning, new = info, inactive = neutral.
public enum ToaStatus {
    case active, pending, new, inactive
    public var kind: ToaBadgeKind {
        switch self {
        case .active: return .success
        case .pending: return .warning
        case .new: return .info
        case .inactive: return .neutral
        }
    }
}

/// Small pill, neutral by default; colour only for states. The word is always shown, colour never carries the meaning alone.
public struct ToaBadge: View {
    public var text: String
    public var kind: ToaBadgeKind
    @Environment(\.toaDark) private var toaDark
    public init(_ text: String, _ kind: ToaBadgeKind = .neutral) { self.text = text; self.kind = kind }
    public init(_ text: String, status: ToaStatus) { self.text = text; self.kind = status.kind }

    private var tint: Color {
        switch kind {
        case .neutral: return ToaRoles(dark: toaDark).textSecondary
        case .success: return ToaColor.success
        case .warning: return ToaColor.warning
        case .error: return ToaColor.error
        case .info: return ToaColor.info
        }
    }

    public var body: some View {
        let roles = ToaRoles(dark: toaDark)
        Text(verbatim: text)
            .font(ToaFont.cairo(12.5, .semibold, relativeTo: .caption))
            .foregroundStyle(tint)
            .padding(.horizontal, 11)
            .padding(.vertical, 3)
            .background(Capsule().fill(kind == .neutral ? roles.page : .clear))
            .overlay(Capsule().strokeBorder(kind == .neutral ? roles.border : tint, lineWidth: 1))
    }
}

// MARK: - List row

/// One row of a list inside a card: optional icon, title, one grey line, and a trailing value or badge.
/// Put rows in a VStack with `.toaCard()` and separate them with `ToaRowDivider()`. Minimum height is the touch size (44).
public struct ToaListRow<Trailing: View>: View {
    public var title: String
    public var subtitle: String?
    public var icon: String?
    private let trailing: Trailing
    @Environment(\.toaDark) private var toaDark

    public init(_ title: String, subtitle: String? = nil, icon: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title; self.subtitle = subtitle; self.icon = icon; self.trailing = trailing()
    }

    public var body: some View {
        let roles = ToaRoles(dark: toaDark)
        HStack(spacing: ToaLayout.Space.s3) {
            if let icon {
                Image(systemName: icon).resizable().scaledToFit().frame(width: 20, height: 20).foregroundStyle(ToaColor.accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).font(ToaFont.cairo(16, .semibold)).foregroundStyle(roles.textPrimary)
                if let subtitle {
                    Text(verbatim: subtitle).font(ToaFont.plex(14, .regular, relativeTo: .subheadline)).foregroundStyle(roles.textSecondary)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: ToaLayout.Space.s3)
            trailing
        }
        .padding(.horizontal, ToaLayout.Space.s4)
        .padding(.vertical, ToaLayout.Space.s3)
        .frame(minHeight: ToaLayout.touchMin)
        .contentShape(Rectangle())
    }
}

public extension ToaListRow where Trailing == EmptyView {
    init(_ title: String, subtitle: String? = nil, icon: String? = nil) {
        self.init(title, subtitle: subtitle, icon: icon) { EmptyView() }
    }
}

// MARK: - Empty state

/// Shown when a list or filter returns nothing: one icon, a short title, one sentence, at most one action.
public struct ToaEmptyState<Action: View>: View {
    public var icon: String
    public var title: String
    public var message: String?
    private let action: Action
    @Environment(\.toaDark) private var toaDark

    public init(icon: String, title: String, message: String? = nil, @ViewBuilder action: () -> Action) {
        self.icon = icon; self.title = title; self.message = message; self.action = action()
    }

    public var body: some View {
        let roles = ToaRoles(dark: toaDark)
        VStack(spacing: ToaLayout.Space.s3) {
            ZStack {
                Circle().fill(ToaColor.accentSoft)
                Image(systemName: icon).resizable().scaledToFit().frame(width: 28, height: 28).foregroundStyle(ToaColor.accent)
            }
            .frame(width: 56, height: 56)
            Text(verbatim: title).font(ToaFont.cairo(20, .semibold, relativeTo: .title3)).foregroundStyle(roles.textPrimary)
            if let message {
                Text(verbatim: message).font(ToaFont.plex(16, .regular)).foregroundStyle(roles.textSecondary).frame(maxWidth: 360)
            }
            action.padding(.top, ToaLayout.Space.s2)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, ToaLayout.Space.s7)
        .padding(.horizontal, ToaLayout.Space.s5)
        .toaCard()
    }
}

public extension ToaEmptyState where Action == EmptyView {
    init(icon: String, title: String, message: String? = nil) {
        self.init(icon: icon, title: title, message: message) { EmptyView() }
    }
}
