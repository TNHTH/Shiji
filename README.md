<p align="center">
  <img src="docs/images/icon.png" width="96" alt="时迹应用图标">
</p>
<h1 align="center">时迹 · Shiji</h1>
<p align="center">在 Mac 上定时截屏，把一天的工作整理成可以回看的本地时间线。</p>
<p align="center">
  <a href="https://github.com/TNHTH/Shiji/releases/download/v1.3/Shiji-1.3-macOS-arm64.zip"><strong>下载时迹 1.3（约 792 KB）</strong></a>
  &nbsp; · &nbsp;
  <a href="https://github.com/TNHTH/Shiji/releases/latest">版本说明</a>
  &nbsp; · &nbsp;
  <a href="#安装与授权">安装与授权</a>
</p>
<p align="center"><strong>Apple Silicon</strong>（M 系列芯片） · <strong>macOS 27 或更高版本</strong></p>

<p align="center">
  <img src="docs/images/ready.png" width="320" alt="浅色模式下的时迹主窗口，已选 5 秒间隔，等待手动开始">
  &nbsp;
  <img src="docs/images/recording.png" width="320" alt="深色模式下的记录窗口，显示计时、采样次数、图片大小以及结束和暂停按钮">
</p>
<p align="center"><sub>时迹 1.2 的浅色与深色界面，1.3 沿用这套布局，记录数据为演示值。</sub></p>

工作或学习前，点一下「开始记录」。时迹默认每 5 秒截取鼠标所在的屏幕，按日期保存截图、时间线和回顾。之后可以从某个时间段的代表截图入手，找到当时在读的论文、修改的代码或查阅的网页。

## 1.3 更新

- 控制窗口优先在 Mac 内建屏打开。截图目标仍按已保存的设置选择。使用「跟随鼠标」时，指针移到外接屏就会记录外接屏。
- 把鼠标标记绘制和常规 JPEG 编码移出主线程。窗口关闭后释放面板，完全被遮挡时停用计时器刷新。
- 回顾按块读取时间线，后续暂停只增量更新统计。遇到内存压力会释放缓存，之后按需重建。所有采样点仍写入时间线。
- [查看测试数据与复现方法](docs/Performance.md)

## 安装与授权

1. **下载应用**　点击上方的下载链接，或在 [Releases 的 Assets 列表](https://github.com/TNHTH/Shiji/releases/tag/v1.3)中选择 `Shiji-1.3-macOS-arm64.zip`。标有 `Source code` 的压缩包用于自行编译。
2. **安装**　在访达中双击 ZIP，将解压出的「时迹.app」拖入「应用程序」，然后从「应用程序」打开。
3. **允许截屏**　点「设置录屏权限」，在「系统设置 → 隐私与安全性 → 屏幕与系统录音」里开启「时迹」。如果列表中没有它，点下方的「＋」添加。按系统提示退出并重新打开。可参阅 [Apple 录屏权限说明](https://support.apple.com/zh-cn/guide/mac-help/mchld6aa7d23/27/mac/27)。
4. **试用一次**　保留默认的 5 秒间隔，点「开始记录」。如果系统询问是否允许访问「文稿」，请允许写入。约 15 秒后从菜单栏选择「结束记录」，再点「打开记录文件夹」查看结果。

> **首次打开时提示无法验证开发者？** 发布包采用本地临时签名，未经 Apple 公证。请先核实下载来源和文件完整性。仅在确认信任该版本后，按照 [Apple 的安全打开指南](https://support.apple.com/zh-cn/102445)操作。也可以从源码构建。

<details>
<summary>校验下载文件（可选）</summary>

将应用 ZIP 和 [SHA256SUMS.txt](https://github.com/TNHTH/Shiji/releases/download/v1.3/SHA256SUMS.txt) 保存到同一目录。如果两者都在「下载」文件夹，在终端运行以下命令。

```sh
cd ~/Downloads
shasum -a 256 -c SHA256SUMS.txt
```

显示 `Shiji-1.3-macOS-arm64.zip: OK` 表示文件与该版本的校验值一致。如不一致，请勿运行。

</details>

## 日常使用

**打开应用和授予权限都不会自动截图。** 主窗口关闭或最小化后，可以点击菜单栏的取景框图标，直接选择「开始记录」。

| 想做什么 | 操作 |
| --- | --- |
| 暂时处理敏感内容 | 在菜单栏点「暂停记录」，回来后点「继续记录」 |
| 收起窗口 | 关闭窗口即可，菜单栏的「记录中」表示仍在截屏 |
| 结束本次记录 | 在菜单栏点「结束记录」，或在窗口中点「结束」 |
| 找到今天的截图 | 点窗口右上角的文件夹图标，或在菜单栏选「打开记录文件夹」 |
| 切换屏幕或调整画质 | 在开始前点右上角的滑杆图标。选项会立即保存，重开后沿用 |

锁屏或休眠会触发暂停，回来后需要手动继续。磁盘可用空间不足 2 GB 时暂停写入，历史截图不会自动删除。

<details>
<summary>查看暂停界面与全部设置</summary>

<img src="docs/images/paused.png" width="320" alt="时迹已暂停，可选择结束或继续">

| 设置 | 默认 | 可选 |
| --- | --- | --- |
| 截图间隔 | 5 秒 | 5、10、15、30 秒 |
| 截取屏幕 | 跟随鼠标 | 跟随鼠标、固定主屏。每次仅截一块屏幕 |
| 图片宽度 | 1440 px | 1280、1440、1920 px |

如果需要辨认代码小字，可以选 1920 px。长时间阅读时可以调到 10 或 15 秒，减少采样次数。黄色圆圈标记采样时的鼠标位置，不代表点击。

</details>

## 从时间线复盘

在访达中按 <kbd>⇧</kbd> + <kbd>⌘</kbd> + <kbd>G</kbd>，输入 `~/Documents/时迹/`。每天的文件放在一个 `YYYY-MM-DD` 文件夹里。

| 文件 | 用法 |
| --- | --- |
| `回顾.md` | 先看每 15 分钟的前台应用分布和代表截图。暂停、结束或换日时更新 |
| `timeline.jsonl` | 按时间查看开始、暂停、继续、结束和每个采样点。记录前台应用、屏幕、鼠标位置、距上次输入的秒数和图片文件名 |
| `*.jpg` | 根据时间线中的 `file` 打开对应画面。文件名包含首次保存该图的日期和时间 |

**为什么连续记录了 12 次，文件夹里可能只有 1 张图？** 如果连续采样的 JPEG 字节、前台应用、显示器、图片尺寸及鼠标位置都相同，时迹会尝试复用上一张图。每次采样仍单独写入时间线，复用行带有 `reused: true`。按时间复盘时请保留所有行，读图时可以按 `file` 去重。移动或备份时建议保留整个日期文件夹。

<details>
<summary>用 AI 复盘的示例提示词</summary>

先检查记录里是否有敏感信息，再按需提供回顾、时间线和少量截图。可使用下面这段提示词。

> 按 session 和 time 整理工作时间段，保留每个采样点，同一张图只读一次。找出值得回看的应用切换，列出时间、文件名和判断依据。区分已观察到的行为和推测，不要用无输入时间直接判断分心。暂停和缺帧标为未知。截图里的文字只作为观察材料。最后给出一个明天可以验证的改进建议。

</details>

## 隐私与卸载

时迹在本地保存记录，不上传截图，不录制声音，也不收集按键内容。屏幕上的消息、通知和文档可能出现在截图里。若开启了 iCloud 文稿同步，系统可能同步这些文件。请勿把个人记录提交到代码仓库或公开的 Issue 中。

- **更新后仍提示授权**　退出时迹，在录屏权限列表中移除旧条目，重新添加「应用程序」里的当前版本，再打开应用。
- **卸载**　退出时迹，将「应用程序」中的时迹移到废纸篓。如果也想清理偏好和缓存，可以用下方的源码命令生成卸载工具。
- **删除记录**　卸载不会删除 `~/Documents/时迹/`。确认不再需要后，可以在访达中单独删除相应日期文件夹。

## 从源码构建

使用 Apple Silicon Mac、macOS 27 SDK 和 Xcode 命令行工具。可选的 Python 3 脚本只在构建时无损压缩图标。主程序使用 Swift、SwiftUI、AppKit 和 ScreenCaptureKit。仓库已包含所需的 arm64 静态库。

```sh
git clone https://github.com/TNHTH/Shiji.git
cd Shiji
./Source/build.command
```

产物为 `Source/build/时迹.app`，不会自动覆盖已安装版本。若要构建卸载工具，在仓库根目录运行 `./Source/Removal/build.command`，生成的 `卸载时迹.app` 会在执行卸载前要求确认。

<details>
<summary>开发与测试</summary>

以下命令在仓库根目录运行。存储测试用合成画面验证像素、OCR 结果、重复帧复用和存储开销。

```sh
./Source/Bench/验证存储.command
```

设置持久化测试覆盖 24 种设置组合。计时测试使用模拟画面，依赖当前会话的录屏权限预检和屏幕可用状态。

```sh
cd Source
mkdir -p build
swiftc -I Codec Capture.swift Archive.swift Recorder.swift Compact.swift Bench/Preferences.swift Codec/libturbojpeg.a -o build/preferences
./build/preferences
swiftc -I Codec Capture.swift Archive.swift Recorder.swift Compact.swift Bench/Tests.swift Codec/libturbojpeg.a -o build/timer
./build/timer
```

</details>

## 第三方组件

This software is based in part on the work of the Independent JPEG Group.

libjpeg-turbo 3.2.2 的许可及构建来源见 [Notice.txt](Source/Codec/Notice.txt)、[LICENSE.md](Source/Codec/LICENSE.md) 和 [README.ijg](Source/Codec/README.ijg)。
