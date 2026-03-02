import SwiftUI

struct SettingsLinkHandler: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .onReceive(NotificationCenter.default.publisher(for: .openSettings)) { notification in
                if let userInfo = notification.userInfo,
                   let tab = userInfo["tab"] as? String
                {
                    AppState.shared.openSettingsTab(tab)
                }
                openSettings()
            }
    }
}
