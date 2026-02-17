import Cocoa

extension Notification.Name {
    static let projectSelected = Notification.Name("projectSelected")
    static let projectTabsChanged = Notification.Name("projectTabsChanged")
}

class ProjectsPageViewController: NSViewController, SidebarPage, NSTableViewDataSource, NSTableViewDelegate {

    // MARK: - SidebarPage

    var pageTitle: String { "Projects" }

    func pageDidBecomeActive() {
        recentsModule.refresh()
    }

    // MARK: - Properties

    private(set) var tableView: NSTableView!
    private var scrollView: NSScrollView!
    private let recentsModule = RecentsModuleView()
    private var allProjectsMenuButton: NSButton!
    private var allProjectsScrollView: NSScrollView!

    struct Section {
        let title: String
        var items: [URL]
    }

    private var sections: [Section] = []
    private var configuredProjects: Set<String> = []

    // MARK: - Lifecycle

    override func loadView() {
        view = NSView()
        view.wantsLayer = true

        setupRecentsModule()
        setupTableView()
        loadProjects()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(projectTabsDidChange(_:)),
            name: .projectTabsChanged,
            object: nil
        )
    }

    @objc private func projectTabsDidChange(_ notification: Notification) {
        guard let info = notification.userInfo?["configuredProjects"] as? Set<String> else { return }
        configuredProjects = info
        tableView.reloadData()
        recentsModule.configuredProjects = info
    }

    // MARK: - Setup

    private func setupRecentsModule() {
        recentsModule.translatesAutoresizingMaskIntoConstraints = false
        recentsModule.onProjectSelected = { [weak self] url in
            self?.selectProject(url: url)
        }
        view.addSubview(recentsModule)

        NSLayoutConstraint.activate([
            recentsModule.topAnchor.constraint(equalTo: view.topAnchor),
            recentsModule.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            recentsModule.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
    }

    private func setupTableView() {
        // Separator between recents and all projects
        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(separator)

        // Section header label
        let headerLabel = NSTextField(labelWithString: "ALL PROJECTS")
        headerLabel.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        headerLabel.textColor = .secondaryLabelColor
        headerLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(headerLabel)

        // Menu button (ellipsis)
        allProjectsMenuButton = NSButton()
        allProjectsMenuButton.bezelStyle = .inline
        allProjectsMenuButton.isBordered = false
        allProjectsMenuButton.image = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: "Section options")
        allProjectsMenuButton.imagePosition = .imageOnly
        allProjectsMenuButton.translatesAutoresizingMaskIntoConstraints = false
        allProjectsMenuButton.target = self
        allProjectsMenuButton.action = #selector(showAllProjectsMenu(_:))
        view.addSubview(allProjectsMenuButton)

        scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        allProjectsScrollView = scrollView

        tableView = NSTableView()
        tableView.headerView = nil
        tableView.rowSizeStyle = .custom
        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.selectionHighlightStyle = .regular
        tableView.style = .plain
        tableView.intercellSpacing = NSSize(width: 0, height: 0)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("ProjectColumn"))
        column.title = ""
        tableView.addTableColumn(column)

        scrollView.documentView = tableView
        view.addSubview(scrollView)

        NSLayoutConstraint.activate([
            separator.topAnchor.constraint(equalTo: recentsModule.bottomAnchor, constant: 8),
            separator.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            separator.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            headerLabel.topAnchor.constraint(equalTo: separator.bottomAnchor, constant: 8),
            headerLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),

            allProjectsMenuButton.centerYAnchor.constraint(equalTo: headerLabel.centerYAnchor),
            allProjectsMenuButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            allProjectsMenuButton.widthAnchor.constraint(equalToConstant: 20),
            allProjectsMenuButton.heightAnchor.constraint(equalToConstant: 20),

            scrollView.topAnchor.constraint(equalTo: headerLabel.bottomAnchor, constant: 4),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        updateAllProjectsCollapsedState()
    }

    @objc private func showAllProjectsMenu(_ sender: NSButton) {
        let menu = NSMenu()
        let collapsed = SessionStore.shared.allProjectsCollapsed

        let collapseItem = NSMenuItem(
            title: collapsed ? "Expand" : "Collapse",
            action: #selector(toggleAllProjectsCollapse),
            keyEquivalent: ""
        )
        collapseItem.target = self
        menu.addItem(collapseItem)

        let point = NSPoint(x: sender.bounds.minX, y: sender.bounds.maxY + 4)
        menu.popUp(positioning: nil, at: point, in: sender)
    }

    @objc private func toggleAllProjectsCollapse() {
        let newValue = !SessionStore.shared.allProjectsCollapsed
        SessionStore.shared.allProjectsCollapsed = newValue
        updateAllProjectsCollapsedState()
    }

    private func updateAllProjectsCollapsedState() {
        allProjectsScrollView.isHidden = SessionStore.shared.allProjectsCollapsed
    }

    private func loadProjects() {
        let fm = FileManager.default
        let projectsDir = fm.homeDirectoryForCurrentUser.appendingPathComponent("Projects")

        var allProjects: [URL] = []
        if let contents = try? fm.contentsOfDirectory(
            at: projectsDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            allProjects = contents.filter { url in
                let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
                return isDir
            }.sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
        }

        sections = [
            Section(title: "ALL PROJECTS", items: allProjects),
        ]

        tableView.reloadData()
    }

    // MARK: - Selection

    /// Programmatically select a project (used by recents module click-through)
    func selectProject(url: URL) {
        for (si, section) in sections.enumerated() {
            if let ii = section.items.firstIndex(of: url) {
                let row = rowIndex(forSection: si, item: ii)
                tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                tableView.scrollRowToVisible(row)
                return
            }
        }
        // Project not in All Projects list — post notification directly
        NotificationCenter.default.post(
            name: .projectSelected,
            object: nil,
            userInfo: ["url": url]
        )
    }

    private func rowIndex(forSection si: Int, item ii: Int) -> Int {
        var row = 0
        for i in 0..<si {
            row += sections[i].items.count
        }
        return row + ii
    }

    // MARK: - NSTableViewDataSource

    func numberOfRows(in tableView: NSTableView) -> Int {
        return sections.reduce(0) { $0 + $1.items.count }
    }

    // MARK: - NSTableViewDelegate

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let (si, ii) = sectionAndItem(for: row)
        let url = sections[si].items[ii]
        let cellView = NSTableCellView()

        let label = NSTextField(labelWithString: url.lastPathComponent)
        label.font = NSFont.systemFont(ofSize: 13, weight: .regular)
        label.textColor = .labelColor
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        label.setContentHuggingPriority(.required, for: .vertical)
        cellView.addSubview(label)
        cellView.textField = label

        // Folder drill-down button
        let folderButton = ProjectActionButton()
        folderButton.projectURL = url
        folderButton.bezelStyle = .inline
        folderButton.isBordered = false
        folderButton.image = NSImage(systemSymbolName: "folder", accessibilityDescription: "Browse files")
        folderButton.imagePosition = .imageOnly
        folderButton.contentTintColor = .secondaryLabelColor
        folderButton.translatesAutoresizingMaskIntoConstraints = false
        folderButton.target = self
        folderButton.action = #selector(browseFilesClicked(_:))
        cellView.addSubview(folderButton)

        // Trailing anchor chain: label ... [dot] ... folderButton |
        let isConfigured = configuredProjects.contains(url.path)
        if isConfigured {
            let dot = NSView()
            dot.wantsLayer = true
            dot.layer?.backgroundColor = NSColor(calibratedWhite: 0.6, alpha: 1.0).cgColor
            dot.layer?.cornerRadius = 3
            dot.translatesAutoresizingMaskIntoConstraints = false
            cellView.addSubview(dot)
            NSLayoutConstraint.activate([
                folderButton.trailingAnchor.constraint(equalTo: cellView.trailingAnchor, constant: -8),
                folderButton.centerYAnchor.constraint(equalTo: cellView.centerYAnchor),
                folderButton.widthAnchor.constraint(equalToConstant: 20),
                folderButton.heightAnchor.constraint(equalToConstant: 20),
                dot.widthAnchor.constraint(equalToConstant: 6),
                dot.heightAnchor.constraint(equalToConstant: 6),
                dot.centerYAnchor.constraint(equalTo: cellView.centerYAnchor),
                dot.trailingAnchor.constraint(equalTo: folderButton.leadingAnchor, constant: -4),
                label.leadingAnchor.constraint(equalTo: cellView.leadingAnchor, constant: 20),
                label.trailingAnchor.constraint(lessThanOrEqualTo: dot.leadingAnchor, constant: -6),
                label.centerYAnchor.constraint(equalTo: cellView.centerYAnchor),
            ])
        } else {
            NSLayoutConstraint.activate([
                folderButton.trailingAnchor.constraint(equalTo: cellView.trailingAnchor, constant: -8),
                folderButton.centerYAnchor.constraint(equalTo: cellView.centerYAnchor),
                folderButton.widthAnchor.constraint(equalToConstant: 20),
                folderButton.heightAnchor.constraint(equalToConstant: 20),
                label.leadingAnchor.constraint(equalTo: cellView.leadingAnchor, constant: 20),
                label.trailingAnchor.constraint(lessThanOrEqualTo: folderButton.leadingAnchor, constant: -6),
                label.centerYAnchor.constraint(equalTo: cellView.centerYAnchor),
            ])
        }

        return cellView
    }

    @objc private func browseFilesClicked(_ sender: ProjectActionButton) {
        guard let url = sender.projectURL else { return }
        NotificationCenter.default.post(
            name: .showFileBrowser,
            object: nil,
            userInfo: ["url": url]
        )
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        return 32
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        return SubtleRowView()
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let row = tableView.selectedRow
        guard row >= 0 else { return }
        let (si, ii) = sectionAndItem(for: row)
        let url = sections[si].items[ii]
        NotificationCenter.default.post(
            name: .projectSelected,
            object: nil,
            userInfo: ["url": url]
        )
    }

    // MARK: - Row mapping (flat — no section header rows)

    private func sectionAndItem(for row: Int) -> (Int, Int) {
        var remaining = row
        for (si, section) in sections.enumerated() {
            if remaining < section.items.count {
                return (si, remaining)
            }
            remaining -= section.items.count
        }
        return (0, 0)
    }
}

// MARK: - ProjectActionButton

private class ProjectActionButton: NSButton {
    var projectURL: URL?
}

// MARK: - SubtleRowView

class SubtleRowView: NSTableRowView {
    override func drawBackground(in dirtyRect: NSRect) {
        super.drawBackground(in: dirtyRect)
        guard isSelected else { return }
        let selectionRect = NSRect(x: 8, y: 1, width: bounds.width - 16, height: bounds.height - 2)
        let path = NSBezierPath(roundedRect: selectionRect, xRadius: 6, yRadius: 6)
        NSColor(calibratedWhite: 0.0, alpha: 0.15).setFill()
        path.fill()
    }

    override func drawSelection(in dirtyRect: NSRect) {
        // Handled in drawBackground
    }

    override var interiorBackgroundStyle: NSView.BackgroundStyle {
        return .normal
    }
}
