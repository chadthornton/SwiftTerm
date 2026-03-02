import Cocoa

// MARK: - DropZone (canvas only — always a split, no center)

enum DropZone: Equatable {
    case left, right, top, bottom

    var isVerticalSplit: Bool {
        return self == .left || self == .right
    }

    var insertsAfter: Bool {
        return self == .right || self == .bottom
    }

    static func from(point: NSPoint, in bounds: NSRect) -> DropZone {
        let relX = (point.x - bounds.minX) / bounds.width
        let relY = (point.y - bounds.minY) / bounds.height

        // Determine which edge is closest
        let distLeft = relX
        let distRight = 1 - relX
        let distBottom = relY       // AppKit: 0 is bottom
        let distTop = 1 - relY

        let minDist = min(distLeft, distRight, distBottom, distTop)
        if minDist == distLeft { return .left }
        if minDist == distRight { return .right }
        if minDist == distBottom { return .bottom }
        return .top
    }

    func highlightRect(in bounds: NSRect) -> NSRect {
        switch self {
        case .left:
            return NSRect(x: bounds.minX, y: bounds.minY, width: bounds.width * 0.5, height: bounds.height)
        case .right:
            return NSRect(x: bounds.midX, y: bounds.minY, width: bounds.width * 0.5, height: bounds.height)
        case .top:
            return NSRect(x: bounds.minX, y: bounds.midY, width: bounds.width, height: bounds.height * 0.5)
        case .bottom:
            return NSRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: bounds.height * 0.5)
        }
    }
}

// MARK: - TabGroupViewDelegate

protocol TabGroupViewDelegate: AnyObject {
    func tabGroupDidRequestNewTab(_ groupView: TabGroupView)
    func tabGroupDidRequestClose(_ groupView: TabGroupView, tabIndex: Int)
    func tabGroupDidRequestSplit(_ groupView: TabGroupView, vertical: Bool)
    /// Ask whether a canvas drop should be accepted (controls highlight visibility)
    func tabGroupShouldAcceptCanvasDrop(sourceGroupId: UUID, targetGroupView: TabGroupView) -> Bool
    /// Ask whether horizontal (row) splits are allowed for drag on this target
    func tabGroupAllowsHorizontalDrop(targetGroupView: TabGroupView) -> Bool
    /// Tab dropped on the canvas — creates a new split pane
    func tabGroupDidReceiveCanvasDrop(sourceTabId: UUID, sourceGroupId: UUID, targetGroupView: TabGroupView, dropZone: DropZone)
    /// Tab dropped on the tab bar — insert into this group
    func tabGroupDidReceiveTabBarDrop(sourceTabId: UUID, sourceGroupId: UUID, targetGroupView: TabGroupView, insertionIndex: Int)
}

// MARK: - CanvasDropView (terminal area, handles split drops)

private class CanvasDropView: NSView {
    weak var groupView: TabGroupView?
    private let dropZoneOverlay = NSView()
    private var currentDropZone: DropZone?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true

        dropZoneOverlay.wantsLayer = true
        dropZoneOverlay.layer?.backgroundColor = NSColor.systemBlue.withAlphaComponent(0.15).cgColor
        dropZoneOverlay.layer?.borderColor = NSColor.systemBlue.withAlphaComponent(0.4).cgColor
        dropZoneOverlay.layer?.borderWidth = 2
        dropZoneOverlay.layer?.cornerRadius = 4
        dropZoneOverlay.isHidden = true
        addSubview(dropZoneOverlay)

        registerForDraggedTypes([.macTerminalTabID])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        // Let clicks pass through to the terminal underneath
        let hit = super.hitTest(point)
        if hit === self || hit === dropZoneOverlay {
            return nil
        }
        return hit
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let payload = sender.draggingPasteboard.string(forType: .macTerminalTabID) else { return [] }
        guard shouldAcceptDrop(payload: payload) else { return [] }
        updateHighlight(for: sender)
        return .move
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let payload = sender.draggingPasteboard.string(forType: .macTerminalTabID) else { return [] }
        guard shouldAcceptDrop(payload: payload) else {
            hideHighlight()
            return []
        }
        updateHighlight(for: sender)
        return .move
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        hideHighlight()
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        hideHighlight()
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let payload = sender.draggingPasteboard.string(forType: .macTerminalTabID),
              let zone = currentDropZone else { return false }
        hideHighlight()

        let parts = payload.split(separator: "|")
        guard parts.count == 2,
              let sourceTabId = UUID(uuidString: String(parts[0])),
              let sourceGroupId = UUID(uuidString: String(parts[1])) else { return false }

        groupView?.delegate?.tabGroupDidReceiveCanvasDrop(
            sourceTabId: sourceTabId,
            sourceGroupId: sourceGroupId,
            targetGroupView: groupView!,
            dropZone: zone
        )
        return true
    }

    private func shouldAcceptDrop(payload: String) -> Bool {
        let parts = payload.split(separator: "|")
        guard parts.count == 2,
              let sourceGroupId = UUID(uuidString: String(parts[1])),
              let gv = groupView else { return false }
        return gv.delegate?.tabGroupShouldAcceptCanvasDrop(sourceGroupId: sourceGroupId, targetGroupView: gv) ?? true
    }

    private func updateHighlight(for sender: NSDraggingInfo) {
        let pt = convert(sender.draggingLocation, from: nil)
        let allowHorizontal = groupView?.delegate?.tabGroupAllowsHorizontalDrop(targetGroupView: groupView!) ?? false
        let zone = canvasDropZone(point: pt, in: bounds, allowHorizontal: allowHorizontal)

        if zone != currentDropZone || dropZoneOverlay.isHidden {
            currentDropZone = zone
            dropZoneOverlay.frame = zone.highlightRect(in: bounds)
            dropZoneOverlay.isHidden = false
            dropZoneOverlay.layer?.backgroundColor = NSColor.systemBlue.withAlphaComponent(0.15).cgColor
        }
    }

    private func canvasDropZone(point: NSPoint, in bounds: NSRect, allowHorizontal: Bool) -> DropZone {
        if allowHorizontal {
            // Full 4-direction: pick closest edge
            let relX = (point.x - bounds.minX) / bounds.width
            let relY = (point.y - bounds.minY) / bounds.height
            let distLeft = relX
            let distRight = 1 - relX
            let distBottom = relY
            let distTop = 1 - relY
            let minDist = min(distLeft, distRight, distBottom, distTop)
            if minDist == distLeft { return .left }
            if minDist == distRight { return .right }
            if minDist == distBottom { return .bottom }
            return .top
        } else {
            // Columns only
            let relX = (point.x - bounds.minX) / bounds.width
            return relX > 0.5 ? .right : .left
        }
    }

    private func hideHighlight() {
        currentDropZone = nil
        dropZoneOverlay.isHidden = true
    }
}

// MARK: - TabGroupView

class TabGroupView: NSView, TabBarViewDelegate {

    let group: TabGroup
    weak var delegate: TabGroupViewDelegate?

    private let tabBar = TabBarView()
    private let contentContainer = NSView()
    private let canvasDropTarget = CanvasDropView()
    private let dimOverlay = NSView()
    private var focusObserver: Any?

    init(group: TabGroup, delegate: TabGroupViewDelegate?) {
        self.group = group
        self.delegate = delegate
        super.init(frame: .zero)
        wantsLayer = true

        tabBar.delegate = self
        tabBar.groupId = group.id
        tabBar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(tabBar)

        contentContainer.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.wantsLayer = true
        contentContainer.layer?.backgroundColor = NSColor.white.cgColor
        addSubview(contentContainer)

        NSLayoutConstraint.activate([
            tabBar.topAnchor.constraint(equalTo: topAnchor),
            tabBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            tabBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            tabBar.heightAnchor.constraint(equalToConstant: 28),

            contentContainer.topAnchor.constraint(equalTo: tabBar.bottomAnchor),
            contentContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
            contentContainer.trailingAnchor.constraint(equalTo: trailingAnchor),
            contentContainer.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        // Dim overlay for unfocused groups
        dimOverlay.wantsLayer = true
        dimOverlay.layer?.backgroundColor = NSColor(calibratedWhite: 1.0, alpha: 0.55).cgColor
        dimOverlay.translatesAutoresizingMaskIntoConstraints = false
        dimOverlay.isHidden = true
        contentContainer.addSubview(dimOverlay)
        NSLayoutConstraint.activate([
            dimOverlay.topAnchor.constraint(equalTo: contentContainer.topAnchor),
            dimOverlay.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            dimOverlay.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            dimOverlay.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),
        ])

        // Canvas drop target sits on top of the content container (above dim overlay)
        // but passes through all clicks via hitTest
        canvasDropTarget.groupView = self
        canvasDropTarget.translatesAutoresizingMaskIntoConstraints = false
        addSubview(canvasDropTarget)
        NSLayoutConstraint.activate([
            canvasDropTarget.topAnchor.constraint(equalTo: contentContainer.topAnchor),
            canvasDropTarget.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            canvasDropTarget.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            canvasDropTarget.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),
        ])

        focusObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didUpdateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.updateFocusState()
        }

        showSelectedTab()
        refreshTabBar()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let obs = focusObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    // MARK: - Tab display

    func showSelectedTab() {
        contentContainer.subviews.forEach { subview in
            if subview !== dimOverlay { subview.removeFromSuperview() }
        }
        if dimOverlay.superview == nil {
            contentContainer.addSubview(dimOverlay)
            NSLayoutConstraint.activate([
                dimOverlay.topAnchor.constraint(equalTo: contentContainer.topAnchor),
                dimOverlay.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
                dimOverlay.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
                dimOverlay.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),
            ])
        }

        guard let tab = group.selectedTab else { return }
        let surfaceView = tab.pane.handler.view
        surfaceView.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(surfaceView, positioned: .below, relativeTo: dimOverlay)
        NSLayoutConstraint.activate([
            surfaceView.topAnchor.constraint(equalTo: contentContainer.topAnchor),
            surfaceView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            surfaceView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            surfaceView.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),
        ])

        // Make sure canvas drop target stays on top
        if canvasDropTarget.superview != nil {
            canvasDropTarget.removeFromSuperview()
        }
        addSubview(canvasDropTarget)
        NSLayoutConstraint.activate([
            canvasDropTarget.topAnchor.constraint(equalTo: contentContainer.topAnchor),
            canvasDropTarget.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            canvasDropTarget.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            canvasDropTarget.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),
        ])
    }

    func refreshTabBar() {
        let items = group.tabs.map { TabBarItem(id: $0.id, title: $0.title) }
        tabBar.update(items: items, selectedIndex: group.selectedTabIndex)
    }

    // MARK: - Focus

    private func updateFocusState() {
        guard let selectedTab = group.selectedTab else {
            dimOverlay.isHidden = false
            return
        }
        let surfaceView = selectedTab.pane.handler.view
        let isFocused = window?.firstResponder === surfaceView ||
                        (window?.firstResponder as? NSView)?.isDescendant(of: surfaceView) == true
        dimOverlay.isHidden = isFocused
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        if hit === dimOverlay {
            return group.selectedTab?.pane.handler.view
        }
        return hit
    }

    // MARK: - TabBarViewDelegate

    func tabBarDidSelectTab(at index: Int) {
        guard index >= 0 && index < group.tabs.count else { return }
        group.selectedTabIndex = index
        showSelectedTab()
        if let window = window {
            group.selectedTab?.pane.handler.becomeFirstResponder(in: window)
        }
    }

    func tabBarDidRequestClose(at index: Int) {
        delegate?.tabGroupDidRequestClose(self, tabIndex: index)
    }

    func tabBarDidRequestNewTab() {
        delegate?.tabGroupDidRequestNewTab(self)
    }

    func tabBarDidRequestSplitVertical() {
        delegate?.tabGroupDidRequestSplit(self, vertical: true)
    }

    func tabBarDidRequestSplitHorizontal() {
        delegate?.tabGroupDidRequestSplit(self, vertical: false)
    }

    func tabBarDidReorderTab(from sourceIndex: Int, to destinationIndex: Int) {
        guard sourceIndex >= 0, sourceIndex < group.tabs.count,
              destinationIndex >= 0, destinationIndex < group.tabs.count,
              sourceIndex != destinationIndex else { return }

        let tab = group.tabs.remove(at: sourceIndex)
        group.tabs.insert(tab, at: destinationIndex)

        if group.selectedTabIndex == sourceIndex {
            group.selectedTabIndex = destinationIndex
        } else if sourceIndex < group.selectedTabIndex && destinationIndex >= group.selectedTabIndex {
            group.selectedTabIndex -= 1
        } else if sourceIndex > group.selectedTabIndex && destinationIndex <= group.selectedTabIndex {
            group.selectedTabIndex += 1
        }

        refreshTabBar()
    }

    func tabBarDidReceiveCrossGroupDrop(sourceTabId: UUID, sourceGroupId: UUID, insertionIndex: Int) {
        delegate?.tabGroupDidReceiveTabBarDrop(
            sourceTabId: sourceTabId,
            sourceGroupId: sourceGroupId,
            targetGroupView: self,
            insertionIndex: insertionIndex
        )
    }
}
