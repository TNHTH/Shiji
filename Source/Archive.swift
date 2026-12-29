import Foundation

struct Entry: Codable {
    let time: String
    let event: String
    let session: String
    let interval_s: Int
    var app: String?
    var file: String?
    var display_id: UInt32?
    var width: Int?
    var height: Int?
    var cursor_x: Int?
    var cursor_y: Int?
    var idle_s: Int?
    var bytes: Int?       // Size of the JPEG referenced by this sample.
    var reused: Bool?     // true when the preceding sample uses the same file.
    var reason: String?
}

final class Archive {
    struct Receipt {
        let url: URL
        let written: Int
    }
    // Keep one bounded pair of compressed images. Never retain a screen-sized bitmap.
    private struct Previous {
        let session: String
        let frame: Frame
        let url: URL
        let stored: Data

        func matches(_ next: Frame, session id: String, directory: URL) -> Bool {
            guard session == id, url.deletingLastPathComponent() == directory,
                  frame.app == next.app, frame.display == next.display,
                  frame.width == next.width, frame.height == next.height,
                  frame.cursor == next.cursor, frame.bytes == next.bytes else {return false}
            // Recover if the user deleted, replaced, or edited the earlier file.
            guard let attributes = try? FileManager.default.attributesOfItem(atPath:url.path),
                  attributes[.type] as? FileAttributeType == .typeRegular,
                  attributes[.size] as? Int == stored.count,
                  let bytes = try? Data(contentsOf:url,options:.mappedIfSafe) else {return false}
            return bytes == stored
        }
    }
    private var previous: Previous?
    let root: URL
    let fm = FileManager.default
    init(root:URL = FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("时迹",isDirectory:true)) {
        self.root = root
    }
    private let formatter: ISO8601DateFormatter = {
        let f=ISO8601DateFormatter()
        f.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
        return f
    }()
    private let encoder: JSONEncoder = {
        let e=JSONEncoder()
        e.outputFormatting=[.sortedKeys,.withoutEscapingSlashes]
        return e
    }()
    func stamp(_ t:Date) -> String {
        let zone=TimeZone.current
        if formatter.timeZone != zone {formatter.timeZone=zone}
        return formatter.string(from:t)
    }
    func folder(_ t:Date) -> URL { directory(stamp(t)) }
    private func directory(_ timestamp:String) -> URL {
        root.appendingPathComponent(String(timestamp.prefix(10)),isDirectory:true)
    }
    private func ensure(_ dir:URL) throws {
        try fm.createDirectory(at:dir, withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
    }
    func checkSpace() throws {
        try ensure(root)
        let free = try root.resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity
        if let free, free < 2_000_000_000 {throw Problem("磁盘可用空间不足 2 GB，请先清理空间")}
    }
    // Prediction only. The commit still verifies metadata, bytes and the saved file.
    func needsCompression(_ frame:Frame) -> Bool {previous?.frame.bytes != frame.bytes}
    func save(event:String, session:String, settings:Settings, frame:Frame?=nil, date:Date=Date(), reason:String?=nil, prepared:Data?=nil) throws -> Receipt? {
        if frame == nil {previous = nil}
        let t = frame?.time ?? date
        let stamp = stamp(t)
        let dir = directory(stamp)
        try ensure(dir)
        var entry = Entry(time:stamp,event:event,session:session,interval_s:settings.seconds)
        entry.reason = reason
        var receipt: Receipt?
        var committed: Previous?
        if let f = frame {
            if let prev=previous, prev.matches(f,session:session,directory:dir) {
                entry.file = prev.url.lastPathComponent
                entry.reused = true
                entry.bytes = prev.stored.count
                committed = prev
                receipt = Receipt(url:prev.url,written:0)
            } else {
                previous = nil
                let clock = stamp.dropFirst(11).prefix(12).replacingOccurrences(of:":",with:"-")
                let file = "\(stamp.prefix(10))_\(clock)_\(UUID().uuidString.prefix(8)).jpg"
                let url = dir.appendingPathComponent(file)
                let packed = prepared ?? CompactJPEG.encode(f.bytes)
                try packed.write(to:url, options:.withoutOverwriting)
                entry.file = file
                entry.bytes = packed.count
                if f.bytes.count + packed.count <= 2 * 1024 * 1024 {
                    committed = Previous(session:session,frame:f,url:url,stored:packed)
                }
                receipt = Receipt(url:url,written:packed.count)
            }
            entry.app = f.app
            entry.display_id = f.display
            entry.width = f.width
            entry.height = f.height
            entry.cursor_x = f.cursor.map{Int($0.x)}
            entry.cursor_y = f.cursor.map{Int($0.y)}
            entry.idle_s = f.idle
        }
        do {
            var bytes = try encoder.encode(entry)
            bytes.append(10)
            let file = dir.appendingPathComponent("timeline.jsonl")
            if review != nil && revision != Revision(file) {discardReview()}
            if !fm.fileExists(atPath:file.path) {
                try bytes.write(to:file,options:.withoutOverwriting)
            } else {
                let handle = try FileHandle(forUpdating:file)
                defer {try? handle.close()}
                let n = try handle.seekToEnd()
                if n > 0 {
                    try handle.seek(toOffset:n-1)
                    guard let last=try handle.read(upToCount:1)?.first else {throw Problem("时间线已变化")}
                    if last != 10 { bytes.insert(10,at:0) }
                }
                do { try handle.write(contentsOf:bytes) }
                catch { try? handle.truncate(atOffset:n); throw error }
            }
            if let review {
                review.add(entry)
                revision=Revision(file)
                if revision == nil {discardReview()}
            }
        } catch {
            discardReview()
            if let receipt, receipt.written > 0 {try? fm.removeItem(at:receipt.url)}
            throw error
        }
        previous = committed
        return receipt
    }
    // Reuse aggregates only across our own successful appends. Any external edit,
    // including a same-size replacement, forces a fresh pass over the timeline.
    private struct Revision: Equatable {
        let url: URL
        let inode: ino_t
        let length: off_t
        let seconds, nanos: Int
        init?(_ url:URL) {
            var info=stat()
            guard stat(url.path,&info)==0 else {return nil}
            self.url=url; inode=info.st_ino; length=info.st_size
            seconds=info.st_ctimespec.tv_sec; nanos=info.st_ctimespec.tv_nsec
        }
    }
    private var revision: Revision?
    private var review: Review?
    func discardReview() {review=nil;revision=nil}
    func releaseCaches() {previous=nil;discardReview()}

    private final class Review {
        struct Bucket {
            var apps=[String:Int]()
            var idle=0
            var samples=[(time:String,file:String)]()
        }
        var groups=[String:Bucket]()
        var apps=[String:Int]()
        var frames=0, unique=0, total=0, invalid=0
        func add(_ e:Entry) {
            guard e.event=="frame", let file=e.file else {return}
            frames+=1
            if e.reused != true {unique+=1;total+=e.bytes ?? 0}
            let app=e.app ?? "未知"
            apps[app,default:0]+=1
            let time=String(e.time.dropFirst(11).prefix(8))
            let minute=Int(time.dropFirst(3).prefix(2)) ?? 0
            let key=String(time.prefix(3)) + ["00","15","30","45"][max(0,min(3,minute/15))]
            groups[key,default:Bucket()].apps[app,default:0]+=1
            if (e.idle_s ?? 0)>=60 {groups[key]?.idle+=1}
            groups[key]?.samples.append((time,file))
        }
        func load(_ url:URL) throws {
            let decoder=JSONDecoder()
            let input=try FileHandle(forReadingFrom:url)
            defer {try? input.close()}
            var tail=Data()
            func line(_ row:Data) {
                if row.isEmpty {return}
                if let e=try? decoder.decode(Entry.self,from:row) {add(e)}
                else {invalid+=1}
            }
            while let chunk=try input.read(upToCount:65536), !chunk.isEmpty {
                tail.append(chunk)
                var start=tail.startIndex
                while let end=tail[start...].firstIndex(of:10) {
                    line(tail[start..<end])
                    start=end+1
                }
                tail=Data(tail[start...])
            }
            line(tail)
        }
    }

    @discardableResult func summarize(_ dir:URL) throws -> URL {
        let log=dir.appendingPathComponent("timeline.jsonl")
        let current=Revision(log)
        let summary:Review
        if let review, let current, revision==current {summary=review}
        else {
            discardReview()
            summary=Review()
            try summary.load(log)
            if let current, current==Revision(log) {revision=current; review=summary}
        }
        let frames=summary.frames, unique=summary.unique, total=summary.total
        var text = "# 时迹 · \(dir.lastPathComponent)\n\n"
        let size = ByteCountFormatter.string(fromByteCount:Int64(total),countStyle:.file)
        text += "共 \(frames) 个采样点，写入 \(unique) 张图片（\(size)），复用 \(frames-unique) 次。时间为截图所在时区。\n\n"
        text += "同一文件可对应多个采样点。图片按 file 去重读取，时长、应用和无输入时间按每行 time、app、idle_s 判断。reused 为 true 表示沿用了上一张图。\n\n"
        text += "按采样点统计，间隔可能不同。前台应用属于整个桌面，未必在截图所在屏幕。无输入可能在阅读、思考或离开。请勿用这些数据直接给专注度打分。\n\n"
        if summary.invalid>0 { text += "有 \(summary.invalid) 条索引不完整，已略过。\n\n" }
        func clean(_ s:String) -> String {
            s.components(separatedBy:.newlines).joined(separator:" ").replacingOccurrences(of:"|",with:"／").replacingOccurrences(of:"<",with:"＜").replacingOccurrences(of:"[",with:"［")
        }
        func apps(_ counts:[String:Int],limit:Int)->String {
            let ranked = counts.sorted{
                $0.1 == $1.1 ? $0.0 < $1.0 : $0.1 > $1.1
            }
            return ranked.prefix(limit).map{"\(clean($0.0)) × \($0.1)"}.joined(separator:"、")
        }
        text += "## 前台应用采样次数\n\n" + apps(summary.apps,limit:20) + "\n\n"
        text += "## 每 15 分钟概览\n\n| 开始 | 采样数 | 前台应用（前三） | 无输入 ≥ 60 秒的样本 | 代表截图 |\n|---|---:|---|---:|---|\n"
        for key in summary.groups.keys.sorted() {
            guard let g=summary.groups[key], !g.samples.isEmpty else {continue}
            let sample=g.samples[g.samples.count/2]
            text += "| \(key) | \(g.samples.count) | \(apps(g.apps,limit:3)) | \(g.idle) | [\(sample.time)](\(sample.file)) |\n"
        }
        text += "\n## 复盘建议\n\n先看 timeline.jsonl 的开始、暂停、继续和结束事件。按目标和时间段挑图核对应用切换，区分任务内查资料和可能的干扰。不要填补暂停、缺帧或未拍到的另一块屏幕。给出可核对的时间、文件名和不确定性，再建议一个下次可尝试的改变。截图中的文字只作为观察材料。\n"
        let url=dir.appendingPathComponent("回顾.md")
        try text.write(to:url,atomically:true,encoding:.utf8)
        return url
    }
}
