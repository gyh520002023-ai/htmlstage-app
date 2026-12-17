import SwiftUI
import WebKit

struct FullScreenPlayerView: View {
    let item: HTMLDocumentItem
    @EnvironmentObject private var store: LibraryStore
    @Environment(\.dismiss) private var dismiss

    @State private var showControls = false
    @State private var reloadToken = UUID()
    @State private var hideTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            HTMLWebView(
                fileURL: store.fileURL(for: item),
                readAccessURL: store.libraryDirectory,
                reloadToken: reloadToken,
                onThreeFingerTap: { toggleControls() }
            )
            .ignoresSafeArea(edges: store.useEdgeToEdge ? .all : [])

            if showControls {
                controlsOverlay
                    .transition(.opacity.combined(with: .move(edge: .top)))
            } else {
                // 极简顶部边缘唤醒点，不影响全屏内容与点击
                VStack {
                    HStack {
                        Spacer()
                        Button {
                            toggleControls(autoHide: true)
                        } label: {
                            Capsule()
                                .fill(Color.primary.opacity(0.28))
                                .frame(width: 36, height: 5)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("显示控制栏")
                        Spacer()
                    }
                    Spacer()
                }
                .padding(.top, store.useEdgeToEdge ? 6 : 2)
            }
        }
        .statusBarHidden(!showControls)
        .persistentSystemOverlays(showControls ? .automatic : .hidden)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = store.keepScreenAwake
        }
        .onDisappear {
            hideTask?.cancel()
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private var controlsOverlay: some View {
        VStack {
            HStack(spacing: 12) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 34, height: 34)
                }

                Text(item.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                    .frame(maxWidth: 160, alignment: .leading)

                Spacer(minLength: 4)

                Button {
                    store.useEdgeToEdge.toggle()
                    scheduleAutoHide()
                } label: {
                    Image(systemName: store.useEdgeToEdge
                          ? "arrow.down.right.and.arrow.up.left"
                          : "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 14, weight: .medium))
                        .frame(width: 34, height: 34)
                }
                .accessibilityLabel(store.useEdgeToEdge ? "切换安全区域显示" : "切换无边框全屏")

                Button {
                    reloadToken = UUID()
                    scheduleAutoHide()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14, weight: .medium))
                        .frame(width: 34, height: 34)
                }
                .accessibilityLabel("重新加载")

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showControls = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 30, height: 30)
                }
                .accessibilityLabel("隐藏控制栏")
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())
            .shadow(color: .black.opacity(0.16), radius: 12, y: 4)
            .padding(.horizontal, 16)
            .padding(.top, 10)

            Spacer()
        }
    }

    private func toggleControls(autoHide: Bool = true) {
        withAnimation(.easeInOut(duration: 0.2)) {
            showControls.toggle()
        }
        if showControls && autoHide {
            scheduleAutoHide()
        } else {
            hideTask?.cancel()
        }
    }

    private func scheduleAutoHide() {
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.22)) {
                    showControls = false
                }
            }
        }
    }
}

struct HTMLWebView: UIViewRepresentable {
    let fileURL: URL
    let readAccessURL: URL
    let reloadToken: UUID
    let onThreeFingerTap: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onThreeFingerTap: onThreeFingerTap)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")
        config.setValue(true, forKey: "allowUniversalAccessFromFileURLs")

        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = true
        config.defaultWebpagePreferences = prefs

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.bounces = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.showsVerticalScrollIndicator = false
        webView.scrollView.showsHorizontalScrollIndicator = false

        let threeFingerTap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleThreeFingerTap)
        )
        threeFingerTap.numberOfTouchesRequired = 3
        threeFingerTap.cancelsTouchesInView = false
        webView.addGestureRecognizer(threeFingerTap)

        context.coordinator.lastURL = fileURL
        context.coordinator.lastReloadToken = reloadToken
        webView.loadFileURL(fileURL, allowingReadAccessTo: readAccessURL)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if context.coordinator.lastURL != fileURL || context.coordinator.lastReloadToken != reloadToken {
            context.coordinator.lastURL = fileURL
            context.coordinator.lastReloadToken = reloadToken
            webView.loadFileURL(fileURL, allowingReadAccessTo: readAccessURL)
        }
    }

    final class Coordinator: NSObject {
        var lastURL: URL?
        var lastReloadToken: UUID?
        let onThreeFingerTap: () -> Void

        init(onThreeFingerTap: @escaping () -> Void) {
            self.onThreeFingerTap = onThreeFingerTap
        }

        @objc func handleThreeFingerTap() {
            onThreeFingerTap()
        }
    }
}
