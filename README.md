# HTMLStage（iOS 本地 HTML 全屏运行器）

一个极简 Apple 风格的 SwiftUI 应用，支持直接导入本地 `.html` / `.htm` 文件、粘贴 HTML 代码、或从其他 App 分享打开，并在无边框全屏 `WKWebView` 中运行。

## 方式一：用 GitHub Actions 自动编译未签名 `.ipa`（免 Mac）
1. 在 GitHub 新建一个仓库（Public 或 Private 均可）。
2. 把本压缩包解压后的 **`HTMLStage/` 文件夹内的所有文件**（包括隐藏目录 `.github/workflows/build-ipa.yml` 和 `project.yml`）上传/推送到仓库根目录（分支 `main` 或 `master`）。
3. 打开仓库的 **Actions** 标签页，等 **Build iOS IPA** 运行完成（约 2–3 分钟）。
4. 在运行结果底部的 **Artifacts** 中下载 `HTMLStage-unsigned-ipa`，解压后得到 `HTMLStage.ipa`。
5. 使用 AltStore / SideStore / Sideloadly / TrollStore 或你常用的自签工具安装到 iPhone。

## 方式二：在 Xcode 中本地构建（iOS 17+）
1. 若本机装有 XcodeGen，在目录内执行 `xcodegen generate` 后打开 `HTMLStage.xcodeproj` 即可。
2. 否则在 Xcode 新建 iOS App（SwiftUI）工程，把 4 个 `.swift` 文件拖进去，并在 **Target → Info → Document Types** 中添加 `public.html`（Role 选 `Viewer`）。
3. 在 **Signing & Capabilities** 登录 Apple ID，连接 iPhone 直接运行。

## 目录结构
- `HTMLStageApp.swift`：App 入口，监听外部 `.html` 打开请求（`onOpenURL`）
- `LibraryStore.swift`：本地文件库管理（导入、保存、重命名、删除、记住上次打开）
- `ContentView.swift`：极简文件列表、从“文件”导入、剪贴板粘贴创建弹窗
- `FullScreenWebView.swift`：全屏 `WKWebView`（支持 JS、`localStorage`、本地媒体自动播放、防误触回弹）与自动隐藏控制胶囊
- `Info.plist`：声明 `public.html` 文件类型、横竖屏方向与 Files 目录共享
- `project.yml`：XcodeGen 工程配置
- `.github/workflows/build-ipa.yml`：GitHub Actions `macos-latest` 自动构建工作流

## 全屏交互
- **唤出/隐藏控制栏**：轻点顶部居中的细胶囊指示条，或 **三指轻点屏幕任意位置**。
- **控制栏功能**：返回列表、切换「无边框全屏 / 安全区域」、重新加载、隐藏控制栏（4 秒无操作自动收起）。
- **外部直接打开**：在「文件」App 或其他 App 中点击 `.html` → 分享 → 在 `HTMLStage` 中打开，会自动导入并全屏运行。
