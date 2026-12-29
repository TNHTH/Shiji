import AppKit
import ScreenCaptureKit
import ImageIO

struct Problem: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

struct Settings {
    var seconds = 5
    var follow = true
    var width = 1440
    var quality: Double { width == 1280 ? 0.48 : 0.62 }
}

struct Frame {
    let bytes: Data
    let time: Date
    let app: String
    let display: UInt32
    let width, height: Int
    let cursor: CGPoint?
    let idle: Int?
}

func sessionAvailable() -> Bool {
    guard let info = CGSessionCopyCurrentDictionary() as? [String:Any] else { return false }
    return info["CGSSessionScreenIsLocked"] as? Bool != true
        && info["kCGSSessionOnConsoleKey"] as? Bool == true
        && info["kCGSessionLoginDoneKey"] as? Bool == true
        && CGDisplayIsAsleep(CGMainDisplayID()) == 0
}

func jpeg(_ image: CGImage, cursor: CGPoint?, quality: Double) throws -> Data {
    let w = image.width, h = image.height
    var output = image
    // Coordinates in the index are measured from the top left of the saved image.
    if let p = cursor {
        guard let ctx = CGContext(data:nil, width:w, height:h, bitsPerComponent:8, bytesPerRow:0,
              space:CGColorSpace(name:CGColorSpace.sRGB)!, bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw Problem("无法创建图像缓冲区") }
        ctx.draw(image, in:CGRect(x:0,y:0,width:w,height:h))
        let ring = CGRect(x:p.x-15, y:CGFloat(h)-p.y-15, width:30, height:30)
        ctx.setStrokeColor(CGColor(gray:0.06, alpha:0.9))
        ctx.setLineWidth(5); ctx.strokeEllipse(in:ring)
        ctx.setStrokeColor(CGColor(srgbRed:1, green:0.81, blue:0.10, alpha:1))
        ctx.setLineWidth(3); ctx.strokeEllipse(in:ring)
        guard let result = ctx.makeImage() else { throw Problem("无法绘制鼠标位置") }
        output = result
    }
    let data = NSMutableData()
    guard let dst = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil)
    else { throw Problem("无法创建 JPEG") }
    CGImageDestinationAddImage(dst, output, [kCGImageDestinationLossyCompressionQuality:quality] as CFDictionary)
    guard CGImageDestinationFinalize(dst) else { throw Problem("无法压缩截图") }
    return data as Data
}

// A serial worker keeps bitmap drawing and entropy coding off the main actor.
// Never enqueue the next sample until the previous one is committed.
actor ImageWorker {
    func render(_ image:CGImage, cursor:CGPoint?, quality:Double) throws -> Data {
        try Task.checkCancellation()
        return try autoreleasepool {try jpeg(image,cursor:cursor,quality:quality)}
    }
    func compact(_ bytes:Data) throws -> Data {
        try Task.checkCancellation()
        return autoreleasepool {CompactJPEG.encode(bytes)}
    }
}

@MainActor final class Camera {
    let worker=ImageWorker()
    private var displays: [SCDisplay]?
    private(set) var generation = 0
    func invalidate() { generation += 1; displays = nil }

    func take(_ settings: Settings) async throws -> Frame {
        guard sessionAvailable() else { throw Problem("屏幕不可用，已暂停") }
        let original = generation
        if displays == nil {
            let screens = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly:true)
            guard generation == original else { throw Problem("显示器已变化") }
            displays = screens.displays
        }
        try Task.checkCancellation()
        guard let displays, !displays.isEmpty else { throw Problem("没有可用显示器") }
        func pointer() -> CGPoint? { CGEvent(source:nil)?.location }
        let start = pointer()
        let target = settings.follow ? displays.first { d in
            start.map { CGDisplayBounds(d.displayID).contains($0) } ?? false
        } : nil
        guard let d = target ?? displays.first(where:{$0.displayID == CGMainDisplayID()})
        else { invalidate(); throw Problem("未找到主显示器") }
        let bounds = CGDisplayBounds(d.displayID)
        guard bounds.width > 0, bounds.height > 0 else { throw Problem("显示器尺寸无效") }
        let filter = SCContentFilter(display:d, excludingWindows:[])
        let config = SCStreamConfiguration()
        config.width = min(settings.width, CGDisplayPixelsWide(d.displayID))
        config.height = max(1,Int((Double(config.width)*bounds.height/bounds.width).rounded()))
        config.showsCursor = true
        config.capturesAudio = false
        let front = NSWorkspace.shared.frontmostApplication?.localizedName ?? "未知"
        let time = Date()
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType:CGEventType(rawValue:UInt32.max)!)
        let image = try await SCScreenshotManager.captureImage(contentFilter:filter, configuration:config)
        try Task.checkCancellation()
        guard generation == original, sessionAvailable() else {throw Problem("显示状态已变化，已暂停")}
        let end = pointer()
        // Keep the ring close to the OS cursor. Very fast motion can move it between samples.
        let sample = (end.map { bounds.contains($0) } == true) ? end : start
        let point = sample.flatMap { p -> CGPoint? in
            guard bounds.contains(p) else { return nil }
            return CGPoint(x:floor((p.x-bounds.minX)*CGFloat(image.width)/bounds.width),
                           y:floor((p.y-bounds.minY)*CGFloat(image.height)/bounds.height))
        }
        let data = try await worker.render(image,cursor:point,quality:settings.quality)
        try Task.checkCancellation()
        guard generation == original else {throw Problem("显示器已变化")}
        return Frame(bytes:data, time:time, app:front, display:d.displayID, width:image.width,
                     height:image.height, cursor:point, idle:idle.isFinite && idle >= 0 && idle < 864000 ? Int(idle) : nil)
    }
}
