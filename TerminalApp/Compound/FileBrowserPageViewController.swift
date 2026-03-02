import Cocoa

extension Notification.Name {
    static let openFileInWebPane = Notification.Name("openFileInWebPane")
}

class FileBrowserPageViewController: NSViewController, SidebarPage,
    NSOutlineViewDataSource, NSOutlineViewDelegate {

    // MARK: - SidebarPage

    var pageTitle: String { "Files" }

    func pageDidBecomeActive() {
        if let url = currentProjectURL {
            reloadRoot(for: url)
        }
    }

    func receiveContext(_ context: Any) {
        guard let url = context as? URL else { return }
        setProject(url)
    }

    // MARK: - Properties

    private var outlineView: NSOutlineView!
    private var scrollView: NSScrollView!
    private var headerLabel: NSTextField!
    private var menuButton: NSButton!
    private var placeholderLabel: NSTextField!
    private var rootItem: FileItem?
    private var currentProjectURL: URL?

    // MARK: - Lifecycle

    override func loadView() {
        view = NSView()
        view.wantsLayer = true

        setupHeader()
        setupOutlineView()
        setupPlaceholder()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(projectDidChange(_:)),
            name: .projectSelected,
            object: nil
        )

        updateVisibility()
    }

    // MARK: - Setup

    private func setupHeader() {
        headerLabel = NSTextField(labelWithString: "FILES")
        headerLabel.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        headerLabel.textColor = .secondaryLabelColor
        headerLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(headerLabel)

        menuButton = NSButton()
        menuButton.bezelStyle = .inline
        menuButton.isBordered = false
        menuButton.image = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: "Section options")
        menuButton.imagePosition = .imageOnly
        menuButton.translatesAutoresizingMaskIntoConstraints = false
        menuButton.target = self
        menuButton.action = #selector(showMenu(_:))
        view.addSubview(menuButton)

        NSLayoutConstraint.activate([
            headerLabel.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            headerLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),

            menuButton.centerYAnchor.constraint(equalTo: headerLabel.centerYAnchor),
            menuButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            menuButton.widthAnchor.constraint(equalToConstant: 20),
            menuButton.heightAnchor.constraint(equalToConstant: 20),
        ])
    }

    private func setupOutlineView() {
        scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false

        outlineView = NSOutlineView()
        outlineView.headerView = nil
        outlineView.rowSizeStyle = .custom
        outlineView.backgroundColor = .clear
        outlineView.dataSource = self
        outlineView.delegate = self
        outlineView.selectionHighlightStyle = .regular
        outlineView.style = .plain
        outlineView.intercellSpacing = NSSize(width: 0, height: 0)
        outlineView.indentationPerLevel = 16

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("FileColumn"))
        column.title = ""
        outlineView.addTableColumn(column)
        outlineView.outlineTableColumn = column

        scrollView.documentView = outlineView
        view.addSubview(scrollView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: headerLabel.bottomAnchor, constant: 4),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func setupPlaceholder() {
        placeholderLabel = NSTextField(labelWithString: "Select a project to browse files")
        placeholderLabel.font = NSFont.systemFont(ofSize: 12)
        placeholderLabel.textColor = .tertiaryLabelColor
        placeholderLabel.alignment = .center
        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(placeholderLabel)

        NSLayoutConstraint.activate([
            placeholderLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            placeholderLabel.topAnchor.constraint(equalTo: headerLabel.bottomAnchor, constant: 40),
            placeholderLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 16),
            placeholderLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -16),
        ])
    }

    // MARK: - Project management

    private func setProject(_ url: URL) {
        currentProjectURL = url
        headerLabel.stringValue = "FILES — \(url.lastPathComponent)"
        reloadRoot(for: url)
    }

    private func reloadRoot(for url: URL) {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            rootItem = nil
            outlineView.reloadData()
            placeholderLabel.stringValue = "Directory not found"
            updateVisibility()
            return
        }

        let item = FileItem(url: url)
        item.loadChildren()
        rootItem = item
        outlineView.reloadData()
        updateVisibility()
    }

    private func updateVisibility() {
        let hasRoot = rootItem != nil && rootItem!.children != nil
        scrollView.isHidden = !hasRoot || SessionStore.shared.filesCollapsed
        placeholderLabel.isHidden = hasRoot
    }

    @objc private func projectDidChange(_ notification: Notification) {
        guard let url = notification.userInfo?["url"] as? URL else { return }
        setProject(url)
    }

    // MARK: - Menu

    @objc private func showMenu(_ sender: NSButton) {
        let menu = NSMenu()
        let collapsed = SessionStore.shared.filesCollapsed

        let collapseItem = NSMenuItem(
            title: collapsed ? "Expand" : "Collapse",
            action: #selector(toggleCollapse),
            keyEquivalent: ""
        )
        collapseItem.target = self
        menu.addItem(collapseItem)

        let point = NSPoint(x: sender.bounds.minX, y: sender.bounds.maxY + 4)
        menu.popUp(positioning: nil, at: point, in: sender)
    }

    @objc private func toggleCollapse() {
        let newValue = !SessionStore.shared.filesCollapsed
        SessionStore.shared.filesCollapsed = newValue
        updateVisibility()
    }

    // MARK: - NSOutlineViewDataSource

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        if item == nil {
            return rootItem?.children?.count ?? 0
        }
        guard let fileItem = item as? FileItem else { return 0 }
        fileItem.loadChildren()
        return fileItem.children?.count ?? 0
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        if item == nil {
            return rootItem!.children![index]
        }
        return (item as! FileItem).children![index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        return (item as? FileItem)?.isDirectory ?? false
    }

    // MARK: - NSOutlineViewDelegate

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let fileItem = item as? FileItem else { return nil }

        let cell = NSTableCellView()

        let imageView = NSImageView()
        imageView.image = fileItem.icon
        imageView.imageScaling = .scaleProportionallyDown
        imageView.translatesAutoresizingMaskIntoConstraints = false

        let textField = NSTextField(labelWithString: fileItem.name)
        textField.font = NSFont.systemFont(ofSize: 13)
        textField.textColor = .labelColor
        textField.lineBreakMode = .byTruncatingTail
        textField.translatesAutoresizingMaskIntoConstraints = false

        cell.addSubview(imageView)
        cell.addSubview(textField)
        cell.imageView = imageView
        cell.textField = textField

        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
            imageView.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 16),
            imageView.heightAnchor.constraint(equalToConstant: 16),
            textField.leadingAnchor.constraint(equalTo: imageView.trailingAnchor, constant: 6),
            textField.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor, constant: -8),
            textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])

        return cell
    }

    func outlineView(_ outlineView: NSOutlineView, heightOfRowByItem item: Any) -> CGFloat {
        return 24
    }

    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? {
        return SubtleRowView()
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        let row = outlineView.selectedRow
        guard row >= 0, let item = outlineView.item(atRow: row) as? FileItem else { return }

        if !item.isDirectory {
            let ext = item.url.pathExtension.lowercased()
            if ext == "html" || ext == "htm" {
                NotificationCenter.default.post(
                    name: .openFileInWebPane,
                    object: nil,
                    userInfo: ["url": item.url]
                )
            } else {
                NSWorkspace.shared.open(item.url)
            }
            outlineView.deselectRow(row)
        }
    }
}
