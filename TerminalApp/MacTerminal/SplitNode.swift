import Cocoa
import SwiftTerm

class TerminalPane {
    let id: UUID
    let terminalView: LocalProcessTerminalView
    let projectPath: String
    var currentDirectory: String

    init(id: UUID = UUID(), terminalView: LocalProcessTerminalView, projectPath: String, currentDirectory: String? = nil) {
        self.id = id
        self.terminalView = terminalView
        self.projectPath = projectPath
        self.currentDirectory = currentDirectory ?? projectPath
    }
}

class TabGroup {
    let id: UUID
    var tabs: [TerminalTab]
    var selectedTabIndex: Int

    init(id: UUID = UUID(), tabs: [TerminalTab], selectedTabIndex: Int = 0) {
        self.id = id
        self.tabs = tabs
        self.selectedTabIndex = selectedTabIndex
    }

    var selectedTab: TerminalTab? {
        guard selectedTabIndex >= 0 && selectedTabIndex < tabs.count else { return nil }
        return tabs[selectedTabIndex]
    }

    var allPanes: [TerminalPane] {
        tabs.map(\.pane)
    }
}

struct TerminalTab {
    let id: UUID
    var title: String
    let pane: TerminalPane

    init(id: UUID = UUID(), title: String, pane: TerminalPane) {
        self.id = id
        self.title = title
        self.pane = pane
    }
}

enum SplitNode {
    case leaf(TabGroup)
    indirect case split(left: SplitNode, right: SplitNode, dividerPosition: CGFloat, isVertical: Bool)

    // MARK: - Group helpers

    func findGroup(id: UUID) -> TabGroup? {
        switch self {
        case .leaf(let group):
            return group.id == id ? group : nil
        case .split(let left, let right, _, _):
            return left.findGroup(id: id) ?? right.findGroup(id: id)
        }
    }

    func findGroup(by terminalView: LocalProcessTerminalView) -> TabGroup? {
        switch self {
        case .leaf(let group):
            return group.tabs.contains(where: { $0.pane.terminalView === terminalView }) ? group : nil
        case .split(let left, let right, _, _):
            return left.findGroup(by: terminalView) ?? right.findGroup(by: terminalView)
        }
    }

    func findGroup(containingTabId tabId: UUID) -> TabGroup? {
        switch self {
        case .leaf(let group):
            return group.tabs.contains(where: { $0.id == tabId }) ? group : nil
        case .split(let left, let right, _, _):
            return left.findGroup(containingTabId: tabId) ?? right.findGroup(containingTabId: tabId)
        }
    }

    var allGroups: [TabGroup] {
        switch self {
        case .leaf(let group):
            return [group]
        case .split(let left, let right, _, _):
            return left.allGroups + right.allGroups
        }
    }

    var firstGroup: TabGroup? {
        switch self {
        case .leaf(let group):
            return group
        case .split(let left, _, _, _):
            return left.firstGroup
        }
    }

    var allPanes: [TerminalPane] {
        allGroups.flatMap { $0.allPanes }
    }

    func splitting(groupId: UUID, with newGroup: TabGroup, vertical: Bool = true) -> SplitNode {
        switch self {
        case .leaf(let group):
            if group.id == groupId {
                return .split(left: .leaf(group), right: .leaf(newGroup), dividerPosition: 0.5, isVertical: vertical)
            }
            return self
        case .split(let left, let right, let pos, let isVert):
            return .split(
                left: left.splitting(groupId: groupId, with: newGroup, vertical: vertical),
                right: right.splitting(groupId: groupId, with: newGroup, vertical: vertical),
                dividerPosition: pos,
                isVertical: isVert
            )
        }
    }

    func removing(groupId: UUID) -> SplitNode? {
        switch self {
        case .leaf(let group):
            return group.id == groupId ? nil : self
        case .split(let left, let right, let pos, let isVert):
            let newLeft = left.removing(groupId: groupId)
            let newRight = right.removing(groupId: groupId)
            if newLeft == nil { return newRight }
            if newRight == nil { return newLeft }
            return .split(left: newLeft!, right: newRight!, dividerPosition: pos, isVertical: isVert)
        }
    }

    /// Returns true if any split node in the tree is horizontal (rows)
    var containsHorizontalSplit: Bool {
        switch self {
        case .leaf:
            return false
        case .split(let left, let right, _, let isVertical):
            if !isVertical { return true }
            return left.containsHorizontalSplit || right.containsHorizontalSplit
        }
    }

    func replacingLeaf(groupId: UUID, with newNode: SplitNode) -> SplitNode {
        switch self {
        case .leaf(let group):
            if group.id == groupId {
                return newNode
            }
            return self
        case .split(let left, let right, let pos, let isVert):
            return .split(
                left: left.replacingLeaf(groupId: groupId, with: newNode),
                right: right.replacingLeaf(groupId: groupId, with: newNode),
                dividerPosition: pos,
                isVertical: isVert
            )
        }
    }
}
