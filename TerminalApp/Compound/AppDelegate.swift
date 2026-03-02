import Cocoa

class AppDelegate: NSObject, NSApplicationDelegate {

    var workspaceController: WorkspaceWindowController?

    private var contentArea: ContentAreaViewController? {
        workspaceController?.contentAreaController
    }

    func applicationDidFinishLaunching(_ aNotification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false

        // Register handlers before any pane creation
        HandlerRegistry.shared.register(HandlerRegistration(
            metadata: HandlerMetadata(
                id: "com.compound.swiftterm",
                name: "SwiftTerm",
                version: "1.0.0",
                author: "Compound",
                description: "Native Swift terminal emulator"
            ),
            surfaceType: .terminal,
            capabilities: [.shellIntegration, .mouseReporting, .scrollMarkers]
        ))

        HandlerRegistry.shared.register(HandlerRegistration(
            metadata: HandlerMetadata(
                id: "com.compound.wkwebview",
                name: "Web Browser",
                version: "1.0.0",
                author: "Compound",
                description: "Minimal web browser pane"
            ),
            surfaceType: .webView,
            capabilities: []
        ))

        HandlerRegistry.shared.register(HandlerRegistration(
            metadata: HandlerMetadata(
                id: "com.compound.launcher",
                name: "Launcher",
                version: "1.0.0",
                author: "Compound",
                description: "New tab launcher"
            ),
            surfaceType: .launcher,
            capabilities: []
        ))

        setupMainMenu()

        let wc = WorkspaceWindowController()
        self.workspaceController = wc
        wc.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        // Restore previous session
        if let state = SessionStore.shared.load() {
            contentArea?.restoreSession(state)
        }
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App menu
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Compound", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Hide Compound", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthersItem = NSMenuItem(title: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthersItem.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthersItem)
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Quit Compound", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu

        // Edit menu (needed for copy/paste in terminal)
        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu

        // Window menu
        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "New Tab", action: #selector(newTab(_:)), keyEquivalent: "t")
        let webPaneItem = NSMenuItem(title: "New Web Pane", action: #selector(newWebPane(_:)), keyEquivalent: "n")
        webPaneItem.keyEquivalentModifierMask = [.command, .shift]
        windowMenu.addItem(webPaneItem)
        windowMenu.addItem(withTitle: "Split Pane Vertically", action: #selector(splitPane(_:)), keyEquivalent: "d")
        let splitHItem = NSMenuItem(title: "Split Pane Horizontally", action: #selector(splitPaneHorizontal(_:)), keyEquivalent: "d")
        splitHItem.keyEquivalentModifierMask = [.command, .shift]
        windowMenu.addItem(splitHItem)
        windowMenu.addItem(NSMenuItem.separator())
        windowMenu.addItem(withTitle: "Show Next Tab", action: #selector(showNextTab(_:)), keyEquivalent: "}")
        windowMenu.addItem(withTitle: "Show Previous Tab", action: #selector(showPreviousTab(_:)), keyEquivalent: "{")
        windowMenu.addItem(NSMenuItem.separator())
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.miniaturize(_:)), keyEquivalent: "m")

        let closePaneItem = NSMenuItem(title: "Close Pane", action: #selector(closePane(_:)), keyEquivalent: "w")
        closePaneItem.keyEquivalentModifierMask = [.command, .shift]
        windowMenu.addItem(closePaneItem)

        windowMenu.addItem(withTitle: "Close Tab", action: #selector(closeTab(_:)), keyEquivalent: "w")
        windowMenuItem.submenu = windowMenu
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = mainMenu
    }

    @objc func newTab(_ sender: Any?) {
        contentArea?.addNewTab()
    }

    @objc func newWebPane(_ sender: Any?) {
        contentArea?.addNewWebPane()
    }

    @objc func splitPane(_ sender: Any?) {
        contentArea?.splitFocusedGroup(vertical: true)
    }

    @objc func splitPaneHorizontal(_ sender: Any?) {
        contentArea?.splitFocusedGroup(vertical: false)
    }

    @objc func closePane(_ sender: Any?) {
        contentArea?.closeCurrentTab()
    }

    @objc func showNextTab(_ sender: Any?) {
        contentArea?.selectNextTab()
    }

    @objc func showPreviousTab(_ sender: Any?) {
        contentArea?.selectPreviousTab()
    }

    @objc func closeTab(_ sender: Any?) {
        contentArea?.closeCurrentTab()
    }

    func applicationWillTerminate(_ aNotification: Notification) {
        if let state = contentArea?.saveSession() {
            SessionStore.shared.save(state)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ application: NSApplication) -> Bool {
        return true
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        return false
    }
}
