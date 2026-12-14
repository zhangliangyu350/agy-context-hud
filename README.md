# AgyContextHUD

面向 macOS 的极简 Antigravity 上下文占用监控悬浮窗。纯 SwiftUI + AppKit 实现，零第三方依赖，仅只读解析本地会话日志。

## 功能特性

- **轻量悬浮胶囊**：`28px` 半透明胶囊实时显示当前会话上下文用量（例如 `● 110k / 512k · 21% CP1`），静置半透明（78%）、鼠标悬停 100% 清晰，支持自由拖拽、相对角落记忆与多屏自动跟随。
- **原地展开详情卡**：点击胶囊原地无缝展开为可拖动详情卡，展示：
  - 实时进度条（标注 `220k` 提醒线、`350k` 警戒线与 `512k` 上限）
  - 峰值上下文、压缩次数（CP）、压缩后底噪
  - 健康状态与交接/压缩建议条
  - 最近 6 条未归档活跃会话（展开期间可点击预览任意会话详情，收起自动回切当前会话）
- **精准只读解析**：
  - 扫描 `~/.gemini/{antigravity,antigravity-ide,antigravity-cli}/brain/*/.system_generated/logs/transcript.jsonl` 与 `annotations/*.pbtxt`
  - 严格按 `last_user_view_time` 自动跟随 Antigravity 当前打开的会话，自动过滤已归档会话
  - 支持 rewind 去重；刚完成 `/compact` 尚未发起下一轮回复时，自动基于 Checkpoint 大小估算 `~XXk`
- **克制的外观与控制**：自适应浅色冷白 / 深色中性主题，底部提供 `仅 AGY ✓ / 全桌面` 显示模式切换、右上角一键 `复位` 与 `退出`。

## 环境要求

- macOS 14+
- Xcode Command Line Tools（提供 `swiftc`）

## 构建与运行

```bash
./build.sh
open -n ./AgyContextHUD.app
```

可选：命令行自检最近会话解析结果：

```bash
./AgyContextHUD.app/Contents/MacOS/AgyContextHUD --selftest
```

## 项目结构

```text
.
├── Sources/
│   ├── TranscriptAnalyzer.swift   # 本地会话日志与标注只读解析、健康度计算
│   └── main.swift                 # SwiftUI + AppKit 悬浮胶囊与详情卡界面
└── build.sh                       # 使用 swiftc 编译打包 AgyContextHUD.app
```
