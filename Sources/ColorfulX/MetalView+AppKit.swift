//
//  MetalView+AppKit.swift
//
//
//  Created by 秋星桥 on 2024/8/13.
//

import Foundation

#if !canImport(UIKit) && canImport(AppKit)

    import AppKit

    open class NSMetalView: NSView {
        var metalLink: MetalLink? = try? .init()

        var qualifiedForUpdate: Bool {
            window != nil
                && frame.width > 0
                && frame.height > 0
                && alphaValue > 0
                && !isHiddenOrHasHiddenAncestor
        }

        init() {
            super.init(frame: .zero)

            wantsLayer = true
            if let metalLink, let layer {
                layer.isOpaque = false
                layer.backgroundColor = NSColor.clear.cgColor
                layer.addSublayer(metalLink.metalLayer)
                metalLink.displayLink.context = .view(self)
                metalLink.onSynchronizationUpdate = { [weak self] in
                    self?.vsyncCheckQualificationAndSend()
                }
            }
            updateQualificationCheck()
        }

        @available(*, unavailable)
        public required init?(coder _: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        deinit { metalLink = nil }

        func vsync() {}

        private func updateQualificationCheck() {
            metalLink?.displayLink.isPaused = !qualifiedForUpdate
        }

        override open var frame: NSRect {
            get { super.frame }
            set {
                super.frame = newValue
                updateQualificationCheck()
            }
        }

        override open func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            updateQualificationCheck()
        }

        override open var isHidden: Bool {
            get { super.isHidden }
            set {
                super.isHidden = newValue
                updateQualificationCheck()
            }
        }

        override open var alphaValue: CGFloat {
            get { super.alphaValue }
            set {
                super.alphaValue = newValue
                updateQualificationCheck()
            }
        }

        override open func viewDidHide() {
            super.viewDidHide()
            updateQualificationCheck()
        }

        override open func viewDidUnhide() {
            super.viewDidUnhide()
            updateQualificationCheck()
        }

        override open func viewDidMoveToSuperview() {
            super.viewDidMoveToSuperview()
            updateQualificationCheck()
        }

        override open func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            updateQualificationCheck()
        }

        private func vsyncCheckQualificationAndSend() {
            guard qualifiedForUpdate else {
                updateQualificationCheck()
                return
            }
            vsync()
        }

        override open func layout() {
            super.layout()
            updateQualificationCheck()
            metalLink?.updateDrawableSize(withBounds: bounds)
        }
    }
#endif
