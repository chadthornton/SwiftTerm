import Cocoa

class WorkspaceWindowController: NSWindowController {

    private(set) var contentAreaController: ContentAreaViewController?

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1400, height: 900),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "MacTerminal"

        super.init(window: window)

        let splitVC = NSSplitViewController()

        let sidebarContainer = SidebarContainerViewController()
        let projectsPage = ProjectsPageViewController()
        sidebarContainer.registerPage(projectsPage)
        let fileBrowserPage = FileBrowserPageViewController()
        sidebarContainer.registerPage(fileBrowserPage)
        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebarContainer)
        sidebarItem.canCollapse = true
        sidebarItem.minimumThickness = 200
        sidebarItem.maximumThickness = 500
        sidebarItem.preferredThicknessFraction = 0.2

        let content = ContentAreaViewController()
        self.contentAreaController = content
        let contentItem = NSSplitViewItem(viewController: content)
        contentItem.minimumThickness = 400

        splitVC.splitView.isVertical = true
        splitVC.addSplitViewItem(sidebarItem)
        splitVC.addSplitViewItem(contentItem)

        window.contentViewController = splitVC
        window.delegate = self

        // Apply saved frame or use default size — must come after contentViewController is set
        // because setting the content view controller can resize the window
        if !window.setFrameUsingName("MainWindow") {
            window.setContentSize(NSSize(width: 1400, height: 900))
            window.center()
        }
        window.setFrameAutosaveName("MainWindow")
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

extension WorkspaceWindowController: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        window?.saveFrame(usingName: "MainWindow")

        // Save session state before window closes
        if let state = contentAreaController?.saveSession() {
            SessionStore.shared.save(state)
        }
    }
}
