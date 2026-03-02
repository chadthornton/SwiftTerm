import Cocoa

// MARK: - Capability

struct Capability: Hashable, Codable {
    let namespace: String
    let name: String

    var qualifiedName: String { "\(namespace).\(name)" }

    init(namespace: String, name: String) {
        self.namespace = namespace
        self.name = name
    }

    init(qualifiedName: String) {
        let parts = qualifiedName.split(separator: ".", maxSplits: 1)
        self.namespace = parts.count > 1 ? String(parts[0]) : ""
        self.name = parts.count > 1 ? String(parts[1]) : qualifiedName
    }
}

extension Capability {
    static let annotationAnchors = Capability(namespace: "pointing", name: "anchor-support")
    static let selectionExport = Capability(namespace: "pointing", name: "selection-export")
    static let search = Capability(namespace: "browsing", name: "search")
    static let structuralIndex = Capability(namespace: "browsing", name: "structural-index")
    static let scrollMarkers = Capability(namespace: "browsing", name: "scroll-markers")
    static let shellIntegration = Capability(namespace: "terminal", name: "shell-integration")
    static let mouseReporting = Capability(namespace: "terminal", name: "mouse-reporting")
}

// MARK: - Handler metadata

struct HandlerMetadata {
    let id: String
    let name: String
    let version: String
    let author: String
    let description: String
}

// MARK: - Surface type

enum SurfaceType: String, Codable {
    case terminal
    case codeEditor
    case markdown
    case filePreview
    case webView
    case launcher
}

// MARK: - SurfaceHandler protocol

protocol SurfaceHandler: AnyObject {
    var metadata: HandlerMetadata { get }
    var surfaceType: SurfaceType { get }
    var capabilities: Set<Capability> { get }
    var view: NSView { get }
    var title: String { get }
    func teardown()
    func becomeFirstResponder(in window: NSWindow)
}
