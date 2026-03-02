import Cocoa
import SwiftTerm

class SwiftTermHandler: SurfaceHandler {

    let metadata = HandlerMetadata(
        id: "com.compound.swiftterm",
        name: "SwiftTerm",
        version: "1.0.0",
        author: "Compound",
        description: "Native Swift terminal emulator with scroll lock toast and annotation support"
    )

    let surfaceType: SurfaceType = .terminal
    let capabilities: Set<Capability> = [
        .shellIntegration,
        .mouseReporting,
        .scrollMarkers,
    ]

    let terminalView: LocalProcessTerminalView
    var currentDirectory: String

    var view: NSView { terminalView }

    var title: String { _title }
    private var _title: String

    init(frame: NSRect, projectPath: String, currentDirectory: String, shell: String, processDelegate: LocalProcessTerminalViewDelegate?) {
        self.currentDirectory = currentDirectory
        self._title = (projectPath as NSString).lastPathComponent

        self.terminalView = LocalProcessTerminalView(frame: frame)
        terminalView.font = NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)
        terminalView.caretColor = .systemBlue
        terminalView.getTerminal().setCursorStyle(.steadyBlock)
        terminalView.nativeBackgroundColor = NSColor.white
        terminalView.nativeForegroundColor = NSColor(calibratedRed: 0.2, green: 0.2, blue: 0.2, alpha: 1.0)
        terminalView.processDelegate = processDelegate

        let shellIdiom = "-" + NSString(string: shell).lastPathComponent
        terminalView.startProcess(executable: shell, execName: shellIdiom, currentDirectory: currentDirectory)
    }

    func updateTitle(_ newTitle: String) {
        _title = newTitle
    }

    func teardown() {
        terminalView.removeFromSuperview()
    }

    func becomeFirstResponder(in window: NSWindow) {
        window.makeFirstResponder(terminalView)
    }
}
