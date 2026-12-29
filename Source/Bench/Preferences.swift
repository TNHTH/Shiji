import Foundation

@main struct PreferenceCheck {
    @MainActor static func main() {
        let name = "local.tnhth.Shiji.test." + UUID().uuidString
        guard let prefs = UserDefaults(suiteName:name) else {print("No test store");exit(2)}
        defer {prefs.removePersistentDomain(forName:name)}
        let model = Recorder(preferences:prefs)
        func matches(_ seconds:Int, _ follow:Bool, _ width:Int)->Bool {
            let fresh = Recorder(preferences:prefs)
            return fresh.mode == .ready && fresh.settings.seconds == seconds &&
                   fresh.settings.follow == follow && fresh.settings.width == width
        }
        var errors=0
        if !matches(5,true,1440) {errors+=1}
        for seconds in [10,15,30,5] {
            for follow in [false,true] {
                for width in [1920,1280,1440] {
                    model.settings.seconds=seconds
                    model.settings.follow=follow
                    model.settings.width=width
                    if !matches(seconds,follow,width) {errors+=1}
                }
            }
        }
        prefs.set(22,forKey:"interval")
        prefs.set(400,forKey:"width")
        prefs.set("invalid",forKey:"mainOnly")
        if !matches(5,true,1440) {errors+=1}
        print("Fresh defaults, 24 configurations, invalid values. Failures: \(errors)")
        if errors != 0 {prefs.removePersistentDomain(forName:name);exit(1)}
    }
}
