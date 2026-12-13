import SwiftUI
import UIKit

final class IPadnGlassView: UIView {
    private let component: GlassComponent
    private var cornerRadius: CGFloat?
    private var capsule: Bool
    private var tint: UIColor?
    private var interactive: Bool
    private var backend: UIView?
    private let tintOverlay = UIView()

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
        tintOverlay.alpha = 0.12
        addSubview(tintOverlay)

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
            tintOverlay.backgroundColor = tint
            if ProcessInfo.processInfo.isLowPowerModeEnabled || UIAccessibility.isReduceTransparencyEnabled {
                view = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
            } else {
                var config = GlassLensConfig()
                config.shape = capsule ? .capsule : .roundedRect(cornerRadius: cornerRadius ?? 0)
                config.bounds = bounds
                let isDark = traitCollection.userInterfaceStyle == .dark
                if component == .tabBar {
                    config.theme = isDark ? .tabBarDark : .tabBarLight
                    config.blur = .tabBar
                } else {
                    config.theme = isDark ? .dark : .light
                }
                config.rim = .subtle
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
        tintOverlay.frame = bounds
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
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
    func makeUIView(context: Context) -> Probe {
        let probe = Probe(frame: .zero)
        probe.isHidden = true
        probe.isUserInteractionEnabled = false
        probe.setContentHuggingPriority(.required, for: .horizontal)
        probe.setContentHuggingPriority(.required, for: .vertical)
        return probe
    }

    func updateUIView(_ uiView: Probe, context: Context) {
        uiView.installIfNeeded()
    }

    final class Probe: UIView {
        private static let glassTag = 0x6950474C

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

        func installIfNeeded() {
            guard #unavailable(iOS 26), window != nil, let bar = tabController()?.tabBar else { return }
            if let glass = bar.viewWithTag(Self.glassTag) as? IPadnGlassView {
                if bar.subviews.first !== glass { bar.sendSubviewToBack(glass) }
                return
            }

            let appearance = bar.standardAppearance
            appearance.configureWithTransparentBackground()
            bar.standardAppearance = appearance
            bar.scrollEdgeAppearance = appearance

            let glass = IPadnGlassView(component: .tabBar)
            glass.tag = Self.glassTag
            glass.translatesAutoresizingMaskIntoConstraints = false
            bar.insertSubview(glass, at: 0)

            let separator = UIView()
            separator.backgroundColor = .separator
            separator.translatesAutoresizingMaskIntoConstraints = false
            glass.addSubview(separator)

            // Extend by the live bottom inset so rotation and safe-area changes need no reinstall.
            let bottomInset = bar.safeAreaLayoutGuide.bottomAnchor.anchorWithOffset(to: bar.bottomAnchor)
            let extensionHeight = bar.bottomAnchor.anchorWithOffset(to: glass.bottomAnchor)
            NSLayoutConstraint.activate([
                glass.topAnchor.constraint(equalTo: bar.topAnchor),
                glass.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
                glass.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
                extensionHeight.constraint(equalTo: bottomInset),
                separator.topAnchor.constraint(equalTo: glass.topAnchor),
                separator.leadingAnchor.constraint(equalTo: glass.leadingAnchor),
                separator.trailingAnchor.constraint(equalTo: glass.trailingAnchor),
                separator.heightAnchor.constraint(equalToConstant: 0.5)
            ])
        }
    }
}
