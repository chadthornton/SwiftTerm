import Cocoa

/// Protocol for sidebar page view controllers.
/// Each page is a self-contained NSViewController swapped in/out by SidebarContainerViewController.
protocol SidebarPage: AnyObject {
    /// Title shown in the segmented control
    var pageTitle: String { get }

    /// The view controller to display
    var viewController: NSViewController { get }

    /// Called when this page becomes the active page
    func pageDidBecomeActive()

    /// Called when this page is swapped out
    func pageDidResignActive()

    /// Called when another component activates this page with context (e.g., drill-down from projects)
    func receiveContext(_ context: Any)
}

extension SidebarPage where Self: NSViewController {
    var viewController: NSViewController { self }
    func pageDidBecomeActive() {}
    func pageDidResignActive() {}
    func receiveContext(_ context: Any) {}
}
