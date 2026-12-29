# 时迹 1.3 性能测试

同一台 Apple Silicon Mac，macOS 27.3.1，Swift 6.4.4。数据来自离线合成画面和模拟时间线，未录制真实桌面。下表是新旧版各 6 轮、正反顺序交替运行的中位数。负载和系统缓存会影响结果。

## 图像处理和写入

每轮依次跑静止、混合、动态三组 1440 × 810 图像，每组 96 个采样点。混合组每三帧更新一次，动态组每帧变化。下表从左至右是 1.2 → 1.3。

| 场景 | 主线程计入的 CPU 毫秒/帧 | 进程 CPU 毫秒/帧 | 处理结束时物理占用 MiB |
|---|---:|---:|---:|
| 静止 | 5.32 → 0.40 | 5.32 → 5.84 | 35.4 → 17.7 |
| 混合 | 5.36 → 0.47 | 5.36 → 5.53 | 49.4 → 32.9 |
| 动态 | 8.61 → 0.32 | 8.61 → 8.21 | 49.0 → 33.0 |

- 包含空间检查、光标绘制、JPEG 编码、精确去重和写入。三组分别保存 1、32、96 张图片，均保留 96 条采样记录。两版各组写入的图片总字节数一致。
- 主线程只计同步操作段，排除了等候异步编码的时间。主线程负担降低，但静止、混合场景的进程总 CPU 时间略增。静止场景按 5 秒采样一次折算，差值约为单核的 0.01%。
- 物理占用取测试进程每组结束时的 phys_footprint，包含测试图。没有计入 App 窗口、系统截屏和采样间隔，不能据此推算实际 App 的常驻内存或电池续航。
- 对同一个 libjpeg-turbo 压缩操作，Swift 和 C 调用层做了 20 轮交替测试，中位耗时约 3.37 和 3.36 毫秒。保留 Swift 调度和原有的 C 编码库。

## 暂停和生成回顾

模拟每 5 秒采样一次、连续 8 小时的 5,760 条记录，加一条损坏的索引行。每轮在同一时间线上追加暂停事件并生成 4 次回顾。

| 指标 | 1.2 | 1.3 |
|---|---:|---:|
| 首次生成 CPU 时间 | 37.83 ms | 28.10 ms |
| 第二次生成 CPU 时间 | 36.33 ms | 0.60 ms |
| 第四次生成 CPU 时间 | 35.11 ms | 0.52 ms |
| 测试进程峰值 RSS | 19.72 MiB | 11.22 MiB |

两版生成的回顾逐字节一致。新版分块读取 JSONL，按 15 分钟统计，保留选取中间样本所需的时间和文件名。仅在追加成功后更新缓存。时间线被外部替换或修改后重新读取，结束时清理缓存。首次回顾仍需扫描当天索引。峰值 RSS 与上一表的物理占用是两种不同指标。

## 复现

在仓库根目录执行。脚本在临时目录生成数据，退出后清理。输出顺序为场景、写入 JPEG 字节数、主线程同步操作 CPU 毫秒/帧、进程 CPU 毫秒/帧、经过毫秒/帧、组末物理占用 MiB。回顾测试依次输出序号、CPU 毫秒和进程峰值 RSS MiB。

```sh
(
  set -e
  cd Source
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  swiftc -Osize -whole-module-optimization -D PIPELINE -I Codec Capture.swift Archive.swift Compact.swift Bench/Storage.swift Codec/libturbojpeg.a -o "$tmp/pipeline"
  "$tmp/pipeline"
  swiftc -Osize -whole-module-optimization -I Codec Capture.swift Archive.swift Compact.swift Bench/Review.swift Codec/libturbojpeg.a -o "$tmp/review"
  "$tmp/review"
)
```

要对照 1.2，可将上面两条编译命令中的 Capture.swift、Archive.swift、Compact.swift 换成 1.2 源文件路径，给图像测试加上 `-D BASE`，回顾测试去掉 `archive.releaseCaches()` 这一行。使用同一套 1.3 测试数据。

另运行 `./Source/Bench/验证存储.command` 验证图片和时间线。12 组图片无损优化前后的解码像素一致。系统 OCR 的输出可能波动，测试同时打印识别结果是否一致和复测信息，以像素比较判断图像是否改变。
