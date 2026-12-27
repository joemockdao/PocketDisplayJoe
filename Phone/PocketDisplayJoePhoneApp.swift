import SwiftUI

@main
struct PocketDisplayJoePhoneApp: App {
    @State private var model = ClientModel()

    var body: some Scene {
        WindowGroup { RootView(model: model) }
    }
}
