import SwiftUI

// The property wrapper also builds with the standalone Swift command-line tools.
typealias ViewState<Value> = SwiftUI.State<Value>

#if os(macOS)
import AppKit

@main
struct MuliApp {
    @MainActor static func main() {
        let application = NSApplication.shared
        let delegate = MenuBarController()
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { application.run() }
    }
}
#else
@main
struct MuliApp: App {
    @ViewState private var session = CalendarSession()

    var body: some Scene {
        WindowGroup {
            CalendarScreen(session: session)
        }
    }
}
#endif
