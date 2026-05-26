import SwiftUI

@main
struct RemoteACDemoApp: App {
    init() {
        AppLogger.shared.info(
            category: "App",
            message: "冷启动，已清空本次开发日志",
            metadata: ["logFile": AppLogger.shared.logFileURL.path]
        )
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
