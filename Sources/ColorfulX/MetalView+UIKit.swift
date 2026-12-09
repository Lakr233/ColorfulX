//
//  MetalView+UIKit.swift
//
//
//  Created by 秋星桥 on 2024/8/13.
//

#if canImport(UIKit)
    import UIKit

    open class UIMetalView: UIView {
        var metalLink: MetalLink? = try? .init()

        private var isLocallyQualifiedForUpdate: Bool {
            window != nil
                && bounds.width > 0
                && bounds.height > 0
                && alpha > 0
                && !isHidden
        }

        private var hasHiddenAncestor: Bool {
            var current = superview
            while let view = current {
                if view.isHidden {
                    return true
                }
                current = view.superview
            }
            return false
        }

        var qualifiedForUpdate: Bool {
            isLocallyQualifiedForUpdate
                && frame.width > 0
                && frame.height > 0
                && !hasHiddenAncestor
        }

        init() {
            super.init(frame: .zero)
            backgroundColor = .clear
            layer.isOpaque = false
            layer.backgroundColor = UIColor.clear.cgColor

            guard let metalLink else { return }

            isUserInteractionEnabled = false

            layer.actions = [
                "position": NSNull(),
                "bounds": NSNull(),
                "frame": NSNull(),
                "transform": NSNull(),
                "sublayerTransform": NSNull(),
            ]
            layer.addSublayer(metalLink.metalLayer)
            metalLink.displayLink.context = .view(self)
            metalLink.onSynchronizationUpdate = { [weak self] in
                self?.vsyncCheckQualificationAndSend()
            }
            updateQualificationCheck()
        }

        @available(*, unavailable)
        public required init?(coder _: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        deinit { metalLink = nil }

        private func updateQualificationCheck() {
            // Only pause DisplayLink for local view properties that UIKit reports via overrides.
            // UIKit has no viewDidHide/viewDidUnhide callback for ancestors, so ancestor isHidden
            // is re-evaluated on each tick to skip rendering without getting stuck when unhidden.
            metalLink?.displayLink.isPaused = !isLocallyQualifiedForUpdate
        }

        override open var frame: CGRect {
            get { super.frame }
            set {
                CATransaction.begin()
                CATransaction.setDisableActions(true)

                super.frame = newValue
                CATransaction.commit()
                updateQualificationCheck()
            }
        }

        override open var bounds: CGRect {
            get { super.bounds }
            set {
                CATransaction.begin()
                CATransaction.setDisableActions(true)

                super.bounds = newValue
                CATransaction.commit()
                updateQualificationCheck()
            }
        }

        override open var center: CGPoint {
            get { super.center }
            set {
                CATransaction.begin()
                CATransaction.setDisableActions(true)

                super.center = newValue
                CATransaction.commit()
            }
        }

        override open var isHidden: Bool {
            get { super.isHidden }
            set {
                super.isHidden = newValue
                updateQualificationCheck()
            }
        }

        override open var alpha: CGFloat {
            get { super.alpha }
            set {
                super.alpha = newValue
                updateQualificationCheck()
            }
        }

        override open func didMoveToWindow() {
            super.didMoveToWindow()
            updateQualificationCheck()
        }

        override open func didMoveToSuperview() {
            super.didMoveToSuperview()
            updateQualificationCheck()
        }

        private func vsyncCheckQualificationAndSend() {
            guard qualifiedForUpdate else {
                updateQualificationCheck()
                return
            }
            vsync()
        }

        func vsync() {}

        override open func layoutSubviews() {
            CATransaction.begin()
            CATransaction.setDisableActions(true)

            super.layoutSubviews()
            updateQualificationCheck()
            metalLink?.updateDrawableSize(withBounds: bounds)

            CATransaction.commit()
        }
    }
#endif
