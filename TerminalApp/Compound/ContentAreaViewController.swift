import Cocoa
import SwiftTerm

class ContentAreaViewController: NSViewController, TabGroupViewDelegate, LocalProcessTerminalViewDelegate {

    // Split tree per project (top-level is SplitNode, leaves are TabGroups)
    private var projectRoots: [String: SplitNode] = [:]
    private var activeProjectPath: String?
    private var focusedGroupId: UUID?
    private var projectFocusedGroupId: [String: UUID] = [:]

    private let contentContainer = NSView()
    private let emptyStateLabel = NSTextField(labelWithString: "Select a project")

    override func loadView() {
        view = NSView()
        view.wantsLayer = true
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        contentContainer.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.wantsLayer = true
        contentContainer.layer?.backgroundColor = NSColor.white.cgColor
        view.addSubview(contentContainer)

        emptyStateLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyStateLabel.font = NSFont.systemFont(ofSize: 16)
        emptyStateLabel.textColor = .secondaryLabelColor
        emptyStateLabel.alignment = .center
        view.addSubview(emptyStateLabel)

        NSLayoutConstraint.activate([
            contentContainer.topAnchor.constraint(equalTo: view.topAnchor),
            contentContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            contentContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            contentContainer.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyStateLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyStateLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(projectSelected(_:)),
            name: .projectSelected,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(launcherChoseHandler(_:)),
            name: .launcherChoseHandler,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(openFileInWebPane(_:)),
            name: .openFileInWebPane,
            object: nil
        )

        updateVisibility()
    }

    // MARK: - Project switching

    @objc private func projectSelected(_ notification: Notification) {
        guard let url = notification.userInfo?["url"] as? URL else { return }
        switchToProject(path: url.path)
    }

    func switchToProject(path: String) {
        if path == activeProjectPath { return }

        // Save focused group for old project
        if let oldPath = activeProjectPath {
            projectFocusedGroupId[oldPath] = focusedGroupId
        }

        // Clear current content
        contentContainer.subviews.forEach { $0.removeFromSuperview() }

        activeProjectPath = path

        // Create initial root if project has none
        if projectRoots[path] == nil {
            let group = createTabGroup(for: path)
            projectRoots[path] = .leaf(group)
        }

        // Build view from root
        let root = projectRoots[path]!
        let rootView = buildView(for: root)
        rootView.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(rootView)
        let margin: CGFloat = 0
        NSLayoutConstraint.activate([
            rootView.topAnchor.constraint(equalTo: contentContainer.topAnchor, constant: margin),
            rootView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor, constant: margin),
            rootView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor, constant: -margin),
            rootView.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor, constant: -margin),
        ])

        // Restore focused group
        focusedGroupId = projectFocusedGroupId[path] ?? root.firstGroup?.id
        focusFirstResponder()

        updateVisibility()
        updateWindowTitle()
        notifyTabsChanged()
    }

    private func updateVisibility() {
        let hasProject = activeProjectPath != nil
        contentContainer.isHidden = !hasProject
        emptyStateLabel.isHidden = hasProject
    }

    private func rebuildContentView() {
        guard let path = activeProjectPath, let root = projectRoots[path] else { return }
        contentContainer.subviews.forEach { $0.removeFromSuperview() }

        let rootView = buildView(for: root)
        rootView.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(rootView)
        NSLayoutConstraint.activate([
            rootView.topAnchor.constraint(equalTo: contentContainer.topAnchor),
            rootView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            rootView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            rootView.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),
        ])

        focusFirstResponder()
    }

    private func focusFirstResponder() {
        guard let path = activeProjectPath, let root = projectRoots[path], let window = view.window else { return }
        if let gId = focusedGroupId, let group = root.findGroup(id: gId), let tab = group.selectedTab {
            tab.pane.handler.becomeFirstResponder(in: window)
        } else if let group = root.firstGroup, let tab = group.selectedTab {
            focusedGroupId = group.id
            tab.pane.handler.becomeFirstResponder(in: window)
        }
    }

    // MARK: - Tab management

    func addNewTab() {
        guard let path = activeProjectPath, let root = projectRoots[path] else { return }
        guard let group = focusedGroup(in: root) else { return }

        let tab = createTab(for: path)
        group.tabs.append(tab)
        group.selectedTabIndex = group.tabs.count - 1

        // Find the TabGroupView and refresh it
        refreshGroupView(for: group)
        notifyTabsChanged()
    }

    func closeCurrentTab() {
        guard let path = activeProjectPath, let root = projectRoots[path] else { return }
        guard let group = focusedGroup(in: root) else { return }
        guard group.selectedTabIndex < group.tabs.count else { return }

        let tab = group.tabs[group.selectedTabIndex]
        tab.pane.handler.teardown()
        group.tabs.remove(at: group.selectedTabIndex)

        if group.tabs.isEmpty {
            // Remove group from tree
            removeGroup(group, from: path)
        } else {
            if group.selectedTabIndex >= group.tabs.count {
                group.selectedTabIndex = group.tabs.count - 1
            }
            refreshGroupView(for: group)
            notifyTabsChanged()
        }
    }

    func selectNextTab() {
        guard let path = activeProjectPath, let root = projectRoots[path] else { return }
        guard let group = focusedGroup(in: root), group.tabs.count > 1 else { return }
        group.selectedTabIndex = (group.selectedTabIndex + 1) % group.tabs.count
        refreshGroupView(for: group)
        if let window = view.window {
            group.selectedTab?.pane.handler.becomeFirstResponder(in: window)
        }
    }

    func selectPreviousTab() {
        guard let path = activeProjectPath, let root = projectRoots[path] else { return }
        guard let group = focusedGroup(in: root), group.tabs.count > 1 else { return }
        group.selectedTabIndex = (group.selectedTabIndex - 1 + group.tabs.count) % group.tabs.count
        refreshGroupView(for: group)
        if let window = view.window {
            group.selectedTab?.pane.handler.becomeFirstResponder(in: window)
        }
    }

    // MARK: - Split actions

    func splitFocusedGroup(vertical: Bool) {
        guard let path = activeProjectPath, let root = projectRoots[path] else { return }
        guard let group = focusedGroup(in: root) else { return }

        let cwd = group.selectedTab?.pane.currentDirectory
        let newGroup = createTabGroup(for: path, currentDirectory: cwd)
        let newRoot = root.splitting(groupId: group.id, with: newGroup, vertical: vertical)
        projectRoots[path] = newRoot
        focusedGroupId = newGroup.id

        rebuildContentView()
        notifyTabsChanged()
    }

    // MARK: - Build view tree

    private func buildView(for node: SplitNode) -> NSView {
        switch node {
        case .leaf(let group):
            let groupView = TabGroupView(group: group, delegate: self)
            groupView.translatesAutoresizingMaskIntoConstraints = false
            return groupView

        case .split(let left, let right, let dividerPosition, let isVertical):
            let splitView = NSSplitView()
            splitView.isVertical = isVertical
            splitView.dividerStyle = .thin
            splitView.translatesAutoresizingMaskIntoConstraints = false

            let leftView = buildView(for: left)
            let rightView = buildView(for: right)
            splitView.addSubview(leftView)
            splitView.addSubview(rightView)

            DispatchQueue.main.async {
                let totalSize = (isVertical ? splitView.bounds.width : splitView.bounds.height) - splitView.dividerThickness
                if totalSize > 0 {
                    splitView.setPosition(totalSize * dividerPosition, ofDividerAt: 0)
                }
            }

            return splitView
        }
    }

    // MARK: - Helpers

    private func focusedGroup(in root: SplitNode) -> TabGroup? {
        if let gId = focusedGroupId, let group = root.findGroup(id: gId) {
            return group
        }
        return root.firstGroup
    }

    private func removeGroup(_ group: TabGroup, from path: String) {
        guard let root = projectRoots[path] else { return }

        // Clean up handler views
        for tab in group.tabs {
            tab.pane.handler.teardown()
        }

        if let newRoot = root.removing(groupId: group.id) {
            projectRoots[path] = newRoot
            focusedGroupId = newRoot.firstGroup?.id
            rebuildContentView()
            notifyTabsChanged()
        } else {
            // Last group removed — clear project
            projectRoots.removeValue(forKey: path)
            activeProjectPath = nil
            focusedGroupId = nil
            contentContainer.subviews.forEach { $0.removeFromSuperview() }
            updateVisibility()
            updateWindowTitle()
            notifyTabsChanged()
        }
    }

    private func refreshGroupView(for group: TabGroup) {
        // Walk the view hierarchy to find the TabGroupView for this group
        if let groupView = findTabGroupView(for: group, in: contentContainer) {
            groupView.showSelectedTab()
            groupView.refreshTabBar()
        }
    }

    private func findTabGroupView(for group: TabGroup, in container: NSView) -> TabGroupView? {
        for subview in container.subviews {
            if let groupView = subview as? TabGroupView, groupView.group === group {
                return groupView
            }
            if let found = findTabGroupView(for: group, in: subview) {
                return found
            }
        }
        return nil
    }

    private func updateWindowTitle() {
        if let path = activeProjectPath, let root = projectRoots[path] {
            let projectName = (path as NSString).lastPathComponent
            if let group = focusedGroup(in: root), let tab = group.selectedTab {
                view.window?.title = "\(projectName) — \(tab.title)"
            } else {
                view.window?.title = projectName
            }
        } else {
            view.window?.title = "Compound"
        }
    }

    private func notifyTabsChanged() {
        var configured = Set<String>()
        for (path, root) in projectRoots {
            let groups = root.allGroups
            let hasMultipleGroups = groups.count > 1
            let hasMultipleTabs = groups.contains { $0.tabs.count > 1 }
            if hasMultipleGroups || hasMultipleTabs {
                configured.insert(path)
            }
        }
        DispatchQueue.main.async {
            NotificationCenter.default.post(
                name: .projectTabsChanged,
                object: nil,
                userInfo: ["configuredProjects": configured]
            )
        }

        let state = saveSession()
        SessionStore.shared.save(state)
    }

    // MARK: - Pane creation

    private func createTerminalPane(for projectPath: String, currentDirectory: String? = nil) -> Pane {
        let cwd = currentDirectory ?? projectPath
        let shell = getShell()
        let handler = SwiftTermHandler(
            frame: contentContainer.bounds,
            projectPath: projectPath,
            currentDirectory: cwd,
            shell: shell,
            processDelegate: self
        )
        return Pane(handler: handler, handlerTypeId: handler.metadata.id, projectPath: projectPath, currentDirectory: cwd)
    }

    /// New tab → opens launcher (user picks handler type)
    private func createTab(for projectPath: String, currentDirectory: String? = nil) -> Tab {
        let cwd = currentDirectory ?? projectPath
        let launcher = LauncherHandler()
        let pane = Pane(handler: launcher, handlerTypeId: launcher.metadata.id, projectPath: projectPath, currentDirectory: cwd)
        launcher.pane = pane
        let projectName = (projectPath as NSString).lastPathComponent
        return Tab(title: projectName, pane: pane)
    }

    /// Direct terminal tab (for splits and session restore)
    private func createTerminalTab(for projectPath: String, currentDirectory: String? = nil) -> Tab {
        let pane = createTerminalPane(for: projectPath, currentDirectory: currentDirectory)
        let projectName = (projectPath as NSString).lastPathComponent
        return Tab(title: projectName, pane: pane)
    }

    /// Splits open a terminal directly (not launcher)
    private func createTabGroup(for projectPath: String, currentDirectory: String? = nil) -> TabGroup {
        let tab = createTerminalTab(for: projectPath, currentDirectory: currentDirectory)
        return TabGroup(tabs: [tab])
    }

    private func getShell() -> String {
        let bufsize = sysconf(_SC_GETPW_R_SIZE_MAX)
        guard bufsize != -1 else { return "/bin/bash" }
        let buffer = UnsafeMutablePointer<Int8>.allocate(capacity: bufsize)
        defer { buffer.deallocate() }
        var pwd = passwd()
        var result: UnsafeMutablePointer<passwd>? = UnsafeMutablePointer<passwd>.allocate(capacity: 1)
        if getpwuid_r(getuid(), &pwd, buffer, bufsize, &result) != 0 {
            return "/bin/bash"
        }
        return String(cString: pwd.pw_shell)
    }

    // MARK: - TabGroupViewDelegate

    func tabGroupDidRequestNewTab(_ groupView: TabGroupView) {
        guard let path = activeProjectPath else { return }
        let group = groupView.group
        focusedGroupId = group.id
        let tab = createTab(for: path, currentDirectory: group.selectedTab?.pane.currentDirectory)
        group.tabs.append(tab)
        group.selectedTabIndex = group.tabs.count - 1
        groupView.showSelectedTab()
        groupView.refreshTabBar()
        if let window = view.window {
            tab.pane.handler.becomeFirstResponder(in: window)
        }
        updateWindowTitle()
        notifyTabsChanged()
    }

    func tabGroupDidRequestClose(_ groupView: TabGroupView, tabIndex: Int) {
        let group = groupView.group
        guard tabIndex >= 0 && tabIndex < group.tabs.count else { return }
        guard let path = activeProjectPath else { return }

        let tab = group.tabs[tabIndex]
        tab.pane.handler.teardown()
        group.tabs.remove(at: tabIndex)

        if group.tabs.isEmpty {
            removeGroup(group, from: path)
        } else {
            if group.selectedTabIndex >= group.tabs.count {
                group.selectedTabIndex = group.tabs.count - 1
            }
            groupView.showSelectedTab()
            groupView.refreshTabBar()
            updateWindowTitle()
            notifyTabsChanged()
        }
    }

    func tabGroupDidRequestSplit(_ groupView: TabGroupView, vertical: Bool) {
        focusedGroupId = groupView.group.id
        splitFocusedGroup(vertical: vertical)
    }

    func tabGroupShouldAcceptCanvasDrop(sourceGroupId: UUID, targetGroupView: TabGroupView) -> Bool {
        guard let path = activeProjectPath, let root = projectRoots[path] else { return false }
        guard let sourceGroup = root.findGroup(id: sourceGroupId) else { return false }
        // Only accept canvas drops if the source group has more than one tab
        // (i.e. pulling a tab out leaves something behind, creating a real new split)
        if sourceGroup.tabs.count <= 1 { return false }
        return true
    }

    func tabGroupAllowsHorizontalDrop(targetGroupView: TabGroupView) -> Bool {
        guard let path = activeProjectPath, let root = projectRoots[path] else { return false }
        return root.containsHorizontalSplit
    }

    func tabGroupDidReceiveCanvasDrop(sourceTabId: UUID, sourceGroupId: UUID, targetGroupView: TabGroupView, dropZone: DropZone) {
        guard let path = activeProjectPath, var root = projectRoots[path] else { return }
        guard let sourceGroup = root.findGroup(id: sourceGroupId) else { return }
        guard let sourceTabIndex = sourceGroup.tabs.firstIndex(where: { $0.id == sourceTabId }) else { return }

        let targetGroup = targetGroupView.group

        // Don't split onto yourself if it's the only tab
        if sourceGroup.id == targetGroup.id && sourceGroup.tabs.count <= 1 { return }

        let sourceTab = sourceGroup.tabs[sourceTabIndex]

        // Remove tab from source group
        sourceTab.pane.handler.view.removeFromSuperview()
        sourceGroup.tabs.remove(at: sourceTabIndex)
        if sourceGroup.selectedTabIndex >= sourceGroup.tabs.count {
            sourceGroup.selectedTabIndex = max(0, sourceGroup.tabs.count - 1)
        }

        // If source group is now empty, remove it from tree FIRST
        if sourceGroup.tabs.isEmpty {
            if let newRoot = root.removing(groupId: sourceGroup.id) {
                root = newRoot
            } else {
                projectRoots[path] = root
                rebuildContentView()
                return
            }
            projectRoots[path] = root
        }

        // Canvas drop = always split
        let newGroup = TabGroup(tabs: [sourceTab])
        let isVertical = dropZone.isVerticalSplit

        if dropZone.insertsAfter {
            projectRoots[path] = root.splitting(groupId: targetGroup.id, with: newGroup, vertical: isVertical)
        } else {
            projectRoots[path] = root.replacingLeaf(
                groupId: targetGroup.id,
                with: .split(left: .leaf(newGroup), right: .leaf(targetGroup), dividerPosition: 0.5, isVertical: isVertical)
            )
        }
        focusedGroupId = newGroup.id

        rebuildContentView()
        updateWindowTitle()
        notifyTabsChanged()
    }

    func tabGroupDidReceiveTabBarDrop(sourceTabId: UUID, sourceGroupId: UUID, targetGroupView: TabGroupView, insertionIndex: Int) {
        guard let path = activeProjectPath, var root = projectRoots[path] else { return }
        guard let sourceGroup = root.findGroup(id: sourceGroupId) else { return }
        guard let sourceTabIndex = sourceGroup.tabs.firstIndex(where: { $0.id == sourceTabId }) else { return }

        let targetGroup = targetGroupView.group

        // Same group = handled as reorder by TabBarView, shouldn't reach here
        if sourceGroup.id == targetGroup.id { return }

        let sourceTab = sourceGroup.tabs[sourceTabIndex]

        // Remove tab from source group
        sourceTab.pane.handler.view.removeFromSuperview()
        sourceGroup.tabs.remove(at: sourceTabIndex)
        if sourceGroup.selectedTabIndex >= sourceGroup.tabs.count {
            sourceGroup.selectedTabIndex = max(0, sourceGroup.tabs.count - 1)
        }

        // Insert into target group at the requested position
        let clampedIndex = max(0, min(insertionIndex, targetGroup.tabs.count))
        targetGroup.tabs.insert(sourceTab, at: clampedIndex)
        targetGroup.selectedTabIndex = clampedIndex
        focusedGroupId = targetGroup.id

        // If source group is now empty, remove it from tree
        if sourceGroup.tabs.isEmpty {
            if let newRoot = root.removing(groupId: sourceGroup.id) {
                projectRoots[path] = newRoot
            }
        }

        rebuildContentView()
        updateWindowTitle()
        notifyTabsChanged()
    }

    // MARK: - View-based tab lookup

    private func findTab(by view: NSView) -> (path: String, group: TabGroup, tabIndex: Int)? {
        for (path, root) in projectRoots {
            for group in root.allGroups {
                if let idx = group.tabs.firstIndex(where: { $0.pane.handler.view === view }) {
                    return (path, group, idx)
                }
            }
        }
        return nil
    }

    // MARK: - Pane replacement

    @objc private func launcherChoseHandler(_ notification: Notification) {
        guard let pane = notification.userInfo?["pane"] as? Pane,
              let handlerTypeId = notification.userInfo?["handlerTypeId"] as? String else { return }
        replaceHandler(in: pane, with: handlerTypeId)
    }

    private func replaceHandler(in pane: Pane, with handlerTypeId: String) {
        guard let path = activeProjectPath else { return }

        pane.handler.teardown()

        let newHandler: any SurfaceHandler
        switch handlerTypeId {
        case "com.compound.swiftterm":
            let cwd = pane.currentDirectory
            let shell = getShell()
            newHandler = SwiftTermHandler(
                frame: contentContainer.bounds,
                projectPath: pane.projectPath,
                currentDirectory: cwd,
                shell: shell,
                processDelegate: self
            )
        case "com.compound.wkwebview":
            let handler = WKWebViewHandler()
            handler.titleUpdateHandler = { [weak self] h in self?.handleWebViewTitleUpdate(h) }
            newHandler = handler
        default:
            return
        }

        pane.handler = newHandler
        pane.handlerTypeId = handlerTypeId

        for group in (projectRoots[path]?.allGroups ?? []) {
            if let tabIndex = group.tabs.firstIndex(where: { $0.pane === pane }) {
                group.tabs[tabIndex].title = newHandler.title
                refreshGroupView(for: group)
                if let window = view.window {
                    newHandler.becomeFirstResponder(in: window)
                }
                break
            }
        }

        updateWindowTitle()
        notifyTabsChanged()
    }

    // MARK: - Web pane

    func addNewWebPane() {
        guard let path = activeProjectPath, let root = projectRoots[path] else { return }
        guard let group = focusedGroup(in: root) else { return }

        let handler = WKWebViewHandler()
        handler.titleUpdateHandler = { [weak self] h in self?.handleWebViewTitleUpdate(h) }
        let pane = Pane(handler: handler, handlerTypeId: handler.metadata.id, projectPath: path, currentDirectory: path)
        let tab = Tab(title: handler.title, pane: pane)
        group.tabs.append(tab)
        group.selectedTabIndex = group.tabs.count - 1

        refreshGroupView(for: group)
        if let window = view.window {
            handler.becomeFirstResponder(in: window)
        }
        updateWindowTitle()
        notifyTabsChanged()
    }

    @objc private func openFileInWebPane(_ notification: Notification) {
        guard let url = notification.userInfo?["url"] as? URL else { return }
        guard let path = activeProjectPath, let root = projectRoots[path] else { return }
        guard let group = focusedGroup(in: root) else { return }

        let handler = WKWebViewHandler(url: url)
        handler.titleUpdateHandler = { [weak self] h in self?.handleWebViewTitleUpdate(h) }
        let pane = Pane(handler: handler, handlerTypeId: handler.metadata.id, projectPath: path, currentDirectory: path)
        let tab = Tab(title: handler.title, pane: pane)
        group.tabs.append(tab)
        group.selectedTabIndex = group.tabs.count - 1

        refreshGroupView(for: group)
        if let window = view.window {
            handler.becomeFirstResponder(in: window)
        }
        updateWindowTitle()
        notifyTabsChanged()
    }

    private func handleWebViewTitleUpdate(_ handler: WKWebViewHandler) {
        guard let result = findTab(by: handler.view) else { return }
        let (path, group, tabIndex) = result
        group.tabs[tabIndex].title = handler.title
        if path == activeProjectPath {
            if let groupView = findTabGroupView(for: group, in: contentContainer) {
                groupView.refreshTabBar()
            }
            if group.id == focusedGroupId && tabIndex == group.selectedTabIndex {
                updateWindowTitle()
            }
        }
        notifyTabsChanged()
    }

    // MARK: - LocalProcessTerminalViewDelegate

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {
    }

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        guard let result = findTab(by: source) else { return }
        let (path, group, tabIndex) = result
        group.tabs[tabIndex].title = title.isEmpty ? "Terminal" : title
        if path == activeProjectPath {
            if let groupView = findTabGroupView(for: group, in: contentContainer) {
                groupView.refreshTabBar()
            }
            if group.id == focusedGroupId && tabIndex == group.selectedTabIndex {
                updateWindowTitle()
            }
        }
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        guard let dir = directory else { return }
        guard let result = findTab(by: source) else { return }
        result.group.tabs[result.tabIndex].pane.currentDirectory = dir
    }

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        guard let result = findTab(by: source) else { return }
        let (path, group, tabIndex) = result

        group.tabs[tabIndex].pane.handler.teardown()
        group.tabs.remove(at: tabIndex)

        if group.tabs.isEmpty {
            removeGroup(group, from: path)
        } else {
            if group.selectedTabIndex >= group.tabs.count {
                group.selectedTabIndex = max(0, group.tabs.count - 1)
            }
            if path == activeProjectPath {
                if let groupView = findTabGroupView(for: group, in: contentContainer) {
                    groupView.showSelectedTab()
                    groupView.refreshTabBar()
                }
            }
            notifyTabsChanged()
        }
    }

    // MARK: - Session persistence

    func saveSession() -> SessionState {
        if let path = activeProjectPath {
            projectFocusedGroupId[path] = focusedGroupId
        }

        var projects: [String: ProjectState] = [:]

        for (path, root) in projectRoots {
            projects[path] = ProjectState(
                rootNode: splitNodeToState(root),
                focusedGroupId: projectFocusedGroupId[path]?.uuidString
            )
        }

        return SessionState(
            version: 2,
            lastOpenProject: activeProjectPath,
            projects: projects
        )
    }

    func restoreSession(_ state: SessionState) {
        guard state.version == 2 else { return }

        for (path, projectState) in state.projects {
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else {
                continue
            }

            let root = stateToSplitNode(projectState.rootNode, projectPath: path)
            projectRoots[path] = root

            if let gIdStr = projectState.focusedGroupId, let gId = UUID(uuidString: gIdStr) {
                projectFocusedGroupId[path] = gId
            } else {
                projectFocusedGroupId[path] = root.firstGroup?.id
            }
        }

        if let lastProject = state.lastOpenProject, projectRoots[lastProject] != nil {
            switchToProject(path: lastProject)
        }
        notifyTabsChanged()
    }

    private func splitNodeToState(_ node: SplitNode) -> SplitNodeState {
        switch node {
        case .leaf(let group):
            let tabStates = group.tabs.map { tab -> TabState in
                TabState(
                    id: tab.id.uuidString,
                    title: tab.title,
                    pane: PaneState(id: tab.pane.id.uuidString, cwd: tab.pane.currentDirectory, handlerTypeId: tab.pane.handlerTypeId)
                )
            }
            return .leaf(TabGroupState(
                id: group.id.uuidString,
                tabs: tabStates,
                selectedTabIndex: group.selectedTabIndex
            ))
        case .split(let left, let right, let pos, let isVert):
            return .split(
                left: splitNodeToState(left),
                right: splitNodeToState(right),
                dividerPosition: Double(pos),
                isVertical: isVert
            )
        }
    }

    private func stateToSplitNode(_ state: SplitNodeState, projectPath: String) -> SplitNode {
        switch state {
        case .leaf(let groupState):
            var tabs: [Tab] = []
            for tabState in groupState.tabs {
                var cwd = tabState.pane.cwd
                var isDir: ObjCBool = false
                if !FileManager.default.fileExists(atPath: cwd, isDirectory: &isDir) || !isDir.boolValue {
                    cwd = projectPath
                }

                let tab: Tab
                let tabId = UUID(uuidString: tabState.id) ?? UUID()
                switch tabState.pane.handlerTypeId {
                case "com.compound.launcher":
                    let launcher = LauncherHandler()
                    let pane = Pane(handler: launcher, handlerTypeId: launcher.metadata.id, projectPath: projectPath, currentDirectory: cwd)
                    launcher.pane = pane
                    tab = Tab(id: tabId, title: tabState.title, pane: pane)
                case "com.compound.wkwebview":
                    let handler = WKWebViewHandler()
                    handler.titleUpdateHandler = { [weak self] h in self?.handleWebViewTitleUpdate(h) }
                    let pane = Pane(handler: handler, handlerTypeId: handler.metadata.id, projectPath: projectPath, currentDirectory: cwd)
                    tab = Tab(id: tabId, title: tabState.title, pane: pane)
                default:
                    let pane = createTerminalPane(for: projectPath, currentDirectory: cwd)
                    tab = Tab(id: tabId, title: tabState.title, pane: pane)
                }
                tabs.append(tab)
            }
            let groupId = UUID(uuidString: groupState.id) ?? UUID()
            let selectedIdx = min(groupState.selectedTabIndex, max(0, tabs.count - 1))
            return .leaf(TabGroup(id: groupId, tabs: tabs, selectedTabIndex: selectedIdx))

        case .split(let left, let right, let pos, let isVert):
            return .split(
                left: stateToSplitNode(left, projectPath: projectPath),
                right: stateToSplitNode(right, projectPath: projectPath),
                dividerPosition: CGFloat(pos),
                isVertical: isVert
            )
        }
    }
}
