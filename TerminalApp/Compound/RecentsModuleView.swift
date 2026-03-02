import Cocoa

class RecentsModuleView: NSView {

    var onProjectSelected: ((URL) -> Void)?
    var configuredProjects: Set<String> = [] {
        didSet { if !isCollapsed { rebuildRows() } }
    }

    private let headerLabel = NSTextField(labelWithString: "RECENT")
    private let menuButton = NSButton()
    private let rowContainer = NSStackView()
    private var recentProjects: [(url: URL, modDate: Date)] = []
    private var isCollapsed: Bool {
        get { SessionStore.shared.recentsCollapsed }
        set {
            SessionStore.shared.recentsCollapsed = newValue
            updateCollapsedState()
        }
    }

    private var displayCount: Int {
        get { SessionStore.shared.recentsCount }
        set {
            SessionStore.shared.recentsCount = newValue
            refresh()
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        // Header
        headerLabel.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        headerLabel.textColor = .secondaryLabelColor
        headerLabel.translatesAutoresizingMaskIntoConstraints = false

        // Menu button (ellipsis)
        menuButton.bezelStyle = .inline
        menuButton.isBordered = false
        menuButton.image = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: "Section options")
        menuButton.imagePosition = .imageOnly
        menuButton.translatesAutoresizingMaskIntoConstraints = false
        menuButton.target = self
        menuButton.action = #selector(showMenu(_:))

        // Row container
        rowContainer.orientation = .vertical
        rowContainer.spacing = 0
        rowContainer.translatesAutoresizingMaskIntoConstraints = false

        addSubview(headerLabel)
        addSubview(menuButton)
        addSubview(rowContainer)

        NSLayoutConstraint.activate([
            headerLabel.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            headerLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),

            menuButton.centerYAnchor.constraint(equalTo: headerLabel.centerYAnchor),
            menuButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            menuButton.widthAnchor.constraint(equalToConstant: 20),
            menuButton.heightAnchor.constraint(equalToConstant: 20),

            rowContainer.topAnchor.constraint(equalTo: headerLabel.bottomAnchor, constant: 4),
            rowContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
            rowContainer.trailingAnchor.constraint(equalTo: trailingAnchor),
            rowContainer.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        updateCollapsedState()
    }

    @objc private func showMenu(_ sender: NSButton) {
        let menu = NSMenu()

        let collapseItem = NSMenuItem(
            title: isCollapsed ? "Expand" : "Collapse",
            action: #selector(toggleCollapse),
            keyEquivalent: ""
        )
        collapseItem.target = self
        menu.addItem(collapseItem)

        menu.addItem(NSMenuItem.separator())

        let currentCount = displayCount
        for count in [5, 10, 15] {
            let item = NSMenuItem(
                title: "Show \(count)",
                action: #selector(changeCount(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.tag = count
            item.state = (count == currentCount) ? .on : .off
            menu.addItem(item)
        }

        let point = NSPoint(x: sender.bounds.minX, y: sender.bounds.maxY + 4)
        menu.popUp(positioning: nil, at: point, in: sender)
    }

    @objc private func toggleCollapse() {
        isCollapsed = !isCollapsed
    }

    @objc private func changeCount(_ sender: NSMenuItem) {
        displayCount = sender.tag
    }

    private func updateCollapsedState() {
        let collapsed = SessionStore.shared.recentsCollapsed
        rowContainer.isHidden = collapsed
        if !collapsed {
            rebuildRows()
        }
    }

    // MARK: - Data

    func refresh() {
        let fm = FileManager.default
        let projectsDir = fm.homeDirectoryForCurrentUser.appendingPathComponent("Projects")

        guard let contents = try? fm.contentsOfDirectory(
            at: projectsDir,
            includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            recentProjects = []
            rebuildRows()
            return
        }

        var projects: [(url: URL, modDate: Date)] = []
        for url in contents {
            guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey]),
                  values.isDirectory == true,
                  let modDate = values.contentModificationDate else { continue }
            projects.append((url: url, modDate: modDate))
        }

        projects.sort { $0.modDate > $1.modDate }
        recentProjects = Array(projects.prefix(displayCount))
        if !SessionStore.shared.recentsCollapsed {
            rebuildRows()
        }
    }

    // MARK: - Row views

    private func rebuildRows() {
        rowContainer.arrangedSubviews.forEach { $0.removeFromSuperview() }

        for project in recentProjects {
            let row = makeRowView(url: project.url)
            rowContainer.addArrangedSubview(row)
            row.leadingAnchor.constraint(equalTo: rowContainer.leadingAnchor).isActive = true
            row.trailingAnchor.constraint(equalTo: rowContainer.trailingAnchor).isActive = true
        }
    }

    private func makeRowView(url: URL) -> NSView {
        let row = RecentsRowView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.heightAnchor.constraint(equalToConstant: 28).isActive = true

        let name = NSTextField(labelWithString: url.lastPathComponent)
        name.font = NSFont.systemFont(ofSize: 13, weight: .regular)
        name.textColor = .labelColor
        name.lineBreakMode = .byTruncatingTail
        name.translatesAutoresizingMaskIntoConstraints = false

        row.addSubview(name)

        let isConfigured = configuredProjects.contains(url.path)
        if isConfigured {
            let dot = NSView()
            dot.wantsLayer = true
            dot.layer?.backgroundColor = NSColor(calibratedWhite: 0.6, alpha: 1.0).cgColor
            dot.layer?.cornerRadius = 3
            dot.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(dot)
            NSLayoutConstraint.activate([
                dot.widthAnchor.constraint(equalToConstant: 6),
                dot.heightAnchor.constraint(equalToConstant: 6),
                dot.centerYAnchor.constraint(equalTo: row.centerYAnchor),
                dot.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -14),
                name.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 20),
                name.trailingAnchor.constraint(lessThanOrEqualTo: dot.leadingAnchor, constant: -6),
                name.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            ])
        } else {
            NSLayoutConstraint.activate([
                name.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 20),
                name.trailingAnchor.constraint(lessThanOrEqualTo: row.trailingAnchor, constant: -12),
                name.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            ])
        }

        // Click handler
        let click = NSClickGestureRecognizer(target: self, action: #selector(rowClicked(_:)))
        row.addGestureRecognizer(click)
        row.projectURL = url

        return row
    }

    @objc private func rowClicked(_ gesture: NSClickGestureRecognizer) {
        guard let row = gesture.view as? RecentsRowView, let url = row.projectURL else { return }
        onProjectSelected?(url)
    }
}

// MARK: - RecentsRowView

private class RecentsRowView: NSView {
    var projectURL: URL?
    private var isHovered = false
    private var trackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        trackingArea = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(trackingArea!)
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard isHovered else { return }
        let hoverRect = NSRect(x: 8, y: 1, width: bounds.width - 16, height: bounds.height - 2)
        let path = NSBezierPath(roundedRect: hoverRect, xRadius: 6, yRadius: 6)
        NSColor(calibratedWhite: 0.0, alpha: 0.08).setFill()
        path.fill()
    }
}
