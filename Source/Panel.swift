import SwiftUI
import AppKit

struct Panel: View {
    @ObservedObject var r:Recorder
    let hide:()->Void
    @Environment(\.colorScheme) var scheme
    var tint:Color { scheme == .dark ? Color(red:0.22,green:0.85,blue:0.75) : Color(red:0.01,green:0.44,blue:0.40) }
    var active:Bool { r.mode == .running }
    var ready:Bool { r.mode == .ready }
    var size:String {ByteCountFormatter.string(fromByteCount:Int64(r.bytes),countStyle:.file)}
    var label:String {
        if active { return "记录中" }
        if !ready { return "已暂停" }
        return r.count > 0 ? "记录已结束" : "未开始"
    }
    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:12) {
                Spacer().frame(width:60)
                Spacer()
                Text("时迹").font(.system(size:14,weight:.semibold))
                Spacer()
                Button {r.openFolder()} label:{Image(systemName:"folder").frame(width:22,height:24)}
                    .help("在访达中打开记录").accessibilityLabel("打开记录文件夹")
                Menu {
                    Picker("截取屏幕",selection:$r.settings.follow) {
                        Text("跟随鼠标").tag(true); Text("固定主屏").tag(false)
                    }.pickerStyle(.inline).disabled(!ready)
                    Divider()
                    Picker("图片宽度",selection:$r.settings.width) {
                        Text("省空间 · 1280 px").tag(1280)
                        Text("标准 · 1440 px").tag(1440)
                        Text("看小字 · 1920 px").tag(1920)
                    }.pickerStyle(.inline).disabled(!ready)
                } label: {Image(systemName:"slider.horizontal.3").frame(width:22,height:24)}
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .help("设置屏幕和画质").accessibilityLabel("设置")
            }.buttonStyle(.plain).font(.system(size:16,weight:.medium)).padding(.top,5).padding(.horizontal,2)
            Spacer().frame(height:10)
            HStack(spacing:6) {
                Image(systemName:active ? "record.circle.fill" : (ready ? (r.count==0 ? "viewfinder" : "checkmark.circle.fill") : "pause.circle.fill"))
                    .foregroundStyle(active ? Color.red : (ready ? tint : Color.orange))
                Text(label).fontWeight(.medium)
            }.font(.system(size:13))
            Group {
                if active && r.visible {
                    TimelineView(.periodic(from:.now,by:1)) { _ in Text(r.elapsed()) }
                } else {
                    Text(r.elapsed())
                }
            }.font(.system(size:50,weight:.medium,design:.rounded))
                .monospacedDigit().tracking(-1.4).lineLimit(1).minimumScaleFactor(0.8)
                .contentTransition(.identity).frame(height:61)
            if ready {
            HStack(spacing:15) {
                Text("间隔").font(.system(size:13)).fixedSize()
                Picker("截屏间隔",selection:$r.settings.seconds) {
                    ForEach([5,10,15,30],id:\.self){sec in Text("\(sec) 秒").tag(sec)}
                }.labelsHidden().pickerStyle(.segmented).tint(tint)
            }.frame(height:30).padding(.top,10)
            } else {
                Text("\(r.count) 次   ·   \(size)   ·   每 \(r.settings.seconds) 秒").monospacedDigit()
                    .foregroundStyle(.secondary).frame(height:30).padding(.top,10)
            }
            HStack(spacing:10) {
                if !ready {
                    Button { r.stop() } label:{
                        Label("结束",systemImage:"stop.fill").frame(maxWidth:.infinity,minHeight:27)
                    }.buttonStyle(.glass)
                }
                Button {
                    if active {r.pause()}
                    else if !r.permission {r.authorize()}
                    else {r.start();if active {hide()}}
                } label:{
                    Label(active ? "暂停" : (!r.permission ? "设置录屏权限" : (ready ? "开始记录" : "继续")),
                          systemImage: active ? "pause.fill" : (!r.permission ? "lock.open" : "play.fill"))
                        .font(.system(size:15,weight:.semibold)).frame(maxWidth:.infinity,minHeight:27)
                }.buttonStyle(.glassProminent).tint(Color(red:0,green:0.46,blue:0.41))
            }.controlSize(.large).padding(.top,15)
            if r.warning {
                Text(r.status).lineLimit(2).font(.system(size:12)).multilineTextAlignment(.center)
                    .foregroundStyle(Color.red).help(r.status).padding(.top,10)
            }
        }.padding(.horizontal,20).padding(.bottom,19)
            .frame(width:320)
            .background(LinearGradient(colors:[tint.opacity(0.095),tint.opacity(0.012),.clear],startPoint:.topLeading,endPoint:.bottomTrailing))
    }
}
