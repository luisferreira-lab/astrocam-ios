import SwiftUI

@main
struct AstroCamApp: App {
    @StateObject private var camera = CameraController()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(camera)
                .preferredColorScheme(.dark)
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
                .onAppear {
                    UIApplication.shared.isIdleTimerDisabled = true // tela sempre acesa
                    camera.start()
                }
        }
        .onChange(of: phase) { _, p in
            if p == .active { camera.resume(); UIApplication.shared.isIdleTimerDisabled = true }
        }
    }
}
