import SwiftData
import SwiftUI

@main
struct GloveboxApp: App {
    @State private var session = Session()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .fontDesign(.rounded)
        }
        .modelContainer(for: [Account.self, Car.self, ServiceRecord.self])
    }
}

/// Shows the garage when someone is signed in, otherwise the sign-in screen.
struct RootView: View {
    @Environment(Session.self) private var session
    @Environment(\.modelContext) private var context

    var body: some View {
        ZStack {
            if let email = session.currentEmail {
                GarageView(ownerEmail: email)
                    .transition(.opacity)
            } else {
                AuthView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: session.currentEmail)
        .task { session.restore(using: context) }
    }
}
