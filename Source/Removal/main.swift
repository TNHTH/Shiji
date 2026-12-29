import AppKit
let fm=FileManager.default
let bundleID="local.tnhth.Shiji"
let app=URL(fileURLWithPath:"/Applications/时迹.app")
let library=fm.urls(for:.libraryDirectory,in:.userDomainMask)[0]
let related=[
    "Preferences/\(bundleID).plist",
    "Caches/\(bundleID)",
    "Saved Application State/\(bundleID).savedState",
    "HTTPStorages/\(bundleID)"
].map{library.appendingPathComponent($0)}
func verify(_ url:URL) -> Bool {
    guard let b=Bundle(url:url) else { return false }
    return b.bundleIdentifier==bundleID && b.executableURL?.lastPathComponent=="Shiji"
}
func remove(_ target:URL,items:[URL],move:(URL)throws->Void) throws {
    if fm.fileExists(atPath:target.path) {
        guard verify(target) else {throw NSError(domain:"非时迹应用，已停止",code:1)}
        try move(target)
    }
    for url in items where fm.fileExists(atPath:url.path) {try move(url)}
}
#if TEST
let base=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer {try? fm.removeItem(at:base)}
try fm.createDirectory(at:base,withIntermediateDirectories:true)
let copy=base.appendingPathComponent("时迹.app")
try fm.copyItem(at:app,to:copy)
let pref=base.appendingPathComponent("prefs")
let photos=base.appendingPathComponent("photos")
try Data([1]).write(to:pref)
try Data([2]).write(to:photos)
try remove(copy,items:[pref]){url in try fm.moveItem(at:url,to:base.appendingPathComponent("removed-"+url.lastPathComponent))}
precondition(fm.fileExists(atPath:photos.path) && !fm.fileExists(atPath:copy.path) && !fm.fileExists(atPath:pref.path))
precondition(!verify(Bundle.main.bundleURL))
print("PASS matched app, preferences moved; photos untouched; unrelated bundle rejected")
#else
let application=NSApplication.shared
application.setActivationPolicy(.accessory)
application.activate(ignoringOtherApps:true)
func alert(_ title:String,_ detail:String,_ confirm:Bool = false)->Bool {
    let a=NSAlert()
    a.messageText=title
    a.informativeText=detail
    a.addButton(withTitle:confirm ? "取消" : "好")
    if confirm {a.addButton(withTitle:"卸载").hasDestructiveAction=true}
    return a.runModal() == .alertSecondButtonReturn
}
guard alert("卸载时迹？","会结束记录，将应用和本机偏好设置移到废纸篓。「文稿/时迹」中的截图、索引和回顾都会保留。",true) else {exit(0)}
let running=NSRunningApplication.runningApplications(withBundleIdentifier:bundleID).filter{$0.bundleURL?.standardizedFileURL.path==app.path}
for process in running {process.terminate()}
let deadline=Date().addingTimeInterval(8)
while running.contains(where:{!$0.isTerminated}) && Date()<deadline {RunLoop.current.run(until:Date().addingTimeInterval(0.1))}
guard !running.contains(where:{!$0.isTerminated}) else {
    _=alert("时迹仍在运行","请先退出时迹，再重新卸载。")
    exit(1)
}
do {
    try remove(app,items:related){url in try fm.trashItem(at:url,resultingItemURL:nil)}
    UserDefaults.standard.removePersistentDomain(forName:bundleID)
    _=alert("已卸载时迹","记录保留在「文稿/时迹」。")
} catch {
    _=alert("卸载未完成",error.localizedDescription)
}
#endif
