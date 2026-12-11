import SwiftUI
import ManiSwiftUIComponents

/// Tab content for a signed-in user who has no organization yet. The Settings tab stays reachable for sign out.
struct NoOrganizationView: View {
    let onCreate: () -> Void

    var body: some View {
        ManiEmptyState(icon: .store, title: "No organization available",
                       message: "Create an organization or accept an invitation to get started.",
                       actionTitle: "Create organization", action: onCreate)
    }
}
