import SwiftUI
import AppKit

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    var r = Recorder()
    var window:NSWindow!
    private let pressure=DispatchSource.makeMemoryPressureSource(eventMask:[.warning,.critical],queue:.main)
    private var releaseTask:Task<Void,Never>?
    private func makePanel() -> NSHostingView<Panel> {
        NSHostingView(rootView:Panel(r:r){[weak self] in self?.closeWindow(); NSApp.hide(nil)})
    }
    private func hidePanel() {
        r.visible=false
        releaseTask?.cancel()
        releaseTask=Task { [weak self] in
            do {try await Task.sleep(for:.milliseconds(300))} catch {return}
            guard let self, !r.visible, !window.isMiniaturized else {return}
            window.contentView=nil
        }
    }
    let extra = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    let quick = NSMenu()
    func item(_ text:String, _ action:Selector, _ key:String = "", symbol:String?=nil)->NSMenuItem {
        let v=NSMenuItem(title:text,action:action,keyEquivalent:key)
        v.target=self
        if let symbol {v.image=NSImage(systemSymbolName:symbol,accessibilityDescription:nil)}
        return v
    }
    func applicationDidFinishLaunching(_ n:Notification) {
        pressure.setEventHandler { [weak self] in
            // Rebuild on demand without touching files or interrupting recording.
            self?.r.archive.releaseCaches()
        }
        pressure.activate()
        let menu = NSMenu()
        let application = NSMenu()
        application.addItem(item("显示时迹",#selector(show),"0"))
        application.addItem(item("打开记录文件夹",#selector(folder),"o"))
        application.addItem(.separator())
        application.addItem(item("关闭窗口",#selector(closeWindow),"w"))
        application.addItem(item("退出时迹",#selector(quit),"q"))
        menu.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu = application
        NSApp.mainMenu = menu
        let host = makePanel()
        window = NSWindow(contentRect:NSRect(origin:.zero,size:host.fittingSize),styleMask:[.titled,.closable,.miniaturizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.delegate = self
        window.title = "时迹"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.contentView = host
        // Keep the control panel on the laptop when an external display is primary.
        if let screen=NSScreen.screens.first(where: { screen in
            guard let id=screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {return false}
            return CGDisplayIsBuiltin(id.uint32Value) != 0
        }) {
            let area=screen.visibleFrame
            window.setFrameOrigin(NSPoint(x:area.midX-window.frame.width/2,y:area.midY-window.frame.height/2))
        } else {window.center()}
        quick.delegate=self
        extra.menu=quick
        r.changed = {[weak self] in self?.updateIcon()}
        r.onIssue = {[weak self] in self?.show()}
        updateIcon()
        let ws = NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.willSleepNotification,NSWorkspace.screensDidSleepNotification,NSWorkspace.sessionDidResignActiveNotification] {
            ws.addObserver(self,selector:#selector(lock),name:event,object:nil)
        }
        for event in ["com.apple.screenIsLocked","com.apple.screensaver.didstart"] {
            DistributedNotificationCenter.default().addObserver(self,selector:#selector(lock),name:Notification.Name(event),object:nil)
        }
        NotificationCenter.default.addObserver(self,selector:#selector(changedScreen),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        show()
    }
    func updateIcon() {
        let running=r.mode == .running
        let symbol=running ? "record.circle.fill" : (r.mode == .paused ? "pause.circle" : "viewfinder")
        let tooltip=running ? "时迹 · 记录中" : (r.mode == .paused ? "时迹 · 已暂停" : "时迹 · 未开始")
        extra.button?.image=NSImage(systemSymbolName:symbol,accessibilityDescription:tooltip)
        extra.button?.title=running ? " 记录中" : ""
        extra.button?.imagePosition=running ? .imageLeading : .imageOnly
        extra.button?.toolTip=tooltip
        NSApp.dockTile.badgeLabel=running ? "录" : nil
    }
    func menuNeedsUpdate(_ menu:NSMenu) {
        menu.removeAllItems()
        if r.mode == .ready {
            menu.addItem(item("开始记录",#selector(quickStart),symbol:"play.fill"))
        } else {
            if r.mode == .running {menu.addItem(item("暂停记录",#selector(pause),symbol:"pause.fill"))}
            else {menu.addItem(item("继续记录",#selector(resume),symbol:"play.fill"))}
            menu.addItem(item("结束记录",#selector(stop),symbol:"stop.fill"))
            menu.addItem(withTitle:"\(r.elapsed())  ·  \(r.count) 次",action:nil,keyEquivalent:"")
        }
        menu.addItem(.separator())
        menu.addItem(item("显示时迹",#selector(show),symbol:"macwindow"))
        menu.addItem(item("打开记录文件夹",#selector(folder),symbol:"folder"))
        menu.addItem(.separator())
        menu.addItem(item(r.mode == .ready ? "退出时迹" : "结束并退出时迹",#selector(quit)))
    }
    func applicationDockMenu(_ sender:NSApplication)->NSMenu? {let m=NSMenu();menuNeedsUpdate(m);return m}
    @objc func changedScreen() { r.camera.invalidate() }
    @objc func lock() { r.pause("锁屏或休眠") }
    @objc func folder() { r.openFolder() }
    @objc func pause() { r.pause() }
    @objc func quickStart() { if r.mode == .ready { startFromMenu() } }
    @objc func resume() { if r.mode == .paused { startFromMenu() } }
    private func startFromMenu() {
        r.start()
        if r.mode == .running {
            if !window.isMiniaturized { closeWindow() }
            NSApp.hide(nil)
        } else {show()}
    }
    @objc func stop() {r.stop();if r.warning {show()}}
    func windowWillClose(_ n:Notification) {hidePanel()}
    func windowDidMiniaturize(_ n:Notification) {r.visible = false}
    func windowDidChangeOcclusionState(_ notification:Notification) {
        guard let w=notification.object as? NSWindow else {return}
        let shown = w.occlusionState.contains(.visible) && !w.isMiniaturized && w.isVisible && !NSApp.isHidden
        if shown != r.visible {r.visible=shown}
    }
    func windowDidDeminiaturize(_ n:Notification) {r.visible = true}
    @objc func closeWindow() {hidePanel();window.orderOut(nil)}
    @objc func quit() {NSApp.terminate(nil)}
    @objc func show() {
        r.refresh()
        releaseTask?.cancel()
        if !(window.contentView is NSHostingView<Panel>) {window.contentView=makePanel()}
        r.visible = true
        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps:true)
        if window.isMiniaturized {window.deminiaturize(nil)}
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(nil)
    }
    func applicationDidHide(_ n:Notification) {r.visible=false}
    func applicationDidUnhide(_ n:Notification) {
        if window.isVisible && !window.isMiniaturized {r.visible=true}
    }
    func applicationDidBecomeActive(_ notification:Notification) {r.refresh()}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {show();return true}
    func applicationWillTerminate(_ n:Notification) {releaseTask?.cancel();pressure.cancel();r.stop()}
}
#if !PREVIEW
@main struct Shiji {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        withExtendedLifetime(delegate){app.run()}
    }
}
#endif
