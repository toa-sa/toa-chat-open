import AppKit
import SwiftUI

@main
struct ConnectionDashboardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

/// ثوابت عنصر شريط القوائم وفتح نافذة اللوحة.
enum DashboardMenuBar {
    static let symbolName = "antenna.radiowaves.left.and.right"
    static let windowID = "dashboard"
    static let windowTitle = "لوحة الاتصال"

    /// نافذة اللوحة الموجودة، سواء عُرفت بمعرّف المشهد أو بالعنوان.
    @MainActor
    static func findDashboardWindow(in windows: [NSWindow]) -> NSWindow? {
        windows.first { window in
            let identifier = window.identifier?.rawValue ?? ""
            return identifier == windowID || identifier.contains(windowID) || window.title == windowTitle
        }
    }
}

/// يعيش طوال عمر التطبيق: ينشئ عنصر شريط القوائم بـ AppKit حتى يفتح في كل المساحات،
/// ويشغّل تحديث الحالة والمؤقت الدوري حتى لو كانت نافذة اللوحة مغلقة.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let model = DashboardModel()

    private var statusItem: NSStatusItem?
    private var statusMenu: NSMenu?
    private var statusMenuItem: NSMenuItem?
    private var openMenuItem: NSMenuItem?
    private var tunnelMenuItem: NSMenuItem?
    private var quitMenuItem: NSMenuItem?
    private var dashboardWindow: NSWindow?
    private var refreshTask: Task<Void, Never>?
    private var tickTask: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        DashboardFonts.register()
        installStatusItem()
        startLoops()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        refreshTask?.cancel()
        tickTask?.cancel()
    }

    // MARK: - Status item

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: DashboardMenuBar.symbolName, accessibilityDescription: "لوحة الاتصال")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "لوحة الاتصال"
            button.setAccessibilityLabel("لوحة الاتصال")
            // نعرض القائمة يدويًا عند الضغط حتى تفتح في أي مساحة/سطح مكتب، وليس فقط في مساحة التطبيق.
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        // عناصر ثابتة تُحدّث في مكانها؛ إفراغ القائمة وقت الفتح يمنع macOS من عرضها أحيانًا.
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self

        let status = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(.separator())

        let open = NSMenuItem(title: "فتح لوحة الاتصال", action: #selector(openDashboardAction), keyEquivalent: "")
        open.target = self
        open.image = symbolImage("macwindow")
        menu.addItem(open)

        let tunnel = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        tunnel.isEnabled = false
        menu.addItem(tunnel)
        menu.addItem(.separator())

        let quit = NSMenuItem(title: "إنهاء لوحة الاتصال", action: #selector(terminateAction), keyEquivalent: "")
        quit.target = self
        quit.image = symbolImage("power")
        menu.addItem(quit)

        statusItem = item
        statusMenu = menu
        statusMenuItem = status
        openMenuItem = open
        tunnelMenuItem = tunnel
        quitMenuItem = quit
        updateMenu()
    }

    func menuWillOpen(_ menu: NSMenu) {
        updateMenu()
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        updateMenu()
        guard let menu = statusMenu else { return }
        NSApp.activate()
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 5), in: sender)
    }

    func updateMenu() {
        let summary = model.summary
        statusMenuItem?.title = summary.text
        statusMenuItem?.image = symbolImage(model.menuBarIconName)
        tunnelMenuItem?.title = model.tunnelOpen ? "الباب العام: مفتوح" : "الباب العام: مقفل"
    }

    private func symbolImage(_ name: String) -> NSImage? {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        image?.isTemplate = true
        return image
    }

    // MARK: - Actions

    @objc private func openDashboardAction() {
        showDashboard()
    }

    @objc private func terminateAction() {
        NSApp.terminate(nil)
    }

    // MARK: - Dashboard window

    private func makeDashboardWindow() -> NSWindow {
        let hosting = NSHostingView(rootView: DashboardView(model: model))
        hosting.frame = NSRect(x: 0, y: 0, width: 1000, height: 700)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = DashboardMenuBar.windowTitle
        window.identifier = NSUserInterfaceItemIdentifier(DashboardMenuBar.windowID)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.center()
        window.setFrameAutosaveName("TOAChatControl.DashboardWindow")
        return window
    }

    private func showDashboard() {
        if dashboardWindow == nil {
            dashboardWindow = makeDashboardWindow()
        }
        guard let window = dashboardWindow else { return }
        NSApp.setActivationPolicy(.regular)
        NSApp.unhide(nil)
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        window.orderFrontRegardless()
    }

    // MARK: - Live refresh

    private func startLoops() {
        Task { @MainActor [weak self] in
            await self?.model.refresh()
            self?.updateMenu()
        }
        refreshTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                if Task.isCancelled { break }
                await self?.model.refresh()
                self?.updateMenu()
            }
        }
        tickTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                await self?.model.tick()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}
