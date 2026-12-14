import SwiftUI

public struct MulticolorGradient: View {
    @Binding var parameters: MulticolorGradientView.Parameters

    public init(parameters: Binding<MulticolorGradientView.Parameters>) { _parameters = parameters }
    public init(parameters: MulticolorGradientView.Parameters) {
        self.init(parameters: .init(get: { parameters }, set: { _ in assertionFailure() }))
    }
    public var body: some View { MulticolorGradientViewRepresentable(parameters: $parameters) }
}

public struct MulticolorGradientViewRepresentable {
    @Binding var parameters: MulticolorGradientView.Parameters

    public init(parameters: Binding<MulticolorGradientView.Parameters>) { _parameters = parameters }
    @MainActor public func updatePropertyToView(_ view: MulticolorGradientView) { view.parameters = parameters }

    @MainActor private func makeView() -> MulticolorGradientView {
        let view = MulticolorGradientView()
        updatePropertyToView(view)
        return view
    }
}

#if canImport(UIKit)
    extension MulticolorGradientViewRepresentable: UIViewRepresentable {
        public func makeUIView(context _: Context) -> MulticolorGradientView { makeView() }
        public func updateUIView(_ view: MulticolorGradientView, context _: Context) { updatePropertyToView(view) }
    }
#elseif canImport(AppKit)
    extension MulticolorGradientViewRepresentable: NSViewRepresentable {
        public func makeNSView(context _: Context) -> MulticolorGradientView { makeView() }
        public func updateNSView(_ view: MulticolorGradientView, context _: Context) { updatePropertyToView(view) }
    }
#else
    #error("unsupported platform")
#endif
