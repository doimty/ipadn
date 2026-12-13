// Derived from valzevul/Telegram-iOS (Telegram iOS contest 2025) commit b0ff7b0,
// submodules/TelegramUI/Components/LiquidGlass/Sources/LiquidGlassConfiguration.swift.
// Telegram for iOS is licensed under GNU GPL v2 or later; this file keeps that license.
// Modified for iPadn (standalone UIKit, no Telegram Display/AsyncDisplayKit/MetalEngine).

import Foundation
import UIKit

// iPadn: Omit contest diagnostics and their property observers.

/// Quality preset for Liquid Glass effects.
/// Higher presets enable more visual effects but require more GPU/CPU resources.
public enum LiquidGlassQualityPreset: Int, Comparable {
    /// All effects disabled - solid colors only
    case disabled = 0
    /// Minimal effects - tint + basic shadow, no animations
    case low = 1
    /// Standard effects - full styling, reduced animations
    case medium = 2
    /// Full effects - all styling and animations enabled
    case full = 3

    public static func < (lhs: LiquidGlassQualityPreset, rhs: LiquidGlassQualityPreset) -> Bool {
        return lhs.rawValue < rhs.rawValue
    }
}

/// Device performance tier based on hardware capabilities.
public enum LiquidGlassDeviceTier: Int {
    /// Very old devices (iPhone 6s, etc.)
    case tier0 = 0
    /// Low-end devices
    case tier1 = 1
    /// Mid-range devices
    case tier2 = 2
    /// High-end devices (iPhone 12+, etc.)
    case tier3 = 3
}

/// Animation style for Liquid Glass interactions.
public enum LiquidGlassAnimationStyle {
    /// Full spring animations with overshoot
    case spring
    /// Reduced animations (faster, no overshoot)
    case reduced
    /// No animations (immediate state changes)
    case none
}

/// Configuration for Liquid Glass effects.
/// Uses simplified presets instead of granular flags for easier tuning.
public final class LiquidGlassConfiguration {

    // MARK: - Singleton

    public static let shared = LiquidGlassConfiguration()

    // MARK: - Quality Settings

    /// Current quality preset, derived from device tier and OS version
    public private(set) var qualityPreset: LiquidGlassQualityPreset

    /// Current device performance tier
    public private(set) var deviceTier: LiquidGlassDeviceTier

    /// Animation style based on quality and accessibility
    public private(set) var animationStyle: LiquidGlassAnimationStyle

    // MARK: - Component Toggles
    // NOTE: All defaults set to TRUE to ensure v2 glass effects are enabled

    /// Enable glass lens on tab bar
    public var tabBarEnabled: Bool = true

    /// Enable glass styling on buttons
    public var buttonsEnabled: Bool = true

    /// Enable glass styling on switches
    public var switchesEnabled: Bool = true

    /// Enable glass styling on sliders
    public var slidersEnabled: Bool = true

    // MARK: - Effect Toggles (within quality preset)

    /// Enable haptic feedback for glass interactions
    /// v0.3.31: Added for Liquid Glass haptic feedback
    public var hapticsEnabled: Bool = true

    /// Enable stretch/squash effects during animations
    public var stretchEnabled: Bool = true

    /// Enable edge highlight effects
    public var edgeHighlightEnabled: Bool = true

    /// Enable shadow effects
    public var shadowEnabled: Bool = true

    /// Enable tap highlight overlay
    public var tapHighlightEnabled: Bool = true

    // MARK: - Animation Parameters

    /// Scale factor when pressed (1.0 = no scale, 0.85 = 15% smaller - very noticeable)
    /// v39: Increased from 0.88 to 0.85 for more visible feedback
    public var tapScaleDown: CGFloat = 0.85

    /// Spring damping for animations (0.0-1.0, lower = more bounce)
    public var springDamping: CGFloat = 0.65

    /// Spring response time in seconds
    public var springResponse: TimeInterval = 0.35

    /// Maximum stretch factor during movement (1.0 = no stretch)
    public var maxStretchFactor: CGFloat = 1.15

    /// Duration for tap highlight fade in (seconds)
    public var highlightFadeInDuration: TimeInterval = 0.08

    /// Duration for tap highlight fade out (seconds)
    public var highlightFadeOutDuration: TimeInterval = 0.25

    // MARK: - Visual Parameters

    /// Blur radius for glass effects (points)
    public var blurRadius: CGFloat = 8.0

    /// Tint alpha for glass background (0.0-1.0)
    public var tintAlpha: CGFloat = 0.7

    /// Shadow opacity (0.0-1.0)
    public var shadowOpacity: CGFloat = 0.12

    /// Shadow blur radius (points)
    public var shadowRadius: CGFloat = 20.0

    /// Edge highlight intensity (0.0-1.0)
    public var edgeHighlightIntensity: CGFloat = 0.9

    // MARK: - Accessibility

    /// Whether Reduce Transparency is enabled
    public private(set) var reduceTransparencyEnabled: Bool = false

    /// Whether Reduce Motion is enabled
    public private(set) var reduceMotionEnabled: Bool = false

    /// Whether Increase Contrast (Darken Colors) is enabled
    public private(set) var increaseContrastEnabled: Bool = false

    // MARK: - Power & Thermal State

    /// Whether Low Power Mode is enabled
    public private(set) var isLowPowerModeEnabled: Bool = false

    /// Current thermal state of the device
    public private(set) var thermalState: ProcessInfo.ThermalState = .nominal

    // MARK: - Initialization

    private init() {
        self.deviceTier = Self.detectDeviceTier()
        self.qualityPreset = Self.defaultQualityPreset(for: self.deviceTier)
        self.animationStyle = .spring

        self.applyPowerStateSettings()
        self.applyAccessibilitySettings()
        self.applyQualityPreset()

        // FORCE ENABLE ALL GLASS EFFECTS for testing/contest
        // This ensures glass effects work regardless of device tier detection
        self.tabBarEnabled = true
        self.switchesEnabled = true
        self.buttonsEnabled = true
        self.slidersEnabled = true

        // Listen for accessibility changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(accessibilitySettingsChanged),
            name: UIAccessibility.reduceTransparencyStatusDidChangeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(accessibilitySettingsChanged),
            name: UIAccessibility.reduceMotionStatusDidChangeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(accessibilitySettingsChanged),
            name: UIAccessibility.darkerSystemColorsStatusDidChangeNotification,
            object: nil
        )

        // Listen for power state changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(powerStateChanged),
            name: NSNotification.Name.NSProcessInfoPowerStateDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(thermalStateChanged),
            name: ProcessInfo.thermalStateDidChangeNotification,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Device Detection

    private static func detectDeviceTier() -> LiquidGlassDeviceTier {
        let physicalMemory = ProcessInfo.processInfo.physicalMemory
        let memoryGB = Double(physicalMemory) / (1024 * 1024 * 1024)

        // Memory-based tier detection
        // This is a simplified heuristic; could be enhanced with device model detection
        if memoryGB < 2.0 {
            return .tier0
        } else if memoryGB < 3.0 {
            return .tier1
        } else if memoryGB < 6.0 {
            return .tier2
        } else {
            return .tier3
        }
    }

    private static func defaultQualityPreset(for tier: LiquidGlassDeviceTier) -> LiquidGlassQualityPreset {
        // iOS version check
        if #available(iOS 15.0, *) {
            // iOS 15+ can handle more effects
            switch tier {
            case .tier0: return .low
            case .tier1: return .medium
            case .tier2: return .full
            case .tier3: return .full
            }
        } else if #available(iOS 14.0, *) {
            // iOS 14
            switch tier {
            case .tier0: return .low
            case .tier1: return .low
            case .tier2: return .medium
            case .tier3: return .full
            }
        } else {
            // iOS 13
            switch tier {
            case .tier0: return .disabled
            case .tier1: return .low
            case .tier2: return .medium
            case .tier3: return .medium
            }
        }
    }

    // MARK: - Quality Preset Application

    private func applyQualityPreset() {
        // NOTE: For contest, ALWAYS keep glass effects enabled
        // Quality preset only affects animation quality, not glass styling
        tabBarEnabled = true
        buttonsEnabled = true
        switchesEnabled = true
        slidersEnabled = true
        edgeHighlightEnabled = true
        shadowEnabled = true
        tapHighlightEnabled = true

        switch qualityPreset {
        case .disabled:
            stretchEnabled = false
            animationStyle = .none

        case .low:
            stretchEnabled = false
            animationStyle = .reduced
            shadowOpacity = 0.08
            shadowRadius = 10.0

        case .medium:
            stretchEnabled = true
            animationStyle = .spring
            maxStretchFactor = 1.08

        case .full:
            stretchEnabled = true
            animationStyle = .spring
            maxStretchFactor = 1.15
        }
    }

    // MARK: - Power State

    @objc private func powerStateChanged() {
        applyPowerStateSettings()
    }

    @objc private func thermalStateChanged() {
        applyPowerStateSettings()
    }

    private func applyPowerStateSettings() {
        isLowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled
        thermalState = ProcessInfo.processInfo.thermalState

        // NOTE: For contest, we keep glass effects enabled regardless of power/thermal state
        // Only reduce animation quality, not disable glass styling entirely

        // Downgrade animation quality in low power mode (but keep glass enabled)
        if isLowPowerModeEnabled {
            animationStyle = .reduced
            stretchEnabled = false
        }

        // Downgrade animations in high thermal state (but keep glass enabled)
        switch thermalState {
        case .critical, .serious:
            animationStyle = .reduced
            stretchEnabled = false
        case .fair:
            animationStyle = .reduced
        case .nominal:
            // Reset animation style if thermal state is normal
            if !isLowPowerModeEnabled {
                animationStyle = .spring
                stretchEnabled = true
            }
        @unknown default:
            break
        }

        // Always keep glass styling enabled
        tabBarEnabled = true
        switchesEnabled = true
        buttonsEnabled = true
        slidersEnabled = true

        applyAccessibilitySettings()
    }

    // MARK: - Accessibility

    @objc private func accessibilitySettingsChanged() {
        applyAccessibilitySettings()
    }

    private func applyAccessibilitySettings() {
        reduceTransparencyEnabled = UIAccessibility.isReduceTransparencyEnabled
        reduceMotionEnabled = UIAccessibility.isReduceMotionEnabled
        increaseContrastEnabled = UIAccessibility.isDarkerSystemColorsEnabled

        // Override settings for accessibility
        if reduceTransparencyEnabled {
            // Use solid backgrounds instead of blur
            blurRadius = 0
            tintAlpha = 1.0
        }

        if reduceMotionEnabled {
            // Reduce or disable animations
            animationStyle = .reduced
            stretchEnabled = false
            springDamping = 1.0 // No bounce
            springResponse = 0.2 // Faster
        }

        if increaseContrastEnabled {
            // Boost edge highlights and shadows for better visibility
            edgeHighlightIntensity = 1.0
            shadowOpacity = 0.2
            shadowRadius = 24.0
        }
    }

    // MARK: - Manual Override (for debugging)

    /// Override the quality preset manually. Useful for testing.
    public func setQualityPreset(_ preset: LiquidGlassQualityPreset) {
        self.qualityPreset = preset
        applyQualityPreset()
        applyAccessibilitySettings() // Re-apply accessibility on top
    }

    /// Force a specific device tier. Useful for testing.
    public func setDeviceTier(_ tier: LiquidGlassDeviceTier) {
        self.deviceTier = tier
        self.qualityPreset = Self.defaultQualityPreset(for: tier)
        applyQualityPreset()
        applyAccessibilitySettings()
    }

    // MARK: - Convenience

    /// Whether any glass effects are currently enabled
    public var isEnabled: Bool {
        return qualityPreset != .disabled && (tabBarEnabled || buttonsEnabled || switchesEnabled || slidersEnabled)
    }

    /// Whether blur should be used (vs solid fallback)
    public var useBlur: Bool {
        return !reduceTransparencyEnabled && qualityPreset >= .low
    }

    /// Whether animations should be used
    public var useAnimations: Bool {
        return animationStyle != .none
    }

    /// Whether spring animations should be used (vs simple ease)
    public var useSpringAnimations: Bool {
        return animationStyle == .spring
    }
}

// MARK: - Debug Description

extension LiquidGlassConfiguration: CustomDebugStringConvertible {
    public var debugDescription: String {
        return """
        LiquidGlassConfiguration:
          Quality: \(qualityPreset)
          Device Tier: \(deviceTier)
          Animation: \(animationStyle)
          Enabled: tabBar=\(tabBarEnabled), buttons=\(buttonsEnabled), switches=\(switchesEnabled), sliders=\(slidersEnabled)
          Effects: stretch=\(stretchEnabled), edge=\(edgeHighlightEnabled), shadow=\(shadowEnabled), highlight=\(tapHighlightEnabled)
          Accessibility: reduceTransparency=\(reduceTransparencyEnabled), reduceMotion=\(reduceMotionEnabled), increaseContrast=\(increaseContrastEnabled)
          Power: lowPowerMode=\(isLowPowerModeEnabled), thermalState=\(thermalState)
        """
    }
}
