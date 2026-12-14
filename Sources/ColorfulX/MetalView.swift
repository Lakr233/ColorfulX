#if canImport(UIKit)
    import UIKit
    public typealias MetalView = UIMetalView

    open class UIMetalView: UIView {
        var metalLink: MetalLink? = try? .init()
        var isLocallyQualifiedForUpdate: Bool {
            window != nil && bounds.width > 0 && bounds.height > 0 && alpha > 0 && !isHidden
        }
        var qualifiedForUpdate: Bool {
            guard isLocallyQualifiedForUpdate, frame.width > 0, frame.height > 0 else { return false }
            var ancestor = superview
            while let view = ancestor, !view.isHidden { ancestor = view.superview }
            return ancestor == nil
        }

        init() {
            super.init(frame: .zero)
            backgroundColor = .clear
            isOpaque = false
            guard let metalLink else { return }
            isUserInteractionEnabled = false
            layer.actions = MetalLink.disabledLayerActions
            attachMetalLink(metalLink, to: layer)
        }

        @available(*, unavailable)
        public required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }
        deinit { metalLink = nil }
        func vsync() {}
        fileprivate func updateQualificationCheck() { metalLink?.displayLink.isPaused = !isLocallyQualifiedForUpdate }

        override open var frame: CGRect {
            get { super.frame }
            set { updatingQualification { withoutActions { super.frame = newValue } } }
        }
        override open var bounds: CGRect {
            get { super.bounds }
            set { updatingQualification { withoutActions { super.bounds = newValue } } }
        }
        override open var center: CGPoint {
            get { super.center }
            set { withoutActions { super.center = newValue } }
        }
        override open var isHidden: Bool { didSet { updateQualificationCheck() } }
        override open var alpha: CGFloat { didSet { updateQualificationCheck() } }
        override open func didMoveToWindow() { updatingQualification { super.didMoveToWindow() } }
        override open func didMoveToSuperview() { updatingQualification { super.didMoveToSuperview() } }
        override open func layoutSubviews() {
            withoutActions {
                super.layoutSubviews()
                updateQualificationCheck()
                metalLink?.updateDrawableSize(withBounds: bounds)
            }
        }
    }
#elseif canImport(AppKit)
    import AppKit
    public typealias MetalView = NSMetalView

    open class NSMetalView: NSView {
        var metalLink: MetalLink? = try? .init()
        var qualifiedForUpdate: Bool {
            window != nil && frame.width > 0 && frame.height > 0 && alphaValue > 0 && !isHiddenOrHasHiddenAncestor
        }

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            if let metalLink, let layer { attachMetalLink(metalLink, to: layer) }
            updateQualificationCheck()
        }

        @available(*, unavailable)
        public required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }
        deinit { metalLink = nil }
        func vsync() {}
        fileprivate func updateQualificationCheck() { metalLink?.displayLink.isPaused = !qualifiedForUpdate }

        override open var frame: NSRect { didSet { updateQualificationCheck() } }
        override open var isHidden: Bool { didSet { updateQualificationCheck() } }
        override open var alphaValue: CGFloat { didSet { updateQualificationCheck() } }
        override open func setFrameSize(_ newSize: NSSize) { updatingQualification { super.setFrameSize(newSize) } }
        override open func viewDidHide() { updatingQualification { super.viewDidHide() } }
        override open func viewDidUnhide() { updatingQualification { super.viewDidUnhide() } }
        override open func viewDidMoveToSuperview() { updatingQualification { super.viewDidMoveToSuperview() } }
        override open func viewDidMoveToWindow() { updatingQualification { super.viewDidMoveToWindow() } }
        override open func layout() {
            super.layout()
            updateQualificationCheck()
            metalLink?.updateDrawableSize(withBounds: bounds)
        }
    }
#else
    #error("Unsupported Platform")
#endif

private extension MetalView {
    func attachMetalLink(_ metalLink: MetalLink, to hostLayer: CALayer) {
        hostLayer.isOpaque = false
        hostLayer.backgroundColor = metalLink.metalLayer.backgroundColor
        hostLayer.addSublayer(metalLink.metalLayer)
        metalLink.displayLink.context = .view(self)
        metalLink.onSynchronizationUpdate = { [weak self] in
            guard let self else { return }
            if qualifiedForUpdate { vsync() } else { updateQualificationCheck() }
        }
        updateQualificationCheck()
    }

    func updatingQualification(_ body: () -> Void) {
        body()
        updateQualificationCheck()
    }
}
