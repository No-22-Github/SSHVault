# SSHVault — Agent 开发与编译指南

本文档面向后续参与本项目二次开发（魔改）的开发者与 AI Agent，说明当前仓库的真实架构、已做的本地定制、构建签名方案以及核心避坑点。

---

## 1. 项目概览

- **定位**：轻量级原生 macOS SSH 连接管理面板（SwiftUI + AppKit，零第三方依赖）。
- **技术栈**：SwiftPM（`Package.swift`，`swift-tools-version: 5.9`），最低支持 macOS 13.0。
- **核心原理**：直接双向读写本机 `~/.ssh/config`（自动备份 `~/.ssh/config.bak`），并通过 AppleScript 或二进制进程调用外部终端建立 SSH/SFTP 会话。

### 目录结构

```text
SSHVault/
├── Package.swift                          # SwiftPM 配置（executableTarget: Sources）
├── Resources/
│   └── Info.plist                         # Bundle ID: com.lzdevs.sshvault，含 NSAppleEventsUsageDescription
├── scripts/
│   ├── build-app.sh                       # Release 编译、组装 .app、自动本地证书签名、可选打 DMG
│   └── gen-icon.sh                        # Swift + CoreGraphics 程序化生成 AppIcon.icns
└── Sources/
    ├── App.swift                          # 应用入口、窗口尺寸与前置激活
    ├── Localization.swift                 # 轻量双语（跟随系统 / 简体中文 / English）实时切换
    ├── Theme.swift                        # 43 套内置配色主题与 ThemeManager
    ├── Models/
    │   ├── SSHHost.swift                  # 主机模型、shellEscaped 转义
    │   ├── SSHConfig.swift                # ~/.ssh/config 双向解析/序列化（保留顶部 preamble 与 Include）
    │   ├── HostGroup.swift                # 分组模型（支持折叠 isCollapsed、隐藏分组 isHiddenGroup）
    │   └── TerminalConfig.swift           # 终端类型枚举、首次启动自动探测、单主机终端覆写
    ├── Services/
    │   ├── SSHConfigService.swift         # ~/.ssh/config 与 groups.json 的 CRUD、自动创建默认「隐藏」分组
    │   ├── SSHKeyService.swift            # ~/.ssh/ 密钥扫描、生成（RSA 4096/Ed25519/ECDSA）、ssh-agent 管理
    │   └── TerminalService.swift          # Ghostty（AppleScript 当前窗口开 Tab）、Terminal.app、iTerm2、SFTP
    └── Views/
        ├── ContentView.swift              # 三栏布局壳子（左侧导航栏 / 中间主面板 / 右侧滑出编辑表单）
        ├── Sidebar/SidebarView.swift      # 主机网格、搜索、可折叠分组与拖放归档
        ├── Hosts/
        │   ├── HostRowView.swift          # 主机卡片（双击连接、悬停编辑、IP 脱敏）
        │   └── HostFormView.swift         # 新增/编辑主机表单
        ├── Keys/KeyManagementView.swift   # SSH 密钥列表、生成弹窗、ssh-agent 增删
        ├── SettingsView.swift             # 语言切换、IP 脱敏、默认终端、主题选择
        ├── TermiusImportView.swift        # Termius ssh:// 分享链接批量导入
        └── AboutView.swift                # 关于弹窗
```

---

## 2. 本地数据持久化路径

| 数据 | 路径 | 说明 |
| :--- | :--- | :--- |
| SSH 主机配置 | `~/.ssh/config` | 权限 `0600`，保存前原子替换并写入 `~/.ssh/config.bak` |
| 分组与折叠状态 | `~/Library/Application Support/SSHVault/groups.json` | 权限 `0600`，按主机 `host` 别名关联 |
| 单主机终端覆写 | `~/Library/Application Support/SSHVault/host_terminal_prefs.json` | 权限 `0600`，按主机 `host` 别名关联 |
| Askpass 脚本 | `~/Library/Application Support/SSHVault/sshvault-askpass.sh` | 权限 `0700`，用于 `ssh-add` 密码弹窗 |
| 偏好设置 | `UserDefaults.standard` | `selectedTheme`、`appLanguage`、`defaultTerminal`、`customTerminalPath`、`maskHostIP`、`ungroupedSectionCollapsed`、`didCreateDefaultHiddenGroup` |

### SSHVault 元数据注释（写入 `~/.ssh/config` 对应 `Host` 块上方）
- `# @label <显示名>`
- `# @icon <SF Symbol 名称>`
- `# @sftppath <初始路径>`
- `# @sshinitpath no`（仅在关闭 SSH 自动 `cd` 时写入）

---

## 3. 开发、编译与签名方案

### 快速开发迭代（推荐）

日常魔改只需编译 `.app` 并跳过耗时的 DMG 打包与 Finder 窗口美化：

```bash
bash scripts/build-app.sh --no-dmg
```

编译完成后重启应用测试：

```bash
killall SSHVault 2>/dev/null; open build/SSHVault.app
```

仅检查编译（不打 `.app` 包）：

```bash
swift build
```

打包完整 `.app` + `.dmg`（发布用）：

```bash
bash scripts/build-app.sh
```

### 本地签名策略（解决每次编译重授 TCC 权限问题）

- macOS 对 ad-hoc 签名（`codesign --sign -`）按二进制 CDHash 记录 TCC 权限（如自动化控制 Ghostty / Terminal / iTerm2），每次重编都会失效并重复弹窗。
- `scripts/build-app.sh` 已配置为**自动查找钥匙串中的有效代码签名证书**（`security find-identity -v -p codesigning`），当前机器会自动匹配本地 `Apple Development` 证书对 `build/SSHVault.app` 签名。
- 只要签名证书和 `Info.plist` 中的 `CFBundleIdentifier`（`com.lzdevs.sshvault`）不变，重编后无需重新授权。
- 如需手动指定证书，可传环境变量：
  ```bash
  CODESIGN_IDENTITY="你的证书名或SHA1" bash scripts/build-app.sh --no-dmg
  ```

### 图标修改与刷新
- 图标不是 SVG/PNG 静态资源，而是由 `scripts/gen-icon.sh` 用 Swift + CoreGraphics 绘制并经 `iconutil` 转为 `build/AppIcon.icns`。
- 改完图标后若 Dock 缓存未刷新，可执行：
  ```bash
  killall SSHVault 2>/dev/null; touch build/SSHVault.app && open build/SSHVault.app
  ```

---

## 4. 关键实现细节与魔改避坑点

### 4.1 `~/.ssh/config` 解析与安全写入
- **禁止丢弃顶部 Preamble**：`SSHConfig.parseWithPreamble` 会保留第一个 `Host` 之前的所有内容（例如 OrbStack 写入的 `Include ~/.orbstack/ssh/config` 或 `Include config.d/...`），序列化时必须传回 `preamble`。
- **支持带 `=` 的值和 Tab 分隔**：`splitDirective` 按 OpenSSH 语法提取首 token 后再判断可选 `=`，避免破坏 `ProxyCommand` / `SetEnv` 等含 `=` 的配置值。
- **注释与消毒**：所有写入的主机字段必须经过 `SSHConfig.sanitizeHost` 过滤控制字符；多行注释每行必须带 `#` 前缀。
- **已知限制（后续魔改可升级）**：`SSHHost.extraOptions` 目前是 `[String: String]`，若单个 `Host` 下需要支持多条同名指令（如多个 `LocalForward`），需改为 `[(key: String, value: String)]`。

### 4.2 终端启动（Ghostty / Terminal / iTerm2）
- **Ghostty（1.3+ / 本机 1.4.0）**：`TerminalService.launchGhostty` 通过 AppleScript (`Ghostty Suite`) 在现有 `front window` 中调用 `new tab in front window with configuration cfg` 开新标签页（无窗口时自动 `new window`），并注入 `TERM=xterm-256color`。若 AppleScript 失败则自动回退到直接拉起 `/Applications/Ghostty.app/Contents/MacOS/ghostty`。
- **回退策略**：首次启动按 `Ghostty -> iTerm2 -> Terminal.app` 自动选定已安装终端；配置的终端缺失时自动回退到系统 `Terminal.app`。
- **已知设计点（魔改参考）**：当前 `TerminalService.connect(to:)` 手动拼接 `ssh -i ... -p ... user@host`，不会自动应用 `~/.ssh/config` 中该 `Host` 下的 `extraOptions`（如 `LocalForward`、`ProxyCommand`）。如果希望完整继承 `~/.ssh/config` 所有高级参数，可将连接命令改为 `ssh <hostAlias>`。

### 4.3 SwiftUI 状态与交互陷阱
- **右侧表单 Identity**：`ContentView` 中的 `HostFormView` 在 `init` 里初始化 `@State`，**必须保留 `.id(host.id)`（编辑态）和 `.id(addHostGroupID)`（新增态）**，否则切换编辑不同主机时会复用旧 `@State` 导致数据互相覆盖。
- **重命名主机别名同步**：分组和终端覆写以 `host.host`（别名）为 key，编辑修改别名时需同步更新 `groups.json` 并清理旧别名的 `TerminalPreferences` 覆写。
- **折叠分组拖放命中**：`SidebarView` 中折叠分组的 `.dropDestination` 依赖固定尺寸槽位（`minHeight: 34`）+ `.contentShape(Rectangle())` 放在 `.dropDestination` 之前 + 用 `.onTapGesture` 代替 `Button` 包裹整行，且 `isTargeted` 状态变化**不可修改 padding/布局尺寸**，否则拖放命中会抖动失效。

### 4.4 进程调用与并发
- `SSHKeyService` 调用 `ssh-keygen` / `ssh-add` 时：
  - 必须先读取 `pipe.fileHandleForReading.readDataToEndOfFile()`，再调用 `process.waitUntilExit()`，防止管道缓冲区满导致死锁。
  - 视图层（`KeyManagementView` / `HostFormView`）须在 `Task.detached` 中调用，避免 `ssh-add` 弹密码框时冻结主线程 UI。

### 4.5 国际化规范
- 新增界面文案统一使用 `L10n.t("English", "中文")`（定义在 `Sources/Localization.swift`），并在需要响应实时切换的 View 中声明 `@ObservedObject private var lm = LanguageManager.shared`。
