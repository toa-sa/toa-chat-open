import SwiftUI
import UIKit
import LocalAuthentication

enum RootTab: String, CaseIterable, Identifiable {
    case chats, device, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .chats: return "المحادثات"
        case .device: return "جهازي"
        case .settings: return "الإعدادات"
        }
    }
    var icon: String {
        switch self {
        case .chats: return "bubble.left.and.bubble.right"
        case .device: return "desktopcomputer"
        case .settings: return "gearshape"
        }
    }
}

struct RootView: View {
    @AppStorage(ThemeManager.storageKey) private var themeRaw = ThemeMode.system.rawValue
    @AppStorage(AppSettings.appLockEnabledKey) private var appLockEnabled = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.toaDark) private var toaDark
    @State private var selectedTab: RootTab = .chats
    @State private var keyboardVisible = false
    @State private var hideTabBar = false
    @State private var unlocked = false
    @State private var isAuthenticating = false
    @State private var wasInBackground = false
    @State private var authMessage: String?
    private var theme: ThemeMode {
        if let override = ProcessInfo.processInfo.environment["UITEST_THEME"], let mode = ThemeMode(rawValue: override) {
            return mode
        }
        return ThemeManager.mode(from: themeRaw)
    }
    private var lockedByAppLock: Bool { appLockEnabled && !unlocked }
    private var showCover: Bool { scenePhase != .active || lockedByAppLock }

    var body: some View {
        ZStack {
            TabView(selection: $selectedTab) {
                ChatListView(hideTabBar: $hideTabBar)
                    .tag(RootTab.chats)
                    .toolbar(.hidden, for: .tabBar)
                    .toaTabBarInset(selection: $selectedTab, visible: !keyboardVisible && !hideTabBar)
                DeviceHomeView(hideTabBar: $hideTabBar)
                    .tag(RootTab.device)
                    .toolbar(.hidden, for: .tabBar)
                    .toaTabBarInset(selection: $selectedTab, visible: !keyboardVisible && !hideTabBar)
                NavigationStack { SettingsView() }
                    .tag(RootTab.settings)
                    .toolbar(.hidden, for: .tabBar)
                    .toaTabBarInset(selection: $selectedTab, visible: !keyboardVisible && !hideTabBar)
            }
            if showCover {
                PrivacyCover(message: lockedByAppLock ? authMessage : nil, showRetry: lockedByAppLock) {
                    authenticateIfNeeded()
                }
            }
        }
        .toaTheme(theme)
        .onAppear {
            guard appLockEnabled, !unlocked else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                if appLockEnabled && !unlocked { authenticateIfNeeded() }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardVisible = false
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                wasInBackground = true
                unlocked = false
            case .active:
                if wasInBackground {
                    wasInBackground = false
                    if appLockEnabled && !unlocked { authenticateIfNeeded() }
                }
            default:
                break
            }
        }
    }

    private func authenticateIfNeeded() {
        guard !isAuthenticating, !unlocked else { return }
        let context = LAContext()
        var policyError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &policyError) else {
            // لا توجد وسيلة تحقق متاحة على الجهاز: لا نحبس المستخدم خارج التطبيق
            unlocked = true
            authMessage = nil
            return
        }
        isAuthenticating = true
        authMessage = nil
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "افتح TOA Chat للوصول إلى محادثاتك") { success, _ in
            Task { @MainActor in
                isAuthenticating = false
                unlocked = success
                authMessage = success ? nil : "تعذّر فتح القفل. اضغط لإعادة المحاولة."
            }
        }
    }
}

struct PrivacyCover: View {
    var message: String?
    var showRetry: Bool = false
    var onRetry: () -> Void = {}
    var body: some View {
        ZStack {
            ToaColor.surfaceSunken.ignoresSafeArea()
            VStack(spacing: ToaLayout.Space.s3) {
                Image("AppMark").resizable().scaledToFit().frame(width: 84, height: 84)
                    .clipShape(.rect(cornerRadius: 20, style: .continuous))
                Image(systemName: "lock.fill").foregroundStyle(ToaColor.accent)
                if let message {
                    Text(verbatim: message).font(ToaFont.plex(14)).foregroundStyle(ToaColor.textSecondary).multilineTextAlignment(.center)
                }
                if showRetry {
                    Button("إعادة المحاولة", systemImage: "faceid") { onRetry() }
                        .buttonStyle(.toa(.primary))
                }
            }.padding(ToaLayout.Space.s5)
        }
    }
}


private struct ToaBottomTabBar: View {
    @Binding var selection: RootTab
    @Environment(\.toaDark) private var toaDark

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        HStack(spacing: 6) {
            ForEach(RootTab.allCases) { tab in
                let selected = selection == tab
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 21, weight: selected ? .semibold : .medium))
                            .frame(height: 24)
                        Text(verbatim: tab.title)
                            .font(ToaFont.cairo(12.5, .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(selected ? ToaColor.accent : roles.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                    .padding(.bottom, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(selected ? ToaColor.accentSoft : Color.clear)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityValue(selected ? "محدد" : "")
                .accessibilityHint("تبويب \(tab.title)")
                .accessibilityIdentifier("tab_\(tab.rawValue)")
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .padding(.bottom, 2)
        .background(roles.page.ignoresSafeArea(edges: .bottom))
    }
}


private extension View {
    func toaTabBarInset(selection: Binding<RootTab>, visible: Bool) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            if visible {
                ToaBottomTabBar(selection: selection)
            }
        }
    }
}
