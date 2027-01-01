import SwiftUI

@main
@MainActor
struct BrassSimulatorApp: App {
    var body: some Scene {
        WindowGroup {
            DemoView(presenter: DemoAssembler.assemble())
                .preferredColorScheme(.dark)
        }
    }
}
