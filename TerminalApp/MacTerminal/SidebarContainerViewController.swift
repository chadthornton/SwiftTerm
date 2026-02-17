import Cocoa

extension Notification.Name {
    static let showFileBrowser = Notification.Name("showFileBrowser")
}

class SidebarContainerViewController: NSViewController {

    private let segmentedControl = NSSegmentedControl()
    private let pageContainer = NSView()
    private var pages: [SidebarPage] = []
    private var activePageIndex: Int = -1

    override func loadView() {
        view = NSView()
        view.wantsLayer = true

        segmentedControl.translatesAutoresizingMaskIntoConstraints = false
        segmentedControl.segmentStyle = .texturedRounded
        segmentedControl.target = self
        segmentedControl.action = #selector(segmentChanged(_:))

        pageContainer.translatesAutoresizingMaskIntoConstraints = false

        // Prevent page content from influencing sidebar width
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        pageContainer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        pageContainer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        view.addSubview(segmentedControl)
        view.addSubview(pageContainer)

        NSLayoutConstraint.activate([
            segmentedControl.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            segmentedControl.centerXAnchor.constraint(equalTo: view.centerXAnchor),

            pageContainer.topAnchor.constraint(equalTo: segmentedControl.bottomAnchor, constant: 8),
            pageContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            pageContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            pageContainer.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleShowFileBrowser(_:)),
            name: .showFileBrowser,
            object: nil
        )
    }

    func registerPage(_ page: SidebarPage) {
        pages.append(page)
        rebuildSegmentedControl()

        if pages.count == 1 {
            showPage(at: 0)
        }
    }

    func switchToPage(title: String, context: Any? = nil) {
        guard let index = pages.firstIndex(where: { $0.pageTitle == title }) else { return }
        showPage(at: index)
        if let ctx = context {
            pages[index].receiveContext(ctx)
        }
    }

    // MARK: - Private

    @objc private func handleShowFileBrowser(_ notification: Notification) {
        guard let url = notification.userInfo?["url"] as? URL else { return }
        switchToPage(title: "Files", context: url)
    }

    private func rebuildSegmentedControl() {
        segmentedControl.segmentCount = pages.count
        for (i, page) in pages.enumerated() {
            segmentedControl.setLabel(page.pageTitle, forSegment: i)
            segmentedControl.setWidth(70, forSegment: i)
        }
        // Hide when only one page
        segmentedControl.isHidden = pages.count <= 1
        if activePageIndex >= 0 {
            segmentedControl.selectedSegment = activePageIndex
        }
    }

    @objc private func segmentChanged(_ sender: NSSegmentedControl) {
        showPage(at: sender.selectedSegment)
    }

    private func showPage(at index: Int) {
        guard index >= 0, index < pages.count else { return }

        // Resign old page
        if activePageIndex >= 0, activePageIndex < pages.count {
            let oldPage = pages[activePageIndex]
            oldPage.pageDidResignActive()
            oldPage.viewController.view.removeFromSuperview()
            oldPage.viewController.removeFromParent()
        }

        activePageIndex = index
        segmentedControl.selectedSegment = index

        let newPage = pages[index]
        let pageView = newPage.viewController.view
        pageView.translatesAutoresizingMaskIntoConstraints = false

        addChild(newPage.viewController)
        pageContainer.addSubview(pageView)

        NSLayoutConstraint.activate([
            pageView.topAnchor.constraint(equalTo: pageContainer.topAnchor),
            pageView.leadingAnchor.constraint(equalTo: pageContainer.leadingAnchor),
            pageView.trailingAnchor.constraint(equalTo: pageContainer.trailingAnchor),
            pageView.bottomAnchor.constraint(equalTo: pageContainer.bottomAnchor),
        ])

        newPage.pageDidBecomeActive()
    }
}
