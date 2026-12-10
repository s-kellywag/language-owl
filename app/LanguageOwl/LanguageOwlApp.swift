import SwiftUI

@main
struct LanguageOwlApp: App {
    @StateObject private var model: AppModel

    init() {
        Appearance.install()
        let m = AppModel()
        #if DEBUG
        // Screenshot runs: start on a given sample course and day with fresh data.
        let o = LaunchOptions.current
        if let id = o.sampleCourse { m.useSample(id, day: o.sampleDay) } else if o.resetData { m.wipeAll() }
        #endif
        _model = StateObject(wrappedValue: m)
    }

    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(model)
        }
    }
}
