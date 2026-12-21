#if os(macOS)
import AppKit
import EventKit
import ServiceManagement
import SwiftUI

@MainActor
@Observable
final class MenuBarPreferences {
    private static let formatKey = "menuBarDateFormat"

    var format: String {
        didSet {
            dateFormat = MenuBarDateFormat(format)
            UserDefaults.standard.set(format, forKey: Self.formatKey)
            onFormatChange?()
        }
    }
    private(set) var dateFormat: MenuBarDateFormat
    private(set) var loginStatus = SMAppService.mainApp.status
    private(set) var loginError: String?
    var onFormatChange: (() -> Void)?

    init() {
        let pattern = UserDefaults.standard.string(forKey: Self.formatKey) ?? MenuBarDateFormat.defaultPattern
        format = pattern
        dateFormat = MenuBarDateFormat(pattern)
    }

    var launchesAtLogin: Bool { loginStatus == .enabled || loginStatus == .requiresApproval }

    func refreshLoginStatus() {
        loginStatus = SMAppService.mainApp.status
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        loginError = nil
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            loginError = error.localizedDescription
        }
        refreshLoginStatus()
    }
}

private struct PopoverCalendarView: View {
    static let width: CGFloat = 360
    let session: CalendarSession
    let onHeightChange: (CGFloat) -> Void

    var body: some View {
        CalendarScreen(session: session, compact: true)
            .frame(width: Self.width)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onHeightChange($0) }
    }
}

@MainActor
final class MenuBarController: NSObject, NSApplicationDelegate {
    private let session = CalendarSession()
    private let preferences = MenuBarPreferences()
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private var popoverHost: NSHostingController<PopoverCalendarView>?
    private var calendarWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var clockTimer: Timer?
    private var holidayTask: Task<Void, Never>?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMainMenu()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item
        item.button?.target = self
        item.button?.action = #selector(statusItemClicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        item.button?.toolTip = "左键查看日历，右键打开菜单"

        popover.behavior = .transient
        let host = NSHostingController(rootView: PopoverCalendarView(session: session) { [weak self] height in
            DispatchQueue.main.async { self?.resizePopover(to: height) }
        })
        host.sizingOptions = [.preferredContentSize]
        popoverHost = host
        popover.contentViewController = host
        measurePopover()

        preferences.onFormatChange = { [weak self] in self?.updateClock() }
        session.refreshCalendar()
        updateClock()
        holidayTask = Task { await session.refreshHolidays() }

        observe(.EKEventStoreChanged) { $0.session.scheduleCalendarRefresh() }
        observe(.NSSystemClockDidChange) { $0.refreshAfterSystemChange() }
        observe(.NSSystemTimeZoneDidChange) { $0.refreshAfterSystemChange() }
        observe(NSWorkspace.didWakeNotification, center: NSWorkspace.shared.notificationCenter) {
            $0.refreshAfterSystemChange()
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        preferences.refreshLoginStatus()
        session.refreshCalendar()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        clockTimer?.invalidate()
        holidayTask?.cancel()
        for (center, token) in observers { center.removeObserver(token) }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where CalendarRoute(url: url) != nil {
            showCalendar()
            session.open(url)
        }
    }

    private func configureMainMenu() {
        // The accessory app still needs the responder-chain editing shortcuts in text fields.
        let mainMenu = NSMenu()
        let applicationItem = mainMenu.addItem(withTitle: "木历", action: nil, keyEquivalent: "")
        let applicationMenu = NSMenu(title: "木历")
        applicationMenu.addItem(withTitle: "退出木历", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        applicationItem.submenu = applicationMenu

        let editItem = mainMenu.addItem(withTitle: "编辑", action: nil, keyEquivalent: "")
        let editMenu = NSMenu(title: "编辑")
        for (title, action, key) in [
            ("撤销", "undo:", "z"), ("剪切", "cut:", "x"), ("复制", "copy:", "c"),
            ("粘贴", "paste:", "v"), ("全选", "selectAll:", "a"),
        ] {
            editMenu.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        let redo = NSMenuItem(title: "重做", action: NSSelectorFromString("redo:"), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.insertItem(redo, at: 1)
        editItem.submenu = editMenu
        let windowItem = mainMenu.addItem(withTitle: "窗口", action: nil, keyEquivalent: "")
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = windowMenu
        NSApp.mainMenu = mainMenu
    }

    private func observe(
        _ name: Notification.Name,
        center: NotificationCenter = .default,
        action: @escaping @MainActor (MenuBarController) -> Void
    ) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                if let self { action(self) }
            }
        }
        observers.append((center, token))
    }

    private func refreshAfterSystemChange() {
        session.refreshCalendar()
        updateClock()
    }

    private func updateClock() {
        clockTimer?.invalidate()
        let now = Date.now
        if CalendarDay(now) != session.today { session.refreshCalendar() }
        let formatter = preferences.dateFormat
        let title = formatter.string(from: now)
        statusItem?.button?.title = title
        statusItem?.button?.setAccessibilityLabel("木历，\(title)")

        let timer = Timer(fire: formatter.nextRefresh(after: now), interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.updateClock() }
        }
        RunLoop.main.add(timer, forMode: .common)
        clockTimer = timer
    }

    private func resizePopover(to height: CGFloat) {
        guard height.isFinite, height > 0 else { return }
        let size = NSSize(width: PopoverCalendarView.width, height: ceil(height))
        if popover.contentSize != size { popover.contentSize = size }
    }

    private func measurePopover() {
        guard let host = popoverHost else { return }
        let size = host.sizeThatFits(in: NSSize(width: PopoverCalendarView.width, height: 800))
        resizePopover(to: size.height)
    }

    @objc private func statusItemClicked() {
        guard let button = statusItem?.button else { return }
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            popover.performClose(nil)
            showMenu(from: button)
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            session.refreshCalendar()
            measurePopover()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            popover.contentViewController?.view.window?.makeFirstResponder(nil)
        }
    }

    private func showMenu(from button: NSStatusBarButton) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for (title, action, key) in [
            ("打开完整日历", #selector(showCalendar), ""),
            ("设置…", #selector(showSettings), ","),
        ] {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.target = self
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出木历", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
        let anchor = NSPoint(x: button.bounds.minX, y: button.isFlipped ? button.bounds.maxY : button.bounds.minY)
        menu.popUp(positioning: nil, at: anchor, in: button)
    }

    @objc private func showCalendar() {
        popover.performClose(nil)
        session.refreshCalendar()
        if calendarWindow == nil {
            let view = CalendarScreen(session: session)
                .frame(minWidth: 340, minHeight: 420)
            let window = makeWindow(title: "木历", size: NSSize(width: 440, height: 580), view: view, resizable: true)
            window.contentMinSize = NSSize(width: 340, height: 420)
            calendarWindow = window
        }
        if let calendarWindow { show(calendarWindow) }
    }

    @objc private func showSettings() {
        popover.performClose(nil)
        session.refreshCalendar()
        preferences.refreshLoginStatus()
        if settingsWindow == nil {
            let view = SettingsSheet(session: session, menuBarPreferences: preferences)
            settingsWindow = makeWindow(title: "木历设置", size: NSSize(width: 460, height: 610), view: view, resizable: false)
        }
        if let settingsWindow { show(settingsWindow) }
    }

    private func makeWindow<Content: View>(title: String, size: NSSize, view: Content, resizable: Bool) -> NSWindow {
        var style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        if resizable { style.insert(.resizable) }
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: style, backing: .buffered, defer: false)
        window.title = title
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]

        let material = NSVisualEffectView()
        material.material = .windowBackground
        material.blendingMode = .behindWindow
        material.state = .active
        window.contentView = material
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        host.translatesAutoresizingMaskIntoConstraints = false
        material.addSubview(host)
        let contentGuide = window.contentLayoutGuide as? NSLayoutGuide
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo: material.leadingAnchor),
            host.trailingAnchor.constraint(equalTo: material.trailingAnchor),
            host.topAnchor.constraint(equalTo: contentGuide?.topAnchor ?? material.topAnchor),
            host.bottomAnchor.constraint(equalTo: material.bottomAnchor),
        ])
        window.setContentSize(size)
        window.center()
        return window
    }

    private func show(_ window: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
#endif
