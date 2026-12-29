import AppKit
import SwiftUI

@MainActor final class Recorder: ObservableObject {
    enum Mode { case ready, running, paused }
    @Published var mode = Mode.ready
    private let preferences: UserDefaults
    @Published var settings: Settings {
        didSet {
            if oldValue.seconds != settings.seconds { preferences.set(settings.seconds, forKey:"interval") }
            if oldValue.follow != settings.follow { preferences.set(!settings.follow, forKey:"mainOnly") }
            if oldValue.width != settings.width { preferences.set(settings.width, forKey:"width") }
        }
    }
    @Published var status = ""
    @Published var count = 0
    @Published var bytes = 0
    @Published var permission = CGPreflightScreenCaptureAccess()
    @Published var warning = false
    @Published var visible = true
    let archive: Archive
    let camera = Camera()
    private var accumulated:TimeInterval = 0
    private var began:TimeInterval?
    func elapsed() -> String {
        let now = ProcessInfo.processInfo.systemUptime
        let s = Int(accumulated + (began.map{max(0,now-$0)} ?? 0))
        return String(format:"%02d:%02d:%02d",s/3600,s/60%60,s%60)
    }
    private var session = ""
    private var pendingDir:URL?
    private var loop:Task<Void,Never>?
    private var token = UUID()
    var changed: (() -> Void)?
    var onIssue: (() -> Void)?
    var source: ((Settings) async throws -> Frame)?
    init(archive: Archive = Archive(), preferences: UserDefaults = .standard) {
        self.archive = archive
        self.preferences = preferences
        var initial = Settings()
        let interval = preferences.integer(forKey:"interval")
        let width = preferences.integer(forKey:"width")
        if [5,10,15,30].contains(interval) { initial.seconds = interval }
        if [1280,1440,1920].contains(width) { initial.width = width }
        if let mainOnly = preferences.object(forKey:"mainOnly") as? Bool { initial.follow = !mainOnly }
        settings = initial
    }
    func refresh() {
        let granted=CGPreflightScreenCaptureAccess()
        if permission != granted {permission=granted}
    }
    func authorize() {
        if !CGPreflightScreenCaptureAccess() { _ = CGRequestScreenCaptureAccess() }
        refresh()
        if !permission {
            status = "请允许「时迹」录屏。如系统要求，请退出并重新打开。"
            NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
        }
    }
    func note(_ event: String, reason: String? = nil, frame:Frame? = nil, prepared:Data? = nil) throws {
        let date = frame?.time ?? Date()
        let dir = archive.folder(date)
        if let old = pendingDir, old != dir {
            try archive.summarize(old)
            archive.discardReview()
        }
        let target = try archive.save(event:event,session:session,settings:settings,frame:frame,date:date,reason:reason,prepared:prepared)
        pendingDir = dir
        if let target {
            count += 1
            if target.written>0 {bytes += target.written}
        }
    }
    func start() {
        guard mode != .running else { return }
        refresh()
        guard permission else { authorize(); return }
        guard sessionAvailable() else { fail("请先解锁屏幕"); return }
        let fresh = mode == .ready
        do {
            try archive.checkSpace()
            if fresh {
                session = UUID().uuidString
                count = 0; bytes = 0; accumulated = 0
            }
            try note(fresh ? "start" : "resume")
        } catch { fail(error.localizedDescription); return }
        warning = false
        status = "等待第一张截图…"
        began = ProcessInfo.processInfo.systemUptime
        mode = .running
        let id = UUID()
        token = id
        changed?()
        loop = Task { [weak self] in
            guard let self else { return }
            let clock = ContinuousClock()
            var next = clock.now.advanced(by:.milliseconds(650))
            while !Task.isCancelled && self.token == id {
                do {
                    try await clock.sleep(until:next,tolerance:.milliseconds(70))
                    try Task.checkCancellation()
                    guard self.token == id, self.mode == .running else {return}
                    guard sessionAvailable() else { self.pause("屏幕已锁定或不可用");return }
                    try self.archive.checkSpace()
                    let generation=self.camera.generation
                    let frame:Frame
                    if let source = self.source { frame = try await source(self.settings) }
                    else {frame = try await self.camera.take(self.settings)}
                    guard !Task.isCancelled, self.mode == .running, self.token == id else {return}
                    let prepared = self.archive.needsCompression(frame)
                        ? try await self.camera.worker.compact(frame.bytes) : nil
                    guard !Task.isCancelled, self.mode == .running, self.token == id else {return}
                    guard self.camera.generation==generation else {throw Problem("显示器已变化")}
                    guard sessionAvailable() else {self.pause("屏幕已锁定或不可用");return}
                    try autoreleasepool {try self.note("frame",frame:frame,prepared:prepared)}
                    repeat { next = next.advanced(by:.seconds(self.settings.seconds)) } while next <= clock.now
                } catch {
                    guard !Task.isCancelled, self.token == id else {return}
                    self.refresh()
                    self.pause("记录中断",issue:error.localizedDescription)
                    self.onIssue?()
                    return
                }
            }
        }
    }
    func pause(_ reason:String = "手动暂停",issue:String? = nil) {
        guard mode == .running else {return}
        halt()
        mode = .paused
        status = reason + "，点击继续后才会再截图。"
        do {
            try note("pause",reason:reason)
            if let dir = pendingDir { try archive.summarize(dir) }
        } catch { fail(error.localizedDescription) }
        if let issue {fail(issue)}
        changed?()
    }
    func stop() {
        guard mode != .ready else {return}
        halt()
        mode = .ready
        status = "本次记录已结束，共 \(count) 张。"
        warning = false
        do {
            try note("stop")
            if let dir = pendingDir { try archive.summarize(dir) }
        } catch {fail(error.localizedDescription)}
        archive.releaseCaches()
        pendingDir=nil
        changed?()
    }
    func halt() {
        if let began { accumulated += max(0,ProcessInfo.processInfo.systemUptime-began) }
        began = nil
        token = UUID()
        loop?.cancel(); loop=nil
        camera.invalidate()
    }
    func fail(_ message:String) {
        status = message
        warning = true
        changed?()
    }
    func openFolder() {
        do {
            let today = archive.folder(Date())
            try FileManager.default.createDirectory(at:archive.root,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            NSWorkspace.shared.open(FileManager.default.fileExists(atPath:today.path) ? today : archive.root)
        } catch {fail(error.localizedDescription)}
    }
}
