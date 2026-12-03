#if DEBUG
import UIKit

/// Draws a dot under each finger, for screen recordings. Debug builds only, and only
/// when launched with `-showTouches`. Touches pass straight through to the app.
@MainActor
enum TouchIndicators {
    private static var observer: NSObjectProtocol?
    private static var overlays: [ObjectIdentifier: UIWindow] = [:]

    static func installIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains("-showTouches"), observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: UIWindow.didBecomeKeyNotification, object: nil, queue: .main) { note in
            MainActor.assumeIsolated {
                guard let window = note.object as? UIWindow else { return }
                attach(to: window)
            }
        }
    }

    private static func attach(to window: UIWindow) {
        guard !(window is OverlayWindow), let scene = window.windowScene,
              overlays[ObjectIdentifier(window)] == nil else { return }
        let overlay = OverlayWindow(windowScene: scene)
        overlay.windowLevel = .alert + 1
        overlay.isUserInteractionEnabled = false
        overlay.rootViewController = UIViewController()
        overlay.rootViewController?.view.backgroundColor = .clear
        overlay.isHidden = false
        overlays[ObjectIdentifier(window)] = overlay
        window.addGestureRecognizer(TouchWatcher(overlay: overlay))
    }
}

private final class OverlayWindow: UIWindow {}

/// Watches every touch in the window without ever recognizing, so nothing is delayed or cancelled.
private final class TouchWatcher: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private weak var overlay: UIWindow?
    private var dots: [ObjectIdentifier: UIView] = [:]

    init(overlay: UIWindow) {
        self.overlay = overlay
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let overlay else { return }
        for touch in touches {
            let dot = UIView(frame: CGRect(x: 0, y: 0, width: 46, height: 46))
            dot.backgroundColor = UIColor(white: 0.35, alpha: 0.35)
            dot.layer.cornerRadius = 23
            dot.layer.borderWidth = 2
            dot.layer.borderColor = UIColor(white: 1, alpha: 0.85).cgColor
            dot.layer.shadowColor = UIColor.black.cgColor
            dot.layer.shadowOpacity = 0.25
            dot.layer.shadowRadius = 4
            dot.center = touch.location(in: overlay)
            dot.transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
            dot.alpha = 0
            overlay.addSubview(dot)
            UIView.animate(withDuration: 0.12) {
                dot.transform = .identity
                dot.alpha = 1
            }
            dots[ObjectIdentifier(touch)] = dot
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let overlay else { return }
        for touch in touches { dots[ObjectIdentifier(touch)]?.center = touch.location(in: overlay) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches) }

    override func reset() {
        super.reset()
        for dot in dots.values { fade(dot) }
        dots = [:]
    }

    private func lift(_ touches: Set<UITouch>) {
        for touch in touches {
            if let dot = dots.removeValue(forKey: ObjectIdentifier(touch)) { fade(dot) }
        }
        // Never recognizes; failing once all fingers are up lets the next touch start fresh.
        if dots.isEmpty { state = .failed }
    }

    private func fade(_ dot: UIView) {
        UIView.animate(withDuration: 0.25, animations: {
            dot.alpha = 0
            dot.transform = CGAffineTransform(scaleX: 1.3, y: 1.3)
        }, completion: { _ in dot.removeFromSuperview() })
    }
}
#endif
