// TOA design tokens v3.2 · Generated from 26_Design_Tokens/toa-tokens.json by build_tokens.py. Do not edit.
// Usage: Text("…").foregroundStyle(ToaColor.textPrimary) · .background(ToaColor.background)
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

public enum ToaColor {
    // Light/dark pairs: follow the system appearance.
    public static let background = adaptive(light: Color(.sRGB, red: 0.9804, green: 0.9804, blue: 0.9686, opacity: 1),
                                        dark: Color(.sRGB, red: 0.0078, green: 0.0588, blue: 0.0392, opacity: 1))
    public static let surface = adaptive(light: Color(.sRGB, red: 1.0000, green: 1.0000, blue: 1.0000, opacity: 1),
                                        dark: Color(.sRGB, red: 0.0118, green: 0.1529, blue: 0.0941, opacity: 1))
    public static let surfaceSunken = adaptive(light: Color(.sRGB, red: 0.9490, green: 0.9529, blue: 0.9373, opacity: 1),
                                        dark: Color(.sRGB, red: 0.0196, green: 0.2000, blue: 0.1294, opacity: 1))
    public static let textPrimary = adaptive(light: Color(.sRGB, red: 0.1216, green: 0.1647, blue: 0.1529, opacity: 1),
                                        dark: Color(.sRGB, red: 0.9882, green: 0.9765, blue: 0.9490, opacity: 1))
    public static let textSecondary = adaptive(light: Color(.sRGB, red: 0.3569, green: 0.4000, blue: 0.3882, opacity: 1),
                                        dark: Color(.sRGB, red: 0.9882, green: 0.9765, blue: 0.9490, opacity: 0.62))
    public static let border = adaptive(light: Color(.sRGB, red: 0.8863, green: 0.8980, blue: 0.8784, opacity: 1),
                                        dark: Color(.sRGB, red: 0.7804, green: 0.6039, blue: 0.1804, opacity: 0.22))
    public static let accent = adaptive(light: Color(.sRGB, red: 0.0510, green: 0.2314, blue: 0.1804, opacity: 1),
                                        dark: Color(.sRGB, red: 0.7804, green: 0.6039, blue: 0.1804, opacity: 1))
    public static let accentText = adaptive(light: Color(.sRGB, red: 0.5412, green: 0.4157, blue: 0.1176, opacity: 1),
                                        dark: Color(.sRGB, red: 0.8863, green: 0.7412, blue: 0.3843, opacity: 1))
    public static let gold = adaptive(light: Color(.sRGB, red: 0.7804, green: 0.6039, blue: 0.1804, opacity: 1),
                                        dark: Color(.sRGB, red: 0.7804, green: 0.6039, blue: 0.1804, opacity: 1))
    public static let success = adaptive(light: Color(.sRGB, red: 0.1176, green: 0.4784, blue: 0.3098, opacity: 1),
                                        dark: Color(.sRGB, red: 0.2471, green: 0.7098, blue: 0.4784, opacity: 1))
    public static let warning = adaptive(light: Color(.sRGB, red: 0.7059, green: 0.3255, blue: 0.0353, opacity: 1),
                                        dark: Color(.sRGB, red: 0.9490, green: 0.6510, blue: 0.3529, opacity: 1))
    public static let error = adaptive(light: Color(.sRGB, red: 0.7059, green: 0.1373, blue: 0.0941, opacity: 1),
                                        dark: Color(.sRGB, red: 0.9490, green: 0.5216, blue: 0.4784, opacity: 1))
    public static let info = adaptive(light: Color(.sRGB, red: 0.1686, green: 0.3725, blue: 0.5412, opacity: 1),
                                        dark: Color(.sRGB, red: 0.4980, green: 0.6980, blue: 0.8667, opacity: 1))
    public static let accentSoft = adaptive(light: Color(.sRGB, red: 0.9176, green: 0.9451, blue: 0.9294, opacity: 1),
                                        dark: Color(.sRGB, red: 0.0196, green: 0.2000, blue: 0.1294, opacity: 1))
    public static let goldSoft = adaptive(light: Color(.sRGB, red: 1.0000, green: 0.9647, blue: 0.8941, opacity: 1),
                                        dark: Color(.sRGB, red: 0.7804, green: 0.6039, blue: 0.1804, opacity: 0.14))
    public static let goldOnGreen = adaptive(light: Color(.sRGB, red: 0.8863, green: 0.7412, blue: 0.3843, opacity: 1),
                                        dark: Color(.sRGB, red: 0.8863, green: 0.7412, blue: 0.3843, opacity: 1))
    public static let warningSoft = adaptive(light: Color(.sRGB, red: 1.0000, green: 0.9647, blue: 0.8941, opacity: 1),
                                        dark: Color(.sRGB, red: 0.9490, green: 0.6510, blue: 0.3529, opacity: 0.12))
    public static let warningBorder = adaptive(light: Color(.sRGB, red: 0.9490, green: 0.8314, blue: 0.5843, opacity: 1),
                                        dark: Color(.sRGB, red: 0.9490, green: 0.6510, blue: 0.3529, opacity: 0.35))
    public static let warningText = adaptive(light: Color(.sRGB, red: 0.4275, green: 0.3137, blue: 0.0118, opacity: 1),
                                        dark: Color(.sRGB, red: 0.9490, green: 0.6510, blue: 0.3529, opacity: 1))
    public static let errorSoft = adaptive(light: Color(.sRGB, red: 0.9922, green: 0.9451, blue: 0.9412, opacity: 1),
                                        dark: Color(.sRGB, red: 0.9490, green: 0.5216, blue: 0.4784, opacity: 0.12))
    public static let errorBorder = adaptive(light: Color(.sRGB, red: 0.9451, green: 0.7686, blue: 0.7490, opacity: 1),
                                        dark: Color(.sRGB, red: 0.9490, green: 0.5216, blue: 0.4784, opacity: 0.35))

    // Brand (same in both modes). Logo colours are reference only: never recolour the symbol.
    public static let logoSymbolGreen = Color(.sRGB, red: 0.0196, green: 0.2000, blue: 0.1294, opacity: 1)
    public static let logoSymbolGold = Color(.sRGB, red: 0.7804, green: 0.6039, blue: 0.1804, opacity: 1)
    public static let brandUiGreen = Color(.sRGB, red: 0.0510, green: 0.2314, blue: 0.1804, opacity: 1)
    public static let brandGold = Color(.sRGB, red: 0.7804, green: 0.6039, blue: 0.1804, opacity: 1)
    public static let brandGoldInk = Color(.sRGB, red: 0.5412, green: 0.4157, blue: 0.1176, opacity: 1)
    public static let brandIvory = Color(.sRGB, red: 0.9882, green: 0.9765, blue: 0.9490, opacity: 1)
    public static let brandIconTile = Color(.sRGB, red: 0.9176, green: 0.9451, blue: 0.9294, opacity: 1)
    public static let void = Color(.sRGB, red: 0.0078, green: 0.0588, blue: 0.0392, opacity: 1)
    public static let void2 = Color(.sRGB, red: 0.0314, green: 0.1647, blue: 0.1255, opacity: 1)
    public static let glow = Color(.sRGB, red: 0.9490, green: 0.8314, blue: 0.5843, opacity: 1)
    public static let glowSoft = Color(.sRGB, red: 0.8902, green: 0.7608, blue: 0.4784, opacity: 1)
    public static let grid = Color(.sRGB, red: 0.7804, green: 0.6039, blue: 0.1804, opacity: 0.18)

    // Video only (24_Video): one path per video, green (default) or ivory. Same names as theme.ts.
    public enum Video {
        public enum Green {
            public static let bg = Color(.sRGB, red: 0.0510, green: 0.2314, blue: 0.1804, opacity: 1)
            public static let deep = Color(.sRGB, red: 0.0314, green: 0.1647, blue: 0.1255, opacity: 1)
            public static let text = Color(.sRGB, red: 1.0000, green: 1.0000, blue: 1.0000, opacity: 1)
            public static let ink = Color(.sRGB, red: 0.9059, green: 0.9373, blue: 0.9137, opacity: 1)
            public static let gold = Color(.sRGB, red: 0.7804, green: 0.6039, blue: 0.1804, opacity: 1)
            public static let goldL = Color(.sRGB, red: 0.8902, green: 0.7608, blue: 0.4784, opacity: 1)
            public static let goldT = Color(.sRGB, red: 0.7804, green: 0.6039, blue: 0.1804, opacity: 1)
            public static let onGold = Color(.sRGB, red: 0.0314, green: 0.1647, blue: 0.1255, opacity: 1)
        }
        public enum Ivory {
            public static let bg = Color(.sRGB, red: 0.9882, green: 0.9765, blue: 0.9490, opacity: 1)
            public static let deep = Color(.sRGB, red: 1.0000, green: 1.0000, blue: 1.0000, opacity: 1)
            public static let text = Color(.sRGB, red: 0.0510, green: 0.2314, blue: 0.1804, opacity: 1)
            public static let ink = Color(.sRGB, red: 0.1216, green: 0.1647, blue: 0.1529, opacity: 1)
            public static let gold = Color(.sRGB, red: 0.7804, green: 0.6039, blue: 0.1804, opacity: 1)
            public static let goldL = Color(.sRGB, red: 0.7804, green: 0.6039, blue: 0.1804, opacity: 1)
            public static let goldT = Color(.sRGB, red: 0.5412, green: 0.4157, blue: 0.1176, opacity: 1)
            public static let onGold = Color(.sRGB, red: 1.0000, green: 1.0000, blue: 1.0000, opacity: 1)
        }
    }

    // Scales 50–950. Text on light: 600 or darker. Text on dark: 500 or lighter.
    public enum Green {
        public static let s50 = Color(.sRGB, red: 0.8824, green: 1.0000, blue: 0.9529, opacity: 1)
        public static let s100 = Color(.sRGB, red: 0.7961, green: 0.9686, blue: 0.9020, opacity: 1)
        public static let s200 = Color(.sRGB, red: 0.6824, green: 0.9020, blue: 0.8196, opacity: 1)
        public static let s300 = Color(.sRGB, red: 0.5373, green: 0.8118, blue: 0.7137, opacity: 1)
        public static let s400 = Color(.sRGB, red: 0.3922, green: 0.7059, blue: 0.6000, opacity: 1)
        public static let s500 = Color(.sRGB, red: 0.2588, green: 0.5961, blue: 0.4941, opacity: 1)
        public static let s600 = Color(.sRGB, red: 0.1451, green: 0.4902, blue: 0.3922, opacity: 1)
        public static let s700 = Color(.sRGB, red: 0.0510, green: 0.3922, blue: 0.3059, opacity: 1)
        public static let s800 = Color(.sRGB, red: 0.0157, green: 0.2980, blue: 0.2275, opacity: 1)
        public static let s900 = Color(.sRGB, red: 0.0510, green: 0.2314, blue: 0.1804, opacity: 1)
        public static let s950 = Color(.sRGB, red: 0.0196, green: 0.2000, blue: 0.1294, opacity: 1)
    }
    public enum Gold {
        public static let s50 = Color(.sRGB, red: 1.0000, green: 0.9647, blue: 0.8941, opacity: 1)
        public static let s100 = Color(.sRGB, red: 1.0000, green: 0.9137, blue: 0.7412, opacity: 1)
        public static let s200 = Color(.sRGB, red: 0.9490, green: 0.8314, blue: 0.5843, opacity: 1)
        public static let s300 = Color(.sRGB, red: 0.8706, green: 0.7216, blue: 0.4118, opacity: 1)
        public static let s400 = Color(.sRGB, red: 0.7804, green: 0.6039, blue: 0.1804, opacity: 1)
        public static let s500 = Color(.sRGB, red: 0.6588, green: 0.4980, blue: 0.0549, opacity: 1)
        public static let s600 = Color(.sRGB, red: 0.5412, green: 0.4157, blue: 0.1176, opacity: 1)
        public static let s700 = Color(.sRGB, red: 0.4275, green: 0.3137, blue: 0.0118, opacity: 1)
        public static let s800 = Color(.sRGB, red: 0.3216, green: 0.2353, blue: 0.0118, opacity: 1)
        public static let s900 = Color(.sRGB, red: 0.2235, green: 0.1569, blue: 0.0000, opacity: 1)
        public static let s950 = Color(.sRGB, red: 0.1294, green: 0.0863, blue: 0.0000, opacity: 1)
    }
    public enum Night {
        public static let s50 = Color(.sRGB, red: 0.9490, green: 0.9686, blue: 1.0000, opacity: 1)
        public static let s100 = Color(.sRGB, red: 0.8745, green: 0.9294, blue: 1.0000, opacity: 1)
        public static let s200 = Color(.sRGB, red: 0.7529, green: 0.8549, blue: 0.9843, opacity: 1)
        public static let s300 = Color(.sRGB, red: 0.6353, green: 0.7529, blue: 0.9098, opacity: 1)
        public static let s400 = Color(.sRGB, red: 0.5098, green: 0.6431, blue: 0.8157, opacity: 1)
        public static let s500 = Color(.sRGB, red: 0.4000, green: 0.5333, blue: 0.7098, opacity: 1)
        public static let s600 = Color(.sRGB, red: 0.3020, green: 0.4314, blue: 0.5961, opacity: 1)
        public static let s700 = Color(.sRGB, red: 0.2235, green: 0.3412, blue: 0.4863, opacity: 1)
        public static let s800 = Color(.sRGB, red: 0.1569, green: 0.2549, blue: 0.3765, opacity: 1)
        public static let s900 = Color(.sRGB, red: 0.1020, green: 0.1725, blue: 0.2627, opacity: 1)
        public static let s950 = Color(.sRGB, red: 0.0549, green: 0.0980, blue: 0.1529, opacity: 1)
    }
    public enum Sand {
        public static let s50 = Color(.sRGB, red: 1.0000, green: 0.9647, blue: 0.9059, opacity: 1)
        public static let s100 = Color(.sRGB, red: 0.9686, green: 0.9137, blue: 0.8275, opacity: 1)
        public static let s200 = Color(.sRGB, red: 0.9020, green: 0.8353, blue: 0.7294, opacity: 1)
        public static let s300 = Color(.sRGB, red: 0.8118, green: 0.7333, blue: 0.6039, opacity: 1)
        public static let s400 = Color(.sRGB, red: 0.7059, green: 0.6196, blue: 0.4784, opacity: 1)
        public static let s500 = Color(.sRGB, red: 0.6000, green: 0.5137, blue: 0.3686, opacity: 1)
        public static let s600 = Color(.sRGB, red: 0.4902, green: 0.4078, blue: 0.2706, opacity: 1)
        public static let s700 = Color(.sRGB, red: 0.3961, green: 0.3216, blue: 0.1961, opacity: 1)
        public static let s800 = Color(.sRGB, red: 0.3020, green: 0.2392, blue: 0.1333, opacity: 1)
        public static let s900 = Color(.sRGB, red: 0.2078, green: 0.1608, blue: 0.0824, opacity: 1)
        public static let s950 = Color(.sRGB, red: 0.1176, green: 0.0902, blue: 0.0431, opacity: 1)
    }

    static func adaptive(light: Color, dark: Color) -> Color {
        #if canImport(UIKit)
        return Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light) })
        #elseif canImport(AppKit)
        return Color(NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(dark) : NSColor(light) })
        #else
        return light
        #endif
    }
}

// Charcoal dark (v1.5): same role names as ToaColor; light stays the same, dark uses the charcoal surfaces.
// A product uses ToaColor (green dark) or ToaCharcoal (charcoal dark), never both.
public enum ToaCharcoal {
    public static let background = ToaColor.adaptive(light: Color(.sRGB, red: 0.9804, green: 0.9804, blue: 0.9686, opacity: 1),
                                               dark: Color(.sRGB, red: 0.0902, green: 0.1176, blue: 0.1451, opacity: 1))
    public static let surface = ToaColor.adaptive(light: Color(.sRGB, red: 1.0000, green: 1.0000, blue: 1.0000, opacity: 1),
                                               dark: Color(.sRGB, red: 0.1373, green: 0.1725, blue: 0.2118, opacity: 1))
    public static let surfaceSunken = ToaColor.adaptive(light: Color(.sRGB, red: 0.9490, green: 0.9529, blue: 0.9373, opacity: 1),
                                               dark: Color(.sRGB, red: 0.0588, green: 0.0784, blue: 0.0941, opacity: 1))
    public static let textPrimary = ToaColor.adaptive(light: Color(.sRGB, red: 0.1216, green: 0.1647, blue: 0.1529, opacity: 1),
                                               dark: Color(.sRGB, red: 0.8667, green: 0.8941, blue: 0.9137, opacity: 1))
    public static let textSecondary = ToaColor.adaptive(light: Color(.sRGB, red: 0.3569, green: 0.4000, blue: 0.3882, opacity: 1),
                                               dark: Color(.sRGB, red: 0.8667, green: 0.8941, blue: 0.9137, opacity: 0.7))
    public static let border = ToaColor.adaptive(light: Color(.sRGB, red: 0.8863, green: 0.8980, blue: 0.8784, opacity: 1),
                                               dark: Color(.sRGB, red: 0.2000, green: 0.2314, blue: 0.2667, opacity: 1))
    public static let accent = ToaColor.adaptive(light: Color(.sRGB, red: 0.0510, green: 0.2314, blue: 0.1804, opacity: 1),
                                               dark: Color(.sRGB, red: 0.7804, green: 0.6039, blue: 0.1804, opacity: 1))
    public static let accentText = ToaColor.adaptive(light: Color(.sRGB, red: 0.5412, green: 0.4157, blue: 0.1176, opacity: 1),
                                               dark: Color(.sRGB, red: 0.8902, green: 0.7608, blue: 0.4784, opacity: 1))
    public static let gold = ToaColor.adaptive(light: Color(.sRGB, red: 0.7804, green: 0.6039, blue: 0.1804, opacity: 1),
                                               dark: Color(.sRGB, red: 0.7804, green: 0.6039, blue: 0.1804, opacity: 1))
    public static let success = ToaColor.adaptive(light: Color(.sRGB, red: 0.1176, green: 0.4784, blue: 0.3098, opacity: 1),
                                               dark: Color(.sRGB, red: 0.4196, green: 0.7882, blue: 0.4196, opacity: 1))
    public static let warning = ToaColor.adaptive(light: Color(.sRGB, red: 0.7059, green: 0.3255, blue: 0.0353, opacity: 1),
                                               dark: Color(.sRGB, red: 0.9098, green: 0.5843, blue: 0.2902, opacity: 1))
    public static let error = ToaColor.adaptive(light: Color(.sRGB, red: 0.7059, green: 0.1373, blue: 0.0941, opacity: 1),
                                               dark: Color(.sRGB, red: 0.9412, green: 0.5412, blue: 0.4784, opacity: 1))
    public static let info = ToaColor.adaptive(light: Color(.sRGB, red: 0.1686, green: 0.3725, blue: 0.5412, opacity: 1),
                                               dark: Color(.sRGB, red: 0.5490, green: 0.6196, blue: 0.9098, opacity: 1))
    public static let accentSoft = ToaColor.adaptive(light: Color(.sRGB, red: 0.9176, green: 0.9451, blue: 0.9294, opacity: 1),
                                               dark: Color(.sRGB, red: 0.1373, green: 0.1725, blue: 0.2118, opacity: 1))
    public static let goldSoft = ToaColor.adaptive(light: Color(.sRGB, red: 1.0000, green: 0.9647, blue: 0.8941, opacity: 1),
                                               dark: Color(.sRGB, red: 0.7804, green: 0.6039, blue: 0.1804, opacity: 0.14))
    public static let goldOnGreen = ToaColor.adaptive(light: Color(.sRGB, red: 0.8863, green: 0.7412, blue: 0.3843, opacity: 1),
                                               dark: Color(.sRGB, red: 0.8902, green: 0.7608, blue: 0.4784, opacity: 1))
    public static let warningSoft = ToaColor.adaptive(light: Color(.sRGB, red: 1.0000, green: 0.9647, blue: 0.8941, opacity: 1),
                                               dark: Color(.sRGB, red: 0.9098, green: 0.5843, blue: 0.2902, opacity: 0.12))
    public static let warningBorder = ToaColor.adaptive(light: Color(.sRGB, red: 0.9490, green: 0.8314, blue: 0.5843, opacity: 1),
                                               dark: Color(.sRGB, red: 0.9098, green: 0.5843, blue: 0.2902, opacity: 0.35))
    public static let warningText = ToaColor.adaptive(light: Color(.sRGB, red: 0.4275, green: 0.3137, blue: 0.0118, opacity: 1),
                                               dark: Color(.sRGB, red: 0.9098, green: 0.5843, blue: 0.2902, opacity: 1))
    public static let errorSoft = ToaColor.adaptive(light: Color(.sRGB, red: 0.9922, green: 0.9451, blue: 0.9412, opacity: 1),
                                               dark: Color(.sRGB, red: 0.9412, green: 0.5412, blue: 0.4784, opacity: 0.12))
    public static let errorBorder = ToaColor.adaptive(light: Color(.sRGB, red: 0.9451, green: 0.7686, blue: 0.7490, opacity: 1),
                                               dark: Color(.sRGB, red: 0.9412, green: 0.5412, blue: 0.4784, opacity: 0.35))
}

// Layout (v1.4): spacing, radius, touch size, screen sizes, elevation. Same values as the web.
public enum ToaLayout {
    public enum Space {
        public static let s1: CGFloat = 4
        public static let s2: CGFloat = 8
        public static let s3: CGFloat = 12
        public static let s4: CGFloat = 16
        public static let s5: CGFloat = 24
        public static let s6: CGFloat = 32
        public static let s7: CGFloat = 48
        public static let s8: CGFloat = 64
    }
    public enum Radius {
        public static let control: CGFloat = 999
        public static let field: CGFloat = 12
        public static let card: CGFloat = 16
    }
    public static let touchMin: CGFloat = 44
    public static let touchMinSm: CGFloat = 34
    public static let breakpointTablet: CGFloat = 640
    public static let breakpointDesktop: CGFloat = 1024
    public static let contentMax: CGFloat = 1200
    public static let signatureWidth: CGFloat = 220
}

public enum ToaShadow {
    // 1 = cards, fields, tables, header · 2 = menus, popovers, toasts · 3 = dialogs and sheets. None for level 1 in dark mode.
    public static let level1 = (color: Color.black.opacity(0.05), radius: CGFloat(12), y: CGFloat(8))
    public static let level2 = (color: Color.black.opacity(0.08), radius: CGFloat(20), y: CGFloat(16))
    public static let level3 = (color: Color.black.opacity(0.14), radius: CGFloat(36), y: CGFloat(32))
}

public extension View {
    func toaShadow(_ s: (color: Color, radius: CGFloat, y: CGFloat)) -> some View {
        shadow(color: s.color, radius: s.radius, x: 0, y: s.y)
    }
}
