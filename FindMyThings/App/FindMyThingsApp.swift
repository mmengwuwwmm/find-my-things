import SwiftUI
// import FirebaseCore

@main
struct FindMyThingsApp: App {
    init() {
        // Temporary bypass: Needs GoogleService-Info.plist from Firebase Console
        // FirebaseApp.configure() 
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .task {
                    do {
                        try await VisionManager.shared.setupModels()
                        try await ReasonerService.shared.setupModels()
                        print("✅ Unified Vision Engine initialized successfully.")
                    } catch {
                        print("⚠️ Failed to initialize Vision Models: \(error)")
                        // Note: The app will continue, but Vision services will return modelsNotLoaded errors
                    }
                }
        }
    }
}
