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

    // Preserve the grab offset, easing it out over one tab. Never quantize
    // the lens to the nearest tab while a finger is down.
    func dragCenter(_ value: DragGesture.Value) -> CGFloat {
        let start = value.startLocation.x
        let offset = center(nearest(to: start)) - start
        let remaining = max(0, 1 - abs(value.translation.width) / pitch)
        let x = value.location.x + offset * remaining
        let stop = min(center(count - 1), max(center(0), x))
        let overshoot = x - stop
        return stop + overshoot / (3 + abs(overshoot) / 4)
    }

    func magnification(at index: Int, under x: CGFloat?) -> CGFloat {
        guard let x else { return 0 }
        let proximity = max(0, 1 - abs(center(index) - x) / pitch)
        return proximity * proximity * (3 - 2 * proximity)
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
    private struct IconPlacement {
        let translation: CGPoint
        let correction: CGPoint
    }

    private var placements: [IconPlacement] = []
    private let originalTransforms: [CATransform3D]
    private let clippedButtons: [UIControl]
    private var lensX: CGFloat?
    private var attached = true

    init(buttons: [UIControl], layout: Layout) {
        self.buttons = buttons
        self.layout = layout
        originalTransforms = buttons.map { $0.layer.sublayerTransform }
        clippedButtons = buttons.filter(\.clipsToBounds)
        for button in clippedButtons { button.clipsToBounds = false }
    }

    func sync(_ next: Layout) {
        if next != layout { layout = next }
        // Measure UIKit only on layout. A drag can deliver 120 samples a second.
        placements = buttons.enumerated().map { index, button in
            let target = button.convert(next.geometry.iconPosition(index), from: button.superview)
            let middle = CGPoint(x: button.bounds.midX, y: button.bounds.midY)
            let icon = button.subviews.compactMap { $0 as? UIImageView }
                .filter { !$0.isHidden && $0.bounds.height >= 16 && $0.bounds.height <= 36 }
                .min { abs($0.center.x - middle.x) < abs($1.center.x - middle.x) }
            let source = icon?.center ?? middle
            return IconPlacement(
                translation: CGPoint(x: target.x - middle.x, y: target.y - middle.y),
                correction: CGPoint(x: middle.x - source.x, y: middle.y - source.y)
            )
        }
        positionIcons(animated: false)
    }

    func commit(_ index: Int) {
        guard attached, buttons.indices.contains(index) else { return }
        let button = buttons[index]
        guard let bar = button.superview, bar.window != nil, button.isEnabled,
              !button.isHidden, button.alpha > 0.01 else { return }
        button.sendActions(for: .touchUpInside)
        if attached, let selected = buttons.firstIndex(where: \.isSelected), selected != layout.selection {
            layout.selection = selected
        }
        bar.setNeedsLayout()
    }

    func preview(_ x: CGFloat?) {
        guard attached, lensX != x else { return }
        let changingHeight = lensX == nil || x == nil
        lensX = x
        positionIcons(animated: changingHeight)
    }

    // Scale around the glyph, letting the native badge move with it.
    private func positionIcons(animated: Bool) {
        let animate = animated && !UIAccessibility.isReduceMotionEnabled
        for (index, placement) in placements.enumerated() {
            let zoom = layout.geometry.magnification(at: index, under: lensX)
            let scale: CGFloat = 0.96 + 0.18 * zoom
            let x = placement.translation.x + placement.correction.x * scale
            let y = placement.translation.y + placement.correction.y * scale
            let translated = CATransform3DMakeTranslation(x, y, 0)
            let transform = CATransform3DScale(translated, scale, scale, 1)
            apply(transform, to: buttons[index].layer, animated: animate)
        }
    }

    private func apply(_ transform: CATransform3D, to layer: CALayer, animated: Bool) {
        guard !CATransform3DEqualToTransform(layer.sublayerTransform, transform) else { return }
        let visible = animated ? layer.presentation() : nil
        let start = visible?.sublayerTransform ?? layer.sublayerTransform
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
    @Environment(\.colorScheme) private var scheme
    @GestureState private var touch: DragGesture.Value?
    @State private var lifted = false

    private func destination(_ value: DragGesture.Value, in geometry: TabGeometry) -> Int? {
        let region = CGRect(origin: .zero, size: geometry.frame.size).insetBy(dx: -20, dy: -28)
        guard region.contains(value.location) else { return nil }
        let x = geometry.dragCenter(value)
        let index = geometry.nearest(to: x)
        return tabs.buttons[index].isEnabled ? index : nil
    }

    private func gesture(in geometry: TabGeometry) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($touch) { value, state, transaction in
                transaction.isContinuous = true
                state = value
            }
            .onChanged { value in
                if !lifted && abs(value.translation.width) >= 4 { lifted = true }
            }
            .onEnded { value in
                defer { lifted = false }
                guard let index = destination(value, in: geometry) else { return }
                // A deliberate re-tap may scroll to the top. Dragging back
                // to the original tab should simply put the lens down.
                if lifted && index == tabs.layout.selection { return }
                tabs.commit(index)
            }
    }

    private func lens(in geometry: TabGeometry, drag: DragGesture.Value?) -> some View {
        let raised = drag != nil && !reduceMotion
        let speed = raised ? min(abs(drag?.velocity.width ?? 0) / 1800, 1) : 0
        let width = geometry.pitch + (raised ? 30 + 8 * speed : 12)
        let height = geometry.frame.height + (raised ? 8 - 3 * speed : -8)
        let x = drag.map(geometry.dragCenter) ?? geometry.center(tabs.layout.selection)
        let travel = (drag?.translation.height ?? 0) * 0.1
        let y = geometry.frame.height / 2 + (raised ? min(3, max(-3, travel)) : 0)
        let restingOpacity = scheme == .dark ? 0.46 : 0.10

        // Only the lifted state has a glass rim. Keep one capsule so the
        // inset selection grows from, and settles back into, the same shape.
        return Capsule()
            .fill(Color.black.opacity(raised ? 0 : restingOpacity))
            .frame(width: width, height: height)
            .glassEffect(raised ? .clear.interactive() : .identity, in: Capsule())
            .shadow(color: .black.opacity(raised ? 0.22 : 0), radius: 4, y: 1)
            .animation(reduceMotion ? nil : .interactiveSpring(response: raised ? 0.16 : 0.32,
                                                               dampingFraction: 0.88), value: speed)
            .position(x: x, y: y)
            .allowsHitTesting(false)
    }

    var body: some View {
        let layout = tabs.layout
        let geometry = layout.geometry
        let focus = touch.flatMap { destination($0, in: geometry) }
        let drag = lifted && focus != nil ? touch : nil
        let raised = drag != nil
        let center = reduceMotion ? nil : drag.map(geometry.dragCenter)
        let spring = Animation.interactiveSpring(response: raised ? 0.21 : 0.32,
                                                 dampingFraction: raised ? 0.83 : 0.86)
        ZStack {
            Capsule()
                .fill(.clear)
                .glassEffect(.regular, in: Capsule())
            lens(in: geometry, drag: drag)
            ForEach(layout.titles.indices, id: \.self) { index in
                let zoom = geometry.magnification(at: index, under: center)
                Text(verbatim: layout.titles[index])
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(layout.selection == index ? layout.tint : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(width: geometry.pitch - 8)
                    .scaleEffect(1 + 0.12 * zoom)
                    .position(x: geometry.center(index), y: geometry.frame.height / 2 + 15)
                    .allowsHitTesting(false)
            }
        }
        // Spring only on pickup, release and navigation. During a drag the
        // lens and magnification follow the touch sample directly.
        .animation(reduceMotion ? nil : spring, value: raised)
        .animation(reduceMotion || raised ? nil : spring, value: layout.selection)
        .frame(width: geometry.frame.width, height: geometry.frame.height)
        .contentShape(Capsule())
        .gesture(gesture(in: geometry))
        .task(id: touch?.startLocation) {
            // A stationary finger produces no new drag events. SwiftUI
            // cancels this delay when the contact ends or is interrupted.
            guard touch != nil else {
                lifted = false
                return
            }
            do {
                try await Task.sleep(for: .milliseconds(110))
                if !Task.isCancelled { lifted = true }
            } catch { return }
        }
        .onChange(of: center) { _, x in tabs.preview(x) }
        .sensoryFeedback(.selection, trigger: raised ? focus : nil) { _, index in index != nil }
        .onDisappear {
            lifted = false
            tabs.preview(nil)
        }
        .padding(TabGeometry.overflow)
        .ignoresSafeArea()
    }
}

@available(iOS 26.0, *)
private final class LiquidTabSurfaceView: UIView {
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let capsule = bounds.insetBy(dx: TabGeometry.overflow, dy: TabGeometry.overflow)
        guard capsule.width > 0, capsule.height > 0, capsule.contains(point) else { return false }
        let radius = capsule.height / 2
        return UIBezierPath(roundedRect: capsule, cornerRadius: radius).contains(point)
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
    private let surface: LiquidTabSurfaceView
    private let clippedBar: Bool
    private let backdrop: UIView
    private let indicator: UIView
    private let backdropAlpha: CGFloat
    private let indicatorAlpha: CGFloat
    private let backdropInteractive: Bool
    private let indicatorInteractive: Bool
    private let interactiveButtons: [UIControl]
    private let nativePresses: [UILongPressGestureRecognizer]

    private init(bar: UIView, backdrop: UIView, indicator: UIView, tabs: TabStrip) {
        self.tabs = tabs
        self.backdrop = backdrop
        self.indicator = indicator
        backdropAlpha = backdrop.alpha
        indicatorAlpha = indicator.alpha
        backdropInteractive = backdrop.isUserInteractionEnabled
        indicatorInteractive = indicator.isUserInteractionEnabled
        interactiveButtons = tabs.buttons.filter(\.isUserInteractionEnabled)
        // MDS installs its own zero-duration drag recognizer on this bar.
        nativePresses = (bar.gestureRecognizers ?? []).compactMap { $0 as? UILongPressGestureRecognizer }
            .filter { $0.minimumPressDuration == 0 && $0.isEnabled }
        clippedBar = bar.clipsToBounds
        host = UIHostingController(rootView: LiquidTabStrip(tabs: tabs))
        surface = LiquidTabSurfaceView(frame: tabs.layout.geometry.hostFrame)
        super.init()
        // The rail already lives in the bottom safe area. An automatic inset
        // here would shrink only the glass and leave the MDS icons behind.
        host.safeAreaRegions = []
        bar.clipsToBounds = false
        surface.clipsToBounds = false
        surface.backgroundColor = .clear
        surface.isOpaque = false
        surface.accessibilityElementsHidden = true
        host.view.frame = surface.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.view.backgroundColor = .clear
        host.view.isOpaque = false
        surface.addSubview(host.view)
        bar.insertSubview(surface, at: 0)
        backdrop.isUserInteractionEnabled = false
        indicator.isUserInteractionEnabled = false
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
        backdrop.isUserInteractionEnabled = backdropInteractive
        indicator.isUserInteractionEnabled = indicatorInteractive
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
        guard !bar.isHidden, bar.alpha > 0.01, bar.window != nil,
              let buttonClass, let containerClass, let indicator, indicator.superview === bar,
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
