// Derived from valzevul/Telegram-iOS (Telegram iOS contest 2025) commit b0ff7b0,
// submodules/TelegramUI/Components/LiquidGlass/Sources/GlassCapabilities.swift.
// Telegram for iOS is licensed under GNU GPL v2 or later; this file keeps that license.
// Modified for iPadn (standalone UIKit, no Telegram Display/AsyncDisplayKit/MetalEngine).

import Foundation
import UIKit

// MARK: - Device Tier

/// Performance tier based on device capabilities
public enum DeviceTier: Int, Comparable {
    /// Lowest tier - oldest supported devices
    case tier0 = 0
    /// Low-mid tier
    case tier1 = 1
    /// Mid-high tier
    case tier2 = 2
    /// Highest tier - newest devices
    case tier3 = 3

    public static func < (lhs: DeviceTier, rhs: DeviceTier) -> Bool {
        return lhs.rawValue < rhs.rawValue
    }
}

// MARK: - Failover Behavior

/// Behavior when a backend fails
public enum FailoverBehavior: Int {
    /// Only disable refraction, keep blur + rim/shadow
    case disableRefractionOnly
    /// Fall back to UIVisualEffectView backend
    case fallbackVisualEffect
    /// Disable glass entirely for the component
    case disableGlass
}

// MARK: - Glass Capabilities

/// Runtime capability detection for glass effects
@MainActor public final class GlassCapabilities {

    // MARK: - Singleton

    public static let current = GlassCapabilities()

    // MARK: - Cached Values

    private var _isPrivateBackdropAvailable: Bool?
    private var _availableFilters: Set<String>?
    private var _deviceTier: DeviceTier?

    // MARK: - Initialization

    private init() {
        // Register for accessibility notifications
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
            selector: #selector(powerModeChanged),
            name: NSNotification.Name.NSProcessInfoPowerStateDidChange,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Private API Detection

    /// Whether CABackdropLayer is available
    public var isPrivateBackdropAvailable: Bool {
        if let cached = _isPrivateBackdropAvailable {
            return cached
        }
        let available = NSClassFromString("CABackdropLayer") is CALayer.Type
        _isPrivateBackdropAvailable = available
        return available
    }

    /// Available private CAFilter names
    public var availableFilters: Set<String> {
        if let cached = _availableFilters {
            return cached
        }

        var filters = Set<String>()

        // Known filter names to probe
        let knownFilters = [
            "gaussianBlur",
            "colorSaturate",
            "colorBrightness",
            "colorMatrix",
            "luminanceToAlpha",
            "lanczosResize"
        ]

        for filterName in knownFilters where makeFilter(filterName) != nil {
            filters.insert(filterName)
        }

        _availableFilters = filters
        return filters
    }

    // iPadn: Probe and create filters through the same guarded runtime selectors.
    func makeFilter(_ name: String) -> NSObject? {
        guard let type = NSClassFromString("CAFilter") as? NSObject.Type else { return nil }
        for selectorName in ["filterWithName:", "filterWithType:"] {
            let selector = NSSelectorFromString(selectorName)
            if type.responds(to: selector),
               let filter = (type as AnyObject).perform(selector, with: name)?.takeUnretainedValue() as? NSObject {
                return filter
            }
        }
        return nil
    }

    /// Whether a specific filter is available
    public func isFilterAvailable(_ name: String) -> Bool {
        return availableFilters.contains(name)
    }

    /// Whether distortion/displacement filters are available for true refraction
    public var hasDistortionFilter: Bool {
        return isFilterAvailable("colorMatrix")
    }

    // MARK: - Accessibility

    /// Whether Reduce Transparency is enabled
    public var reduceTransparencyEnabled: Bool {
        return UIAccessibility.isReduceTransparencyEnabled
    }

    /// Whether Reduce Motion is enabled
    public var reduceMotionEnabled: Bool {
        return UIAccessibility.isReduceMotionEnabled
    }

    /// Whether Increase Contrast is enabled
    public var increaseContrastEnabled: Bool {
        return UIAccessibility.isDarkerSystemColorsEnabled
    }

    // MARK: - Power State

    /// Whether Low Power Mode is enabled
    public var isLowPowerModeEnabled: Bool {
        return ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    /// Current thermal state
    public var thermalState: ProcessInfo.ThermalState {
        return ProcessInfo.processInfo.thermalState
    }

    /// Whether we should reduce effects due to thermal state
    public var shouldReduceForThermal: Bool {
        return thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
    }

    // MARK: - Device Tier

    /// Detected device performance tier
    public var deviceTier: DeviceTier {
        if let cached = _deviceTier {
            return cached
        }

        let tier = detectDeviceTier()
        _deviceTier = tier
        return tier
    }

    private func detectDeviceTier() -> DeviceTier {
        // Use physical memory as primary indicator
        let memoryGB = Double(ProcessInfo.processInfo.physicalMemory) / (1024 * 1024 * 1024)

        // Also consider processor count
        let processorCount = ProcessInfo.processInfo.processorCount

        if memoryGB >= 6.0 && processorCount >= 6 {
            return .tier3
        } else if memoryGB >= 4.0 && processorCount >= 6 {
            return .tier2
        } else if memoryGB >= 3.0 {
            return .tier1
        } else {
            return .tier0
        }
    }

    // MARK: - OS Version

    /// Current operating system version
    public var osVersion: OperatingSystemVersion {
        return ProcessInfo.processInfo.operatingSystemVersion
    }

    /// Major iOS version number
    public var iosMajorVersion: Int {
        return osVersion.majorVersion
    }

    /// Whether running on iOS 26 or later (with native glass support)
    public var hasNativeGlassSupport: Bool {
        return iosMajorVersion >= 26
    }

    // MARK: - Backend Selection

    /// Select the best available backend for a component
    public func selectBackend(
        for component: GlassComponent,
        config: GlassConfiguration
    ) -> GlassBackendKind {
        // Check for accessibility overrides first
        if reduceTransparencyEnabled {
            return .visualEffectFallback
        }

        // Check power/thermal constraints
        if isLowPowerModeEnabled && config.disableOnLowPowerMode {
            return .visualEffectFallback
        }

        if shouldReduceForThermal {
            return .visualEffectFallback
        }

        // iPadn: Prefer the private backdrop only when both the layer and blur are available.
        let preferred = config.backendOverride(for: component) ?? config.preferredBackend
        if preferred == .privateBackdrop && config.allowPrivateBackdrop && isBackendAvailable(.privateBackdrop) {
            return .privateBackdrop
        }

        return .visualEffectFallback
    }

    /// Check if a backend is available on this device/OS
    public func isBackendAvailable(_ kind: GlassBackendKind) -> Bool {
        switch kind {
        case .privateBackdrop:
            return isPrivateBackdropAvailable && isFilterAvailable("gaussianBlur")
        case .visualEffectFallback:
            return true // Always available
        }
    }

    // MARK: - Refraction Policy Selection

    /// Select appropriate refraction policy based on device capabilities
    public func selectRefractionPolicy(
        for component: GlassComponent,
        config: GlassConfiguration
    ) -> RefractionPolicy {
        // Check accessibility
        if reduceTransparencyEnabled || reduceMotionEnabled {
            return .off
        }

        // Check power/thermal
        if (isLowPowerModeEnabled && config.disableOnLowPowerMode) || shouldReduceForThermal {
            return .cheapApprox
        }

        let basePolicy = config.refractionPolicy

        // Apply tier-based adjustments
        switch deviceTier {
        case .tier0:
            // Lowest tier: cheapApprox only
            return basePolicy == .off ? .off : .cheapApprox

        case .tier1:
            // Low-mid tier: trueRefraction only for tabBar OR buttons
            if basePolicy == .trueRefraction {
                if component == .tabBar || component == .buttons {
                    return .trueRefraction
                }
                return .cheapApprox
            }
            return basePolicy

        case .tier2:
            // Mid-high tier: trueRefraction for tabBar + buttons; slider optional
            if basePolicy == .trueRefraction {
                if component == .sliders {
                    // Use cheapApprox for sliders on tier2 unless explicitly requested
                    return config.refractionQuality == .high ? .trueRefraction : .cheapApprox
                }
                return .trueRefraction
            }
            return basePolicy

        case .tier3:
            // Highest tier: full support
            return basePolicy
        }
    }

    // MARK: - Notifications

    @objc private func accessibilitySettingsChanged() {
        // Post notification for UI to update
        NotificationCenter.default.post(
            name: GlassCapabilities.capabilitiesDidChangeNotification,
            object: self
        )
    }

    @objc private func powerModeChanged() {
        NotificationCenter.default.post(
            name: GlassCapabilities.capabilitiesDidChangeNotification,
            object: self
        )
    }

    // MARK: - Notifications

    public static let capabilitiesDidChangeNotification = Notification.Name("GlassCapabilitiesDidChange")
}

// MARK: - Glass Configuration

/// Global configuration for glass effects
@MainActor public final class GlassConfiguration {

    // MARK: - Singleton

    public static let shared = GlassConfiguration()

    // MARK: - Backend Selection

    /// Preferred backend kind
    public var preferredBackend: GlassBackendKind = .privateBackdrop

    /// Whether to allow private backdrop backend
    public var allowPrivateBackdrop: Bool = true

    // MARK: - Refraction Policy

    /// Global refraction policy
    public var refractionPolicy: RefractionPolicy = .trueRefraction

    /// Global refraction quality
    public var refractionQuality: RefractionQuality = .medium

    /// Maximum update rate in Hz
    public var maxUpdateHz: Int = 30

    /// Whether to disable effects in Low Power Mode
    public var disableOnLowPowerMode: Bool = true

    // MARK: - Container Engine

    /// Whether container engine is enabled
    public var containerEnabled: Bool = true

    /// Components that should use container engine
    public var containerTargets: Set<GlassComponent> = [.tabBar]

    // MARK: - Private Filter Safety

    /// Whether to only use safe/known filters
    public var useSafeFiltersOnly: Bool = true

    // MARK: - Failover

    /// Whether automatic failover is enabled
    public var failoverEnabled: Bool = true

    /// Behavior when backend fails
    public var failoverBehavior: FailoverBehavior = .fallbackVisualEffect

    // MARK: - Per-Component Overrides

    /// Backend override for tab bar
    public var tabBarBackendOverride: GlassBackendKind?

    /// Backend override for buttons
    public var buttonsBackendOverride: GlassBackendKind?

    /// Backend override for switches
    public var switchesBackendOverride: GlassBackendKind?

    /// Backend override for sliders
    public var slidersBackendOverride: GlassBackendKind?

    // MARK: - Helpers

    /// Get backend override for a component
    public func backendOverride(for component: GlassComponent) -> GlassBackendKind? {
        switch component {
        case .tabBar:
            return tabBarBackendOverride
        case .buttons:
            return buttonsBackendOverride
        case .switches:
            return switchesBackendOverride
        case .sliders:
            return slidersBackendOverride
        }
    }

    /// Set backend override for a component
    public func setBackendOverride(_ kind: GlassBackendKind?, for component: GlassComponent) {
        switch component {
        case .tabBar:
            tabBarBackendOverride = kind
        case .buttons:
            buttonsBackendOverride = kind
        case .switches:
            switchesBackendOverride = kind
        case .sliders:
            slidersBackendOverride = kind
        }
    }

    // MARK: - Initialization

    private init() {
        // Apply OS-specific defaults
        applyOSDefaults()
    }

    private func applyOSDefaults() {
        let osVersion = GlassCapabilities.current.iosMajorVersion
        let tier = GlassCapabilities.current.deviceTier

        // iPadn: All components inherit the private backdrop preference on every OS.
        switch osVersion {
        case 18...:
            refractionPolicy = .trueRefraction
            refractionQuality = .medium
            containerEnabled = tier >= .tier2

        case 17:
            refractionPolicy = .trueRefraction
            refractionQuality = tier >= .tier2 ? .medium : .low
            containerEnabled = tier >= .tier2

        case 16:
            refractionPolicy = tier >= .tier2 ? .trueRefraction : .cheapApprox
            refractionQuality = .low
            containerEnabled = tier >= .tier3

        default:
            refractionPolicy = tier >= .tier2 ? .trueRefraction : .cheapApprox
            refractionQuality = .low
            containerEnabled = false
        }
    }
}
