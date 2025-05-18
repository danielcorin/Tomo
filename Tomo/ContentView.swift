//
//  ContentView.swift
//  Tomo
//
//  Created by Daniel Corin on 4/15/25.
//

import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject private var appState: AppState
    @State private var isDragging = false
    @State private var hideTrafficLights: Bool = UserDefaults.standard.object(forKey: AppConfig.hideTrafficLightButtonsKey) as? Bool ?? true

    var body: some View {
        ZStack {
            // Full-window frosted glass background including title bar
            VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
                .ignoresSafeArea()

            // Chat interface
            ChatView(viewModel: appState.chatAppState.chatViewModel)
                .padding(.top, hideTrafficLights ? 0 : 1)
        }
        .frame(minWidth: DesignSystem.Size.minWindowWidth, minHeight: DesignSystem.Size.minWindowHeight)
        .background(DesignSystem.Colors.clear)
        .sheet(isPresented: $appState.showSettings, onDismiss: nil) {
            SettingsView()
                .background(VisualEffectView(material: .windowBackground, blendingMode: .behindWindow))
        }
        .onAppear {
            // Initial check
            self.hideTrafficLights = UserDefaults.standard.object(forKey: AppConfig.hideTrafficLightButtonsKey) as? Bool ?? true
            // Observe setting changes
            NotificationCenter.default.addObserver(forName: NSNotification.Name("WindowSettingsChanged"), object: nil, queue: .main) { _ in
                self.hideTrafficLights = UserDefaults.standard.object(forKey: AppConfig.hideTrafficLightButtonsKey) as? Bool ?? true
            }
        }
    }

    // Custom NSVisualEffectView wrapper for SwiftUI
    struct VisualEffectView: NSViewRepresentable {
        let material: NSVisualEffectView.Material
        let blendingMode: NSVisualEffectView.BlendingMode

        func makeNSView(context: Context) -> NSVisualEffectView {
            let view = NSVisualEffectView()
            view.material = material
            view.blendingMode = blendingMode
            view.state = .active
            return view
        }

        func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
            nsView.material = material
            nsView.blendingMode = blendingMode
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AppState.shared)
}
