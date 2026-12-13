import SwiftUI
import UIKit

final class IPadnGlassView: UIView {
    private let component: GlassComponent
    private var cornerRadius: CGFloat?
    private var capsule: Bool
    private var tint: UIColor?
    private var interactive: Bool
    private var backend: UIView?
    private lazy var overlay = UIView()
    private lazy var tintLayer = CALayer()
    private lazy var highlight = CAGradientLayer()
    private lazy var rim = CAGradientLayer()
    private lazy var rimMask = CAShapeLayer()

    fileprivate static var usesThinMaterial: Bool {
        ProcessInfo.processInfo.isLowPowerModeEnabled || UIAccessibility.isReduceTransparencyEnabled
    }

    init(cornerRadius: CGFloat? = nil, capsule: Bool = false, tint: UIColor? = nil,
         interactive: Bool = false, component: GlassComponent = .buttons) {
        self.component = component
        self.cornerRadius = cornerRadius
        self.capsule = capsule
        self.tint = tint
        self.interactive = interactive
        super.init(frame: .zero)

        isUserInteractionEnabled = false
        clipsToBounds = true
        layer.cornerCurve = .continuous
        if #unavailable(iOS 26) {
            overlay.isUserInteractionEnabled = false
            addSubview(overlay)
            overlay.layer.addSublayer(tintLayer)
            overlay.layer.addSublayer(highlight)
            rimMask.fillColor = nil
            rimMask.strokeColor = UIColor.white.cgColor
            rimMask.lineWidth = 1
            rim.mask = rimMask
            overlay.layer.addSublayer(rim)
        }

        for name in [Notification.Name.NSProcessInfoPowerStateDidChange,
                     UIAccessibility.reduceTransparencyStatusDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged(_:)),
                                                   name: name, object: nil)
        }
        rebuildBackend()
    }

    required init?(coder: NSCoder) { return nil }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private nonisolated func settingsChanged(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            self?.rebuildBackend()
        }
    }

    func update(cornerRadius: CGFloat?, capsule: Bool, tint: UIColor?, interactive: Bool) {
        guard self.cornerRadius != cornerRadius || self.capsule != capsule ||
              self.tint != tint || self.interactive != interactive else { return }
        self.cornerRadius = cornerRadius
        self.capsule = capsule
        self.tint = tint
        self.interactive = interactive
        rebuildBackend()
    }

    private func rebuildBackend() {
        backend?.removeFromSuperview()
        let view: UIView
        if #available(iOS 26, *) {
            let effect = UIGlassEffect(style: .regular)
            effect.tintColor = tint
            effect.isInteractive = interactive
            let glass = UIVisualEffectView(effect: effect)
            if capsule {
                glass.cornerConfiguration = .capsule()
            } else if let radius = cornerRadius, radius > 0 {
                glass.cornerConfiguration = .corners(radius: .fixed(Double(radius)))
            }
            view = glass
        } else {
            if Self.usesThinMaterial {
                view = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
            } else if component == .tabBar,
                      GlassCapabilities.current.selectBackend(for: .tabBar, config: .shared) != .privateBackdrop
                        || !GlassCapabilities.current.isFilterAvailable("colorSaturate") {
                view = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
            } else {
                var config = GlassLensConfig()
                config.shape = capsule ? .capsule : .roundedRect(cornerRadius: cornerRadius ?? 0)
                config.bounds = bounds
                let isDark = traitCollection.userInterfaceStyle == .dark
                if component == .tabBar {
                    config.theme = isDark ? .tabBarDark : .tabBarLight
                    config.blur = .tabBar
                    config.highlight.maxAlpha = 0
                } else {
                    config.theme = isDark ? .dark : .light
                }
                config.rim.intensity = 0
                config.shadow = .none
                view = GlassLensView(component: component, config: config)
            }
        }
        backend = view
        view.frame = bounds
        insertSubview(view, at: 0)
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = capsule ? bounds.height / 2 : (cornerRadius ?? 0)
        backend?.frame = bounds
        guard #unavailable(iOS 26), !bounds.isEmpty else { return }
        if component == .tabBar, let glass = backend as? GlassLensView, window != nil {
            // The backend initializes on first layout and uses the preset radius only when active.
            glass.layoutIfNeeded()
            if glass.currentBackendKind == .privateBackdrop {
                glass.setHighlightProgress(1, animated: false)
            }
        }

        let dark = traitCollection.userInterfaceStyle == .dark
        let selection = component == .tabBar && interactive
        let color: UIColor? = selection ? tintColor : tint
        let shine: CGFloat = selection ? (dark ? 0.18 : 0.45) : (dark ? 0.12 : 0.35)
        let rimTop: CGFloat = selection ? 0.9 : (dark ? 0.35 : 0.75)
        overlay.frame = bounds
        overlay.backgroundColor = UIColor.systemBackground.withAlphaComponent(dark ? 0.25 : 0.35)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tintLayer.frame = overlay.bounds
        tintLayer.backgroundColor = color?.resolvedColor(with: traitCollection).cgColor
        tintLayer.opacity = selection ? 0.10 : 0.12
        highlight.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height / 2)
        highlight.colors = [UIColor.white.withAlphaComponent(shine).cgColor,
                            UIColor.white.withAlphaComponent(0).cgColor]
        rim.frame = overlay.bounds
        rim.colors = [UIColor.white.withAlphaComponent(rimTop).cgColor,
                      UIColor.white.withAlphaComponent(dark ? 0.05 : 0.15).cgColor]
        rimMask.frame = rim.bounds
        rimMask.path = UIBezierPath(roundedRect: rim.bounds.insetBy(dx: 0.5, dy: 0.5),
                                    cornerRadius: max(0, layer.cornerRadius - 0.5)).cgPath
        CATransaction.commit()
    }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        if #unavailable(iOS 26) { setNeedsLayout() }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if #unavailable(iOS 26) { setNeedsLayout() }
        if traitCollection.userInterfaceStyle != previousTraitCollection?.userInterfaceStyle {
            (backend as? GlassLensView)?.updateTheme(isDark: traitCollection.userInterfaceStyle == .dark)
        }
    }
}

struct LiquidGlassBackground: UIViewRepresentable {
    var cornerRadius: CGFloat? = nil
    var capsule = false
    var tint: UIColor? = nil
    var interactive = false

    func makeUIView(context: Context) -> IPadnGlassView {
        IPadnGlassView(cornerRadius: cornerRadius, capsule: capsule, tint: tint, interactive: interactive)
    }

    func updateUIView(_ uiView: IPadnGlassView, context: Context) {
        uiView.update(cornerRadius: cornerRadius, capsule: capsule, tint: tint, interactive: interactive)
    }
}

extension View {
    func liquidGlassCapsule(tint: Color? = nil, interactive: Bool = false) -> some View {
        background(
            LiquidGlassBackground(capsule: true, tint: tint.map { UIColor($0) }, interactive: interactive)
                .allowsHitTesting(false)
        )
        .contentShape(Capsule(style: .continuous))
    }

    func liquidGlass(cornerRadius: CGFloat, tint: Color? = nil) -> some View {
        background(
            LiquidGlassBackground(cornerRadius: cornerRadius, tint: tint.map { UIColor($0) })
                .allowsHitTesting(false)
        )
        .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

struct TabBarGlassInstaller: UIViewRepresentable {
    let selectedIndex: Int

    func makeUIView(context: Context) -> Probe {
        let probe = Probe(frame: .zero)
        probe.isHidden = true
        probe.isUserInteractionEnabled = false
        probe.setContentHuggingPriority(.required, for: .horizontal)
        probe.setContentHuggingPriority(.required, for: .vertical)
        return probe
    }

    func updateUIView(_ uiView: Probe, context: Context) {
        uiView.update(selectedIndex: selectedIndex)
    }

    private final class GlassContainer: UIView {
        private let glass = IPadnGlassView(capsule: true, component: .tabBar)
        private let lens = IPadnGlassView(capsule: true, interactive: true, component: .tabBar)
        var selectedIndex = 0 {
            didSet { setNeedsLayout() }
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            layer.shadowColor = UIColor.black.cgColor
            layer.shadowOpacity = 0.12
            layer.shadowRadius = 16
            layer.shadowOffset = CGSize(width: 0, height: 6)
            addSubview(glass)
            addSubview(lens)
        }

        required init?(coder: NSCoder) { return nil }

        /// iPadn: pull the system items in from the bar edges so they sit evenly inside the capsule
        /// instead of spreading across the full width (edge items used to touch the capsule rim).
        private var fittedWidth: CGFloat = -1
        /// Gap between the capsule rim and the selection lens, the same on every side.
        static let lensInset: CGFloat = 4
        /// Capsule inset from the screen edges; larger = items sit closer together.
        static let sideInset: CGFloat = 24
        private func fitItems(in bar: UITabBar) {
            let count = max(1, bar.items?.count ?? 0)
            let itemWidth = floor((glass.frame.width - 2 * Self.lensInset) / CGFloat(count))
            guard itemWidth > 0, abs(itemWidth - fittedWidth) > 0.5 else { return }
            fittedWidth = itemWidth
            bar.itemPositioning = .centered
            bar.itemWidth = itemWidth
            bar.itemSpacing = 0
            // A UITabBarAppearance overrides the bar's own positioning properties.
            for appearance in [bar.standardAppearance, bar.scrollEdgeAppearance].compactMap({ $0 }) {
                appearance.stackedItemPositioning = .centered
                appearance.stackedItemWidth = itemWidth
                appearance.stackedItemSpacing = 0
            }
            let standard = bar.standardAppearance
            bar.standardAppearance = standard
            bar.scrollEdgeAppearance = standard
            bar.setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            // iPadn: the capsule wraps icon + label with breathing room (iOS 26 proportions),
            // so it grows past the 49pt item area: ~6pt above the bar and into the home-indicator inset.
            let height = min(64, bounds.height + 14)
            glass.frame = CGRect(x: Self.sideInset, y: bounds.midY - height / 2,
                                 width: max(0, bounds.width - 2 * Self.sideInset), height: height)
            layer.shadowPath = GlassShape.capsule.path(in: glass.frame)

            guard let bar = superview as? UITabBar, !glass.frame.isEmpty else {
                lens.isHidden = true
                return
            }
            fitItems(in: bar)
            // iPadn: place the lens by slot, not by the system button frame, so every tab
            // (edges included) gets the same lens size and the same gap to the rim.
            let count = max(1, bar.items?.count ?? 0)
            guard (0..<count).contains(selectedIndex) else {
                lens.isHidden = true
                return
            }
            let track = glass.frame.insetBy(dx: Self.lensInset, dy: Self.lensInset)
            let slot = track.width / CGFloat(count)
            let target = CGRect(x: track.minX + slot * CGFloat(selectedIndex), y: track.minY,
                                width: slot, height: track.height).integral
            let animate = !lens.isHidden && !lens.frame.isEmpty && !UIAccessibility.isReduceMotionEnabled
                && !IPadnGlassView.usesThinMaterial
            lens.isHidden = false
            guard lens.frame != target else { return }
            if animate {
                UIView.animate(withDuration: 0.42, delay: 0, usingSpringWithDamping: 0.78,
                               initialSpringVelocity: 0.6, options: [.beginFromCurrentState, .allowUserInteraction]) {
                    self.lens.frame = target
                }
            } else {
                UIView.performWithoutAnimation { self.lens.frame = target }
            }
        }
    }

    final class Probe: UIView {
        private static let glassTag = 0x6950474C
        private var selectedIndex = 0

        func update(selectedIndex: Int) {
            self.selectedIndex = selectedIndex
            installIfNeeded()
        }

        override var intrinsicContentSize: CGSize { .zero }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard #unavailable(iOS 26), window != nil else { return }
            installIfNeeded()
            // SwiftUI can attach the tab controller after its background view.
            DispatchQueue.main.async { [weak self] in
                self?.installIfNeeded()
            }
        }

        private func tabController() -> UITabBarController? {
            var responder = next
            while let current = responder {
                if let tabs = current as? UITabBarController { return tabs }
                if let tabs = (current as? UIViewController)?.tabBarController { return tabs }
                responder = current.next
            }
            return findTabs(in: window?.rootViewController)
        }

        private func findTabs(in controller: UIViewController?) -> UITabBarController? {
            guard let controller = controller else { return nil }
            if let tabs = controller as? UITabBarController { return tabs }
            for child in controller.children {
                if let tabs = findTabs(in: child) { return tabs }
            }
            return findTabs(in: controller.presentedViewController)
        }

        private func installIfNeeded() {
            guard #unavailable(iOS 26), window != nil, let bar = tabController()?.tabBar else { return }
            if let container = bar.viewWithTag(Self.glassTag) as? GlassContainer {
                if bar.subviews.first !== container { bar.sendSubviewToBack(container) }
                container.selectedIndex = selectedIndex
                return
            }

            let appearance = bar.standardAppearance
            appearance.configureWithTransparentBackground()
            appearance.shadowColor = .clear
            appearance.shadowImage = nil
            appearance.backgroundEffect = nil
            bar.standardAppearance = appearance
            bar.scrollEdgeAppearance = appearance

            let container = GlassContainer(frame: .zero)
            container.tag = Self.glassTag
            container.selectedIndex = selectedIndex
            container.translatesAutoresizingMaskIntoConstraints = false
            bar.insertSubview(container, at: 0)
            NSLayoutConstraint.activate([
                container.topAnchor.constraint(equalTo: bar.topAnchor),
                container.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
                container.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
                container.bottomAnchor.constraint(equalTo: bar.safeAreaLayoutGuide.bottomAnchor)
            ])
        }
    }
}
