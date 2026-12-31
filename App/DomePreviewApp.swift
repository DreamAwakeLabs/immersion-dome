import SwiftUI

@main
struct DomePreviewApp: App {
    /// Shared by the window and the immersive space, so the controls and the dome screen drive
    /// one player.
    @State private var model = DomePreviewModel()

    var body: some Scene {
        WindowGroup {
            ContentView().environment(model)
        }
        .windowResizability(.contentSize)

        ImmersiveSpace(id: DomeView.spaceID) {
            DomeView().environment(model)
        }
        .immersionStyle(selection: .constant(.full), in: .full)
    }
}
