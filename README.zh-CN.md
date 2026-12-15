<p align="center">
  <img src="docs/hero-banner.jpg" alt="AgyContextHUD 封面图" width="100%" />
</p>

<h1 align="center">AgyContextHUD</h1>

<p align="center">
  <strong>面向 macOS 的极简 Antigravity 上下文占用监控悬浮窗</strong><br/>
  纯 SwiftUI + AppKit 原生编写 · 零第三方依赖 · 仅只读解析本地日志 · 多屏自动跟随
</p>

<p align="center">
  <a href="https://github.com/zhangliangyu350/agy-context-hud/releases"><img src="https://img.shields.io/github/v/release/zhangliangyu350/agy-context-hud?style=flat-square&color=18191D" alt="Release"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-18191D?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-5%20%7C%20SwiftUI%20%2B%20AppKit-18191D?style=flat-square&logo=swift&logoColor=white" alt="Swift">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-18191D?style=flat-square" alt="MIT License"></a>
</p>

<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong>
</p>

---

## 为什么做这个工具？

在 Antigravity 里进行长会话开发时，上下文经常在不知不觉中逼近 `512k` 自动压缩线；一旦反复压缩或压缩后底噪居高不下，回答质量和稳定性都会明显下降。

**AgyContextHUD** 是一个独立的 macOS 伴生悬浮工具，不抢窗口焦点、不占 Dock、无需申请录屏或辅助功能权限，让你随时一眼掌握当前会话的上下文占用、压缩次数与健康状态。

---

## 效果预览

<p align="center">
  <img src="docs/theme-showcase.jpg" alt="浅色与深色双主题对比" width="100%" />
</p>

<p align="center">
  <img src="docs/features-overview.jpg" alt="多屏自动跟随与原地展开详情卡" width="100%" />
</p>

---

## 核心特性

- **极简 28px 半透明悬浮胶囊**
  - 实时展示当前会话用量（如 `● 132k / 512k · 26% CP1`）。
  - 静置 `78%` 半透明、悬停 `100%` 清晰，采用 `nonactivatingPanel` 绝不抢占当前编辑焦点。
- **点击原地无缝展开详情卡**
  - 点胶囊即可从同一角落展开可拖动详情卡，收起自动回归胶囊。
  - 进度条直观标出 `220k` 提醒线、`350k` 警戒线与 `512k` 上限；下方展示 **峰值**、**压缩次数（CP）** 与 **压缩后底噪**。
  - 列出最近 6 条未归档活跃会话：展开期间可点击任意行预览其上下文详情，收起或切会话后自动回切当前 Antigravity 会话。
- **双屏 / 多屏按屏幕自动跟随（零权限弹窗）**
  - 通过 `CGWindowListCopyWindowInfo` 自动检测当前最前 Antigravity 窗口（或「全桌面」模式下当前前台应用）落在哪块屏，无需录屏/辅助功能权限。
  - 按**相对屏幕四角边距**记忆位置，不同分辨率屏幕间切换自然贴角，并自动适配显示器热插拔与排列变更。
- **精准只读解析本地会话**
  - 仅只读扫描 `~/.gemini/{antigravity,antigravity-ide,antigravity-cli}/brain/*/.system_generated/logs/transcript.jsonl` 与 `annotations/*.pbtxt`。
  - 严格按 `last_user_view_time` 跟随 Antigravity 左侧点击切会话，自动过滤已归档会话、支持 rewind 去重，并在刚 `/compact` 后按 Checkpoint 大小估算 `~XXk`。
- **克制的外观与控制**
  - 自适应浅色冷白（`#FFFFFF`）与深色中性（`#1B1C1F`）主题，底部提供 `仅 AGY ✓ / 全桌面` 切换、一键 `复位` 到当前活跃屏右上角与 `退出`。

---

## 安装与运行

### 方式一：直接下载预编译版本（推荐）

前往 [**GitHub Releases**](https://github.com/zhangliangyu350/agy-context-hud/releases) 下载最新的 Universal（同时支持 Apple Silicon 与 Intel Mac）压缩包：

1. 解压 `AgyContextHUD-v2.0.0-universal.zip`，将 `AgyContextHUD.app` 拖入 `/Applications`。
2. 由于未购买 Apple Developer 签名，首次打开前执行一次去隔离命令（或右键 → **打开**）：
   ```bash
   xattr -dr com.apple.quarantine /Applications/AgyContextHUD.app
   open /Applications/AgyContextHUD.app
   ```

### 方式二：从源码一键编译

环境要求：**macOS 14+** 与 **Xcode Command Line Tools**（提供 `swiftc`），零第三方依赖：

```bash
git clone https://github.com/zhangliangyu350/agy-context-hud.git
cd agy-context-hud
./build.sh
open -n ./AgyContextHUD.app
```

可选：在终端自检本地会话解析结果：

```bash
./AgyContextHUD.app/Contents/MacOS/AgyContextHUD --selftest
```

---

## 项目结构

```text
.
├── Sources/
│   ├── TranscriptAnalyzer.swift   # 本地会话日志与标注只读解析、健康度计算
│   ├── HUDViews.swift             # 自适应主题、状态存储、悬浮胶囊与详情卡 SwiftUI 视图
│   ├── PanelHosting.swift         # 无焦点悬浮面板与点击/拖拽区分宿主视图
│   ├── DisplayLocator.swift       # 多屏活跃窗口定位与相对四角锚点持久化
│   └── main.swift                 # AppDelegate 生命周期编排、定时刷新与程序入口
├── docs/                          # README 视觉展示素材
├── build.sh                       # 使用 swiftc 一键编译打包 AgyContextHUD.app
├── README.md                      # 英文说明文档
├── README.zh-CN.md                # 简体中文说明文档
└── LICENSE                        # MIT 开源协议
```

---

## 隐私与安全

- **100% 本地只读**：仅读取 `~/.gemini/` 下的 Antigravity 会话日志与标注，绝不修改任何文件，无网络请求，无埋点统计。
- **零系统敏感权限**：无需申请辅助功能、输入监控或录屏权限。

---

## 开源协议

[MIT](LICENSE) © 2026 zhangliangyu350
