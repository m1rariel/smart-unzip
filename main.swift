import AppKit
import UniformTypeIdentifiers

enum Failure: String, LocalizedError {
    case invalid = "Повреждённый, зашифрованный или неподдерживаемый ZIP."
    case path = "Обнаружен небезопасный путь или повтор имени."
    case limit = "Превышен лимит в 4 ГиБ или 20 000 записей."
    case quarantine = "Не удалось сохранить метку безопасности."
    var errorDescription: String? { rawValue }
}

func unpack(_ source: URL) throws -> URL {
    let fm = FileManager.default
    guard source.isFileURL, source.pathExtension.lowercased() == "zip",
          try source.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true,
          let reader = zip_open(source.path) else { throw Failure.invalid }
    defer { _ = zip_close(reader) }
    let parent = source.deletingLastPathComponent()
    let stage = parent.appendingPathComponent(".unzip-" + UUID().uuidString)
    try fm.createDirectory(at: stage, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer { try? fm.removeItem(at: stage) }
    var bytes = [UInt8](repeating: 0, count: 65536)
    var total = 0
    var entries = 0
    while true {
        var raw: UnsafePointer<CChar>?
        let kind = zip_next(reader, &raw)
        if kind == 0 { break }
        guard kind > 0, let raw, let name = String(validatingCString: raw) else { throw Failure.invalid }
        entries += 1
        guard entries <= 20000 else { throw Failure.limit }
        let parts = name.split(separator: "/").filter { $0 != "." }
        guard !name.hasPrefix("/"), !name.contains("\\"), !parts.contains(".."),
              parts.count <= 80, !parts.isEmpty || kind == 2 else { throw Failure.path }
        let file = parts.reduce(stage) { $0.appendingPathComponent(String($1)) }
        try fm.createDirectory(at: kind == 2 ? file : file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if kind == 2 { continue }
        let fd = open(file.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw Failure.path }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        while true {
            let n = bytes.withUnsafeMutableBytes { zip_read(reader, $0.baseAddress, $0.count) }
            guard n >= 0 else { throw Failure.invalid }
            if n == 0 { break }
            total += n
            guard total <= 4 * 1024 * 1024 * 1024 else { throw Failure.limit }
            try handle.write(contentsOf: bytes.prefix(n))
        }
        try handle.close()
        guard preserve_quarantine(source.path, file.path) == 0 else { throw Failure.quarantine }
    }
    guard entries > 0 else { throw Failure.invalid }
    guard preserve_quarantine(source.path, stage.path) == 0 else { throw Failure.quarantine }
    let stem = source.deletingPathExtension().lastPathComponent
    let base = stem.isEmpty || stem == "." || stem == ".." ? "Archive" : stem
    for i in 1...9999 {
        let folder = parent.appendingPathComponent(i == 1 ? base : "\(base) \(i)")
        if renamex_np(stage.path, folder.path, UInt32(RENAME_EXCL)) == 0 { return folder }
        if errno != EEXIST { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }
    throw Failure.path
}

@MainActor
final class App: NSObject, NSApplicationDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    var busy = false
    func applicationDidFinishLaunching(_ notification: Notification) {
        item.button?.image = NSImage(systemSymbolName: "archivebox", accessibilityDescription: "Smart Unzip")
        let menu = NSMenu()
        menu.addItem(withTitle: "Распаковать ZIP…", action: #selector(choose), keyEquivalent: "o").target = self
        menu.addItem(withTitle: "Завершить Smart Unzip", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        choose()
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        choose()
        return false
    }
    @objc func choose() {
        guard !busy else { return }
        busy = true
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.zip]
        panel.allowsMultipleSelection = true
        panel.prompt = "Распаковать"
        panel.message = "Каждый ZIP будет распакован в отдельную папку рядом с архивом."
        guard panel.runModal() == .OK else { busy = false; return }
        let sources = panel.urls
        Task {
            defer { busy = false; item.button?.title = "" }
            var folders = [URL]()
            var originals = [(URL, URLResourceValues)]()
            var errors = [String]()
            for (index, source) in sources.enumerated() {
                item.button?.title = " \(index + 1)/\(sources.count)"
                let identity = try? source.resourceValues(forKeys: [.fileResourceIdentifierKey, .contentModificationDateKey])
                do {
                    let result = try await Task.detached { try unpack(source) }.value
                    folders.append(result)
                    if let identity, identity.fileResourceIdentifier != nil { originals.append((source, identity)) }
                } catch { errors.append(source.lastPathComponent + " — " + error.localizedDescription) }
            }
            NSApp.activate()
            let alert = NSAlert()
            alert.messageText = "Распаковано \(folders.count) из \(sources.count)"
            alert.informativeText = (folders.map(\.lastPathComponent) + errors).prefix(10).joined(separator: "\n")
            alert.addButton(withTitle: "Готово")
            if !folders.isEmpty { alert.addButton(withTitle: "Показать в Finder") }
            if !originals.isEmpty { alert.addButton(withTitle: "В Корзину исходные ZIP (\(originals.count))") }
            switch alert.runModal() {
            case .alertSecondButtonReturn: NSWorkspace.shared.activateFileViewerSelecting(folders)
            case .alertThirdButtonReturn:
                for (url, original) in originals {
                    do {
                        let fresh = URL(fileURLWithPath: url.path)
                        let current = try fresh.resourceValues(forKeys: [.fileResourceIdentifierKey, .contentModificationDateKey])
                        guard let id = original.fileResourceIdentifier, id.isEqual(current.fileResourceIdentifier),
                              original.contentModificationDate == current.contentModificationDate else {
                            throw CocoaError(.fileWriteFileExists)
                        }
                        try FileManager.default.trashItem(at: fresh, resultingItemURL: nil)
                    }
                    catch { NSAlert(error: error).runModal() }
                }
            default: break
            }
        }
    }
}
if CommandLine.arguments.dropFirst().first == "--extract" {
    for path in CommandLine.arguments.dropFirst(2) {
        do { print(try unpack(URL(fileURLWithPath: path)).path) }
        catch { print(error.localizedDescription); exit(1) }
    }
    exit(0)
}
let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.run()
