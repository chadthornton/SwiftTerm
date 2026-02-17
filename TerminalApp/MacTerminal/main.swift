import Cocoa

let app = NSApplication.shared
let appDelegate = AppDelegate()
app.delegate = appDelegate

// Hold a strong reference so ARC doesn't release the delegate
// (NSApplication.delegate is weak)
withExtendedLifetime(appDelegate) {
    app.run()
}
