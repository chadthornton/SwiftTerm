import Foundation

struct SessionState: Codable {
    var version: Int = 2
    var lastOpenProject: String?
    var projects: [String: ProjectState]
    var recentsCount: Int?
    var recentsCollapsed: Bool?
    var allProjectsCollapsed: Bool?
    var filesCollapsed: Bool?
}

extension SessionStore {
    var recentsCount: Int {
        get { load()?.recentsCount ?? 5 }
        set {
            var state = load() ?? SessionState(projects: [:])
            state.recentsCount = newValue
            save(state)
        }
    }

    var recentsCollapsed: Bool {
        get { load()?.recentsCollapsed ?? false }
        set {
            var state = load() ?? SessionState(projects: [:])
            state.recentsCollapsed = newValue
            save(state)
        }
    }

    var allProjectsCollapsed: Bool {
        get { load()?.allProjectsCollapsed ?? false }
        set {
            var state = load() ?? SessionState(projects: [:])
            state.allProjectsCollapsed = newValue
            save(state)
        }
    }

    var filesCollapsed: Bool {
        get { load()?.filesCollapsed ?? false }
        set {
            var state = load() ?? SessionState(projects: [:])
            state.filesCollapsed = newValue
            save(state)
        }
    }
}

struct ProjectState: Codable {
    var rootNode: SplitNodeState
    var focusedGroupId: String?
}

indirect enum SplitNodeState: Codable {
    case leaf(TabGroupState)
    case split(left: SplitNodeState, right: SplitNodeState, dividerPosition: Double, isVertical: Bool)

    private enum CodingKeys: String, CodingKey {
        case type, group, left, right, dividerPosition, isVertical
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        if type == "leaf" {
            let group = try container.decode(TabGroupState.self, forKey: .group)
            self = .leaf(group)
        } else {
            let left = try container.decode(SplitNodeState.self, forKey: .left)
            let right = try container.decode(SplitNodeState.self, forKey: .right)
            let pos = try container.decode(Double.self, forKey: .dividerPosition)
            let isVert = try container.decodeIfPresent(Bool.self, forKey: .isVertical) ?? true
            self = .split(left: left, right: right, dividerPosition: pos, isVertical: isVert)
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .leaf(let group):
            try container.encode("leaf", forKey: .type)
            try container.encode(group, forKey: .group)
        case .split(let left, let right, let pos, let isVert):
            try container.encode("split", forKey: .type)
            try container.encode(left, forKey: .left)
            try container.encode(right, forKey: .right)
            try container.encode(pos, forKey: .dividerPosition)
            try container.encode(isVert, forKey: .isVertical)
        }
    }
}

struct TabGroupState: Codable {
    var id: String
    var tabs: [TabState]
    var selectedTabIndex: Int
}

struct TabState: Codable {
    var id: String
    var title: String
    var pane: PaneState
}

struct PaneState: Codable {
    var id: String
    var cwd: String
    var handlerTypeId: String?
}

class SessionStore {
    static let shared = SessionStore()

    private var sessionURL: URL {
        let configDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/macterminal")
        return configDir.appendingPathComponent("sessions.json")
    }

    func save(_ state: SessionState) {
        let dir = sessionURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(state) else { return }
        try? data.write(to: sessionURL, options: .atomic)
    }

    func load() -> SessionState? {
        guard let data = try? Data(contentsOf: sessionURL) else { return nil }

        // Try to decode — if version != 2, discard (v1 migration = start fresh)
        guard let state = try? JSONDecoder().decode(SessionState.self, from: data) else {
            return nil
        }
        if state.version != 2 {
            return nil
        }
        return state
    }
}
