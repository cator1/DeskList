# DeskList

一款贴在 macOS 桌面边缘的待办清单。鼠标移到拉手上就能查看任务，移开约 5 秒后自动收起。有紧急任务时，清单会保持展开，直到你手动收起。

使用 SwiftUI 和 AppKit 开发。任务、草稿和历史备份只存放在本机，无需注册账号。

## 下载安装

**[下载 DeskList 1.2.0 通用版（ZIP）](https://github.com/cator1/DeskList/releases/download/v1.2.0/DeskList-1.2.0-macOS-universal.zip)** · [版本说明与 SHA-256 校验文件](https://github.com/cator1/DeskList/releases/tag/v1.2.0)

适用于 macOS 15 及以上版本，包含 Apple 芯片和 Intel 两种架构。无需安装 Xcode。

1. 解压 ZIP，将 `DeskList.app` 拖到「应用程序」。更新前请先从菜单栏退出旧版。
2. 从「应用程序」打开 DeskList。需要登录时自动启动，可在「系统设置 → 通用 → 登录项与扩展」中添加。

此版本使用本地临时签名，未使用 Developer ID 签名，未经 Apple 公证。macOS 可能阻止首次打开。请先核对来源和校验值，并阅读 [Apple 关于安全打开 App 的说明](https://support.apple.com/zh-cn/102445)。

## 从源码构建

在 Apple Silicon Mac、macOS 26 和 Xcode Command Line Tools 的 Swift 6.3 环境下完成测试。构建脚本使用 Swift 5 语言模式，无需下载第三方依赖。

在仓库根目录运行以下命令。

```sh
./Scripts/build.sh test
./Scripts/build.sh
open .build/DeskList.app
```

构建产物使用本地临时签名。可将 `.build/DeskList.app` 复制到 `~/Applications/`，再从 macOS「系统设置 → 通用 → 登录项与扩展」选择是否登录时打开。更新前请从菜单栏正常退出旧版，避免同时运行两个副本。

可选运行 `./Scripts/build.sh benchmark`，用临时生成的任务测试布局与保存耗时。详见[性能复测说明](Tests/Performance/README.md)。

## 使用清单

点击右下角「新建」填写标题，截止时间和详情选填。点击详情前的虚线圆点，即可将任务标为紧急。点击分栏筛选，再点一次回到全部事项。

| 分栏 | 判定规则 |
| --- | --- |
| 🔴 Rush · 别睡了 | 已逾期、手动标红，或在当前时间加 24 小时所在日期结束前截止 |
| 🟠 Working · 该动了 | 超出 Rush 范围，且在下周同一时刻所在日期结束前截止 |
| 🟢 Future Work · 再躺会 | 更晚截止，或无截止时间且未手动标红 |

- 标题旁的数字显示全部未完成任务数。有 Rush 任务时徽章变为暗红色，切换分栏不影响总数。
- 拖动标题移动清单，拖动六点手柄调整组内顺序。
- 展开任务编辑详情。可直接粘贴网页链接，文件或文件夹路径请单独放一行。
- 勾选完成后可以撤销，也可以从底部「已完成」恢复任务。
- 删除单条任务后，5 秒内可在底部撤销。之后仍可通过菜单栏「最近删除」找回，保留期为 30 天。
- 点菜单栏清单图标可切换置顶、锁定或解锁高度、恢复默认排序。「重置位置」会将清单移到主屏幕右上角。

## 本地数据与恢复

数据文件为 `~/Library/Application Support/DeskList/tasks.json`。文本输入停顿 350 毫秒后保存，结构变更立即排队写入。异常退出时可能丢失尚未写入的文字。

菜单栏提供「最近删除」和「数据管理」。默认保留 30 天删除记录、5 个历史快照和最近 7 天的每日备份。备份与主文件位于同一台电脑，均未加密。迁移或降级前请先导出 JSON，并检查目标版本兼容性。

[备份与恢复说明](RECOVERY.md) · [更新记录](CHANGELOG.md)

## 项目结构

| 目录 | 内容 |
| --- | --- |
| `Sources/App` | 进程入口、窗口、菜单与系统事件 |
| `Sources/Models` | 任务、紧急程度、时间和拖动计算 |
| `Sources/Services` | 存储、备份校验、恢复和链接 |
| `Sources/Views` | 桌面卡片、任务行、侧边拉手和恢复窗口 |
| `Tests` | 使用临时数据的回归测试 |
| `Resources` · `Scripts` | 应用元数据与构建脚本 |
