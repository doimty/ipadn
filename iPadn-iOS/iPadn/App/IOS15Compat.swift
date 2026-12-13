import SwiftUI
import UIKit

struct CompatDuration {
    let nanoseconds: UInt64

    static func milliseconds(_ v: Int) -> CompatDuration {
        CompatDuration(nanoseconds: UInt64(max(0, v)) * 1_000_000)
    }

    static func seconds(_ v: Int) -> CompatDuration {
        CompatDuration(nanoseconds: UInt64(max(0, v)) * 1_000_000_000)
    }

    static func seconds(_ v: Double) -> CompatDuration {
        CompatDuration(nanoseconds: UInt64(max(0, v) * 1_000_000_000))
    }
}

extension Task where Success == Never, Failure == Never {
    static func compatSleep(for d: CompatDuration) async throws {
        try await Task.sleep(nanoseconds: d.nanoseconds)
    }
}

// MARK: - Labeled rows

struct LabeledContentStyleConfiguration {
    let label: AnyView
    let content: AnyView
}

protocol LabeledContentStyle {
    typealias Configuration = LabeledContentStyleConfiguration
    associatedtype Body: View
    @ViewBuilder func makeBody(configuration: Configuration) -> Body
}

private struct LabeledContentStyleKey: EnvironmentKey {
    typealias Value = ((LabeledContentStyleConfiguration) -> AnyView)?
    static let defaultValue: Value = nil
}

private extension EnvironmentValues {
    var compatLabeledContentStyle: LabeledContentStyleKey.Value {
        get { self[LabeledContentStyleKey.self] }
        set { self[LabeledContentStyleKey.self] = newValue }
    }
}

extension View {
    func labeledContentStyle<S: LabeledContentStyle>(_ style: S) -> some View {
        environment(\.compatLabeledContentStyle, { AnyView(style.makeBody(configuration: $0)) })
    }
}

struct LabeledContent<Label: View, Content: View>: View {
    @Environment(\.compatLabeledContentStyle) private var style
    private let label: Label
    private let content: Content

    init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.content = content()
    }

    init(value: some StringProtocol, @ViewBuilder label: () -> Label) where Content == Text {
        self.init(content: { Text(value) }, label: label)
    }

    init(_ titleKey: LocalizedStringKey, value: some StringProtocol) where Label == Text, Content == Text {
        self.init(value: value) { Text(titleKey) }
    }

    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, value: some StringProtocol) where Label == Text, Content == Text {
        self.init(value: value) { Text(title) }
    }

    init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) where Label == Text {
        self.init(content: content) { Text(titleKey) }
    }

    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) where Label == Text {
        self.init(content: content) { Text(title) }
    }

    var body: some View {
        if let style {
            style(LabeledContentStyleConfiguration(label: AnyView(label), content: AnyView(content)))
        } else {
            HStack(alignment: .firstTextBaseline) {
                label
                Spacer(minLength: 12)
                content.foregroundStyle(.secondary).multilineTextAlignment(.trailing)
            }
        }
    }
}

// MARK: - Sharing and navigation

struct ShareLink<Label: View>: View {
    private enum Item {
        case url(URL)
        case text(String)
    }

    private let item: Item
    private let label: Label

    init(item: URL, @ViewBuilder label: () -> Label) {
        self.item = .url(item)
        self.label = label()
    }

    init(item: String, @ViewBuilder label: () -> Label) {
        self.item = .text(item)
        self.label = label()
    }

    var body: some View {
        if #available(iOS 16, *) {
            switch item {
            case .url(let url): SwiftUI.ShareLink(item: url) { label }
            case .text(let text): SwiftUI.ShareLink(item: text) { label }
            }
        } else {
            Button(action: share) { label }
        }
    }

    private func share() {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
            .compactMap(\.keyWindow).first
        guard var presenter = window?.rootViewController else { return }
        while let next = presenter.presentedViewController { presenter = next }

        let value: Any
        switch item {
        case .url(let url): value = url
        case .text(let text): value = text
        }
        let controller = UIActivityViewController(activityItems: [value], applicationActivities: nil)
        if let popover = controller.popoverPresentationController {
            let bounds = presenter.view.bounds
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(x: bounds.midX, y: bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        presenter.present(controller, animated: true)
    }
}

struct CompatNavigationLink<Value: Hashable, Label: View>: View {
    let value: Value
    @ViewBuilder var label: Label

    var body: some View {
        if #available(iOS 16, *) {
            NavigationLink(value: value) { label }
        } else {
            NBNavigationLink(value: value) { label }
        }
    }
}

// MARK: - View modifiers

enum CompatDetent {
    case medium, large, height(CGFloat)

    @available(iOS 16, *)
    var detent: PresentationDetent {
        switch self {
        case .medium: return .medium
        case .large: return .large
        case .height(let height): return .height(height)
        }
    }
}

enum CompatToolbarPlacement {
    case tabBar, navigationBar

    @available(iOS 16, *)
    var placement: ToolbarPlacement {
        switch self {
        case .tabBar: return .tabBar
        case .navigationBar: return .navigationBar
        }
    }
}

extension View {
    @ViewBuilder func compatPresentationDetents(_ detents: [CompatDetent]) -> some View {
        if #available(iOS 16, *) { presentationDetents(Set(detents.map(\.detent))) }
        else { self }
    }

    @ViewBuilder func compatPresentationDragIndicatorVisible() -> some View {
        if #available(iOS 16, *) { presentationDragIndicator(.visible) }
        else { self }
    }

    @ViewBuilder func compatScrollDismissesKeyboardInteractively() -> some View {
        if #available(iOS 16, *) { scrollDismissesKeyboard(.interactively) }
        else { self }
    }

    @ViewBuilder func compatScrollContentBackgroundHidden() -> some View {
        if #available(iOS 16, *) { scrollContentBackground(.hidden) }
        else { self }
    }

    @ViewBuilder func compatToolbarBackground(_ visibility: Visibility, for bar: CompatToolbarPlacement) -> some View {
        if #available(iOS 16, *) { toolbarBackground(visibility, for: bar.placement) }
        else { self }
    }

    @ViewBuilder func compatToolbarBackground<S: ShapeStyle>(_ style: S, for bar: CompatToolbarPlacement) -> some View {
        if #available(iOS 16, *) { toolbarBackground(style, for: bar.placement) }
        else { self }
    }

    @ViewBuilder func compatScrollDisabled(_ disabled: Bool) -> some View {
        if #available(iOS 16, *) { scrollDisabled(disabled) }
        else { self }
    }

    @ViewBuilder func compatFontWeight(_ weight: Font.Weight?) -> some View {
        if #available(iOS 16, *) { fontWeight(weight) }
        else { self }
    }

    @ViewBuilder func compatContentTransitionOpacity() -> some View {
        if #available(iOS 16, *) { contentTransition(.opacity) }
        else { self }
    }

    @ViewBuilder func compatContentTransitionNumeric(countsDown: Bool = false) -> some View {
        if #available(iOS 17, *) { contentTransition(.numericText(countsDown: countsDown)) }
        else if #available(iOS 16, *) { contentTransition(.numericText()) }
        else { self }
    }

    @ViewBuilder func compatNavigationSplitViewColumnWidth(min: CGFloat, ideal: CGFloat, max: CGFloat) -> some View {
        if #available(iOS 16, *) { navigationSplitViewColumnWidth(min: min, ideal: ideal, max: max) }
        else { self }
    }
}
