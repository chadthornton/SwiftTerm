import Cocoa

extension NSPasteboard.PasteboardType {
    static let macTerminalTabID = NSPasteboard.PasteboardType("com.macterminal.tab-id")
}

protocol TabBarViewDelegate: AnyObject {
    func tabBarDidSelectTab(at index: Int)
    func tabBarDidRequestClose(at index: Int)
    func tabBarDidRequestNewTab()
    func tabBarDidRequestSplitVertical()
    func tabBarDidRequestSplitHorizontal()
    func tabBarDidReorderTab(from sourceIndex: Int, to destinationIndex: Int)
    func tabBarDidReceiveCrossGroupDrop(sourceTabId: UUID, sourceGroupId: UUID, insertionIndex: Int)
}

struct TabBarItem {
    let id: UUID
    var title: String
}

class TabBarView: NSView, NSDraggingSource {

    weak var delegate: TabBarViewDelegate?
    var groupId: UUID?
    private var items: [TabBarItem] = []
    private var selectedIndex: Int = 0
    private var hoverTrackingArea: NSTrackingArea?
    private var hoveredIndex: Int? = nil

    private var dragStartPoint: NSPoint?
    private var dragTabIndex: Int?
    private let dragThreshold: CGFloat = 4

    // Drop state: insertion indicator for cross-group drops
    private var dropInsertionIndex: Int?
    // Track the source group to distinguish reorder vs cross-group
    private var dropSourceGroupId: UUID?

    private let tabHeight: CGFloat = 28
    private let newTabButtonWidth: CGFloat = 32

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.macTerminalTabID])
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        registerForDraggedTypes([.macTerminalTabID])
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: tabHeight)
    }

    func update(items: [TabBarItem], selectedIndex: Int) {
        self.items = items
        self.selectedIndex = selectedIndex
        needsDisplay = true
        invalidateIntrinsicContentSize()
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        let bg = NSColor(calibratedWhite: 0.92, alpha: 1.0)
        bg.setFill()
        dirtyRect.fill()

        guard !items.isEmpty else { return }

        let availableWidth = bounds.width - newTabButtonWidth
        let tabWidth = min(180, max(80, availableWidth / CGFloat(items.count)))

        for (i, item) in items.enumerated() {
            let tabRect = NSRect(x: CGFloat(i) * tabWidth, y: 0, width: tabWidth, height: tabHeight)

            // Tab background
            if i == selectedIndex {
                NSColor.white.setFill()
            } else if hoveredIndex == i {
                NSColor(calibratedWhite: 0.96, alpha: 1.0).setFill()
            } else {
                NSColor(calibratedWhite: 0.92, alpha: 1.0).setFill()
            }
            tabRect.fill()

            // Separator line between tabs
            if i > 0 && i != selectedIndex && i - 1 != selectedIndex {
                NSColor(calibratedWhite: 0.82, alpha: 1.0).setStroke()
                let sep = NSBezierPath()
                sep.move(to: NSPoint(x: tabRect.minX, y: 4))
                sep.line(to: NSPoint(x: tabRect.minX, y: tabHeight - 4))
                sep.stroke()
            }

            // Title
            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 11),
                .foregroundColor: i == selectedIndex ? NSColor.labelColor : NSColor.secondaryLabelColor,
            ]
            let titleStr = NSAttributedString(string: item.title, attributes: titleAttrs)
            let titleSize = titleStr.size()

            // Leave room for close button on hover
            let closeSize: CGFloat = 16
            let textMaxWidth = tabWidth - 24 - (hoveredIndex == i ? closeSize + 4 : 0)
            let titleRect = NSRect(
                x: tabRect.minX + 12,
                y: (tabHeight - titleSize.height) / 2,
                width: min(titleSize.width, textMaxWidth),
                height: titleSize.height
            )
            titleStr.draw(with: titleRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])

            // Close button on hover
            if hoveredIndex == i {
                let closeRect = NSRect(
                    x: tabRect.maxX - closeSize - 6,
                    y: (tabHeight - closeSize) / 2,
                    width: closeSize,
                    height: closeSize
                )
                let closeAttrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 12),
                    .foregroundColor: NSColor.secondaryLabelColor,
                ]
                let closeStr = NSAttributedString(string: "\u{2715}", attributes: closeAttrs)
                let closeStrSize = closeStr.size()
                closeStr.draw(at: NSPoint(
                    x: closeRect.midX - closeStrSize.width / 2,
                    y: closeRect.midY - closeStrSize.height / 2
                ))
            }
        }

        // Bottom border on the tab bar (except under selected tab)
        NSColor(calibratedWhite: 0.82, alpha: 1.0).setStroke()
        let border = NSBezierPath()
        border.move(to: NSPoint(x: 0, y: 0))
        let selectedStart = CGFloat(selectedIndex) * tabWidth
        let selectedEnd = selectedStart + tabWidth
        if selectedStart > 0 {
            border.line(to: NSPoint(x: selectedStart, y: 0))
        }
        border.move(to: NSPoint(x: selectedEnd, y: 0))
        border.line(to: NSPoint(x: bounds.width, y: 0))
        border.stroke()

        // "+" button
        let plusRect = NSRect(x: CGFloat(items.count) * tabWidth, y: 0, width: newTabButtonWidth, height: tabHeight)
        let plusAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 16, weight: .light),
            .foregroundColor: NSColor.secondaryLabelColor,
        ]
        let plusStr = NSAttributedString(string: "+", attributes: plusAttrs)
        let plusSize = plusStr.size()
        plusStr.draw(at: NSPoint(
            x: plusRect.midX - plusSize.width / 2,
            y: plusRect.midY - plusSize.height / 2
        ))

        // Draw drop insertion indicator
        if let insertIdx = dropInsertionIndex {
            let x = CGFloat(insertIdx) * tabWidth
            NSColor.systemBlue.setFill()
            NSRect(x: x - 1, y: 2, width: 2, height: tabHeight - 4).fill()
        }
    }

    // MARK: - Mouse handling

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = hoverTrackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        let newHovered = tabIndex(at: pt)
        if newHovered != hoveredIndex {
            hoveredIndex = newHovered
            needsDisplay = true
        }
    }

    override func mouseExited(with event: NSEvent) {
        hoveredIndex = nil
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)

        // Check "+" button
        let availableWidth = bounds.width - newTabButtonWidth
        let tabWidth = items.isEmpty ? 0 : min(180, max(80, availableWidth / CGFloat(items.count)))
        let plusStart = CGFloat(items.count) * tabWidth
        if pt.x >= plusStart && pt.x < plusStart + newTabButtonWidth {
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if flags.contains(.option) {
                delegate?.tabBarDidRequestSplitVertical()
            } else {
                delegate?.tabBarDidRequestNewTab()
            }
            return
        }

        guard let index = tabIndex(at: pt) else { return }

        // Check close button hit
        let closeSize: CGFloat = 16
        let tabStart = CGFloat(index) * tabWidth
        let closeRect = NSRect(
            x: tabStart + tabWidth - closeSize - 6,
            y: (tabHeight - closeSize) / 2,
            width: closeSize,
            height: closeSize
        )
        if closeRect.contains(pt) {
            delegate?.tabBarDidRequestClose(at: index)
            return
        }

        // Record for potential drag
        dragStartPoint = pt
        dragTabIndex = index

        delegate?.tabBarDidSelectTab(at: index)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let startPt = dragStartPoint, let index = dragTabIndex else { return }
        let pt = convert(event.locationInWindow, from: nil)
        let distance = hypot(pt.x - startPt.x, pt.y - startPt.y)
        guard distance >= dragThreshold else { return }

        // Clear drag tracking so we don't re-trigger
        dragStartPoint = nil
        dragTabIndex = nil

        let item = items[index]
        let pasteboardItem = NSPasteboardItem()
        let groupIdStr = groupId?.uuidString ?? ""
        pasteboardItem.setString("\(item.id.uuidString)|\(groupIdStr)", forType: .macTerminalTabID)

        let draggingItem = NSDraggingItem(pasteboardWriter: pasteboardItem)

        // Create snapshot image of the tab
        let availableWidth = bounds.width - newTabButtonWidth
        let tabWidth = min(180, max(80, availableWidth / CGFloat(items.count)))
        let tabRect = NSRect(x: CGFloat(index) * tabWidth, y: 0, width: tabWidth, height: tabHeight)
        draggingItem.setDraggingFrame(tabRect, contents: snapshotImage(of: tabRect, title: item.title))

        beginDraggingSession(with: [draggingItem], event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        dragStartPoint = nil
        dragTabIndex = nil
    }

    // MARK: - NSDraggingSource

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        return .move
    }

    // MARK: - NSDraggingDestination (tab bar receives drops for insertion)

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let payload = sender.draggingPasteboard.string(forType: .macTerminalTabID) else { return [] }
        parseSourceGroup(from: payload)
        // Reject drag if it's from this group and there's only one tab (nothing to reorder)
        if dropSourceGroupId == groupId && items.count <= 1 { return [] }
        updateInsertionIndex(for: sender)
        return .move
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard sender.draggingPasteboard.string(forType: .macTerminalTabID) != nil else { return [] }
        if dropSourceGroupId == groupId && items.count <= 1 {
            clearDropState()
            return []
        }
        updateInsertionIndex(for: sender)
        return .move
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        clearDropState()
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        clearDropState()
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let payload = sender.draggingPasteboard.string(forType: .macTerminalTabID),
              let insertIdx = dropInsertionIndex else {
            clearDropState()
            return false
        }

        let parts = payload.split(separator: "|")
        guard parts.count == 2,
              let sourceTabId = UUID(uuidString: String(parts[0])),
              let sourceGroupId = UUID(uuidString: String(parts[1])) else {
            clearDropState()
            return false
        }

        let isSameGroup = sourceGroupId == groupId

        clearDropState()

        if isSameGroup {
            // Reorder within this tab bar
            guard let sourceIndex = items.firstIndex(where: { $0.id == sourceTabId }) else { return false }
            var destIndex = insertIdx
            if sourceIndex < destIndex { destIndex -= 1 }
            if sourceIndex != destIndex {
                delegate?.tabBarDidReorderTab(from: sourceIndex, to: destIndex)
            }
        } else {
            // Cross-group drop — forward to delegate
            delegate?.tabBarDidReceiveCrossGroupDrop(sourceTabId: sourceTabId, sourceGroupId: sourceGroupId, insertionIndex: insertIdx)
        }
        return true
    }

    private func parseSourceGroup(from payload: String) {
        let parts = payload.split(separator: "|")
        if parts.count == 2, let gId = UUID(uuidString: String(parts[1])) {
            dropSourceGroupId = gId
        }
    }

    private func updateInsertionIndex(for sender: NSDraggingInfo) {
        let pt = convert(sender.draggingLocation, from: nil)
        let tw = currentTabWidth()
        guard tw > 0 else { return }

        // Insertion index: which gap between tabs is closest
        let rawIndex = Int(round(pt.x / tw))
        let insertIdx = max(0, min(rawIndex, items.count))

        if insertIdx != dropInsertionIndex {
            dropInsertionIndex = insertIdx
            needsDisplay = true
        }
    }

    private func clearDropState() {
        dropInsertionIndex = nil
        dropSourceGroupId = nil
        needsDisplay = true
    }

    // MARK: - Helpers

    private func snapshotImage(of rect: NSRect, title: String) -> NSImage {
        let image = NSImage(size: rect.size)
        image.lockFocus()

        // Background
        NSColor(calibratedWhite: 0.96, alpha: 0.9).setFill()
        let path = NSBezierPath(roundedRect: NSRect(origin: .zero, size: rect.size), xRadius: 4, yRadius: 4)
        path.fill()

        // Border
        NSColor(calibratedWhite: 0.8, alpha: 1.0).setStroke()
        path.stroke()

        // Title
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: NSColor.labelColor,
        ]
        let str = NSAttributedString(string: title, attributes: attrs)
        let strSize = str.size()
        str.draw(at: NSPoint(x: 8, y: (rect.height - strSize.height) / 2))

        image.unlockFocus()
        return image
    }

    private func tabIndex(at point: NSPoint) -> Int? {
        guard !items.isEmpty else { return nil }
        let tw = currentTabWidth()
        let index = Int(point.x / tw)
        guard index >= 0 && index < items.count else { return nil }
        return index
    }

    private func currentTabWidth() -> CGFloat {
        guard !items.isEmpty else { return 0 }
        let availableWidth = bounds.width - newTabButtonWidth
        return min(180, max(80, availableWidth / CGFloat(items.count)))
    }

    func tabWidth() -> CGFloat {
        return currentTabWidth()
    }
}
