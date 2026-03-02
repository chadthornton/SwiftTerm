import Cocoa

class FileItem {
    let url: URL
    let name: String
    let isDirectory: Bool
    private(set) var children: [FileItem]?  // nil = not loaded, [] = empty

    init(url: URL) {
        self.url = url
        self.name = url.lastPathComponent
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey])
        self.isDirectory = values?.isDirectory ?? false
    }

    var isLoaded: Bool { children != nil }

    func loadChildren() {
        guard isDirectory, children == nil else { return }
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            children = []
            return
        }

        let items = contents.map { FileItem(url: $0) }
        // Directories first, then alphabetical within each group
        children = items.sorted { a, b in
            if a.isDirectory != b.isDirectory { return a.isDirectory }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    var icon: NSImage {
        NSWorkspace.shared.icon(forFile: url.path)
    }
}
