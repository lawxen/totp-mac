import AppKit
import TotpCore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private let store: EntryStore = {
        let environment = ProcessInfo.processInfo.environment
        if let path = environment["TOTP_DATA_PATH"], !path.isEmpty {
            return EntryStore(fileURL: URL(fileURLWithPath: path))
        }
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--data"), index + 1 < arguments.count {
            let path = arguments[index + 1]
            if !path.isEmpty {
                return EntryStore(fileURL: URL(fileURLWithPath: path))
            }
        }
        return EntryStore()
    }()
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var manageWindow: NSWindow?
    private var lastPopoverClose: TimeInterval = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMainMenu()
        buildStatusItem()

        let arguments = CommandLine.arguments
        let environment = ProcessInfo.processInfo.environment
        if arguments.contains("--manage") || environment["TOTP_SHOW_MANAGE"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.showManageWindow()
            }
        }
        if arguments.contains("--popover") || environment["TOTP_SHOW_POPOVER"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.showPopover()
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showManageWindow()
        return true
    }

    // MARK: - Status item

    private func buildStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let image = NSImage(
            systemSymbolName: "lock.shield",
            accessibilityDescription: "totp 验证码"
        )
        image?.isTemplate = true
        item.button?.image = image
        item.button?.imagePosition = .imageOnly
        item.button?.toolTip = "totp 验证码"
        item.button?.target = self
        item.button?.action = #selector(statusItemClicked(_:))
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem = item
    }

    @objc private func statusItemClicked(_ sender: Any?) {
        guard let event = NSApp.currentEvent else {
            showPopover()
            return
        }
        if event.type == .rightMouseUp {
            if popover?.isShown == true {
                popover?.close()
            }
            showStatusMenu(with: event)
            return
        }
        if popover?.isShown == true {
            popover?.close()
            return
        }
        if Date().timeIntervalSinceReferenceDate - lastPopoverClose < 0.2 {
            return
        }
        showPopover()
    }

    private func showStatusMenu(with event: NSEvent) {
        let menu = NSMenu()
        addMenuItem(to: menu, title: "打开管理窗口", action: #selector(openManageFromMenu(_:)), key: "")
        addMenuItem(to: menu, title: "快捷面板", action: #selector(openQuickFromMenu(_:)), key: "")
        menu.addItem(.separator())
        addMenuItem(to: menu, title: "打开数据文件夹", action: #selector(openDataFolderFromMenu(_:)), key: "")
        menu.addItem(.separator())
        addMenuItem(to: menu, title: "退出 totp", action: #selector(quitFromMenu(_:)), key: "q")
        if let button = statusItem?.button {
            NSMenu.popUpContextMenu(menu, with: event, for: button)
        }
    }

    private func addMenuItem(to menu: NSMenu, title: String, action: Selector, key: String) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
    }

    @objc private func openManageFromMenu(_ sender: Any?) {
        showManageWindow()
    }

    @objc private func openQuickFromMenu(_ sender: Any?) {
        showPopover()
    }

    @objc private func openDataFolderFromMenu(_ sender: Any?) {
        store.ensureDataDirectory()
        NSWorkspace.shared.open(store.dataDirectory)
    }

    @objc private func quitFromMenu(_ sender: Any?) {
        NSApp.terminate(nil)
    }

    // MARK: - Popover

    private func quickPanelAvailableHeight() -> CGFloat {
        let screen = statusItem?.button?.window?.screen ?? NSScreen.main
        return (screen?.visibleFrame.height ?? 900) - 30
    }

    private func quickPanelHeight() -> CGFloat {
        let rowCount = min(AppSettings.quickPanelLimit, store.entries.count)
        return QuickPanelLayout.height(
            rowCount: rowCount,
            availableHeight: quickPanelAvailableHeight()
        )
    }

    private func resizePopover(to height: CGFloat) {
        guard let popover else { return }
        let size = NSSize(width: QuickPanelLayout.width, height: height)
        popover.contentSize = size
        popover.contentViewController?.view.frame = NSRect(origin: .zero, size: size)
    }

    private func showPopover() {
        guard let button = statusItem?.button else { return }
        if popover?.isShown == true { return }

        let height = quickPanelHeight()
        let root = QuickPanelView(
            store: store,
            availableHeight: quickPanelAvailableHeight(),
            onOpenManage: { [weak self] in self?.showManageWindow() },
            onClose: { [weak self] in self?.popover?.close() },
            onHeightChange: { [weak self] newHeight in
                self?.resizePopover(to: newHeight)
            }
        )
        let hosting = NSHostingController(rootView: root)
        hosting.view.frame = NSRect(
            x: 0,
            y: 0,
            width: QuickPanelLayout.width,
            height: height
        )

        let popover = NSPopover()
        popover.contentViewController = hosting
        popover.contentSize = NSSize(width: QuickPanelLayout.width, height: height)
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        self.popover = popover

        activateApp()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        hosting.view.window?.makeKey()
    }

    func popoverDidShow(_ notification: Notification) {
        popover?.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) {
        lastPopoverClose = Date().timeIntervalSinceReferenceDate
        let closedPopover = notification.object as? NSPopover
        DispatchQueue.main.async { [weak self] in
            guard let self, self.popover === closedPopover else { return }
            // Release the hosting controller and its per-row timelines.
            self.popover = nil
        }
    }

    // MARK: - Management window

    private func showManageWindow() {
        popover?.close()

        if manageWindow == nil {
            let root = ManageView(store: store)
            let hosting = NSHostingController(rootView: root)
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1000, height: 680),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.title = "totp"
            window.contentViewController = hosting
            window.setContentSize(NSSize(width: 1000, height: 680))
            window.minSize = NSSize(width: 860, height: 540)
            window.isReleasedWhenClosed = false
            window.isRestorable = false
            window.delegate = self
            window.center()
            manageWindow = window
        }

        activateApp()
        manageWindow?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              window === manageWindow else {
            return
        }
        // Drop the SwiftUI hierarchy (and its timelines) when the window closes.
        manageWindow = nil
    }

    private func activateApp() {
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    // MARK: - Menus

    private func buildMainMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)
        appMenu.addItem(NSMenuItem(
            title: "关于 totp",
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
        ))
        appMenu.addItem(.separator())
        let manageItem = NSMenuItem(
            title: "打开管理窗口",
            action: #selector(openManageFromMenu(_:)),
            keyEquivalent: "o"
        )
        manageItem.target = self
        appMenu.addItem(manageItem)
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(
            title: "隐藏 totp",
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        ))
        appMenu.addItem(NSMenuItem(
            title: "退出 totp",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        ))

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)
        editMenu.addItem(NSMenuItem(title: "撤销", action: Selector(("undo:")), keyEquivalent: "z"))
        editMenu.addItem(NSMenuItem(title: "重做", action: Selector(("redo:")), keyEquivalent: "Z"))
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: "剪切", action: Selector(("cut:")), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "复制", action: Selector(("copy:")), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "粘贴", action: Selector(("paste:")), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: "全选", action: Selector(("selectAll:")), keyEquivalent: "a"))

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "窗口")
        windowItem.submenu = windowMenu
        mainMenu.addItem(windowItem)
        windowMenu.addItem(NSMenuItem(
            title: "关闭",
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        ))
        windowMenu.addItem(NSMenuItem(
            title: "最小化",
            action: #selector(NSWindow.performMiniaturize(_:)),
            keyEquivalent: "m"
        ))

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }
}
