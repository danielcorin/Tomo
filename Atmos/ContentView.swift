//
//  ContentView.swift
//  Atmos
//
//  Created by Daniel Corin on 4/15/25.
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var appState: AppState
    @State private var isDragging = false

    var body: some View {
        ZStack {
            // Full-window frosted glass background including title bar
            VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
                .ignoresSafeArea()

            // Content goes here
            VStack {
                Spacer()
                Text("Atmos")
                    .font(.title)
                    .foregroundColor(.secondary)
                Spacer()
            }
        }
        .frame(minWidth: 280, minHeight: 420)
        .background(Color.clear)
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

#Preview {
    ContentView()
        .environmentObject(AppState())
}
