// Derived from valzevul/Telegram-iOS (Telegram iOS contest 2025) commit b0ff7b0,
// submodules/TelegramUI/Components/LiquidGlass/Sources/GlassBackendVisualEffectFallback.swift.
// Telegram for iOS is licensed under GNU GPL v2 or later; this file keeps that license.
// Modified for iPadn (standalone UIKit, no Telegram Display/AsyncDisplayKit/MetalEngine).

import Foundation
import UIKit

// MARK: - Visual Effect Fallback Backend

/// Safety net backend using UIVisualEffectView
/// This is the fallback when private APIs are unavailable
public final class GlassBackendVisualEffectFallback: GlassBackend {

    // MARK: - GlassBackend Protocol

    public static var kind: GlassBackendKind { .visualEffectFallback }

    public static var requiredCapabilities: Set<GlassCapability> {
        return [.visualEffectView]
    }

    public static var estimatedCost: GlassBackendCost { .low }

    public var config: GlassLensConfig {
        didSet {
            updateAppearance()
        }
    }

    public var layer: CALayer {
        return containerView.layer
    }

    /// The container view that holds the blur effect view and all decorative layers
    public var view: UIView? {
        return containerView
    }

    // MARK: - Views

    private let containerView: UIView
    private let blurEffectView: UIVisualEffectView
    private let decorativeView: UIView

    // MARK: - Layers (added to decorativeView.layer)

    private let shadowLayer: CALayer
    private let tintLayer: CALayer
    private let edgeHighlightLayer: CAGradientLayer
    private let bottomIridescentLayer: CAGradientLayer  // Bottom iridescent glow
    private let innerShadowLayer: CALayer
    private let darkEdgeLayer: CAShapeLayer  // Dark edge beneath white rim for contrast
    private let rimLayer: CAShapeLayer
    private let highlightLayer: CALayer
    private var bulgeLayer: CAGradientLayer?

    // MARK: - State

    private var highlightProgress: CGFloat = 0
    private var pressedProgress: CGFloat = 0

    // MARK: - Initialization

    public init(config: GlassLensConfig = GlassLensConfig()) {
        self.config = config

        // Create container view
        self.containerView = UIView()
        containerView.backgroundColor = .clear
        containerView.clipsToBounds = false

        // iPadn: Keep the material visible when the private backdrop is unavailable.
        let blurEffect = UIBlurEffect(style: .systemUltraThinMaterial)
        self.blurEffectView = UIVisualEffectView(effect: blurEffect)
        blurEffectView.clipsToBounds = true

        // Create decorative view for glass rim/highlight layers
        self.decorativeView = UIView()
        decorativeView.backgroundColor = .clear
        decorativeView.isUserInteractionEnabled = false

        // Shadow layer (subtle drop shadow for depth)
        self.shadowLayer = CALayer()
        shadowLayer.shadowColor = UIColor.black.cgColor
        shadowLayer.shadowOpacity = 0.1
        shadowLayer.shadowRadius = 6
        shadowLayer.shadowOffset = CGSize(width: 0, height: 2)

        // Tint layer - use a GRAY tint for contrast against white background
        // White tint on white background = invisible; gray creates subtle differentiation
        self.tintLayer = CALayer()
        tintLayer.backgroundColor = UIColor(white: 0.85, alpha: 0.25).cgColor  // Gray for contrast

        // Edge highlight layer (radial gradient for glossiness at top-left)
        self.edgeHighlightLayer = CAGradientLayer()
        edgeHighlightLayer.type = .radial
        edgeHighlightLayer.startPoint = CGPoint(x: 0.25, y: 0.15)
        edgeHighlightLayer.endPoint = CGPoint(x: 1.0, y: 1.0)

        // Bottom iridescent layer - rainbow glow at bottom (pink/purple/blue)
        self.bottomIridescentLayer = CAGradientLayer()
        bottomIridescentLayer.type = .axial
        bottomIridescentLayer.startPoint = CGPoint(x: 0.0, y: 0.5)
        bottomIridescentLayer.endPoint = CGPoint(x: 1.0, y: 1.0)

        // Inner shadow layer (concave depth effect)
        self.innerShadowLayer = CALayer()

        // Dark edge layer - thin dark stroke beneath white rim for definition
        // Creates contrast so the pill is visible on light backgrounds
        self.darkEdgeLayer = CAShapeLayer()
        darkEdgeLayer.fillColor = nil
        darkEdgeLayer.strokeColor = UIColor.black.withAlphaComponent(0.12).cgColor
        darkEdgeLayer.lineWidth = 1.0

        // Rim layer - SUBTLE WHITE glow (like real glass)
        // Creates the "glass edge catching light" effect (Fresnel)
        // Idle state is subtle - bright effects show during transitions
        self.rimLayer = CAShapeLayer()
        rimLayer.fillColor = nil
        // Soft white rim - subtle glass edge
        rimLayer.strokeColor = UIColor.white.withAlphaComponent(0.5).cgColor
        rimLayer.lineWidth = 1.0
        // Soft white glow
        rimLayer.shadowColor = UIColor.white.cgColor
        rimLayer.shadowOffset = .zero
        rimLayer.shadowRadius = 4
        rimLayer.shadowOpacity = 0.35

        // Highlight layer (tap feedback overlay)
        self.highlightLayer = CALayer()
        highlightLayer.opacity = 0

        // Build view hierarchy
        containerView.addSubview(blurEffectView)
        containerView.addSubview(decorativeView)

        // Build layer hierarchy on decorative view
        decorativeView.layer.addSublayer(shadowLayer)
        decorativeView.layer.addSublayer(tintLayer)
        decorativeView.layer.addSublayer(edgeHighlightLayer)
        decorativeView.layer.addSublayer(bottomIridescentLayer)  // Bottom rainbow glow
        decorativeView.layer.addSublayer(innerShadowLayer)
        decorativeView.layer.addSublayer(darkEdgeLayer)  // Dark edge beneath rim for contrast
        decorativeView.layer.addSublayer(rimLayer)
        decorativeView.layer.addSublayer(highlightLayer)

        // Initial setup
        updateAppearance()
    }

    // MARK: - Appearance Updates

    private func updateAppearance() {
        let bounds = config.bounds
        let shape = config.shape
        let localBounds = CGRect(origin: .zero, size: bounds.size)
        let maskPath = shape.path(in: localBounds)

        // Update container view
        containerView.frame = bounds

        // Configure blur view with glass shape mask
        blurEffectView.frame = localBounds
        let blurMaskLayer = CAShapeLayer()
        blurMaskLayer.frame = localBounds
        blurMaskLayer.path = maskPath
        blurEffectView.layer.mask = blurMaskLayer

        // Update decorative view
        decorativeView.frame = localBounds

        // Update shadow - subtle drop shadow for depth
        shadowLayer.frame = localBounds
        shadowLayer.shadowOpacity = Float(config.shadow.opacity * 0.8)
        shadowLayer.shadowRadius = config.shadow.radius
        shadowLayer.shadowOffset = config.shadow.offset
        shadowLayer.shadowColor = config.shadow.color.cgColor
        shadowLayer.shadowPath = maskPath

        // Tint layer - EXTREMELY subtle fill for glass lens effect
        // Reference shows nearly transparent glass - rim is the main visible element
        // Almost invisible tint
        tintLayer.frame = localBounds
        tintLayer.isHidden = false
        // EXTREMELY subtle tint - barely visible
        let tintBrightness: CGFloat = config.theme.isDark ? 1.0 : 0.0
        let tintAlpha: CGFloat = config.theme.isDark ? 0.02 : 0.03  // Nearly invisible
        tintLayer.backgroundColor = UIColor(white: tintBrightness, alpha: tintAlpha).cgColor

        // Apply shape mask to tint layer
        let tintMask = CAShapeLayer()
        tintMask.path = maskPath
        tintLayer.mask = tintMask

        // Update edge highlight - iridescent glossy effect
        updateEdgeHighlight(bounds: localBounds, maskPath: maskPath)

        // Update bottom iridescent glow - rainbow colors at bottom
        updateBottomIridescent(bounds: localBounds, maskPath: maskPath)

        // Update inner shadow - very subtle depth
        updateInnerShadow(bounds: localBounds, maskPath: maskPath)

        // Update rim layer - this is the main visual indicator of the glass lens
        updateRimLayer(bounds: localBounds, maskPath: maskPath)

        // Update highlight layer
        highlightLayer.frame = localBounds
        highlightLayer.backgroundColor = config.highlight.color.cgColor
        let highlightMask = CAShapeLayer()
        highlightMask.path = maskPath
        highlightLayer.mask = highlightMask

        // Apply cheap refraction approximation (subtle gradient bulge)
        if config.refraction.policy == .cheapApprox {
            applyCheapRefraction()
        } else {
            bulgeLayer?.removeFromSuperlayer()
            bulgeLayer = nil
        }
    }

    private func updateRimLayer(bounds: CGRect, maskPath: CGPath) {
        rimLayer.frame = bounds

        // Create an INSET path so the stroke is fully visible inside the shape
        let insetBounds = CGRect(origin: .zero, size: bounds.size).insetBy(dx: 0.75, dy: 0.75)
        let insetPath = config.shape.path(in: insetBounds)
        rimLayer.path = insetPath

        // Rim - SUBTLE WHITE glow (like real glass)
        // Idle state is very subtle - reference iOS 26 shows barely visible rim at rest
        // Full effect becomes visible during interactions (via alpha change on parent lens view)
        let rimAlpha: CGFloat = config.theme.isDark ? 0.3 : 0.4  // Reduced for subtle idle appearance
        rimLayer.strokeColor = UIColor.white.withAlphaComponent(rimAlpha).cgColor
        rimLayer.lineWidth = 1.0

        // Soft white glow - reduced for subtle idle appearance
        rimLayer.shadowColor = UIColor.white.cgColor
        rimLayer.shadowOffset = .zero
        rimLayer.shadowRadius = 4
        rimLayer.shadowOpacity = config.theme.isDark ? 0.2 : 0.3  // Reduced from 0.3/0.35

        // Dark edge layer - very subtle for definition
        darkEdgeLayer.frame = bounds
        let darkEdgeInset = CGRect(origin: .zero, size: bounds.size).insetBy(dx: 0.5, dy: 0.5)
        let darkEdgePath = config.shape.path(in: darkEdgeInset)
        darkEdgeLayer.path = darkEdgePath
        // Very subtle dark edge
        let darkEdgeAlpha: CGFloat = config.theme.isDark ? 0.02 : 0.03
        darkEdgeLayer.strokeColor = UIColor.black.withAlphaComponent(darkEdgeAlpha).cgColor
        darkEdgeLayer.lineWidth = 0.5
    }

    private func updateEdgeHighlight(bounds: CGRect, maskPath: CGPath) {
        edgeHighlightLayer.frame = CGRect(origin: .zero, size: bounds.size)

        // Iridescent highlight - HIDDEN by default (only show during transitions)
        // In idle state, glass should be subtle like real glass
        edgeHighlightLayer.opacity = 0  // Hidden in idle state

        // Subtle white highlight for idle state (not iridescent)
        let highlightAlpha: CGFloat = config.theme.isDark ? 0.15 : 0.2

        // Soft white gradient - subtle glass reflection
        let whiteColor = UIColor.white.withAlphaComponent(highlightAlpha)
        let clearColor = UIColor.clear

        edgeHighlightLayer.colors = [
            whiteColor.cgColor,
            clearColor.cgColor
        ]
        edgeHighlightLayer.locations = [0.0, 0.5]

        // Position the highlight at top-left for realistic glass reflection
        edgeHighlightLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        edgeHighlightLayer.endPoint = CGPoint(x: 1.0, y: 1.0)

        let edgeMask = CAShapeLayer()
        edgeMask.path = maskPath
        edgeHighlightLayer.mask = edgeMask
    }

    private func updateBottomIridescent(bounds: CGRect, maskPath: CGPath) {
        bottomIridescentLayer.frame = CGRect(origin: .zero, size: bounds.size)

        // Rainbow/iridescent glow - HIDDEN by default (only show during transitions)
        // In idle state, glass should be subtle like real glass
        bottomIridescentLayer.opacity = 0  // Hidden in idle state

        // Configure the iridescent colors (will be shown during animation)
        let iridescentAlpha: CGFloat = config.theme.isDark ? 0.4 : 0.5

        // Colors from left to right: pink → purple → cyan/blue
        let pinkColor = UIColor(red: 1.0, green: 0.35, blue: 0.65, alpha: iridescentAlpha)
        let purpleColor = UIColor(red: 0.65, green: 0.25, blue: 0.95, alpha: iridescentAlpha)
        let blueColor = UIColor(red: 0.25, green: 0.55, blue: 1.0, alpha: iridescentAlpha)
        let cyanColor = UIColor(red: 0.2, green: 0.9, blue: 1.0, alpha: iridescentAlpha * 0.7)
        bottomIridescentLayer.colors = [
            pinkColor.cgColor,
            purpleColor.cgColor,
            blueColor.cgColor,
            cyanColor.cgColor
        ]
        bottomIridescentLayer.locations = [0.0, 0.35, 0.65, 1.0]

        // Horizontal gradient at bottom
        bottomIridescentLayer.startPoint = CGPoint(x: 0.0, y: 0.6)
        bottomIridescentLayer.endPoint = CGPoint(x: 1.0, y: 1.0)

        // Mask to shape and fade at top
        let iridescentMask = CAGradientLayer()
        iridescentMask.frame = CGRect(origin: .zero, size: bounds.size)
        iridescentMask.colors = [
            UIColor.clear.cgColor,
            UIColor.clear.cgColor,
            UIColor.white.cgColor,
            UIColor.white.cgColor
        ]
        iridescentMask.locations = [0.0, 0.4, 0.65, 1.0]
        iridescentMask.startPoint = CGPoint(x: 0.5, y: 0.0)
        iridescentMask.endPoint = CGPoint(x: 0.5, y: 1.0)

        // Also apply shape mask
        let shapeMask = CAShapeLayer()
        shapeMask.path = maskPath
        iridescentMask.mask = shapeMask

        bottomIridescentLayer.mask = iridescentMask
    }

    private func updateInnerShadow(bounds: CGRect, maskPath: CGPath) {
        innerShadowLayer.frame = CGRect(origin: .zero, size: bounds.size)

        // Inner shadow creates subtle depth/concave effect
        // Very subtle - glass lens should look light and floaty
        let outerPath = CGMutablePath()
        outerPath.addRect(bounds.insetBy(dx: -20, dy: -20))
        outerPath.addPath(maskPath)

        innerShadowLayer.shadowPath = outerPath
        innerShadowLayer.masksToBounds = true
        innerShadowLayer.shadowColor = UIColor.black.cgColor
        innerShadowLayer.shadowOffset = CGSize(width: 0, height: 1)
        // Very subtle inner shadow
        innerShadowLayer.shadowOpacity = config.theme.isDark ? 0.05 : 0.08
        innerShadowLayer.shadowRadius = 2

        let innerMask = CAShapeLayer()
        innerMask.path = maskPath
        innerMask.fillRule = .evenOdd
        innerShadowLayer.mask = innerMask
    }

    // MARK: - GlassBackend Methods

    public func render() {
        updateAppearance()
    }

    public func setHighlightProgress(_ progress: CGFloat, animated: Bool) {
        self.highlightProgress = progress
        let targetOpacity = Float(progress * config.highlight.maxAlpha)

        // Show edge highlight during highlight (subtle glass reflection effect)
        // NOTE: bottomIridescentLayer is kept hidden to avoid horizontal line artifact
        let highlightOpacity = Float(progress * 0.4)  // Subtle highlight during transition

        if animated {
            let animation = CABasicAnimation(keyPath: "opacity")
            animation.fromValue = highlightLayer.opacity
            animation.toValue = targetOpacity
            animation.duration = config.highlight.animationDuration
            animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
            highlightLayer.add(animation, forKey: "highlightOpacity")

            // Animate only edge highlight (top-left gloss), NOT bottom iridescent
            let highlightAnim = CABasicAnimation(keyPath: "opacity")
            highlightAnim.toValue = highlightOpacity
            highlightAnim.duration = config.highlight.animationDuration
            highlightAnim.timingFunction = CAMediaTimingFunction(name: .easeOut)
            edgeHighlightLayer.add(highlightAnim, forKey: "edgeHighlightOpacity")
        }

        highlightLayer.opacity = targetOpacity
        edgeHighlightLayer.opacity = highlightOpacity
        // Keep bottomIridescentLayer hidden - it creates horizontal line artifact
        bottomIridescentLayer.opacity = 0
    }

    public func setPressedProgress(_ progress: CGFloat, animated: Bool) {
        self.pressedProgress = progress

        let scale = 1.0 - (progress * 0.05) // Scale down to 95% when fully pressed

        if animated {
            let animation = CASpringAnimation(keyPath: "transform.scale")
            animation.fromValue = containerView.layer.presentation()?.value(forKeyPath: "transform.scale") ?? 1.0
            animation.toValue = scale
            animation.damping = 15
            animation.stiffness = 300
            animation.mass = 1.0
            animation.duration = animation.settlingDuration
            containerView.layer.add(animation, forKey: "pressScale")
        }

        containerView.layer.transform = CATransform3DMakeScale(scale, scale, 1.0)
    }

    public func invalidate() {
        containerView.removeFromSuperview()
        containerView.layer.removeAllAnimations()
    }
}

// MARK: - Cheap Approximation Helpers

extension GlassBackendVisualEffectFallback {

    /// Apply cheap refraction approximation (rim highlight + gradient bulge)
    private func applyCheapRefraction() {
        let strength = config.refraction.strength
        let bounds = config.bounds
        let localBounds = CGRect(origin: .zero, size: bounds.size)

        // Enhance rim highlight for fake refraction feel
        let enhancedIntensity = config.rim.intensity + strength * 0.3

        // Create or update bulge layer
        if bulgeLayer == nil {
            let newBulgeLayer = CAGradientLayer()
            newBulgeLayer.type = .radial
            newBulgeLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
            newBulgeLayer.endPoint = CGPoint(x: 1.0, y: 1.0)
            decorativeView.layer.insertSublayer(newBulgeLayer, above: tintLayer)
            bulgeLayer = newBulgeLayer
        }

        if let bulge = bulgeLayer {
            bulge.frame = localBounds
            bulge.colors = [
                UIColor.white.withAlphaComponent(strength * 0.15).cgColor,
                UIColor.clear.cgColor
            ]
            bulge.locations = [0.0, 0.7]

            let bulgeMask = CAShapeLayer()
            bulgeMask.path = config.shape.path(in: localBounds)
            bulge.mask = bulgeMask
        }

        // Update edge highlight with enhanced rim
        edgeHighlightLayer.colors = [
            UIColor.white.withAlphaComponent(enhancedIntensity * 0.7).cgColor,
            UIColor.white.withAlphaComponent(enhancedIntensity * 0.3).cgColor,
            UIColor.clear.cgColor
        ]
    }
}
