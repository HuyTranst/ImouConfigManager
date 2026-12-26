import SwiftUI

@main
struct ImouConfigManagerApp: App {
    var body: some Scene {
        WindowGroup {
            ConfigToolHomeView()
                .preferredColorScheme(.light)
        }
    }
}
