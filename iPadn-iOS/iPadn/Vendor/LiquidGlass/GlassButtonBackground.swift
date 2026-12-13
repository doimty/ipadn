// Derived from valzevul/Telegram-iOS (Telegram iOS contest 2025) commit b0ff7b0,
// submodules/TelegramUI/Components/LiquidGlass/Sources/GlassButtonBackground.swift.
// Telegram for iOS is licensed under GNU GPL v2 or later; this file keeps that license.
// Modified for iPadn (standalone UIKit, no Telegram Display/AsyncDisplayKit/MetalEngine).

import Foundation
import UIKit

// MARK: - Glass Button Background

/// A liquid glass background view for buttons.
/// Uses stroke-based rim highlights (NOT blur) for the glass effect.
///
/// Liquid glass effect is achieved through:
/// 1. Bright white STROKE around the edge (the key element!)
/// 2. Nearly transparent fill
/// 3. Subtle top shimmer gradient
/// 4. Drop shadow for depth
public final class GlassButtonBackground: UIView {

    // MARK: - Properties

    /// Current theme
    private var isDark: Bool = false

    /// Button shape
    public enum Shape {
        case circle
        case capsule
        case roundedRect(cornerRadius: CGFloat)
    }

    private var shape: Shape = .circle

    // MARK: - Glass Layers

    /// Outer shadow layer
    private var shadowLayer: CALayer?

    /// Fill layer (very subtle background tint)
    private var fillLayer: CALayer?

    /// Rim stroke layer (CAShapeLayer with white stroke - KEY to liquid glass!)
    private var rimStrokeLayer: CAShapeLayer?

    /// Inner glow layer (subtle top gradient)
    private var innerGlowLayer: CAGradientLayer?

    /// Shimmer layer (top reflection)
    private var shimmerLayer: CAGradientLayer?

    /// Tap highlight layer
    private var tapHighlightLayer: CALayer?

    // MARK: - Initialization

    public init(shape: Shape = .circle) {
        self.shape = shape
        super.init(frame: .zero)

        isUserInteractionEnabled = false
        backgroundColor = .clear
        clipsToBounds = false

        setupLayers()
    }

    required init?(coder: NSCoder) {
        return nil
    }

    // MARK: - Setup Layers

    private func setupLayers() {
        // Shadow layer (very subtle drop shadow - reduced to avoid gray tint)
        let shadow = CALayer()
        shadow.shadowColor = UIColor.black.cgColor
        shadow.shadowOffset = CGSize(width: 0, height: 1)
        shadow.shadowRadius = 3
        shadow.shadowOpacity = 0.06
        shadow.backgroundColor = UIColor.clear.cgColor
        layer.addSublayer(shadow)
        self.shadowLayer = shadow

        // Fill layer (nearly invisible background)
        let fill = CALayer()
        fill.backgroundColor = UIColor.white.withAlphaComponent(0.02).cgColor
        fill.masksToBounds = true
        layer.addSublayer(fill)
        self.fillLayer = fill

        // Inner glow (very subtle top gradient - reduced)
        let inner = CAGradientLayer()
        inner.colors = [
            UIColor.white.withAlphaComponent(0.06).cgColor,
            UIColor.white.withAlphaComponent(0.02).cgColor,
            UIColor.clear.cgColor
        ]
        inner.locations = [0.0, 0.3, 0.6]
        inner.startPoint = CGPoint(x: 0.5, y: 0.0)
        inner.endPoint = CGPoint(x: 0.5, y: 1.0)
        inner.masksToBounds = true
        layer.addSublayer(inner)
        self.innerGlowLayer = inner

        // Shimmer layer (subtle top reflection - reduced)
        let shimmer = CAGradientLayer()
        shimmer.colors = [
            UIColor.white.withAlphaComponent(0.1).cgColor,
            UIColor.white.withAlphaComponent(0.03).cgColor,
            UIColor.clear.cgColor
        ]
        shimmer.locations = [0.0, 0.2, 0.45]
        shimmer.startPoint = CGPoint(x: 0.3, y: 0.0)
        shimmer.endPoint = CGPoint(x: 0.7, y: 0.45)
        shimmer.masksToBounds = true
        layer.addSublayer(shimmer)
        self.shimmerLayer = shimmer

        // Rim stroke layer (subtle white stroke - key to liquid glass!)
        let rim = CAShapeLayer()
        rim.fillColor = UIColor.clear.cgColor
        rim.strokeColor = UIColor.white.withAlphaComponent(0.3).cgColor
        rim.lineWidth = 1.0
        layer.addSublayer(rim)
        self.rimStrokeLayer = rim

        // Tap highlight layer (subtle)
        let tap = CALayer()
        tap.backgroundColor = UIColor.white.withAlphaComponent(0.08).cgColor
        tap.opacity = 0
        tap.masksToBounds = true
        layer.addSublayer(tap)
        self.tapHighlightLayer = tap
    }

    // MARK: - Public API

    /// Update theme
    public func updateTheme(isDark: Bool) {
        guard self.isDark != isDark else { return }
        self.isDark = isDark
        updateLayerColors()
    }

    /// Update layout
    public override func layoutSubviews() {
        super.layoutSubviews()

        let cornerRadius: CGFloat
        switch shape {
        case .circle:
            cornerRadius = min(bounds.width, bounds.height) / 2.0
        case .capsule:
            cornerRadius = min(bounds.width, bounds.height) / 2.0
        case .roundedRect(let radius):
            cornerRadius = radius
        }

        let path = UIBezierPath(roundedRect: bounds.insetBy(dx: 0.75, dy: 0.75), cornerRadius: cornerRadius - 0.75)

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        // Shadow
        shadowLayer?.frame = bounds
        shadowLayer?.cornerRadius = cornerRadius
        shadowLayer?.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: cornerRadius).cgPath

        // Fill
        fillLayer?.frame = bounds
        fillLayer?.cornerRadius = cornerRadius

        // Inner glow
        innerGlowLayer?.frame = bounds
        innerGlowLayer?.cornerRadius = cornerRadius

        // Shimmer
        shimmerLayer?.frame = bounds
        shimmerLayer?.cornerRadius = cornerRadius

        // Rim stroke
        rimStrokeLayer?.frame = bounds
        rimStrokeLayer?.path = path.cgPath

        // Tap highlight
        tapHighlightLayer?.frame = bounds
        tapHighlightLayer?.cornerRadius = cornerRadius

        CATransaction.commit()
    }

    // iPadn: Use the built-in opacity highlight without Telegram's tap animator.
    /// Show highlight (for pressed state)
    public func showHighlight(animated: Bool = true) {
        let targetOpacity: Float = 0.25

        if animated {
            let animation = CABasicAnimation(keyPath: "opacity")
            animation.fromValue = tapHighlightLayer?.opacity
            animation.toValue = targetOpacity
            animation.duration = 0.1
            animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
            tapHighlightLayer?.add(animation, forKey: "highlightIn")
        }
        tapHighlightLayer?.opacity = targetOpacity
    }

    /// Hide highlight
    public func hideHighlight(animated: Bool = true) {
        if animated {
            let animation = CABasicAnimation(keyPath: "opacity")
            animation.fromValue = tapHighlightLayer?.opacity
            animation.toValue = 0
            animation.duration = 0.15
            animation.timingFunction = CAMediaTimingFunction(name: .easeIn)
            tapHighlightLayer?.add(animation, forKey: "highlightOut")
        }
        tapHighlightLayer?.opacity = 0
    }

    // MARK: - Layer Colors

    private func updateLayerColors() {
        let fillColor: UIColor
        let rimColor: UIColor
        let shimmerColor: UIColor

        if isDark {
            // Slightly brighter in dark mode but still subtle
            fillColor = UIColor.white.withAlphaComponent(0.03)
            rimColor = UIColor.white.withAlphaComponent(0.25)
            shimmerColor = UIColor.white.withAlphaComponent(0.08)
        } else {
            // Ultra-subtle in light mode to avoid gray tint
            fillColor = UIColor.white.withAlphaComponent(0.02)
            rimColor = UIColor.white.withAlphaComponent(0.3)
            shimmerColor = UIColor.white.withAlphaComponent(0.1)
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        fillLayer?.backgroundColor = fillColor.cgColor
        rimStrokeLayer?.strokeColor = rimColor.cgColor

        innerGlowLayer?.colors = [
            shimmerColor.withAlphaComponent(shimmerColor.cgColor.alpha * 0.6).cgColor,
            shimmerColor.withAlphaComponent(shimmerColor.cgColor.alpha * 0.2).cgColor,
            UIColor.clear.cgColor
        ]

        shimmerLayer?.colors = [
            shimmerColor.cgColor,
            shimmerColor.withAlphaComponent(shimmerColor.cgColor.alpha * 0.3).cgColor,
            UIColor.clear.cgColor
        ]

        CATransaction.commit()
    }
}

// MARK: - Factory Methods

public extension GlassButtonBackground {

    /// Create a circular glass button background
    static func circle() -> GlassButtonBackground {
        return GlassButtonBackground(shape: .circle)
    }

    /// Create a capsule glass button background
    static func capsule() -> GlassButtonBackground {
        return GlassButtonBackground(shape: .capsule)
    }

    /// Create a rounded rect glass button background
    static func roundedRect(cornerRadius: CGFloat) -> GlassButtonBackground {
        return GlassButtonBackground(shape: .roundedRect(cornerRadius: cornerRadius))
    }
}
