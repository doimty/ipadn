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

        /// Capsule inset from the screen edges (0 = edge to edge, user request 2026-12-13).
        static let sideInset: CGFloat = 0
        /// Gap between the capsule rim and the selection lens.
        static let lensInset: CGFloat = 4

        // MARK: Drag to switch tabs (iOS 26 style)
        private lazy var pan: UIPanGestureRecognizer = {
            let gesture = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            gesture.cancelsTouchesInView = false
            gesture.delaysTouchesBegan = false
            return gesture
        }()
        private var dragging = false
        private var dragOffset: CGFloat = 0

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            pan.view?.removeGestureRecognizer(pan)
            superview?.addGestureRecognizer(pan)
        }

        private func tabButtons(in bar: UITabBar) -> [UIControl] {
            bar.subviews.compactMap { $0 as? UIControl }
                .filter { String(describing: type(of: $0)).contains("TabBarButton") && !$0.isHidden }
                .sorted { $0.frame.minX < $1.frame.minX }
        }

        /// One lens width for every tab: as wide as the narrowest button allows while staying
        /// centred on its button and inside the capsule, so edge tabs look like the middle ones.
        private func lensWidth(track: CGRect, centers: [CGFloat], buttonWidth: CGFloat) -> CGFloat {
            var width = buttonWidth - 4
            for center in centers {
                width = min(width, 2 * (center - track.minX), 2 * (track.maxX - center))
            }
            return max(44, width)
        }

        private func geometry() -> (bar: UITabBar, buttons: [UIControl], centers: [CGFloat], track: CGRect, width: CGFloat)? {
            guard let bar = superview as? UITabBar, !glass.frame.isEmpty else { return nil }
            let buttons = tabButtons(in: bar)
            guard !buttons.isEmpty else { return nil }
            let frames = buttons.map { convert($0.frame, from: bar) }
            let centers = frames.map { $0.midX }
            let track = glass.frame.insetBy(dx: Self.lensInset, dy: Self.lensInset)
            let minButton = frames.map { $0.width }.min() ?? 64
            return (bar, buttons, centers, track, lensWidth(track: track, centers: centers, buttonWidth: minButton))
        }

        @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
            guard let g = geometry(), g.buttons.indices.contains(selectedIndex) else { return }
            let x = gesture.location(in: self).x
            switch gesture.state {
            case .began:
                // Only start dragging when the finger is on the current lens.
                guard lens.frame.insetBy(dx: -16, dy: -12).contains(gesture.location(in: self)) else {
                    dragging = false
                    return
                }
                dragging = true
                dragOffset = lens.frame.midX - x
                UIView.animate(withDuration: 0.2) { self.lens.transform = CGAffineTransform(scaleX: 1.08, y: 1.08) }
            case .changed:
                guard dragging else { return }
                let center = min(max(x + dragOffset, g.track.minX + g.width / 2), g.track.maxX - g.width / 2)
                lens.center = CGPoint(x: center, y: g.track.midY)
            case .ended, .cancelled, .failed:
                guard dragging else { return }
                dragging = false
                let center = lens.center.x
                let nearest = g.centers.indices.min { abs(g.centers[$0] - center) < abs(g.centers[$1] - center) } ?? selectedIndex
                UIView.animate(withDuration: 0.2) { self.lens.transform = .identity }
                if nearest != selectedIndex, gesture.state == .ended {
                    // Let UIKit/SwiftUI perform the selection exactly as a tap would.
                    g.buttons[nearest].sendActions(for: .touchDown)
                    g.buttons[nearest].sendActions(for: .touchUpInside)
                    if let controller = g.bar.delegate as? UITabBarController, controller.selectedIndex != nearest,
                       let items = g.bar.items, items.indices.contains(nearest) {
                        g.bar.selectedItem = items[nearest]
                        g.bar.delegate?.tabBar?(g.bar, didSelect: items[nearest])
                    }
                }
                setNeedsLayout()
            default:
                break
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            // iPadn: the capsule wraps icon + label with breathing room (iOS 26 proportions),
            // so it grows past the 49pt item area: ~6pt above the bar and into the home-indicator inset.
            let height = min(64, bounds.height + 14)
            glass.frame = CGRect(x: Self.sideInset, y: bounds.midY - height / 2,
                                 width: max(0, bounds.width - 2 * Self.sideInset), height: height)
            layer.shadowPath = GlassShape.capsule.path(in: glass.frame)
            guard !dragging else { return }

            // iPadn: centre the lens on the real system button (not on a computed slot).
            guard let g = geometry(), g.centers.indices.contains(selectedIndex) else {
                lens.isHidden = true
                return
            }
            // bounds + center (not frame) so this stays correct while the drag scale animates back.
            let size = CGRect(x: 0, y: 0, width: g.width, height: g.track.height)
            let center = CGPoint(x: g.centers[selectedIndex], y: g.track.midY)
            let animate = !lens.isHidden && !lens.bounds.isEmpty && !UIAccessibility.isReduceMotionEnabled
                && !IPadnGlassView.usesThinMaterial
            lens.isHidden = false
            guard lens.bounds != size || lens.center != center else { return }
            let apply = { self.lens.bounds = size; self.lens.center = center }
            if animate {
                UIView.animate(withDuration: 0.42, delay: 0, usingSpringWithDamping: 0.78,
                               initialSpringVelocity: 0.6, options: [.beginFromCurrentState, .allowUserInteraction],
                               animations: apply)
            } else {
                UIView.performWithoutAnimation(apply)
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
