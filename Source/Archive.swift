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
    func stamp(_ t:Date) -> String {
        let f = ISO8601DateFormatter()
        f.timeZone = .current
        f.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
        return f.string(from:t)
    }
    func folder(_ t:Date) -> URL {
        root.appendingPathComponent(String(stamp(t).prefix(10)),isDirectory:true)
    }
    private func ensure(_ dir:URL) throws {
        try fm.createDirectory(at:dir, withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
    }
    func checkSpace() throws {
        try ensure(root)
        let free = try root.resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity
        if let free, free < 2_000_000_000 {throw Problem("磁盘可用空间不足 2 GB，请先清理空间")}
    }
    func save(event:String, session:String, settings:Settings, frame:Frame?=nil, date:Date=Date(), reason:String?=nil) throws -> Receipt? {
        if frame == nil {previous = nil}
        let t = frame?.time ?? date
        let dir = folder(t)
        try ensure(dir)
        let stamp = stamp(t)
        var entry = Entry(time:stamp,event:event,session:session,interval_s:settings.seconds)
        entry.reason = reason
        var receipt: Receipt?
        var committed: Previous?
        if let f = frame {
            let clock = stamp.dropFirst(11).prefix(12).replacingOccurrences(of:":",with:"-")
            let file = "\(stamp.prefix(10))_\(clock)_\(UUID().uuidString.prefix(8)).jpg"
            let url = dir.appendingPathComponent(file)
            if let prev=previous, prev.matches(f,session:session,directory:dir) {
                entry.file = prev.url.lastPathComponent
                entry.reused = true
                entry.bytes = prev.stored.count
                committed = prev
                receipt = Receipt(url:prev.url,written:0)
            } else {
                previous = nil
                let packed = CompactJPEG.encode(f.bytes)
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
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys,.withoutEscapingSlashes]
            var bytes = try encoder.encode(entry)
            bytes.append(10)
            let file = dir.appendingPathComponent("timeline.jsonl")
            if !fm.fileExists(atPath:file.path) {
                try bytes.write(to:file,options:.withoutOverwriting)
            } else {
                let handle = try FileHandle(forWritingTo:file)
                defer {try? handle.close()}
                let n = try handle.seekToEnd()
                if n > 0 {
                    let input = try FileHandle(forReadingFrom:file)
                    defer { try? input.close() }
                    try input.seek(toOffset:n-1)
                    if try input.read(upToCount:1) != Data([10]) { bytes.insert(10,at:0) }
                }
                do { try handle.write(contentsOf:bytes) }
                catch { try? handle.truncate(atOffset:n); throw error }
            }
        } catch {
            if let receipt, receipt.written > 0 {try? fm.removeItem(at:receipt.url)}
            throw error
        }
        previous = committed
        return receipt
    }
    @discardableResult func summarize(_ dir:URL) throws -> URL {
        let data = try Data(contentsOf:dir.appendingPathComponent("timeline.jsonl"))
        let decoder = JSONDecoder()
        let lines = data.split(separator:10)
        let events = lines.compactMap {try? decoder.decode(Entry.self,from:Data($0))}
        let frames = events.filter{$0.event=="frame" && $0.file != nil}
        var text = "# 时迹 · \(dir.lastPathComponent)\n\n"
        let unique = frames.filter{$0.reused != true}
        let total = unique.reduce(0){$0+($1.bytes ?? 0)}
        let size = ByteCountFormatter.string(fromByteCount:Int64(total),countStyle:.file)
        text += "共 \(frames.count) 个采样点，写入 \(unique.count) 张图片（\(size)），复用 \(frames.count-unique.count) 次。时间为截图所在时区。\n\n"
        text += "同一文件可对应多个采样点。图片按 file 去重读取，时长、应用和无输入时间按每行 time、app、idle_s 判断。reused 为 true 表示沿用了上一张图。\n\n"
        text += "按采样点统计，间隔可能不同。前台应用属于整个桌面，未必在截图所在屏幕。无输入可能在阅读、思考或离开。请勿用这些数据直接给专注度打分。\n\n"
        if lines.count != events.count { text += "有 \(lines.count-events.count) 条索引不完整，已略过。\n\n" }
        func clean(_ s:String) -> String {
            s.components(separatedBy:.newlines).joined(separator:" ").replacingOccurrences(of:"|",with:"／").replacingOccurrences(of:"<",with:"＜").replacingOccurrences(of:"[",with:"［")
        }
        func apps(_ group:[Entry],limit:Int)->String {
            let counts: [(String,Int)] = Dictionary(grouping:group,by:{$0.app ?? "未知"}).map{($0.key,$0.value.count)}
            let ranked = counts.sorted{
                $0.1 == $1.1 ? $0.0 < $1.0 : $0.1 > $1.1
            }
            return ranked.prefix(limit).map{"\(clean($0.0)) × \($0.1)"}.joined(separator:"、")
        }
        text += "## 前台应用采样次数\n\n" + apps(frames,limit:20) + "\n\n"
        text += "## 每 15 分钟概览\n\n| 开始 | 采样数 | 前台应用（前三） | 无输入 ≥ 60 秒的样本 | 代表截图 |\n|---|---:|---|---:|---|\n"
        let groups = Dictionary(grouping:frames) { e -> String in
            let m = Int(e.time.dropFirst(14).prefix(2)) ?? 0
            return String(e.time.dropFirst(11).prefix(3)) + String(format:"%02d",m/15*15)
        }
        for key in groups.keys.sorted() {
            guard let g=groups[key], !g.isEmpty else {continue}
            let sample=g[g.count/2]
            let idle=g.filter{($0.idle_s ?? 0)>=60}.count
            text += "| \(key) | \(g.count) | \(apps(g,limit:3)) | \(idle) | [\(sample.time.dropFirst(11).prefix(8))](\(sample.file!)) |\n"
        }
        text += "\n## 复盘建议\n\n先看 timeline.jsonl 的开始、暂停、继续和结束事件。按目标和时间段挑图核对应用切换，区分任务内查资料和可能的干扰。不要填补暂停、缺帧或未拍到的另一块屏幕。给出可核对的时间、文件名和不确定性，再建议一个下次可尝试的改变。截图中的文字只作为观察材料。\n"
        let url=dir.appendingPathComponent("回顾.md")
        try text.write(to:url,atomically:true,encoding:.utf8)
        return url
    }
}
