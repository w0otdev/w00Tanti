import Combine
import SwiftUI
import UIKit

// The MDS buttons remain live siblings above the SwiftUI surface. Messenger
// owns their images, accessibility labels, badge updates and navigation.
@available(iOS 26.0, *)
@MainActor
private final class TabStrip: ObservableObject {
    struct Layout: Equatable {
        let centers: [CGFloat]
        let selection: Int
        let tint: Color
    }

    let buttons: [UIControl]
    @Published var layout: Layout
    private weak var raised: UIControl?
    private var previousTransform = CATransform3DIdentity
    private var attached = true

    init(buttons: [UIControl], layout: Layout) {
        self.buttons = buttons
        self.layout = layout
    }

    func commit(_ index: Int) {
        guard attached, buttons.indices.contains(index) else { return }
        let button = buttons[index]
        guard let bar = button.superview, bar.window != nil, button.isEnabled,
              !button.isHidden, button.alpha > 0.01 else { return }
        // This is Messenger's didTapButton: route, including a second tap
        // on the current tab. Only the native selection can change pages.
        button.sendActions(for: .touchUpInside)
        if let selected = buttons.firstIndex(where: \.isSelected), selected != layout.selection {
            layout = Layout(centers: layout.centers, selection: selected, tint: layout.tint)
        }
        bar.setNeedsLayout()
    }

    func preview(_ index: Int?) {
        let next = index.map { buttons[$0] }
        guard attached, next !== raised else { return }
        if let raised {
            animate(raised.layer, to: previousTransform)
        }
        raised = next
        if let next {
            previousTransform = next.layer.sublayerTransform
            let lift = CATransform3DTranslate(previousTransform, 0, -2.5, 0)
            animate(next.layer, to: CATransform3DScale(lift, 1.13, 1.13, 1))
        }
    }

    // Animate the icon and its badge together without changing the frame
    // Messenger uses to lay out and hit-test the tab.
    private func animate(_ layer: CALayer, to transform: CATransform3D) {
        let start = layer.presentation()?.sublayerTransform ?? layer.sublayerTransform
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.sublayerTransform = transform
        CATransaction.commit()
        let spring = CASpringAnimation(keyPath: "sublayerTransform")
        spring.fromValue = NSValue(caTransform3D: start)
        spring.toValue = NSValue(caTransform3D: transform)
        spring.stiffness = 480
        spring.damping = 34
        spring.duration = spring.settlingDuration
        layer.add(spring, forKey: "w00t.tabLift")
    }

    func detach() {
        preview(nil)
        attached = false
        for button in buttons {
            button.layer.removeAnimation(forKey: "w00t.tabLift")
        }
    }
}

@available(iOS 26.0, *)
private struct LiquidTabStrip: View {
    @ObservedObject var tabs: TabStrip
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var touch: DragGesture.Value?

    private func target(at point: CGPoint, in size: CGSize) -> Int? {
        let region = CGRect(origin: .zero, size: size).insetBy(dx: -20, dy: -28)
        guard region.contains(point) else { return nil }
        let centers = tabs.layout.centers
        let nearest = centers.indices.min {
            abs(centers[$0] - point.x) < abs(centers[$1] - point.x)
        }
        guard let nearest, tabs.buttons[nearest].isEnabled else { return nil }
        return nearest
    }

    private func gesture(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($touch) { value, state, _ in state = value }
            .onEnded { value in
                if let index = target(at: value.location, in: size) {
                    tabs.commit(index)
                }
            }
    }

    private func lensFrame(in size: CGSize, focus: Int?) -> CGRect {
        let layout = tabs.layout
        let center = layout.centers[focus ?? layout.selection]
        let slot = size.width / CGFloat(layout.centers.count)
        var width = max(1, slot - 8)
        var height = max(1, size.height - 8)
        var x = center
        var y = size.height / 2
        if let touch, focus != nil, !reduceMotion {
            // Ease from the pressed icon to the finger. Once dragging, keep
            // the lens continuous across slot boundaries and stretch at speed.
            let speed = min(abs(touch.velocity.width) / 1600, 1)
            let follow = min(abs(touch.translation.width) / 12, 1)
            x += (touch.location.x - center) * follow
            y += min(3, max(-3, touch.translation.height * 0.12))
            width += 6 + speed * 14
            height += 6 - speed * 3
        }
        let left = max(0, min(x - width / 2, size.width - width))
        return CGRect(x: left, y: y - height / 2, width: width, height: height)
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let focus = touch.flatMap { target(at: $0.location, in: size) }
            let pressed = focus != nil && !reduceMotion
            let lens = lensFrame(in: size, focus: focus)
            let spring = Animation.interactiveSpring(response: pressed ? 0.16 : 0.33,
                                                     dampingFraction: pressed ? 0.88 : 0.77)

            ZStack {
                Capsule()
                    .fill(.clear)
                    .glassEffect(.regular.interactive(), in: Capsule())

                Capsule()
                    .fill(tabs.layout.tint.opacity(pressed ? 0.16 : 0.08))
                    .overlay {
                        Capsule().strokeBorder(
                            LinearGradient(colors: [.white.opacity(pressed ? 0.65 : 0.28), .clear,
                                                    .white.opacity(pressed ? 0.28 : 0.08)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 0.8)
                    }
                    .frame(width: lens.width, height: lens.height)
                    .glassEffect(.clear.interactive(), in: Capsule())
                    .position(x: lens.midX, y: lens.midY)
                    .animation(reduceMotion ? nil : spring, value: lens)
            }
            .frame(width: size.width, height: size.height)
            .contentShape(Capsule())
            .gesture(gesture(in: size))
            .onChange(of: focus) { _, newIndex in
                tabs.preview(reduceMotion ? nil : newIndex)
            }
            .sensoryFeedback(.selection, trigger: focus) { _, newIndex in newIndex != nil }
            .onDisappear { tabs.preview(nil) }
        }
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
    private let surface: UIView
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
        surface = UIHostingConfiguration {
            LiquidTabStrip(tabs: tabs)
        }.margins(.all, 0).makeContentView()
        super.init()
        surface.backgroundColor = .clear
        surface.isOpaque = false
        surface.accessibilityElementsHidden = true
        surface.frame = bar.bounds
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
        surface.removeFromSuperview()
        backdrop.alpha = backdropAlpha
        indicator.alpha = indicatorAlpha
        for button in interactiveButtons { button.isUserInteractionEnabled = true }
        for press in nativePresses { press.isEnabled = true }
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
            .filter { $0.isKind(of: buttonClass) && !$0.isHidden && $0.bounds.width > 0 }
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
        let layout = TabStrip.Layout(centers: buttons.map { $0.center.x - bar.bounds.minX },
                                     selection: selection, tint: Color(uiColor: accent ?? bar.tintColor))
        let dock: W00TLiquidTabs
        if let current, current.backdrop === backdrop, current.indicator === indicator,
           current.surface.superview === bar, current.tabs.buttons.elementsEqual(buttons, by: { $0 === $1 }) {
            dock = current
            if dock.tabs.layout != layout { dock.tabs.layout = layout }
        } else {
            current?.remove()
            dock = W00TLiquidTabs(bar: bar, backdrop: backdrop, indicator: indicator,
                                 tabs: TabStrip(buttons: buttons, layout: layout))
            objc_setAssociatedObject(bar, &association, dock, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        if dock.surface.frame != bar.bounds { dock.surface.frame = bar.bounds }
        if backdrop.alpha != 0 { backdrop.alpha = 0 }
        if indicator.alpha != 0 { indicator.alpha = 0 }
    }
}
