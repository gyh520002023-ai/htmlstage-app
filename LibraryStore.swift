import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct HTMLDocumentItem: Identifiable, Hashable, Codable {
    let id: UUID
    var title: String
    let fileName: String
    var lastModified: Date
    var fileSize: Int64

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }
}

@MainActor
final class LibraryStore: ObservableObject {
    @Published var items: [HTMLDocumentItem] = []
    @Published var activeItem: HTMLDocumentItem?
    @Published var errorMessage: String?

    @AppStorage("autoOpenLast") var autoOpenLast: Bool = false
    @AppStorage("lastOpenedFileName") var lastOpenedFileName: String = ""
    @AppStorage("keepScreenAwake") var keepScreenAwake: Bool = true
    @AppStorage("useEdgeToEdge") var useEdgeToEdge: Bool = true

    private let fileManager = FileManager.default
    private let metadataFileName = ".library_index.json"

    var libraryDirectory: URL {
        let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("HTMLStageLibrary", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    init() {
        loadItems()
        syncUnmanagedFiles()
        if autoOpenLast, let match = items.first(where: { $0.fileName == lastOpenedFileName }) {
            activeItem = match
        }
    }

    func fileURL(for item: HTMLDocumentItem) -> URL {
        libraryDirectory.appendingPathComponent(item.fileName)
    }

    func handleIncomingURL(_ url: URL) {
        guard let imported = importFile(from: url) else { return }
        open(imported)
    }

    @discardableResult
    func importFile(from sourceURL: URL) -> HTMLDocumentItem? {
        let accessing = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if accessing { sourceURL.stopAccessingSecurityScopedResource() }
        }

        let ext = sourceURL.pathExtension.lowercased()
        guard ext == "html" || ext == "htm" || ext == "xhtml" else {
            errorMessage = "仅支持导入 .html / .htm 文件。"
            return nil
        }

        let rawBaseName = sourceURL.deletingPathExtension().lastPathComponent
        let safeBaseName = rawBaseName.isEmpty ? "Untitled" : rawBaseName
        let targetFileName = uniqueFileName(base: safeBaseName, ext: ext)
        let targetURL = libraryDirectory.appendingPathComponent(targetFileName)

        do {
            if fileManager.fileExists(atPath: targetURL.path) {
                try fileManager.removeItem(at: targetURL)
            }
            try fileManager.copyItem(at: sourceURL, to: targetURL)
            let size = (try? fileManager.attributesOfItem(atPath: targetURL.path)[.size] as? Int64) ?? 0
            let newItem = HTMLDocumentItem(
                id: UUID(),
                title: safeBaseName,
                fileName: targetFileName,
                lastModified: Date(),
                fileSize: size
            )
            items.insert(newItem, at: 0)
            saveIndex()
            return newItem
        } catch {
            errorMessage = "导入失败：\(error.localizedDescription)"
            return nil
        }
    }

    @discardableResult
    func importFromRawHTML(title: String, html: String) -> HTMLDocumentItem? {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseName = trimmedTitle.isEmpty ? "新建页面" : trimmedTitle
        let targetFileName = uniqueFileName(base: baseName, ext: "html")
        let targetURL = libraryDirectory.appendingPathComponent(targetFileName)

        guard let data = html.data(using: .utf8) else {
            errorMessage = "HTML 内容编码失败。"
            return nil
        }

        do {
            try data.write(to: targetURL, options: .atomic)
            let newItem = HTMLDocumentItem(
                id: UUID(),
                title: baseName,
                fileName: targetFileName,
                lastModified: Date(),
                fileSize: Int64(data.count)
            )
            items.insert(newItem, at: 0)
            saveIndex()
            return newItem
        } catch {
            errorMessage = "保存失败：\(error.localizedDescription)"
            return nil
        }
    }

    func open(_ item: HTMLDocumentItem) {
        lastOpenedFileName = item.fileName
        activeItem = item
    }

    func rename(_ item: HTMLDocumentItem, newTitle: String) {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[idx].title = trimmed
        items[idx].lastModified = Date()
        saveIndex()
    }

    func delete(at offsets: IndexSet) {
        for index in offsets {
            let item = items[index]
            let url = fileURL(for: item)
            try? fileManager.removeItem(at: url)
            if lastOpenedFileName == item.fileName {
                lastOpenedFileName = ""
            }
        }
        items.remove(atOffsets: offsets)
        saveIndex()
    }

    private func uniqueFileName(base: String, ext: String) -> String {
        let sanitized = base
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        var candidate = "\(sanitized).\(ext)"
        var counter = 2
        while fileManager.fileExists(atPath: libraryDirectory.appendingPathComponent(candidate).path) {
            candidate = "\(sanitized) \(counter).\(ext)"
            counter += 1
        }
        return candidate
    }

    private func loadItems() {
        let indexURL = libraryDirectory.appendingPathComponent(metadataFileName)
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([HTMLDocumentItem].self, from: data) else {
            return
        }
        items = decoded.filter { fileManager.fileExists(atPath: fileURL(for: $0).path) }
    }

    private func syncUnmanagedFiles() {
        let known = Set(items.map(\.fileName))
        guard let urls = try? fileManager.contentsOfDirectory(
            at: libraryDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        var added = false
        for url in urls {
            let ext = url.pathExtension.lowercased()
            let fileName = url.lastPathComponent
            guard (ext == "html" || ext == "htm" || ext == "xhtml"), !known.contains(fileName) else { continue }
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            let item = HTMLDocumentItem(
                id: UUID(),
                title: url.deletingPathExtension().lastPathComponent,
                fileName: fileName,
                lastModified: values?.contentModificationDate ?? Date(),
                fileSize: Int64(values?.fileSize ?? 0)
            )
            items.insert(item, at: 0)
            added = true
        }
        if added {
            saveIndex()
        }
    }

    private func saveIndex() {
        let indexURL = libraryDirectory.appendingPathComponent(metadataFileName)
        if let encoded = try? JSONEncoder().encode(items) {
            try? encoded.write(to: indexURL, options: .atomic)
        }
    }
}
