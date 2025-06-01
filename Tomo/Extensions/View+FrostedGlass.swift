import SwiftUI

extension View {
    @ViewBuilder
    func conditionalMaterial<S: Shape>(_ material: Material, in shape: S) -> some View {
        ConditionalMaterialView(content: self, material: material, shape: shape)
    }

    @ViewBuilder
    func conditionalMaterial(_ material: Material) -> some View {
        ConditionalMaterialView(content: self, material: material, shape: Rectangle())
    }

    @ViewBuilder
    func conditionalMaterialFill<S: Shape>(_ material: Material, shape: S) -> some View {
        ConditionalMaterialFillView(material: material, shape: shape)
    }
}

struct ConditionalMaterialView<Content: View, S: Shape>: View {
    let content: Content
    let material: Material
    let shape: S
    @State private var disableFrostedGlass = AppConfig.isFrostedGlassDisabled

    var body: some View {
        content
            .background(
                disableFrostedGlass ?
                    AnyView(shape.fill(Color(.controlBackgroundColor))) :
                    AnyView(shape.fill(material))
            )
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpacitySettingsChanged"))) { _ in
                disableFrostedGlass = AppConfig.isFrostedGlassDisabled
            }
    }
}

struct ConditionalMaterialFillView<S: Shape>: View {
    let material: Material
    let shape: S
    @State private var disableFrostedGlass = AppConfig.isFrostedGlassDisabled

    var body: some View {
        if disableFrostedGlass {
            shape.fill(Color(.controlBackgroundColor))
        } else {
            shape.fill(material)
        }
    }
}
