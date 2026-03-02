import Cocoa
import WebKit

class WKWebViewHandler: NSObject, SurfaceHandler, WKNavigationDelegate {

    let metadata = HandlerMetadata(
        id: "com.compound.wkwebview",
        name: "Web Browser",
        version: "1.0.0",
        author: "Compound",
        description: "Minimal web browser pane"
    )

    let surfaceType: SurfaceType = .webView
    let capabilities: Set<Capability> = []

    private let containerView = NSView()
    private let addressBar = NSTextField()
    private let webView: WKWebView

    var title: String { _title }
    private var _title: String = "New Tab"

    var view: NSView { containerView }

    var titleUpdateHandler: ((WKWebViewHandler) -> Void)?

    override init() {
        let config = WKWebViewConfiguration()
        self.webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        setupUI()
        webView.navigationDelegate = self
    }

    init(url: URL) {
        let config = WKWebViewConfiguration()
        self.webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        setupUI()
        webView.navigationDelegate = self
        load(url: url)
    }

    private func setupUI() {
        containerView.wantsLayer = true

        // Address bar
        addressBar.translatesAutoresizingMaskIntoConstraints = false
        addressBar.placeholderString = "Enter URL..."
        addressBar.font = NSFont.systemFont(ofSize: 13)
        addressBar.bezelStyle = .roundedBezel
        addressBar.target = self
        addressBar.action = #selector(addressBarAction(_:))
        containerView.addSubview(addressBar)

        // Web view
        webView.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(webView)

        NSLayoutConstraint.activate([
            addressBar.topAnchor.constraint(equalTo: containerView.topAnchor, constant: 4),
            addressBar.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 8),
            addressBar.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -8),
            addressBar.heightAnchor.constraint(equalToConstant: 28),

            webView.topAnchor.constraint(equalTo: addressBar.bottomAnchor, constant: 4),
            webView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),
        ])
    }

    @objc private func addressBarAction(_ sender: NSTextField) {
        var urlString = sender.stringValue.trimmingCharacters(in: .whitespaces)
        if !urlString.contains("://") {
            urlString = "https://" + urlString
        }
        guard let url = URL(string: urlString) else { return }
        load(url: url)
    }

    func load(url: URL) {
        addressBar.stringValue = url.absoluteString
        webView.load(URLRequest(url: url))
    }

    func teardown() {
        webView.stopLoading()
        containerView.removeFromSuperview()
    }

    func becomeFirstResponder(in window: NSWindow) {
        window.makeFirstResponder(addressBar)
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let pageTitle = webView.title, !pageTitle.isEmpty {
            _title = pageTitle
        }
        if let url = webView.url {
            addressBar.stringValue = url.absoluteString
        }
        titleUpdateHandler?(self)
    }
}
