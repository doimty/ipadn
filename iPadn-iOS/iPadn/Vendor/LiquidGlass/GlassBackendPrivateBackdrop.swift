// Derived from valzevul/Telegram-iOS (Telegram iOS contest 2025) commit b0ff7b0,
// submodules/TelegramUI/Components/LiquidGlass/Sources/GlassBackendPrivateBackdrop.swift.
// Telegram for iOS is licensed under GNU GPL v2 or later; this file keeps that license.
// Modified for iPadn (standalone UIKit, no Telegram Display/AsyncDisplayKit/MetalEngine).

import Foundation
import UIKit

// MARK: - Private Backdrop Backend

/// Primary backend using CABackdropLayer + CAFilter pipeline
/// Provides live backdrop sampling with blur and optional distortion
public final class GlassBackendPrivateBackdrop: GlassBackend {

    // MARK: - GlassBackend Protocol

    public static var kind: GlassBackendKind { .privateBackdrop }

    public static var requiredCapabilities: Set<GlassCapability> {
        return [.privateBackdropLayer, .privateFilters]
    }

    public static var estimatedCost: GlassBackendCost { .medium }

    public var config: GlassLensConfig {
        didSet {
            updateAppearance()
        }
    }

    public var layer: CALayer {
        return containerLayer
    }

    // MARK: - Layers

    private let containerLayer: CALayer
    private let shadowLayer: CALayer
    private var backdropLayer: CALayer?
    private let tintLayer: CALayer
    private let edgeHighlightLayer: CAGradientLayer
    private let innerShadowLayer: CALayer
    private let rimLayer: CALayer
    private let highlightLayer: CALayer

    // MARK: - Private API References

    private var filterChain: [AnyObject] = []
    private var colorMatrixFilter: NSObject?  // v0.3.5: Store reference for dynamic updates
    private var isBackdropSetUp = false

    // MARK: - State

    private var highlightProgress: CGFloat = 0
    private var pressedProgress: CGFloat = 0

    // MARK: - Idle/Active State Management

    /// Blur radius when idle - v0.3.4: Restored to subtle blur for glass feel
    private let idleBlurRadius: CGFloat = 1.5
    /// Current effective blur radius (animated between idle and active)
    private var currentBlurRadius: CGFloat = 1.5
    /// Current refraction strength (0 in idle, config value when active)
    private var currentRefractionStrength: CGFloat = 0

    // MARK: - Initialization

    public init(config: GlassLensConfig = GlassLensConfig()) throws {
        self.config = config

        // Verify private APIs are available
        guard GlassCapabilities.current.isPrivateBackdropAvailable else {
            throw GlassBackendError.privateAPIUnavailable
        }

        // Create container layer
        self.containerLayer = CALayer()

        // Shadow layer
        self.shadowLayer = CALayer()
        shadowLayer.shadowColor = UIColor.black.cgColor
        shadowLayer.shadowOpacity = 0
        shadowLayer.shadowRadius = 4
        shadowLayer.shadowOffset = CGSize(width: 0, height: 2)

        // Tint layer
        self.tintLayer = CALayer()

        // Edge highlight layer
        self.edgeHighlightLayer = CAGradientLayer()
        edgeHighlightLayer.type = .radial
        edgeHighlightLayer.startPoint = CGPoint(x: 0.3, y: 0.2)
        edgeHighlightLayer.endPoint = CGPoint(x: 1.0, y: 1.0)

        // Inner shadow layer
        self.innerShadowLayer = CALayer()

        // Rim layer for edge glow
        self.rimLayer = CALayer()

        // Highlight layer
        self.highlightLayer = CALayer()
        highlightLayer.opacity = 0

        // Build layer hierarchy
        containerLayer.addSublayer(shadowLayer)
        // backdropLayer will be inserted here
        containerLayer.addSublayer(tintLayer)
        containerLayer.addSublayer(edgeHighlightLayer)
        containerLayer.addSublayer(innerShadowLayer)
        containerLayer.addSublayer(rimLayer)
        containerLayer.addSublayer(highlightLayer)

        // Setup backdrop
        try setupBackdrop()
        updateAppearance()
    }

    // MARK: - Private API Setup

    private func setupBackdrop() throws {
        // iPadn: Use CALayer's autoreleased factory instead of manually pairing alloc/init.
        let selector = NSSelectorFromString("layer")
        guard let type = NSClassFromString("CABackdropLayer") as? CALayer.Type,
              type.responds(to: selector),
              let backdrop = (type as AnyObject).perform(selector)?.takeUnretainedValue() as? CALayer else {
            throw GlassBackendError.privateAPIUnavailable
        }
        self.backdropLayer = backdrop

        // Apply filter chain
        try applyFilterChain(to: backdrop)

        // Insert backdrop layer after shadow
        containerLayer.insertSublayer(backdrop, above: shadowLayer)

        // Start with idle state opacity (visible frosted glass effect)
        backdrop.opacity = 0.5

        isBackdropSetUp = true
    }

    private func applyFilterChain(to layer: CALayer) throws {
        filterChain.removeAll()

        // iPadn: Fail over unless the first filter really is a Gaussian blur.
        let capabilities = GlassCapabilities.current
        guard let blurFilter = capabilities.makeFilter("gaussianBlur") else {
            throw GlassBackendError.filterNotAvailable("gaussianBlur")
        }
        blurFilter.setValue(currentBlurRadius, forKey: "inputRadius")
        filterChain.append(blurFilter)

        // 2. Color Saturation (optional, enhances glass feel)
        if let satFilter = capabilities.makeFilter("colorSaturate") {
            satFilter.setValue(config.blur.saturation, forKey: "inputAmount")
            filterChain.append(satFilter)
        }

        // 3. Brightness adjustment (optional)
        if let brightFilter = capabilities.makeFilter("colorBrightness") {
            brightFilter.setValue(config.blur.brightness - 1.0, forKey: "inputAmount")
            filterChain.append(brightFilter)
        }

        // 4. Color Matrix for refraction - use currentRefractionStrength (0 in idle, animated to full)
        // v0.3.5: Store reference for dynamic updates (don't rely on hardcoded index)
        if config.refraction.policy == .trueRefraction, let matrixFilter = capabilities.makeFilter("colorMatrix") {
            var matrix = Self.refractionColorMatrix(isDark: config.theme.isDark, strength: currentRefractionStrength)
            matrixFilter.setValue(
                NSValue(bytes: &matrix, objCType: "{CAColorMatrix=ffffffffffffffffffff}"),
                forKey: "inputColorMatrix"
            )
            self.colorMatrixFilter = matrixFilter
            filterChain.append(matrixFilter)
        }

        // Apply filters to layer
        layer.filters = filterChain
    }

    /// Create color matrix that simulates refraction color shift
    private static func refractionColorMatrix(isDark: Bool, strength: CGFloat) -> [Float32] {
        let s = Float32(strength)

        if isDark {
            // Dark mode: subtle cool shift
            return [
                1.0 + s * 0.08, -s * 0.02, -s * 0.01, 0.0, s * 0.05,
                -s * 0.01, 1.0 + s * 0.02, -s * 0.01, 0.0, s * 0.05,
                -s * 0.01, -s * 0.02, 1.0 + s * 0.1, 0.0, s * 0.05,
                0.0, 0.0, 0.0, 1.0, 0.0
            ]
        } else {
            // Light mode: subtle warm shift
            return [
                1.0 + s * 0.1, -s * 0.02, -s * 0.01, 0.0, -s * 0.08,
                -s * 0.01, 1.0 + s * 0.06, -s * 0.01, 0.0, -s * 0.08,
                -s * 0.01, -s * 0.02, 1.0 + s * 0.02, 0.0, -s * 0.08,
                0.0, 0.0, 0.0, 1.0, 0.0
            ]
        }
    }

    // MARK: - Appearance Updates

    private func updateAppearance() {
        let bounds = config.bounds
        let shape = config.shape
        let theme = config.theme

        // Update container
        containerLayer.frame = bounds
        containerLayer.masksToBounds = false

        let localBounds = CGRect(origin: .zero, size: bounds.size)
        let maskPath = shape.path(in: localBounds)

        // Update shadow
        shadowLayer.frame = localBounds
        shadowLayer.shadowOpacity = Float(config.shadow.opacity)
        shadowLayer.shadowRadius = config.shadow.radius
        shadowLayer.shadowOffset = config.shadow.offset
        shadowLayer.shadowColor = config.shadow.color.cgColor
        shadowLayer.shadowPath = maskPath

        // Update backdrop layer
        if let backdrop = backdropLayer {
            backdrop.frame = localBounds
            backdrop.masksToBounds = true

            let backdropMask = CAShapeLayer()
            backdropMask.path = maskPath
            backdrop.mask = backdropMask

            // Update blur radius if changed
            updateBlurRadius()
        }

        // Update tint layer (visible glass tint for frosted effect)
        tintLayer.frame = localBounds
        tintLayer.backgroundColor = theme.tintColor.withAlphaComponent(theme.tintAlpha).cgColor
        let tintMask = CAShapeLayer()
        tintMask.path = maskPath
        tintLayer.mask = tintMask

        // Update edge highlight
        updateEdgeHighlight(bounds: localBounds, maskPath: maskPath)

        // Update inner shadow
        updateInnerShadow(bounds: localBounds, maskPath: maskPath)

        // Update rim layer
        updateRimLayer(bounds: localBounds, maskPath: maskPath)

        // Update highlight layer
        highlightLayer.frame = localBounds
        highlightLayer.backgroundColor = config.highlight.color.cgColor
        let highlightMask = CAShapeLayer()
        highlightMask.path = maskPath
        highlightLayer.mask = highlightMask
    }

    private func updateBlurRadius() {
        guard let blurFilter = filterChain.first as? NSObject else { return }
        blurFilter.setValue(currentBlurRadius, forKey: "inputRadius")
        backdropLayer?.filters = filterChain
    }

    /// Update filters based on current state (blur radius + refraction strength)
    private func updateFiltersForState() {
        guard let backdrop = backdropLayer else { return }

        // Update blur radius
        if let blurFilter = filterChain.first as? NSObject {
            blurFilter.setValue(currentBlurRadius, forKey: "inputRadius")
        }

        // v0.3.5: Update refraction color matrix using stored reference (not hardcoded index)
        if config.refraction.policy == .trueRefraction, let matrixFilter = colorMatrixFilter {
            var matrix = Self.refractionColorMatrix(isDark: config.theme.isDark, strength: currentRefractionStrength)
            matrixFilter.setValue(
                NSValue(bytes: &matrix, objCType: "{CAColorMatrix=ffffffffffffffffffff}"),
                forKey: "inputColorMatrix"
            )
        }

        // Re-apply filters
        backdrop.filters = filterChain
    }

    private func updateEdgeHighlight(bounds: CGRect, maskPath: CGPath) {
        // DISABLED: Radial gradient creates visible circular artifact
        // The rim layer (Fresnel effect) is the primary visual element for liquid glass
        edgeHighlightLayer.isHidden = true
    }

    private func updateInnerShadow(bounds: CGRect, maskPath: CGPath) {
        innerShadowLayer.frame = bounds

        // Very subtle inner shadow
        let outerPath = CGMutablePath()
        outerPath.addRect(bounds.insetBy(dx: -20, dy: -20))
        outerPath.addPath(maskPath)

        innerShadowLayer.shadowPath = outerPath
        innerShadowLayer.masksToBounds = true
        innerShadowLayer.shadowColor = UIColor.black.cgColor
        innerShadowLayer.shadowOffset = CGSize(width: 0, height: 0.5)
        innerShadowLayer.shadowOpacity = Float(config.shadow.opacity * 0.2)
        innerShadowLayer.shadowRadius = 1

        let innerMask = CAShapeLayer()
        innerMask.path = maskPath
        innerMask.fillRule = .evenOdd
        innerShadowLayer.mask = innerMask
    }

    private func updateRimLayer(bounds: CGRect, maskPath: CGPath) {
        let rim = config.rim
        rimLayer.frame = bounds

        // Dark edge beneath white rim for contrast - very subtle to not overpower rim
        let darkEdgeShape = CAShapeLayer()
        darkEdgeShape.path = maskPath
        darkEdgeShape.fillColor = nil
        darkEdgeShape.strokeColor = UIColor.black.withAlphaComponent(0.04).cgColor
        darkEdgeShape.lineWidth = 0.5

        // White rim stroke - THE main visible element, prominent glowing edge
        let rimShape = CAShapeLayer()
        rimShape.path = maskPath
        rimShape.fillColor = nil
        rimShape.strokeColor = UIColor.white.withAlphaComponent(min(rim.intensity * 1.2, 1.0)).cgColor
        rimShape.lineWidth = 2.5

        // Very strong glow effect for Fresnel rim - the key iOS 26 glass look
        rimShape.shadowColor = UIColor.white.cgColor
        rimShape.shadowOffset = .zero
        rimShape.shadowRadius = 10
        rimShape.shadowOpacity = Float(min(rim.intensity * 0.9, 1.0))

        rimLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        rimLayer.addSublayer(darkEdgeShape)
        rimLayer.addSublayer(rimShape)

        let rimMask = CAShapeLayer()
        rimMask.path = maskPath
        rimLayer.mask = rimMask
    }

    // MARK: - GlassBackend Methods

    public func render() {
        updateAppearance()
    }

    public func setHighlightProgress(_ progress: CGFloat, animated: Bool) {
        self.highlightProgress = progress

        // Animate highlight layer opacity
        let targetOpacity = Float(progress * config.highlight.maxAlpha)
        if animated {
            let animation = CABasicAnimation(keyPath: "opacity")
            animation.fromValue = highlightLayer.opacity
            animation.toValue = targetOpacity
            animation.duration = config.highlight.animationDuration
            animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
            highlightLayer.add(animation, forKey: "highlightOpacity")
        }
        highlightLayer.opacity = targetOpacity

        // Animate blur radius: idle (0.5) → active (config.blur.radius)
        let targetBlur = idleBlurRadius + (config.blur.radius - idleBlurRadius) * progress
        currentBlurRadius = targetBlur

        // Animate refraction strength: 0 → config value
        let targetRefraction = config.refraction.strength * progress
        currentRefractionStrength = targetRefraction

        // Update filters with new values
        updateFiltersForState()

        // Animate backdrop opacity (more visible when active)
        let backdropOpacity: Float = Float(0.5 + progress * 0.5)  // 0.5 idle → 1.0 active
        if animated {
            let opacityAnim = CABasicAnimation(keyPath: "opacity")
            opacityAnim.fromValue = backdropLayer?.opacity
            opacityAnim.toValue = backdropOpacity
            opacityAnim.duration = config.highlight.animationDuration
            backdropLayer?.add(opacityAnim, forKey: "backdropOpacity")
        }
        backdropLayer?.opacity = backdropOpacity
    }

    public func setPressedProgress(_ progress: CGFloat, animated: Bool) {
        self.pressedProgress = progress

        let scale = 1.0 - (progress * 0.05)

        if animated {
            let animation = CASpringAnimation(keyPath: "transform.scale")
            animation.fromValue = containerLayer.presentation()?.value(forKeyPath: "transform.scale") ?? 1.0
            animation.toValue = scale
            animation.damping = 15
            animation.stiffness = 300
            animation.mass = 1.0
            animation.duration = animation.settlingDuration
            containerLayer.add(animation, forKey: "pressScale")
        }

        containerLayer.transform = CATransform3DMakeScale(scale, scale, 1.0)
    }

    public func invalidate() {
        backdropLayer?.removeFromSuperlayer()
        backdropLayer = nil
        filterChain.removeAll()
        colorMatrixFilter = nil  // v0.3.5: Clear stored reference
        containerLayer.removeAllAnimations()
        isBackdropSetUp = false
    }

    // MARK: - Theme Update

    public func updateTheme(isDark: Bool) {
        var newConfig = config
        newConfig.theme = isDark ? .dark : .light
        self.config = newConfig

        // Rebuild filter chain with new theme
        if let backdrop = backdropLayer {
            try? applyFilterChain(to: backdrop)
        }
    }

    // MARK: - Refraction Strength

    public func setRefractionStrength(_ strength: CGFloat, animated: Bool) {
        var newConfig = config
        newConfig.refraction.strength = strength
        self.config = newConfig

        // Update color matrix filter
        if let backdrop = backdropLayer {
            try? applyFilterChain(to: backdrop)
        }
    }
}

// MARK: - Factory

extension GlassBackendPrivateBackdrop {

    /// Create a standard lens backend with default settings
    public static func standardLens(bounds: CGRect, isDark: Bool) -> GlassBackendPrivateBackdrop? {
        var config = GlassLensConfig()
        config.bounds = bounds
        config.shape = .capsule
        config.theme = isDark ? .dark : .light

        return try? GlassBackendPrivateBackdrop(config: config)
    }
}
