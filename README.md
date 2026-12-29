# 时迹 · Shiji

一款用于个人工作复盘的 macOS 菜单栏应用。手动开始后，每隔一段时间保存一张截图，并按天生成可供 AI 分析的时间线。

**当前版本 1.2** · Apple Silicon · macOS 27 或更高版本 · Swift、AppKit、SwiftUI 和 ScreenCaptureKit

## 安装与使用

1. 从 [Releases](https://github.com/TNHTH/Shiji/releases/latest) 下载 `Shiji-1.2-macOS-arm64.zip`，解压后把「时迹」拖到「应用程序」文件夹。
2. 首次使用时在「系统设置 → 隐私与安全性 → 屏幕与系统录音」中允许时迹。如果 macOS 提示重新启动应用，照提示操作。授权本身不会启动记录。
3. 在窗口或菜单栏取景框图标里点「开始记录」。显示「记录中」时，可从菜单栏暂停、继续或结束。关闭窗口后仍会继续记录。锁屏或休眠会触发暂停。
4. 点文件夹图标查看当天的记录。退出再打开会保留设置，仍需手动开始。

本仓库提供个人本机使用的临时签名版本，未经 Apple 公证。重新编译后 macOS 可能需要重新授权。若开关已开但应用仍显示未授权，可退出时迹，在录屏列表中移除旧条目，重新添加当前版本。

| 设置 | 默认 | 可选 |
| --- | --- | --- |
| 采样间隔 | 5 秒 | 5、10、15、30 秒 |
| 显示器 | 跟随鼠标 | 跟随鼠标、固定主屏，每次仅截一块屏幕 |
| 截图宽度 | 1440 px | 1280、1440、1920 px |

## 记录与复盘

按本地日期保存到 `~/Documents/时迹/YYYY-MM-DD/`。磁盘可用空间低于 2 GB 时暂停，不会自动删除历史截图。

- **JPEG** 保存屏幕画面，黄圈标注鼠标位置。JPEG 编码后再优化熵编码，文件没有变小时沿用原 JPEG。
- **timeline.jsonl** 逐行记录开始、暂停、继续、结束和各采样点。同一会话中，连续采样的 JPEG 字节、前台应用、屏幕、尺寸及鼠标位置都一致时可复用上一张图，标记为 `reused: true`。每个采样点仍保留时间和距上次输入的秒数。
- **回顾.md** 按 15 分钟汇总，暂停、结束和日期变化时更新。

复盘时先按 `session` 和 `time` 读取完整时间线，再按 `file` 去重选择图片。不要通过照片张数推断时长。无输入也可能意味着阅读或思考，切换窗口也可能是同一任务的一部分。

应用不上传记录，不采集声音或按键内容。通知、聊天和其他敏感信息可能出现在画面里，涉及隐私时请先暂停。若已启用文稿同步，系统可能同步记录文件。请将记录目录与源码仓库分开。

## 从源码构建

使用 macOS 27 SDK 和 Xcode 命令行工具。在仓库根目录运行以下命令，构建过程不会覆盖已安装版本。

```sh
./Source/build.command
```

产物为 `Source/build/时迹.app`。可向脚本传入一个绝对路径指定输出目录。应用静态链接随仓库提供的 arm64 版 libjpeg-turbo，无需额外安装运行时。

### 测试

使用合成画面检查像素、OCR 结果、重复帧复用和存储开销，无需录制个人桌面。

```sh
./Source/Bench/验证存储.command
```

在 `Source` 目录下运行以下命令验证设置持久化。计时测试使用模拟画面，依赖当前会话的录屏权限预检和屏幕可用状态。

```sh
cd Source
mkdir -p build
swiftc -I Codec Capture.swift Archive.swift Recorder.swift Compact.swift Bench/Preferences.swift Codec/libturbojpeg.a -o build/preferences
./build/preferences
swiftc -I Codec Capture.swift Archive.swift Recorder.swift Compact.swift Bench/Tests.swift Codec/libturbojpeg.a -o build/timer
./build/timer
```

## 卸载

退出后将「应用程序」里的时迹移到废纸篓即可。若也想移除偏好设置与缓存，可在仓库根目录运行 `./Source/Removal/build.command` 编译卸载工具，打开生成的「卸载时迹.app」并确认。两种方式都会保留文稿中的记录。

## 第三方组件

This software is based in part on the work of the Independent JPEG Group.

libjpeg-turbo 3.2.2 的许可和构建来源见 [Notice.txt](Source/Codec/Notice.txt)、[LICENSE.md](Source/Codec/LICENSE.md) 和 [README.ijg](Source/Codec/README.ijg)。
