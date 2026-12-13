// Derived from valzevul/Telegram-iOS (Telegram iOS contest 2025) commit b0ff7b0,
// submodules/TelegramUI/Components/LiquidGlass/Sources/GlassBackend.swift.
// Telegram for iOS is licensed under GNU GPL v2 or later; this file keeps that license.
// Modified for iPadn (standalone UIKit, no Telegram Display/AsyncDisplayKit/MetalEngine).

import Foundation
import UIKit

// MARK: - Backend Kind

// iPadn: Only the two standalone UIKit backends are bundled.
/// Available glass rendering backends
public enum GlassBackendKind: Int, CaseIterable {
    /// CABackdropLayer + CAFilter pipeline (primary for iOS 13-18)
    case privateBackdrop
    /// UIVisualEffectView safety net fallback
    case visualEffectFallback
}

// MARK: - Glass Shape

/// Supported glass lens shapes
public enum GlassShape {
    case circle
    case capsule
    case roundedRect(cornerRadius: CGFloat)

    /// Generate CGPath for this shape within given bounds
    public func path(in bounds: CGRect) -> CGPath {
        switch self {
        case .circle:
            return CGPath(ellipseIn: bounds, transform: nil)
        case .capsule:
            let radius = min(bounds.width, bounds.height) / 2
            return CGPath(roundedRect: bounds, cornerWidth: radius, cornerHeight: radius, transform: nil)
        case .roundedRect(let cornerRadius):
            return CGPath(roundedRect: bounds, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        }
    }
}

// MARK: - Glass Theme

/// Theme configuration for glass appearance
public struct GlassTheme {
    public var isDark: Bool
    public var tintColor: UIColor
    public var tintAlpha: CGFloat

    public init(isDark: Bool, tintColor: UIColor = .white, tintAlpha: CGFloat = 0.1) {
        self.isDark = isDark
        self.tintColor = tintColor
        self.tintAlpha = tintAlpha
    }

    public static let light = GlassTheme(isDark: false, tintColor: .white, tintAlpha: 0.05)
    public static let dark = GlassTheme(isDark: true, tintColor: .white, tintAlpha: 0.05)
    /// Tab bar light theme - fully transparent glass
    /// v0.3.72: Removed all tint (was still too dark when dragging)
    public static let tabBarLight = GlassTheme(isDark: false, tintColor: .clear, tintAlpha: 0.0)
    /// Tab bar dark theme - clear glass, no tint
    /// Lens should be transparent with visible refracted edges
    public static let tabBarDark = GlassTheme(isDark: true, tintColor: .clear, tintAlpha: 0.0)
    /// Switch container light theme - transparent glass with refraction (like tab bar)
    /// v39: Changed from gray tint (0.2) to transparent (0.0) to match tab bar behavior
    public static let switchContainerLight = GlassTheme(isDark: false, tintColor: .clear, tintAlpha: 0.0)
    /// Switch container dark theme - transparent glass with refraction (like tab bar)
    /// v39: Changed from gray tint (0.15) to transparent (0.0) to match tab bar behavior
    public static let switchContainerDark = GlassTheme(isDark: true, tintColor: .clear, tintAlpha: 0.0)
}

// MARK: - Refraction Policy

/// Refraction rendering policy
public enum RefractionPolicy: Int {
    /// No refraction effect
    case off
    /// Cheap approximation using rim highlight + inner shadow + gradient
    case cheapApprox
    /// True displacement/distortion refraction
    case trueRefraction
}

// MARK: - Refraction Config

/// Configuration for refraction effect
public struct RefractionConfig {
    public var policy: RefractionPolicy
    public var strength: CGFloat
    public var quality: RefractionQuality

    public init(policy: RefractionPolicy = .trueRefraction, strength: CGFloat = 0.15, quality: RefractionQuality = .medium) {
        self.policy = policy
        self.strength = strength
        self.quality = quality
    }

    public static let off = RefractionConfig(policy: .off, strength: 0, quality: .low)
    public static let cheapApprox = RefractionConfig(policy: .cheapApprox, strength: 0.1, quality: .low)
    public static let standard = RefractionConfig(policy: .trueRefraction, strength: 0.15, quality: .medium)
    /// Tab bar refraction - glass edge distortion
    /// v0.3.70: Restored to 0.5 (edge-only distortion makes higher strength acceptable)
    public static let tabBar = RefractionConfig(policy: .trueRefraction, strength: 0.5, quality: .medium)
    /// v0.3.14: Slider knob refraction - larger edge distortion than tab bar
    /// Increased from 0.5 to 0.65 for more prominent glass edge effect on small lens
    public static let slider = RefractionConfig(policy: .trueRefraction, strength: 0.65, quality: .medium)
}

/// Refraction quality levels
public enum RefractionQuality: Int {
    case low = 0
    case medium = 1
    case high = 2

    /// Target update rate in Hz
    public var updateHz: Int {
        switch self {
        case .low: return 15
        case .medium: return 30
        case .high: return 60
        }
    }

    /// Downscale factor for backdrop capture
    public var downscaleFactor: CGFloat {
        switch self {
        case .low: return 0.25
        case .medium: return 0.5
        case .high: return 1.0
        }
    }
}

// MARK: - Blur Config

/// Configuration for blur effect
public struct BlurConfig {
    public var radius: CGFloat
    public var saturation: CGFloat
    public var brightness: CGFloat

    public init(radius: CGFloat = 8.0, saturation: CGFloat = 1.3, brightness: CGFloat = 0.95) {
        self.radius = radius
        self.saturation = saturation
        self.brightness = brightness
    }

    public static let standard = BlurConfig(radius: 6.0, saturation: 1.2, brightness: 0.98)
    public static let subtle = BlurConfig(radius: 4.0, saturation: 1.1, brightness: 0.99)
    public static let strong = BlurConfig(radius: 10.0, saturation: 1.3, brightness: 0.95)
    /// Moderate blur on a solid tab bar background.
    public static let tabBar = BlurConfig(radius: 20.0, saturation: 1.8, brightness: 1.0)
    /// Switch container - stronger blur for prominent glass effect during drag
    public static let switchContainer = BlurConfig(radius: 8.0, saturation: 1.25, brightness: 0.96)
    /// v0.3.13: Slider knob - minimal blur for crystal clear glass
    /// Refraction/iridescence provide glass effect, not blur
    public static let sliderKnob = BlurConfig(radius: 0.5, saturation: 1.0, brightness: 1.0)
}

// MARK: - Rim Config

/// Configuration for rim/edge highlight effect
public struct RimConfig {
    public var intensity: CGFloat
    public var width: CGFloat
    public var power: CGFloat

    public init(intensity: CGFloat = 0.9, width: CGFloat = 2.0, power: CGFloat = 3.0) {
        self.intensity = intensity
        self.width = width
        self.power = power
    }

    public static let standard = RimConfig()
    public static let subtle = RimConfig(intensity: 0.5, width: 1.0, power: 2.0)
    public static let pronounced = RimConfig(intensity: 1.0, width: 3.0, power: 4.0)
}

// MARK: - Edge Effects Config

/// Configuration for edge visual effects (Fresnel, chromatic aberration, iridescence)
public struct EdgeEffectsConfig {
    /// Chromatic aberration strength (RGB color separation at edges). Range: 0.0-0.2
    public var chromaticAberration: CGFloat
    /// Iridescence blend intensity (rainbow effect at edges). Range: 0.0-0.5
    public var iridescenceIntensity: CGFloat
    /// Iridescence color saturation. Range: 0.0-1.0
    public var iridescenceSaturation: CGFloat
    /// Enable edge Fresnel effect (physics-based edge glow)
    public var fresnelEnabled: Bool
    /// Fresnel blend intensity. Range: 0.0-1.0
    public var fresnelIntensity: CGFloat
    /// Edge color sampling blend alpha (0.0 = disabled, 1.0 = full tinting). Range: 0.0-1.0
    public var edgeColorBlendAlpha: CGFloat

    public init(
        chromaticAberration: CGFloat = 0.06,
        iridescenceIntensity: CGFloat = 0.18,
        iridescenceSaturation: CGFloat = 0.5,
        fresnelEnabled: Bool = true,
        fresnelIntensity: CGFloat = 0.15,
        edgeColorBlendAlpha: CGFloat = 0.3
    ) {
        self.chromaticAberration = chromaticAberration
        self.iridescenceIntensity = iridescenceIntensity
        self.iridescenceSaturation = iridescenceSaturation
        self.fresnelEnabled = fresnelEnabled
        self.fresnelIntensity = fresnelIntensity
        self.edgeColorBlendAlpha = edgeColorBlendAlpha
    }

    /// Standard edge effects with visible Fresnel and enhanced iridescence
    public static let standard = EdgeEffectsConfig()
    /// Subtle edge effects matching previous hardcoded values
    public static let subtle = EdgeEffectsConfig(
        chromaticAberration: 0.03,
        iridescenceIntensity: 0.12,
        iridescenceSaturation: 0.4,
        fresnelEnabled: false,
        fresnelIntensity: 0.0,
        edgeColorBlendAlpha: 0.0  // Disabled for subtle
    )
    /// Pronounced edge effects for maximum glass character
    public static let pronounced = EdgeEffectsConfig(
        chromaticAberration: 0.08,
        iridescenceIntensity: 0.25,
        iridescenceSaturation: 0.6,
        fresnelEnabled: true,
        fresnelIntensity: 0.2,
        edgeColorBlendAlpha: 0.5  // Stronger tinting for pronounced
    )
}

// MARK: - Shadow Config

/// Configuration for shadow effect
public struct ShadowConfig {
    public var opacity: CGFloat
    public var radius: CGFloat
    public var offset: CGSize
    public var color: UIColor

    public init(opacity: CGFloat = 0.12, radius: CGFloat = 4.0, offset: CGSize = CGSize(width: 0, height: 2), color: UIColor = .black) {
        self.opacity = opacity
        self.radius = radius
        self.offset = offset
        self.color = color
    }

    public static let standard = ShadowConfig()
    public static let none = ShadowConfig(opacity: 0, radius: 0, offset: .zero)
}

// MARK: - Highlight Config

/// Configuration for tap/press highlight effect
public struct HighlightConfig {
    public var color: UIColor
    public var maxAlpha: CGFloat
    public var animationDuration: TimeInterval

    public init(color: UIColor = .white, maxAlpha: CGFloat = 0.3, animationDuration: TimeInterval = 0.15) {
        self.color = color
        self.maxAlpha = maxAlpha
        self.animationDuration = animationDuration
    }

    public static let standard = HighlightConfig()
}

// MARK: - Sampling Scope

/// Defines what content the glass lens should sample/blur
public enum SamplingScope {
    /// Only blur content within the specified container view
    case localContainer(UIView)
    /// No backdrop sampling (for isolated glass elements)
    case none
}

// MARK: - Glass Lens Config

/// Complete configuration for a glass lens
public struct GlassLensConfig {
    public var shape: GlassShape
    public var bounds: CGRect
    public var theme: GlassTheme
    public var refraction: RefractionConfig
    public var blur: BlurConfig
    public var rim: RimConfig
    public var shadow: ShadowConfig
    public var highlight: HighlightConfig
    public var samplingScope: SamplingScope
    public var edgeEffects: EdgeEffectsConfig

    public init(
        shape: GlassShape = .capsule,
        bounds: CGRect = .zero,
        theme: GlassTheme = .light,
        refraction: RefractionConfig = .standard,
        blur: BlurConfig = .standard,
        rim: RimConfig = .standard,
        shadow: ShadowConfig = .standard,
        highlight: HighlightConfig = .standard,
        samplingScope: SamplingScope = .none,
        edgeEffects: EdgeEffectsConfig = .standard
    ) {
        self.shape = shape
        self.bounds = bounds
        self.theme = theme
        self.refraction = refraction
        self.blur = blur
        self.rim = rim
        self.shadow = shadow
        self.highlight = highlight
        self.samplingScope = samplingScope
        self.edgeEffects = edgeEffects
    }
}

// MARK: - Backend Cost

/// Estimated cost/performance impact of a backend
public enum GlassBackendCost: Int, Comparable {
    case negligible = 0
    case low = 1
    case medium = 2
    case high = 3

    public static func < (lhs: GlassBackendCost, rhs: GlassBackendCost) -> Bool {
        return lhs.rawValue < rhs.rawValue
    }
}

// MARK: - Glass Capability

/// Individual capabilities that backends may require
public enum GlassCapability: String, CaseIterable {
    case privateBackdropLayer = "CABackdropLayer"
    case privateFilters = "CAFilter"
    case visualEffectView = "UIVisualEffectView"
}

// MARK: - Glass Backend Protocol

/// Protocol for glass rendering backends
@MainActor public protocol GlassBackend: AnyObject {
    /// The kind of backend this is
    static var kind: GlassBackendKind { get }

    /// Capabilities required for this backend to function
    static var requiredCapabilities: Set<GlassCapability> { get }

    /// Estimated performance cost of this backend
    static var estimatedCost: GlassBackendCost { get }

    /// The layer that renders the glass effect
    var layer: CALayer { get }

    /// Optional view for view-based backends (e.g., UIVisualEffectView)
    /// If provided, this view should be added to the view hierarchy instead of just the layer
    var view: UIView? { get }

    /// Current configuration
    var config: GlassLensConfig { get set }

    /// Update the glass effect for the current configuration
    func render()

    /// Set highlight progress (0.0 = no highlight, 1.0 = full highlight)
    func setHighlightProgress(_ progress: CGFloat, animated: Bool)

    /// Set pressed progress (0.0 = not pressed, 1.0 = fully pressed)
    func setPressedProgress(_ progress: CGFloat, animated: Bool)

    /// Called when the backend should clean up resources
    func invalidate()
}

// Default implementations for backends
extension GlassBackend {
    public var view: UIView? { nil }
}

// MARK: - Backend Error

/// Errors that can occur during backend operations
public enum GlassBackendError: Error {
    case privateAPIUnavailable
    case filterNotAvailable(String)
    case renderingFailed(String)
    case configurationInvalid(String)
}

// MARK: - Glass Component

/// Components that can use glass effects
public enum GlassComponent: String, CaseIterable {
    case tabBar
    case buttons
    case switches
    case sliders
}
