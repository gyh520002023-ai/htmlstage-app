import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var store: LibraryStore

    @State private var isImporterPresented = false
    @State private var isPasteSheetPresented = false
    @State private var renamingItem: HTMLDocumentItem?
    @State private var renameText = ""

    var body: some View {
        NavigationStack {
            Group {
                if store.items.isEmpty {
                    emptyState
                } else {
                    documentList
                }
            }
            .navigationTitle("HTMLStage")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Toggle("启动时打开上次页面", isOn: $store.autoOpenLast)
                        Toggle("全屏时保持屏幕常亮", isOn: $store.keepScreenAwake)
                        Toggle("默认无边框全屏", isOn: $store.useEdgeToEdge)
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            isImporterPresented = true
                        } label: {
                            Label("从“文件”导入", systemImage: "folder")
                        }

                        Button {
                            isPasteSheetPresented = true
                        } label: {
                            Label("粘贴 HTML 代码", systemImage: "doc.on.clipboard")
                        }
                    } label: {
                        Image(systemName: "plus")
                            .fontWeight(.semibold)
                    }
                }
            }
            .fileImporter(
                isPresented: $isImporterPresented,
                allowedContentTypes: [.html, .xhtml],
                allowsMultipleSelection: true
            ) { result in
                handleImport(result)
            }
            .sheet(isPresented: $isPasteSheetPresented) {
                PasteHTMLSheet { title, code in
                    if let created = store.importFromRawHTML(title: title, html: code) {
                        store.open(created)
                    }
                }
            }
            .fullScreenCover(item: $store.activeItem) { item in
                FullScreenPlayerView(item: item)
                    .environmentObject(store)
            }
            .alert("重命名", isPresented: Binding(
                get: { renamingItem != nil },
                set: { if !$0 { renamingItem = nil } }
            )) {
                TextField("页面名称", text: $renameText)
                Button("取消", role: .cancel) { renamingItem = nil }
                Button("保存") {
                    if let item = renamingItem {
                        store.rename(item, newTitle: renameText)
                    }
                    renamingItem = nil
                }
            }
            .alert("提示", isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }
            )) {
                Button("好", role: .cancel) { store.errorMessage = nil }
            } message: {
                Text(store.errorMessage ?? "")
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("还没有 HTML 页面", systemImage: "doc.richtext")
        } description: {
            Text("从“文件”导入单文件 .html，或直接粘贴代码即可全屏运行。")
        } actions: {
            VStack(spacing: 12) {
                Button {
                    isImporterPresented = true
                } label: {
                    Label("导入 HTML 文件", systemImage: "folder.badge.plus")
                        .frame(maxWidth: 220)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button {
                    isPasteSheetPresented = true
                } label: {
                    Label("粘贴代码创建", systemImage: "doc.on.clipboard")
                        .frame(maxWidth: 220)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
            .padding(.top, 8)
        }
    }

    private var documentList: some View {
        List {
            ForEach(store.items) { item in
                Button {
                    store.open(item)
                } label: {
                    HStack(spacing: 14) {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.accentColor.opacity(0.12))
                            .frame(width: 40, height: 40)
                            .overlay {
                                Image(systemName: "chevron.left.forwardslash.chevron.right")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Color.accentColor)
                            }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title)
                                .font(.body.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            Text("\(item.formattedSize) · \(item.lastModified.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button {
                        store.open(item)
                    } label: {
                        Label("全屏打开", systemImage: "play.fill")
                    }

                    Button {
                        renameText = item.title
                        renamingItem = item
                    } label: {
                        Label("重命名", systemImage: "pencil")
                    }

                    ShareLink(item: store.fileURL(for: item)) {
                        Label("导出 / 分享", systemImage: "square.and.arrow.up")
                    }

                    Button(role: .destructive) {
                        if let idx = store.items.firstIndex(where: { $0.id == item.id }) {
                            store.delete(at: IndexSet(integer: idx))
                        }
                    } label: {
                        Label("删除", systemImage: "trash")
                    }
                }
            }
            .onDelete(perform: store.delete)
        }
        .listStyle(.insetGrouped)
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            var lastImported: HTMLDocumentItem?
            for url in urls {
                if let item = store.importFile(from: url) {
                    lastImported = item
                }
            }
            if urls.count == 1, let single = lastImported {
                store.open(single)
            }
        case .failure(let error):
            store.errorMessage = "打开文件选择器失败：\(error.localizedDescription)"
        }
    }
}

struct PasteHTMLSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var htmlCode = ""

    let onSave: (String, String) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("名称") {
                    TextField("例如：我的小游戏", text: $title)
                }

                Section {
                    TextEditor(text: $htmlCode)
                        .font(.system(.footnote, design: .monospaced))
                        .frame(minHeight: 280)
                } header: {
                    HStack {
                        Text("HTML 代码")
                        Spacer()
                        Button("从剪贴板粘贴") {
                            if let clip = UIPasteboard.general.string {
                                htmlCode = clip
                            }
                        }
                        .font(.caption)
                    }
                }
            }
            .navigationTitle("粘贴创建")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("全屏运行") {
                        onSave(title, htmlCode)
                        dismiss()
                    }
                    .disabled(htmlCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
