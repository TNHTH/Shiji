import Foundation
import Darwin
@main struct Review {
 static func main() throws {
    let fm=FileManager.default
    let root=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? fm.removeItem(at:root)}
    let archive=Archive(root:root)
    let day=Calendar.current.startOfDay(for:Date(timeIntervalSince1970:1735360000))
    let dir=archive.folder(day)
    try fm.createDirectory(at:dir,withIntermediateDirectories:true)
    let log=dir.appendingPathComponent("timeline.jsonl")
    let encoder=JSONEncoder()
    let stamp=ISO8601DateFormatter()
    stamp.timeZone = .current
    stamp.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
    var data=Data()
    let session=UUID().uuidString
    for i in 0..<5760 {
        let t=stamp.string(from:day.addingTimeInterval(Double(i*5)))
        var e=Entry(time:t,event:"frame",session:session,interval_s:5)
        e.file="sample-\(i/2)-1234-8888.jpg"; e.app="App-\(i%7)"; e.idle_s=i%120; e.bytes=80000; e.width=1440; e.height=810; e.cursor_x=i; e.cursor_y=i; e.display_id=2;e.reused=i%2==1 ? true:nil
        data.append(try encoder.encode(e));data.append(10)
    }
    try data.write(to:log)
    data=Data()
    try Data("bad row\n".utf8).appendTo(log)
    var last=Data()
    for i in 0...3 {
        let start=clock()
        let out=try autoreleasepool { () throws -> URL in
            _=try archive.save(event:"pause",session:session,settings:Settings(),date:day)
            return try archive.summarize(dir)
        }
        let ms=Double(clock()-start)/Double(CLOCKS_PER_SEC)*1000
        var usage=rusage();getrusage(RUSAGE_SELF,&usage)
        print("review",i,ms,Double(usage.ru_maxrss)/1048576)
        let output=try Data(contentsOf:out)
        if i>0 && last != output {throw Problem("Summary changed on pause")}
        last=output
    }
    guard let text=String(data:last,encoding:.utf8), text.contains("5760 个采样点，写入 2880 张"),
          text.contains("有 1 条索引不完整"),text.contains("sample-45-1234-8888.jpg") else {throw Problem("Invalid summary")}
    let frame=Frame(bytes:Data([1,2,3]),time:day,app:"Fixture",display:1,width:1,height:1,cursor:nil,idle:0)
    _=try archive.save(event:"frame",session:session,settings:Settings(),frame:frame)
    let url=try archive.summarize(dir)
    let updated=try Data(contentsOf:url)
    guard String(decoding:updated,as:UTF8.self).contains("5761 个采样点") else {throw Problem("Missing append")}
    archive.releaseCaches()
    guard try Data(contentsOf:archive.summarize(dir))==updated else {throw Problem("Cache mismatch")}
    let replacement=try String(contentsOf:log,encoding:.utf8).replacingOccurrences(of:"Fixture",with:"Changed")
    try replacement.write(to:log,atomically:true,encoding:.utf8)
    let rebuilt=try String(contentsOf:archive.summarize(dir),encoding:.utf8)
    guard rebuilt.contains("Changed × 1"),!rebuilt.contains("Fixture × 1") else {throw Problem("Replacement missed")}
    print("PASS 5760 frames, partial row, append, eviction and same-size replacement")
 }
}
extension Data {
 func appendTo(_ url:URL) throws {
    let h=try FileHandle(forWritingTo:url);defer {try? h.close()}
    try h.seekToEnd();try h.write(contentsOf:self)
 }
}
