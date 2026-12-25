import Combine
import SwiftUI
import UIKit

// Use the same coordinates for the live MDS icons, SwiftUI titles, lens and taps.
// A two-button bar can still have a full-width frame in Messenger.
@available(iOS 26.0, *)
private struct TabGeometry: Equatable {
    let frame: CGRect
    let pitch: CGFloat
    let count: Int

    init(bounds: CGRect, count: Int) {
        self.count = count
        let width = min(bounds.width - 10, 20 + 94 * CGFloat(count))
        pitch = (width - 20) / CGFloat(count)
        let height: CGFloat = 62
        frame = CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2,
                       width: width, height: height)
    }

    // Leave room for the raised lens and its shadow even during a fast drag.
    static let overflow: CGFloat = 12
    var hostFrame: CGRect { frame.insetBy(dx: -Self.overflow, dy: -Self.overflow) }

    func center(_ index: Int) -> CGFloat {
        10 + (CGFloat(index) + 0.5) * pitch
    }

    func iconPosition(_ index: Int) -> CGPoint {
        CGPoint(x: frame.minX + center(index), y: frame.midY - 7.5)
    }

    func nearest(to x: CGFloat) -> Int {
        min(count - 1, max(0, Int((x - 10) / pitch)))
    }
}

@available(iOS 26.0, *)
@MainActor
private final class TabStrip: ObservableObject {
    struct Layout: Equatable {
        let geometry: TabGeometry
        let titles: [String]
        var selection: Int
        let tint: Color
    }

    let buttons: [UIControl]
    @Published private(set) var layout: Layout
    private let originalTransforms: [CATransform3D]
    private let clippedButtons: [UIControl]
    private var raised: Int?
    private var attached = true

    init(buttons: [UIControl], layout: Layout) {
        self.buttons = buttons
        self.layout = layout
        originalTransforms = buttons.map { $0.layer.sublayerTransform }
        clippedButtons = buttons.filter(\.clipsToBounds)
        for button in clippedButtons { button.clipsToBounds = false }
    }

    func sync(_ next: Layout) {
        let switching = next.selection != layout.selection && next.geometry == layout.geometry
        if next != layout { layout = next }
        positionIcons(animated: switching)
    }

    func commit(_ index: Int) {
        guard attached, buttons.indices.contains(index) else { return }
        let button = buttons[index]
        guard let bar = button.superview, bar.window != nil, button.isEnabled,
              !button.isHidden, button.alpha > 0.01 else { return }
        button.sendActions(for: .touchUpInside)
        if attached, let selected = buttons.firstIndex(where: \.isSelected), selected != layout.selection {
            layout.selection = selected
            positionIcons(animated: true)
        }
        bar.setNeedsLayout()
    }

    func preview(_ index: Int?) {
        guard attached, raised != index else { return }
        raised = index
        positionIcons(animated: true)
    }

    // Keep the native frame and badge hierarchy intact. Measure the icon alone,
    // since including the unread badge in the center would shift the glyph.
    private func positionIcons(animated: Bool) {
        for (index, button) in buttons.enumerated() {
            guard let bar = button.superview else { continue }
            let target = button.convert(layout.geometry.iconPosition(index), from: bar)
            let middle = CGPoint(x: button.bounds.midX, y: button.bounds.midY)
            let icon = button.subviews.compactMap { $0 as? UIImageView }
                .filter { !$0.isHidden && $0.bounds.height >= 16 && $0.bounds.height <= 36 }
                .min { abs($0.center.x - middle.x) < abs($1.center.x - middle.x) }
            let source = icon?.center ?? middle
            let scale: CGFloat = raised == index ? 1.14 : (layout.selection == index ? 1.06 : 0.95)
            var transform = CATransform3DMakeTranslation(target.x - middle.x, target.y - middle.y, 0)
            transform = CATransform3DScale(transform, scale, scale, 1)
            transform = CATransform3DTranslate(transform, middle.x - source.x, middle.y - source.y, 0)
            apply(transform, to: button.layer, animated: animated && !UIAccessibility.isReduceMotionEnabled)
        }
    }

    private func apply(_ transform: CATransform3D, to layer: CALayer, animated: Bool) {
        guard !CATransform3DEqualToTransform(layer.sublayerTransform, transform) else { return }
        let start = layer.presentation()?.sublayerTransform ?? layer.sublayerTransform
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.sublayerTransform = transform
        CATransaction.commit()
        guard animated else {
            layer.removeAnimation(forKey: "w00t.tabLift")
            return
        }
        let spring = CASpringAnimation(keyPath: "sublayerTransform")
        spring.fromValue = NSValue(caTransform3D: start)
        spring.toValue = NSValue(caTransform3D: transform)
        spring.stiffness = 480
        spring.damping = 34
        spring.duration = spring.settlingDuration
        layer.add(spring, forKey: "w00t.tabLift")
    }

    func detach() {
        attached = false
        for (button, transform) in zip(buttons, originalTransforms) {
            button.layer.removeAnimation(forKey: "w00t.tabLift")
            apply(transform, to: button.layer, animated: false)
        }
        for button in clippedButtons { button.clipsToBounds = true }
    }
}

@available(iOS 26.0, *)
private struct LiquidTabStrip: View {
    @ObservedObject var tabs: TabStrip
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var touch: DragGesture.Value?

    private func target(at point: CGPoint, in geometry: TabGeometry) -> Int? {
        let region = CGRect(origin: .zero, size: geometry.frame.size).insetBy(dx: -20, dy: -28)
        guard region.contains(point) else { return nil }
        let index = geometry.nearest(to: point.x)
        return tabs.buttons[index].isEnabled ? index : nil
    }

    private func gesture(in geometry: TabGeometry) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($touch) { value, state, _ in state = value }
            .onEnded { value in
                if let index = target(at: value.location, in: geometry) {
                    tabs.commit(index)
                }
            }
    }

    private func lensFrame(in geometry: TabGeometry, focus: Int?) -> CGRect {
        let center = geometry.center(focus ?? tabs.layout.selection)
        var x = center
        var y = geometry.frame.height / 2
        var width = geometry.pitch + 28
        var height = geometry.frame.height + 8
        if let touch, focus != nil, !reduceMotion {
            let speed = min(abs(touch.velocity.width) / 1600, 1)
            let follow = min(abs(touch.translation.width) / 12, 1)
            x += (touch.location.x - center) * follow
            y += min(2, max(-2, touch.translation.height * 0.10))
            width += 4 + speed * 10
            height += 4 - speed * 3
        }
        x = min(geometry.center(geometry.count - 1), max(geometry.center(0), x))
        return CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height)
    }

    private func lens(_ frame: CGRect, pressed: Bool) -> some View {
        Capsule()
            .fill(.clear)
            .frame(width: frame.width, height: frame.height)
            .glassEffect(.clear.interactive(), in: Capsule())
            .overlay {
                Capsule().strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.24), .black.opacity(0.32),
                                            .black.opacity(0.30), .white.opacity(0.20)],
                                   startPoint: .top, endPoint: .bottom), lineWidth: 0.7)
            }
            .shadow(color: .black.opacity(pressed ? 0.22 : 0.14), radius: pressed ? 5 : 2, y: 1)
            .position(x: frame.midX, y: frame.midY)
    }

    var body: some View {
        let layout = tabs.layout
        let geometry = layout.geometry
        let focus = touch.flatMap { target(at: $0.location, in: geometry) }
        let pressed = focus != nil && !reduceMotion
        let frame = lensFrame(in: geometry, focus: focus)
        let spring = Animation.interactiveSpring(response: pressed ? 0.15 : 0.33,
                                                 dampingFraction: pressed ? 0.88 : 0.8)
        ZStack {
            Capsule()
                .fill(.clear)
                .glassEffect(.regular.interactive(), in: Capsule())
            lens(frame, pressed: pressed)
                .animation(reduceMotion ? nil : spring, value: frame)
            ForEach(layout.titles.indices, id: \.self) { index in
                let selected = layout.selection == index
                let enlarged = (focus ?? layout.selection) == index
                Text(verbatim: layout.titles[index])
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(selected ? layout.tint : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(width: geometry.pitch - 8)
                    .scaleEffect(enlarged ? 1.1 : 1)
                    .position(x: geometry.center(index), y: geometry.frame.height / 2 + 15)
                    .animation(reduceMotion ? nil : spring, value: enlarged)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: geometry.frame.width, height: geometry.frame.height)
        .contentShape(Capsule())
        .gesture(gesture(in: geometry))
        .onChange(of: focus) { _, newIndex in
            tabs.preview(reduceMotion ? nil : newIndex)
        }
        .sensoryFeedback(.selection, trigger: focus) { _, newIndex in newIndex != nil }
        .onDisappear { tabs.preview(nil) }
        .padding(TabGeometry.overflow)
        .ignoresSafeArea()
    }
}

@available(iOS 26.0, *)
@MainActor
@objc(W00TLiquidTabs)
public final class W00TLiquidTabs: NSObject {
    private static var association: UInt8 = 0
    private static let buttonClass: AnyClass? = NSClassFromString("_TtC15MDSModernTabBar21MDSModernTabBarButton")
    private static let containerClass: AnyClass? = NSClassFromString("_TtC24MDSFloatingContainerView24MDSFloatingContainerView")

    private let tabs: TabStrip
    private let host: UIHostingController<LiquidTabStrip>
    private var surface: UIView { host.view }
    private let clippedBar: Bool
    private let backdrop: UIView
    private let indicator: UIView
    private let backdropAlpha: CGFloat
    private let indicatorAlpha: CGFloat
    private let interactiveButtons: [UIControl]
    private let nativePresses: [UILongPressGestureRecognizer]

    private init(bar: UIView, backdrop: UIView, indicator: UIView, tabs: TabStrip) {
        self.tabs = tabs
        self.backdrop = backdrop
        self.indicator = indicator
        backdropAlpha = backdrop.alpha
        indicatorAlpha = indicator.alpha
        interactiveButtons = tabs.buttons.filter(\.isUserInteractionEnabled)
        // MDS installs its own zero-duration drag recognizer on this bar.
        nativePresses = (bar.gestureRecognizers ?? []).compactMap { $0 as? UILongPressGestureRecognizer }
            .filter { $0.minimumPressDuration == 0 && $0.isEnabled }
        clippedBar = bar.clipsToBounds
        host = UIHostingController(rootView: LiquidTabStrip(tabs: tabs))
        super.init()
        // The rail already lives in the bottom safe area. An automatic inset
        // here would shrink only the glass and leave the MDS icons behind.
        host.safeAreaRegions = []
        bar.clipsToBounds = false
        surface.clipsToBounds = false
        surface.backgroundColor = .clear
        surface.isOpaque = false
        surface.accessibilityElementsHidden = true
        surface.frame = tabs.layout.geometry.hostFrame
        bar.insertSubview(surface, at: 0)
        for name in [UIAccessibility.voiceOverStatusDidChangeNotification,
                     UIAccessibility.switchControlStatusDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(updateInput(_:)),
                                                   name: name, object: nil)
        }
        updateInput(nil)
    }

    @objc private func updateInput(_ notification: Notification?) {
        let nativeInput = UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
        surface.isUserInteractionEnabled = !nativeInput
        for button in interactiveButtons { button.isUserInteractionEnabled = nativeInput }
        for press in nativePresses { press.isEnabled = nativeInput }
        if nativeInput { tabs.preview(nil) }
    }

    private func remove() {
        NotificationCenter.default.removeObserver(self)
        tabs.detach()
        surface.superview?.clipsToBounds = clippedBar
        surface.removeFromSuperview()
        backdrop.alpha = backdropAlpha
        indicator.alpha = indicatorAlpha
        for button in interactiveButtons { button.isUserInteractionEnabled = true }
        for press in nativePresses { press.isEnabled = true }
    }

    private static func titles(for buttons: [UIControl], in bar: UIView) -> [String] {
        let vietnamese = Bundle.main.preferredLocalizations.first?.hasPrefix("vi") == true
        let rtl = bar.effectiveUserInterfaceLayoutDirection == .rightToLeft
        return buttons.enumerated().map { index, button in
            let title = (button as? UIButton)?.currentTitle ?? button.accessibilityLabel ?? ""
            // Accessibility labels can append the unread count after the name.
            if let prefix = title.split(whereSeparator: { ",，\n".contains($0) }).first {
                let name = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
                if name.contains(where: \.isLetter) { return name }
            }
            let position = rtl ? buttons.count - index - 1 : index
            if position == 0 { return vietnamese ? "Đoạn chat" : "Chats" }
            if position == buttons.count - 1 { return "Menu" }
            if position == 1 { return vietnamese ? "Mọi người" : "People" }
            if position == 2 { return vietnamese ? "Thông báo" : "Notifications" }
            return ""
        }
    }

    @objc(syncBar:indicator:accent:)
    public static func sync(bar: UIView, indicator: UIView?, accent: UIColor?) {
        let current = objc_getAssociatedObject(bar, &association) as? W00TLiquidTabs
        guard let buttonClass, let containerClass, let indicator, indicator.superview === bar,
              let backdrop = bar.subviews.first(where: { $0.isKind(of: containerClass) }),
              bar.bounds.height >= 36, bar.bounds.width > 2 * bar.bounds.height else {
            current?.remove()
            objc_setAssociatedObject(bar, &association, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            return
        }
        // Physical centers also work for RTL and accounts with a different
        // number of tabs. A missing selection can occur during account changes.
        let buttons = bar.subviews.compactMap { $0 as? UIControl }
            .filter { $0.isKind(of: buttonClass) && !$0.isHidden && $0.alpha > 0.01 && $0.bounds.width > 0 }
            .sorted { $0.center.x < $1.center.x }
        let canActivate = buttons.allSatisfy { button in
            let actions = button.actions(forTarget: bar, forControlEvent: .touchUpInside)
            return actions?.contains("didTapButton:") == true
        }
        guard buttons.count >= 2, canActivate, let selection = buttons.firstIndex(where: \.isSelected) else {
            current?.remove()
            objc_setAssociatedObject(bar, &association, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            return
        }
        let geometry = TabGeometry(bounds: bar.bounds, count: buttons.count)
        let layout = TabStrip.Layout(geometry: geometry, titles: titles(for: buttons, in: bar),
                                     selection: selection, tint: Color(uiColor: accent ?? bar.tintColor))
        let dock: W00TLiquidTabs
        if let current, current.backdrop === backdrop, current.indicator === indicator,
           current.surface.superview === bar, current.tabs.buttons.elementsEqual(buttons, by: { $0 === $1 }) {
            dock = current
        } else {
            current?.remove()
            dock = W00TLiquidTabs(bar: bar, backdrop: backdrop, indicator: indicator,
                                 tabs: TabStrip(buttons: buttons, layout: layout))
            objc_setAssociatedObject(bar, &association, dock, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        if dock.surface.frame != geometry.hostFrame { dock.surface.frame = geometry.hostFrame }
        dock.tabs.sync(layout)
        if backdrop.alpha != 0 { backdrop.alpha = 0 }
        if indicator.alpha != 0 { indicator.alpha = 0 }
    }
}
