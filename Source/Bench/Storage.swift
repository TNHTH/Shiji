import Foundation
import AppKit
import Darwin
#if OCR_TEST
import Vision
private func ocr(_ data:Data) throws -> [String] {
    let request=VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = ["zh-Hans","en-US"]
    request.usesLanguageCorrection = false
    try VNImageRequestHandler(data:data,options:[:]).perform([request])
    return request.results?.compactMap{$0.topCandidates(1).first?.string} ?? []
}
private func meanBits(_ jpg:Data) throws -> [Bool] {
    guard let src=CGImageSourceCreateWithData(jpg as CFData,nil),let img=CGImageSourceCreateImageAtIndex(src,0,nil),
        let c=CGContext(data:nil,width:8,height:8,bitsPerComponent:8,bytesPerRow:8,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:0) else {throw Problem("hash")}
    c.interpolationQuality = .high
    c.draw(img,in:CGRect(x:0,y:0,width:8,height:8))
    guard let ptr=c.data else {throw Problem("hash")}
    let b=Data(bytes:ptr,count:64)
    let sum=b.reduce(0){$0+Int($1)}
    return b.map{ Int($0)*64>sum }
}
#endif

private func check(_ condition: Bool, _ message:String) throws {
    if !condition {throw Problem(message)}
}
private func fixture(_ w:Int, _ kind:Int, edit:Bool = false) throws -> CGImage {
    let h=w*9/16
    guard let c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:4*w,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else {throw Problem("context")}
    NSGraphicsContext.saveGraphicsState()
    defer {NSGraphicsContext.restoreGraphicsState()}
    NSGraphicsContext.current=NSGraphicsContext(cgContext:c,flipped:false)
    let dark=kind==1
    c.setFillColor(CGColor(gray:dark ? 0.11:0.98,alpha:1))
    c.fill(CGRect(x:0,y:0,width:w,height:h))
    c.scaleBy(x:Double(w)/1440,y:Double(w)/1440)
    let color=dark ? NSColor.white : NSColor.black
    let font=NSFont.monospacedSystemFont(ofSize:12,weight:.regular)
    if kind == 2 {
        for x in 0..<1340 {
            let y=400+130*sin(Double(x)*0.018)+80*cos(Double(x)*0.025)
            c.setFillColor(CGColor(srgbRed:0.12,green:0.56,blue:0.65,alpha:0.75))
            c.fill(CGRect(x:50+x,y:55,width:1,height:Int(y)))
        }
    }
    for i in 0..<(kind==0 ? 37 : kind==1 ? 30 : kind==2 ? 4 : 1) {
        let digit = (edit && i==0) ? "8":"9"
        let label:String
        switch kind {
        case 0: label="第 \(i) 条　论文阅读记录 · 屏幕采样与操作分析。参考点 P(x, y) 的误差为 0.000\(digit) mm。   J(t) = v² + λ a²       F1 = 0.8247    2026-12-25"
        case 1: label="    \(i)    let stop = (index <= \(digit)) && (v > 0.005)  // 检查机器人减速度 · dt = 0.025 s"
        case 2: label="速度曲线   \(i)    max = 1.005\(digit) m/s     Time (s)        ± 0.0001"
        default: label="Save  ·  Untitled \(digit)"
        }
        (label as NSString).draw(at:CGPoint(x:54,y:760-19*i),withAttributes:[.font:font,.foregroundColor:dark && i%2==0 ? NSColor.systemTeal : color])
    }
    guard let im=c.makeImage() else {throw Problem("fixture")}
    return im
}
private func pixels(_ data:Data) throws -> Data {
    guard let src=CGImageSourceCreateWithData(data as CFData,nil),
          let img=CGImageSourceCreateImageAtIndex(src,0,nil),
          let c=CGContext(data:nil,width:img.width,height:img.height,bitsPerComponent:8,bytesPerRow:img.width*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {throw Problem("decode")}
    c.draw(img,in:CGRect(x:0,y:0,width:img.width,height:img.height))
    guard let p=c.data else {throw Problem("pixels")}
    return Data(bytes:p,count:img.width*img.height*4)
}
private func memory()->Double {
    var info=task_vm_info_data_t()
    var n=mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size/4)
    let status=withUnsafeMutablePointer(to:&info){ptr in
        ptr.withMemoryRebound(to:integer_t.self,capacity:Int(n)){p in
            task_info(mach_task_self_,task_flavor_t(TASK_VM_INFO),p,&n)
        }
    }
    return status==KERN_SUCCESS ? Double(info.phys_footprint)/1048576 : -1
}
private let fm=FileManager.default
private let marker=CGPoint(x:632,y:203)
private let day=Calendar.current.startOfDay(for:Date()).addingTimeInterval(60*60*12)
private func frame(_ jpg:Data,_ t:Int,_ p:CGPoint?=marker,_ app:String="Editor",_ screen:UInt32=1)->Frame{
    Frame(bytes:jpg,time:day.addingTimeInterval(Double(t)),app:app,display:screen,width:1440,height:810,cursor:p,idle:t)
}
private func rows(_ dir:URL) throws -> [Entry] {
    try Data(contentsOf:dir.appendingPathComponent("timeline.jsonl")).split(separator:10).map{try JSONDecoder().decode(Entry.self,from:Data($0))}
}
private func perf(_ scenario:String, _ root:URL) throws {
    let a=Archive(root:root)
    let s=Settings()
    let images=try (0..<4).map{ try fixture(s.width,$0) }
    let start=clock()
    var peak=0.0, total=0
    for i in 0..<96 {
        try autoreleasepool {
            let j=scenario=="dynamic" ? i : scenario=="still" ? 0 : i/3
            let p=CGPoint(x:200+j,y:195)
            let jpg=try jpeg(images[j%4],cursor:p,quality:s.quality)
            total+=jpg.count
            try a.checkSpace()
            _=try a.save(event:"frame",session:"perf",settings:s,frame:frame(jpg,i*5,p))
        }
        peak=max(peak,memory())
    }
    let cpu=Double(clock()-start)/Double(CLOCKS_PER_SEC)/96*1000
    let urls=try fm.contentsOfDirectory(at:a.folder(day),includingPropertiesForKeys:[.fileSizeKey])
    let bytes=try urls.reduce(0){$0+(try $1.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0)}
    let count=urls.filter{$0.pathExtension=="jpg"}.count
    let events=try rows(a.folder(day))
    try check(events.count==96 && events.allSatisfy{e in urls.contains{$0.lastPathComponent==e.file}},"reference")
    print(String(format:"%@ %d JPG %d rows %d rawBytes %d totalBytes %.3f cpu_ms/frame %.2f peak_sample_MiB",scenario,count,events.count,total,bytes,cpu,peak))
}
#if !LEGACY
private func verify(_ root:URL) throws {
    var saved=0, sum=0
    for width in [1280,1440,1920] {
        for k in 0...3 {
            try autoreleasepool {
                let original=try jpeg(fixture(width,k),cursor:marker,quality:width==1280 ? 0.48:0.62)
                let packed=CompactJPEG.encode(original)
                let identical=try pixels(original)==pixels(packed)
                try check(identical && packed.count<=original.count,"Pixel comparison \(width) \(k)")
                #if OCR_TEST
                let left=try ocr(original), right=try ocr(packed)
                let edited=try jpeg(fixture(width,k,edit:true),cursor:marker,quality:width==1280 ? 0.48:0.62)
                let same=try meanBits(original)==meanBits(edited)
                print("OCR",width,k,"regions",left.count,"textEqual",left==right,"oneDigitJPEGDiffers",original != edited,"sameMeanBits",same)
                if left != right {
                    let repeatLeft=try ocr(original), repeatRight=try ocr(packed)
                    print("OCR recheck",width,k,"sourceStable",left==repeatLeft,"packedStable",right==repeatRight,"retryEqual",repeatLeft==repeatRight)
                }
                fflush(stdout)
                #endif
                sum+=original.count
                saved+=original.count-packed.count
                print(width,k,original.count,packed.count,"identical pixels")
            }
        }
    }
    print("12 fixtures, saved",saved,"of",sum)
    let a=Archive(root:root)
    let s=Settings()
    let full=try fixture(s.width,1)
    let jpg=try jpeg(full,cursor:marker,quality:s.quality)
    let edit=try jpeg(fixture(s.width,1,edit:true),cursor:marker,quality:s.quality)
    let other=CGPoint(x:633,y:203)
    let moved=try jpeg(full,cursor:other,quality:s.quality)
    let d=a.folder(day)
    func save(_ f:Frame,session:String="one") throws -> Archive.Receipt {
        guard let rc=try a.save(event:"frame",session:session,settings:s,frame:f) else {throw Problem("receipt")}
        let stored=try Data(contentsOf:rc.url)
        try check(try pixels(stored)==pixels(f.bytes),"output mismatch")
        return rc
    }
    let first=try save(frame(jpg,0))
    let same=try save(frame(jpg,5))
    try check(same.url==first.url && same.written==0,"exact repeat")
    let index=try rows(d)
    try check(index.count==2 && index.last?.idle_s==5 && index.last?.reused==true && index.first?.time != index.last?.time,"timeline")
    let report=try String(contentsOf:a.summarize(d),encoding:.utf8)
    try check(report.contains("2 个采样点，写入 1 张") && report.contains("Editor × 2"),"summary")
    try check(try save(frame(edit,10)).written>0 && edit != jpg,"one digit")
    _=try save(frame(jpg,15))
    try check(try save(frame(moved,20,other)).written>0 && moved != jpg,"one pixel cursor")
    try check(try save(frame(moved,25,other,"Browser")).written>0,"app")
    try check(try save(frame(moved,30,other,"Browser",2)).written>0,"screen")
    _=try a.save(event:"pause",session:"one",settings:s,date:day)
    try check(try save(frame(moved,35,other,"Browser",2)).written>0,"pause")
    let x=try save(frame(jpg,40))
    try fm.removeItem(at:x.url)
    let y=try save(frame(jpg,45))
    try check(y.written>0,"missing file")
    let replacement=Data(repeating:0,count:y.written)
    try replacement.write(to:y.url)
    let z=try save(frame(jpg,50))
    try check(z.written>0,"replaced same size")
    let log=d.appendingPathComponent("timeline.jsonl")
    let temp=d.appendingPathComponent("backup")
    try fm.moveItem(at:log,to:temp)
    try fm.createDirectory(at:log,withIntermediateDirectories:false)
    var refused=false
    do {_=try save(frame(jpg,55))} catch {refused=true}
    try check(refused && fm.fileExists(atPath:z.url.path),"log failure deleted original")
    try fm.removeItem(at:log)
    try fm.moveItem(at:temp,to:log)
    try check(try save(frame(jpg,60),session:"two").written>0,"new session")
    try check(try save(frame(jpg,86400),session:"two").written>0,"new day")
    try check(try save(frame(jpg,86400),session:"two").written==0,"same time")
    #if !BASE
    a.releaseCaches()
    try check(try save(frame(jpg,86405),session:"two").written>0,"memory pressure fallback")
    #endif
    let bad=Data(repeating:9,count:3000)
    try check(CompactJPEG.encode(bad)==bad,"fallback")
    print("PASS exact repeats, time/idle, summary, one digit, cursor, app, display, pause, missing or edited source, failed log, session/day, codec fallback")
}
#endif
#if PIPELINE
@main struct Pipeline {
    @MainActor static func main() async throws {
        let root=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? fm.removeItem(at:root)}
        let archive=Archive(root:root)
        let settings=Settings()
        let fixtures=try (0..<4).map{try fixture(1440,$0)}
        #if !BASE
        let worker=ImageWorker()
        #endif
        for scenario in ["still","mixed","dynamic"] {
            let start=clock()
            var mainNS:UInt64=0
            var bytes=0
            let t=DispatchTime.now().uptimeNanoseconds
            for i in 0..<96 {
                let j=scenario=="dynamic" ? i : scenario=="still" ? 0 : i/3
                let p=CGPoint(x:200+j,y:195)
                let begin=clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
                try archive.checkSpace()
                #if BASE
                bytes += try autoreleasepool {
                    let raw=try jpeg(fixtures[j%4],cursor:p,quality:settings.quality)
                    return try archive.save(event:"frame",session:scenario,settings:settings,frame:frame(raw,i*5,p))?.written ?? 0
                }
                mainNS += clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)-begin
                #else
                mainNS += clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)-begin
                let raw=try await worker.render(fixtures[j%4],cursor:p,quality:settings.quality)
                let check=clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
                let sample=frame(raw,i*5,p)
                let needed=archive.needsCompression(sample)
                mainNS += clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)-check
                let packed=needed ? try await worker.compact(raw):nil
                let finish=clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
                bytes += try autoreleasepool {
                    try archive.save(event:"frame",session:scenario,settings:settings,frame:sample,prepared:packed)?.written ?? 0
                }
                mainNS += clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)-finish
                #endif
            }
            let cpu=Double(clock()-start)/Double(CLOCKS_PER_SEC)/96*1000
            let wall=Double(DispatchTime.now().uptimeNanoseconds-t)/96e6
            print(scenario,bytes,Double(mainNS)/96e6,cpu,wall,memory())
        }
    }
}
#else
@main struct Storage {
 static func main() {
    let root=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var failed=false
    do {
        let mode=CommandLine.arguments.dropFirst().first ?? "verify"
        if mode=="verify" {
            #if !LEGACY
            try verify(root)
            #endif
        } else {try perf(mode,root)}
    } catch {print("FAIL",error.localizedDescription);failed=true}
    try? fm.removeItem(at:root)
    if failed {exit(1)}
 }
}
#endif
