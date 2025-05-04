//
//  ContentView.swift
//  Atmos
//
//  Created by Daniel Corin on 4/15/25.
//

import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject private var appState: AppState
    @State private var isDragging = false

    var body: some View {
        ZStack {
            // Full-window frosted glass background including title bar
            VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
                .ignoresSafeArea()

            // Chat interface
            ChatView(viewModel: appState.chatAppState.chatViewModel)
        }
        .frame(minWidth: DesignSystem.Size.minWindowWidth, minHeight: DesignSystem.Size.minWindowHeight)
        .background(DesignSystem.Colors.clear)
        .sheet(isPresented: $appState.showSettings, onDismiss: nil) {
            SettingsView()
                .background(VisualEffectView(material: .windowBackground, blendingMode: .behindWindow))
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
        .environmentObject(AppState())
}
