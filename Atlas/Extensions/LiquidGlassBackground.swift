import SwiftUI

extension View {
    @ViewBuilder
    func atlasTabBehavior() -> some View {
        if #available(iOS 26, *) {
            tabBarMinimizeBehavior(.onScrollDown)
        } else {
            self
        }
    }

    @ViewBuilder
    func atlasPrimaryAction() -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.glassProminent)
        } else {
            buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
        }
    }
}

private struct AtlasGlass<S: Shape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let shape: S
    let tint: Color?
    let interactive: Bool
    let fallback: Color

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26, *), !reduceTransparency {
            let surface = Glass.regular.tint(tint)
            content.glassEffect(interactive ? surface.interactive() : surface, in: shape)
        } else {
            content.background(fallback, in: shape)
        }
    }
}

extension View {
    func atlasGlass<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = false,
                              fallback: Color = AtlasTheme.cardFill) -> some View {
        modifier(AtlasGlass(shape: shape, tint: tint, interactive: interactive, fallback: fallback))
    }
}
