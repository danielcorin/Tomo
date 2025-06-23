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
    @EnvironmentObject private var providerManager: ProviderConfigurationManager
    @EnvironmentObject private var personaManager: PersonaManager
    @State private var hideTrafficLights: Bool = UserDefaults.standard.object(forKey: AppConfig.hideTrafficLightButtonsKey) as? Bool ?? false

    var body: some View {
        ZStack {
            // Full-window frosted glass background including title bar
            VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
                .ignoresSafeArea()

            // Chat interface
            ChatView(viewModel: appState.chatAppState.chatViewModel)
                .ignoresSafeArea(hideTrafficLights ? .all : [], edges: .top)

            // Model selector overlay
            if appState.isModelSelectorVisible {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()
                    .onTapGesture {
                        // Don't call appState.hideModelSelector() directly
                        // Let the ModelSelector handle its own animated dismissal
                        // We'll trigger this through a notification
                        NotificationCenter.default.post(name: NSNotification.Name("DismissModelSelector"), object: nil)
                    }

                ModelSelector(
                    selectorMode: $appState.selectorMode,
                    onModelSelected: { provider, model in
                        DispatchQueue.main.async {
                            providerManager.selectProvider(provider)
                            providerManager.selectModelForProvider(provider.id, model: model)
                            appState.hideModelSelector()
                        }
                    },
                    onPersonaSelected: { persona in
                        DispatchQueue.main.async {
                            if let persona = persona {
                                personaManager.selectPersona(persona)
                            } else {
                                personaManager.clearSelection()
                            }
                            appState.hideModelSelector()
                        }
                    },
                    onDismiss: {
                        DispatchQueue.main.async {
                            appState.hideModelSelector()
                        }
                    }
                )
                .padding(DesignSystem.Spacing.medium.value)
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .scale(scale: 0.95)),
                    removal: .opacity.combined(with: .scale(scale: 0.95))
                ))
            }
        }
        .frame(minWidth: DesignSystem.Size.minWindowWidth, minHeight: DesignSystem.Size.minWindowHeight)
        .background(DesignSystem.Colors.clear)
        .animation(.easeInOut(duration: 0.2), value: appState.isModelSelectorVisible)
        .onAppear {
            // Initial check
            self.hideTrafficLights = UserDefaults.standard.object(forKey: AppConfig.hideTrafficLightButtonsKey) as? Bool ?? false
            // Observe setting changes
            NotificationCenter.default.addObserver(forName: NSNotification.Name("WindowSettingsChanged"), object: nil, queue: .main) { _ in
                self.hideTrafficLights = UserDefaults.standard.object(forKey: AppConfig.hideTrafficLightButtonsKey) as? Bool ?? false
            }
        }
    }
}

// Custom NSVisualEffectView wrapper for SwiftUI
extension ContentView {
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
