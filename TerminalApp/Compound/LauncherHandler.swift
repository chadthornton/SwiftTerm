import Cocoa

class LauncherHandler: SurfaceHandler {

    let metadata = HandlerMetadata(
        id: "com.compound.launcher",
        name: "New Tab",
        version: "1.0.0",
        author: "Compound",
        description: "Choose a pane type"
    )

    let surfaceType: SurfaceType = .launcher
    let capabilities: Set<Capability> = []

    private let containerView = NSView()

    var title: String { "New Tab" }
    var view: NSView { containerView }

    /// The pane this launcher lives in — set by ContentAreaViewController after creation
    weak var pane: Pane?

    init() {
        setupUI()
    }

    private func setupUI() {
        containerView.wantsLayer = true
        containerView.layer?.backgroundColor = NSColor.white.cgColor

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 12
        stack.alignment = .centerX
        stack.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: containerView.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: containerView.centerYAnchor),
        ])

        let heading = NSTextField(labelWithString: "Open a new pane")
        heading.font = NSFont.systemFont(ofSize: 16, weight: .medium)
        heading.textColor = .labelColor
        stack.addArrangedSubview(heading)

        let buttonData: [(label: String, action: Selector)] = [
            ("Terminal  (T)", #selector(openTerminal)),
            ("Web Browser  (B)", #selector(openBrowser)),
        ]

        for data in buttonData {
            let button = NSButton(title: data.label, target: self, action: data.action)
            button.bezelStyle = .rounded
            button.font = NSFont.systemFont(ofSize: 14)
            button.widthAnchor.constraint(equalToConstant: 200).isActive = true
            stack.addArrangedSubview(button)
        }
    }

    @objc private func openTerminal() {
        requestReplacement(handlerTypeId: "com.compound.swiftterm")
    }

    @objc private func openBrowser() {
        requestReplacement(handlerTypeId: "com.compound.wkwebview")
    }

    private func requestReplacement(handlerTypeId: String) {
        guard let pane = pane else { return }
        NotificationCenter.default.post(
            name: .launcherChoseHandler,
            object: nil,
            userInfo: [
                "pane": pane,
                "handlerTypeId": handlerTypeId,
            ]
        )
    }

    func teardown() {
        containerView.removeFromSuperview()
    }

    func becomeFirstResponder(in window: NSWindow) {
        window.makeFirstResponder(containerView)
    }
}

extension Notification.Name {
    static let launcherChoseHandler = Notification.Name("launcherChoseHandler")
}
