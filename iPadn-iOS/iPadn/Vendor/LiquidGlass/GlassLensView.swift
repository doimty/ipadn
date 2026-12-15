// Derived from valzevul/Telegram-iOS (Telegram iOS contest 2025) commit b0ff7b0,
// submodules/TelegramUI/Components/LiquidGlass/Sources/GlassLensView.swift.
// Telegram for iOS is licensed under GNU GPL v2 or later; this file keeps that license.
// Modified for iPadn (standalone UIKit, no Telegram Display/AsyncDisplayKit/MetalEngine).

import Foundation
import UIKit

// MARK: - Glass Lens View

/// Unified glass lens view that delegates to the appropriate backend
public final class GlassLensView: UIView {

    // MARK: - Properties

    private var backend: GlassBackend?
    private var backendKind: GlassBackendKind = .visualEffectFallback

    /// Current configuration
    public var config: GlassLensConfig {
        didSet {
            backend?.config = config
            updateLayout()
        }
    }

    /// The component type for this lens
    public let component: GlassComponent

    // MARK: - State

    private var isSetUp = false

    // MARK: - Initialization

    public init(component: GlassComponent, config: GlassLensConfig = GlassLensConfig()) {
        self.component = component
        self.config = config
        super.init(frame: .zero)

        isOpaque = false
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) {
        return nil
    }

    // MARK: - Setup

    public override func didMoveToWindow() {
        super.didMoveToWindow()

        // Only setup backend if we have valid bounds
        // If bounds are zero, defer setup to layoutSubviews
        if window != nil && !isSetUp && bounds.width > 0 && bounds.height > 0 {
            setupBackend()
            isSetUp = true
        }
    }

    private func setupBackend(forcedKind: GlassBackendKind? = nil) {
        // Select the best backend for this component
        let capabilities = GlassCapabilities.current
        let configuration = GlassConfiguration.shared

        backendKind = forcedKind ?? capabilities.selectBackend(for: component, config: configuration)

        // Create the backend
        do {
            backend = try createBackend(kind: backendKind)
        } catch {
            // iPadn: Report the actual backend when private setup fails after probing.
            backendKind = .visualEffectFallback
            if configuration.failoverEnabled {
                handleBackendFailure()
            }
        }

        // Add backend to hierarchy
        if let backend = backend {
            // If backend has a view, add it as a subview (needed for UIVisualEffectView)
            if let backendView = backend.view {
                addSubview(backendView)
            } else {
                // Otherwise, add just the layer
                layer.addSublayer(backend.layer)
            }
        }

        updateLayout()
    }

    private func createBackend(kind: GlassBackendKind) throws -> GlassBackend {
        switch kind {
        case .privateBackdrop:
            return try GlassBackendPrivateBackdrop(config: config)
        case .visualEffectFallback:
            return GlassBackendVisualEffectFallback(config: config)
        }
    }

    private func handleBackendFailure() {
        let configuration = GlassConfiguration.shared

        switch configuration.failoverBehavior {
        case .disableRefractionOnly:
            // Try same backend with refraction disabled
            var fallbackConfig = config
            fallbackConfig.refraction.policy = .off
            backend = GlassBackendVisualEffectFallback(config: fallbackConfig)

        case .fallbackVisualEffect:
            // Fall back to UIVisualEffectView
            backend = GlassBackendVisualEffectFallback(config: config)

        case .disableGlass:
            // Don't create any backend
            backend = nil
        }
    }

    // MARK: - Layout

    public override func layoutSubviews() {
        super.layoutSubviews()

        // Deferred backend setup - if didMoveToWindow was called with zero bounds
        if window != nil && !isSetUp && bounds.width > 0 && bounds.height > 0 {
            setupBackend()
            isSetUp = true
        }

        updateLayout()
    }

    private func updateLayout() {
        var updatedConfig = config
        updatedConfig.bounds = bounds
        backend?.config = updatedConfig

        // Update frame for view or layer
        if let backendView = backend?.view {
            backendView.frame = bounds
        } else {
            backend?.layer.frame = bounds
        }
        backend?.render()
    }

    // MARK: - Theme

    public func updateTheme(isDark: Bool) {
        var updatedConfig = config
        // Use tab bar specific themes for tab bar component
        if component == .tabBar {
            updatedConfig.theme = isDark ? .tabBarDark : .tabBarLight
        } else {
            updatedConfig.theme = isDark ? .dark : .light
        }
        self.config = updatedConfig
    }

    // MARK: - Interactions

    public func setHighlightProgress(_ progress: CGFloat, animated: Bool = true) {
        backend?.setHighlightProgress(progress, animated: animated)
    }

    public func setPressedProgress(_ progress: CGFloat, animated: Bool = true) {
        backend?.setPressedProgress(progress, animated: animated)
    }

    /// Set lifted progress for tab bar selection (0.0 = not lifted, 1.0 = fully lifted)
    /// Unlike pressed which scales down, lifted scales UP the lens
    public func setLiftedProgress(_ progress: CGFloat, animated: Bool = true) {
        // Scale up when lifted (1.0 -> 1.02 at full lift)
        let scale = 1.0 + (progress * 0.02)

        if animated {
            UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0.5, options: [.allowUserInteraction]) {
                self.transform = CGAffineTransform(scaleX: scale, y: scale)
            }
        } else {
            self.transform = CGAffineTransform(scaleX: scale, y: scale)
        }

        // Also add subtle highlight glow when lifted
        if let backendLayer = backend?.layer {
            let shadowOpacity: Float = Float(progress * 0.15)
            if animated {
                let animation = CABasicAnimation(keyPath: "shadowOpacity")
                animation.fromValue = backendLayer.shadowOpacity
                animation.toValue = shadowOpacity
                animation.duration = 0.35
                animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
                backendLayer.add(animation, forKey: "liftedShadow")
            }
            backendLayer.shadowColor = UIColor.white.cgColor
            backendLayer.shadowOffset = .zero
            backendLayer.shadowRadius = 8
            backendLayer.shadowOpacity = shadowOpacity
        }
    }

    // MARK: - Tap Animation

    public func animateTapDown() {
        setHighlightProgress(1.0, animated: true)
        setPressedProgress(1.0, animated: true)
    }

    public func animateTapUp() {
        setHighlightProgress(0.0, animated: true)
        setPressedProgress(0.0, animated: true)
    }

    // MARK: - Backend Switching

    /// Force a specific backend (for testing/debugging)
    public func forceBackend(_ kind: GlassBackendKind) {
        // iPadn: Use the same failover path for explicit backend changes.
        invalidate()
        setupBackend(forcedKind: kind)
        isSetUp = true
    }

    /// Get the current backend kind
    public var currentBackendKind: GlassBackendKind {
        return backendKind
    }

    // MARK: - Cleanup

    public func invalidate() {
        if let existingBackend = backend {
            existingBackend.invalidate()
            if let backendView = existingBackend.view {
                backendView.removeFromSuperview()
            } else {
                existingBackend.layer.removeFromSuperlayer()
            }
        }
        backend = nil
        isSetUp = false
    }

    // iPadn: Both UIKit backends release with the view without main-actor calls from deinit.
}

// MARK: - Factory Methods

extension GlassLensView {

    /// Create a standard tab bar lens
    /// - Subtle at rest (rim barely visible)
    /// - Full glass effect when lifted/interacted with
    public static func tabBarLens(isDark: Bool = false) -> GlassLensView {
        var config = GlassLensConfig()
        // Use capsule for pill shape with semi-circular ends (iOS 26 style)
        config.shape = .capsule
        // Use tab bar specific configs with stronger blur/refraction
        config.theme = isDark ? .tabBarDark : .tabBarLight
        config.refraction = .tabBar
        config.blur = .tabBar
        // Standard rim intensity for visible glass edge effect
        config.rim = .standard  // intensity: 0.9 for prominent Fresnel rim
        config.shadow = .none  // Remove shadow at rest for cleaner look
        // Pronounced edge effects for maximum glass character
        config.edgeEffects = .pronounced

        return GlassLensView(component: .tabBar, config: config)
    }

    /// Create a button lens
    public static func buttonLens(isDark: Bool = false) -> GlassLensView {
        var config = GlassLensConfig()
        config.shape = .circle
        config.theme = isDark ? .dark : .light
        config.refraction = .standard
        config.blur = .subtle
        config.rim = .subtle
        config.shadow = .standard

        return GlassLensView(component: .buttons, config: config)
    }

    /// Create a switch container lens (for press/drag interaction)
    /// Uses prominent glass effect with visible frosted fill during drag
    public static func switchContainerLens(isDark: Bool = false) -> GlassLensView {
        var config = GlassLensConfig()
        config.shape = .capsule  // Pill shape matching switch
        // Use switch-specific themes with visible gray fill
        config.theme = isDark ? .switchContainerDark : .switchContainerLight
        // Use stronger refraction and blur for prominent glass effect
        config.refraction = .tabBar          // Strong refraction for magnification effect
        config.blur = .switchContainer       // Stronger blur for glass feel
        config.rim = .pronounced             // Visible glowing rim on interaction
        config.shadow = .standard

        return GlassLensView(component: .switches, config: config)
    }

    /// Create a slider thumb lens (legacy - use sliderKnobLens for v0.3+ transparent glass)
    public static func sliderThumbLens(isDark: Bool = false) -> GlassLensView {
        var config = GlassLensConfig()
        config.shape = .circle
        config.theme = isDark ? .dark : .light
        // Sliders use cheaper refraction by default due to drag updates
        config.refraction = GlassCapabilities.current.deviceTier >= .tier3 ? .standard : .cheapApprox
        config.blur = .subtle
        config.rim = .subtle
        config.shadow = .standard

        return GlassLensView(component: .sliders, config: config)
    }

    /// Create a slider knob lens - transparent horizontal capsule showing track through it
    /// v0.3: Matches tab bar architecture for true transparency + refraction
    public static func sliderKnobLens(isDark: Bool = false) -> GlassLensView {
        var config = GlassLensConfig()
        // HORIZONTAL capsule shape (pill), not circle
        config.shape = .capsule
        // Use tab bar themes with tintAlpha: 0.0 for transparency
        config.theme = isDark ? .tabBarDark : .tabBarLight
        // v0.3.14: Use slider-specific refraction (0.65) for larger edge distortion
        config.refraction = .slider
        // v0.3.8: Use smaller blur for small lens - 6px blur on 50px lens = opaque
        config.blur = .sliderKnob
        // Standard rim for subtle white edge glow
        config.rim = .standard
        // No shadow needed - the lens floats over the track
        config.shadow = .none
        // Standard edge effects for slider
        config.edgeEffects = .standard

        return GlassLensView(component: .sliders, config: config)
    }

    /// Create a switch knob lens - transparent capsule showing track through it
    /// v0.3.25: Use same config as sliderKnobLens for proper refraction/iridescence
    public static func switchKnobLens(isDark: Bool = false) -> GlassLensView {
        var config = GlassLensConfig()
        // Capsule shape for switch knob
        config.shape = .capsule
        // Use tab bar themes with tintAlpha: 0.0 for transparency
        config.theme = isDark ? .tabBarDark : .tabBarLight
        // v0.3.25: Use slider refraction (0.65) - same as working slider knob
        config.refraction = .slider
        // v0.3.25: Use sliderKnob blur (0.5 radius) - tabBar's 6.0 was too opaque
        config.blur = .sliderKnob
        // Standard rim for white edge glow
        config.rim = .standard
        config.shadow = .none
        // Standard edge effects for switch knob
        config.edgeEffects = .standard

        return GlassLensView(component: .switches, config: config)
    }
}
