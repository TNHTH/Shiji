import AppKit
import ImageIO

@main struct Tests {
 @MainActor static func main() async {
    do {try await exercise()} catch {print("FAIL",error.localizedDescription); exit(1)}
 }
 static func expect(_ passed:Bool,line:Int = #line) throws {
    guard passed else {throw Problem("Check failed on line \(line)")}
 }
 @MainActor static func exercise() async throws {
    let fm = FileManager.default
    let tmp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? fm.removeItem(at:tmp)}
    let a = Archive(root:tmp)
    guard let ctx = CGContext(data:nil,width:1440,height:810,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue), let prefs = UserDefaults(suiteName:tmp.lastPathComponent) else {throw Problem("Setup failed")}
    defer {prefs.removePersistentDomain(forName:tmp.lastPathComponent)}
    ctx.setFillColor(CGColor(gray:0.9,alpha:1));ctx.fill(CGRect(x:0,y:0,width:1440,height:810))
    let point = CGPoint(x:973,y:200)
    guard let source = ctx.makeImage() else {throw Problem("Synthetic frame failed")}
    let jpg = try jpeg(source,cursor:point,quality:0.62)
    func fake(_ time: Date) -> Frame {
        Frame(bytes:jpg,time:time,app:"Test | 模拟",display:1,width:1440,height:810,cursor:point,idle:67)
    }
    let start = Calendar.current.startOfDay(for:Date())
    let before = start.addingTimeInterval(-1)
    let settings = Settings()
    for t in [before,start,start] {
        guard let url = try a.save(event:"frame",session:"test",settings:settings,frame:fake(t))?.url else {throw Problem("No file")}
        guard let src=CGImageSourceCreateWithURL(url as CFURL,nil),let image = CGImageSourceCreateImageAtIndex(src,0,nil) else {throw Problem("Bad JPEG")}
        try expect(image.width==1440 && image.height==810)
    }
    try expect(a.folder(before) != a.folder(start))
    let files = try fm.contentsOfDirectory(atPath:a.folder(start).path)
    try expect(files.filter{$0.hasSuffix(".jpg")}.count==1)
    let review = try String(contentsOf:a.summarize(a.folder(start)),encoding:.utf8)
    try expect(review.contains("00:00 | 2") && review.contains("模拟 × 2"))
    print("PASS midnight, duplicate timestamps, JPEG decoding and daily summary")
    guard CGPreflightScreenCaptureAccess() else {throw Problem("Missing permission, no prompt requested")}
    let recorder = Recorder(archive:a,preferences:prefs)
    recorder.settings = Settings()
    recorder.source = { _ in fake(Date()) }
    recorder.start()
    try await Task.sleep(for:.seconds(6.5))
    let stored=CompactJPEG.encode(jpg)
    try expect(recorder.bytes == stored.count)
    recorder.pause()
    try expect(recorder.count==2 && recorder.mode == .paused)
    try await Task.sleep(for:.seconds(5.5))
    try expect(recorder.count==2)
    recorder.start()
    try await Task.sleep(for:.seconds(1.1))
    recorder.stop()
    try expect(recorder.count==3 && recorder.mode == .ready)
    try expect(recorder.bytes == stored.count*2)
    let json = try Data(contentsOf:a.folder(Date()).appendingPathComponent("timeline.jsonl"))
    let events = try json.split(separator:10).map{try JSONDecoder().decode(Entry.self,from:Data($0))}
    try expect(events.suffix(7).map{$0.event}==["start","frame","frame","pause","resume","frame","stop"])
    print("PASS timer pause resume stop + JSONL event order")
    recorder.source = { _ in try? await Task.sleep(for:.seconds(2)); return fake(Date()) }
    recorder.start()
    try await Task.sleep(for:.seconds(1))
    recorder.pause("锁屏通知模拟")
    try await Task.sleep(for:.seconds(0.25))
    try expect(recorder.count==0)
    recorder.stop()
    recorder.source = { _ in throw Problem("模拟错误") }
    recorder.start()
    try await Task.sleep(for:.seconds(1.25))
    try expect(recorder.mode == .paused && recorder.warning && recorder.count==0)
    recorder.stop()
    print("PASS cancelled in-flight frame + error pause")
 }
}
