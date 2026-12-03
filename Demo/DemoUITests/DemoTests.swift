import ObjectiveC
import XCTest

/// Plays every feature once, for a screen recording that loops: it starts and ends on Neutral
/// in black and white with nothing saved. Expects a fresh install.
///
/// Every time a UI test reads the app (finds an element, reads a frame or a value), the app's
/// main thread stops to answer, and a screen recording shows that as a freeze and then a jump.
/// So this runs twice:
///   DEMO_MODE=survey  reads every position the demo needs and saves them to DEMO_LAYOUT.
///   DEMO_MODE=replay  (the recorded run) plays the same gestures from the saved positions,
///                     as raw touches, and never reads the app.
/// Pass them to xcodebuild as TEST_RUNNER_DEMO_MODE and TEST_RUNNER_DEMO_LAYOUT.
/// XCTest's own screen recording and per-event snapshots also stall the display, so run this
/// through Demo/record.sh, which turns them off and records the replay.
final class DemoTests: XCTestCase {
    private var app: XCUIApplication!
    private var surveying = true
    private var layout = Layout()
    private var layoutURL: URL!

    @MainActor
    func testDemo() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        surveying = env["DEMO_MODE"] != "replay"
        layoutURL = URL(fileURLWithPath: env["DEMO_LAYOUT"] ?? NSTemporaryDirectory() + "demo-layout.json")
        if !surveying { layout = try JSONDecoder().decode(Layout.self, from: Data(contentsOf: layoutURL)) }

        app = XCUIApplication()
        app.launchArguments = ["-showTouches"]
        app.launch()
        XCTAssertTrue(pad("Brows").waitForExistence(timeout: 10))
        // The character never stops breathing, so waiting for the app to go idle only adds dead time.
        skipIdleWaits()
        // Read everything on the first screen now, before the part that gets recorded.
        let carousel = rect("carousel") { self.app.otherElements["Expression"].firstMatch }
        let face = rect("face") { self.character() }
        let pads = ["Brows", "Eyes", "Mouth"].map { name in (name, rect("pad.\(name)") { self.pad(name) }) }
        let tense = rect("family.Tense") { self.app.buttons["Tense"] }
        let colorButton = rect("color") { self.colorToggle() }
        let create = rect("create") { self.app.buttons["Create an expression"] }
        let libraryButton = rect("library") { self.app.buttons["Expression library"] }
        let window = rect("window") { self.app.windows.firstMatch }
        pause(2)

        // Carousel: swipe back through the upbeat faces, then jump to a family and pick Fear.
        drag(point(carousel, 0.3, 0.5), to: point(carousel, 0.75, 0.5), hold: 0.05, velocity: 500)
        pause(1.5)
        drag(point(carousel, 0.35, 0.5), to: point(carousel, 0.6, 0.5), hold: 0.05, velocity: 300)
        pause(1.5)
        tap(center(tense))
        // Let the long scroll to Tense finish, or the next tap lands on a face further along.
        pause(2.2)
        if surveying { XCTAssertEqual(carouselValue(), "Worried") }
        // Tense opens on Worried; Fear is the next face along.
        // The carousel's own frame isn't centred on screen, but the face it centres is.
        tap(CGPoint(x: window.midX + 76, y: carousel.midY))
        pause(1.8)
        if surveying { XCTAssertEqual(carouselValue(), "Fear") }

        // Color on.
        tap(center(colorButton))
        pause(1.3)

        // Drag the face: the eyes lead, the head follows.
        drag(point(face, 0.5, 0.5), to: point(face, 0.2, 0.25), hold: 0.7, velocity: 400)
        pause(0.3)
        drag(point(face, 0.55, 0.45), to: point(face, 0.85, 0.7), hold: 0.7, velocity: 400)
        pause(1.1)

        // The three pads.
        let spots: [String: [(Double, Double)]] = ["Brows": [(-0.9, -0.6), (0.85, 0.8)], "Eyes": [(0.9, 0.4), (-0.7, -0.75)],
                                                   "Mouth": [(0.9, 0.85), (-0.6, -0.9)]]
        for (name, frame) in pads {
            for (n, spot) in spots[name]!.enumerated() {
                let start = knob("knob.\(name).\(n)") { self.pad(name) }
                drag(padPoint(frame, start.x, start.y), to: padPoint(frame, spot.0, spot.1), hold: 0.35, velocity: 380)
                pause(0.2)
            }
        }
        pause(0.6)
        // Double-tap sends one pad home; the arrow resets the rest.
        doubleTap(center(pads[1].1))
        pause(1.2)
        // Only shows once a part has moved.
        tap(center(rect("reset") { self.app.buttons["Reset all parts"] }))
        pause(1.4)

        // Make "Suspicion" from scratch.
        tap(center(create))
        pause(1.1)
        slide("Frown to smile", to: -0.3)
        slide("Open", to: 0.02)
        slide("Lopsided", to: 0.9)
        segment("Eyes")
        slide("Close eyelids", to: 0.5)
        slide("Eyelid angle", to: -0.45)
        slide("Look left or right", to: 0.85)
        segment("Brows")
        slide("Furrow", to: 0.7)
        slide("Raise one brow", to: 1)
        segment("Head")
        slide("Tilt", to: 0.3)
        pause(0.6)
        tap(center(rect("editor.save") { self.app.navigationBars.buttons["Save"] }))
        pause(0.6)
        if surveying { XCTAssertTrue(app.alerts.textFields.firstMatch.waitForExistence(timeout: 3)) }
        if surveying { XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3)) }
        // Let the keyboard finish rising so the saved key frames are where they stay.
        pause(0.9)
        type("Suspicion", as: "name")
        // Let the alert finish rising above the keyboard before tapping it.
        pause(1.2)
        tap(center(rect("name.save") { self.app.alerts.buttons["Save"] }))
        if surveying { XCTAssertTrue(app.navigationBars["New expression"].waitForNonExistence(timeout: 5)) }
        pause(surveying ? 1.6 : 1.9)

        // The library: find it, rename it, delete it.
        tap(center(libraryButton))
        pause(1)
        // One flick to the bottom, where your own faces are.
        drag(point(window, 0.5, 0.85), to: point(window, 0.5, 0.2), hold: 0, velocity: 3000)
        pause(1.6)
        let saved = rect("library.suspicion") { self.app.buttons["Suspicion"].firstMatch }
        press(center(saved), for: 0.9)
        pause(0.5)
        tap(center(rect("menu.rename") { self.app.buttons["Rename"] }))
        pause(0.6)
        if surveying { XCTAssertTrue(app.alerts.textFields.firstMatch.waitForExistence(timeout: 3)) }
        if surveying { XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3)) }
        pause(0.9)
        type([.delete, .delete], as: "rename")
        type("ous", as: "rename")
        pause(1.2)
        tap(center(rect("rename.confirm") { self.app.alerts.buttons["Rename"] }))
        pause(1.2)
        press(center(saved), for: 0.9)
        pause(0.5)
        tap(center(rect("menu.delete") { self.app.buttons["Delete"] }))
        pause(0.8)
        tap(center(rect("delete.confirm") { self.app.buttons.matching(NSPredicate(format: "label == 'Delete'")).firstMatch }))
        pause(1.2)
        tap(center(rect("library.done") { self.app.buttons["Done"] }))
        pause(1.2)

        // Back to where it started.
        tap(center(colorButton))
        pause(4)

        if surveying { try JSONEncoder().encode(layout).write(to: layoutURL) }
    }

    private func carouselValue() -> String? {
        app.otherElements["Expression"].firstMatch.value as? String
    }

    // MARK: - Positions

    /// The saved positions: frames, knob readings, slider positions and keyboard keys.
    private struct Layout: Codable {
        var rects: [String: CGRect] = [:]
        var numbers: [String: Double] = [:]
    }

    /// Reads an element's frame while surveying; replays it otherwise.
    private func rect(_ key: String, _ element: () -> XCUIElement) -> CGRect {
        if !surveying { return layout.rects[key]! }
        let e = element()
        if !e.exists { XCTAssertTrue(e.waitForExistence(timeout: 3), key) }
        layout.rects[key] = e.frame
        return e.frame
    }

    private func number(_ key: String, _ read: () -> Double) -> Double {
        if !surveying { return layout.numbers[key]! }
        let value = read()
        layout.numbers[key] = value
        return value
    }

    // MARK: - Gestures, all in screen points

    private func center(_ r: CGRect) -> CGPoint { CGPoint(x: r.midX, y: r.midY) }
    private func point(_ r: CGRect, _ x: Double, _ y: Double) -> CGPoint { CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * y) }

    private func tap(_ p: CGPoint) { touch([(0, p), (0.06, p)]) }
    private func doubleTap(_ p: CGPoint) { touch([(0, p), (0.06, p)], [(0.16, p), (0.22, p)]) }
    private func press(_ p: CGPoint, for seconds: Double) { touch([(0, p), (seconds, p)]) }

    /// Presses, moves to `to` at `velocity` points per second, holds, then lifts.
    private func drag(_ from: CGPoint, to: CGPoint, hold: Double, velocity: Double) {
        let travel = max(hypot(to.x - from.x, to.y - from.y) / velocity, 0.05)
        var path: [(Double, CGPoint)] = [(0, from), (0.08, from)]
        let steps = max(Int(travel * 60), 1)
        for i in 1...steps {
            let t = Double(i) / Double(steps)
            path.append((0.08 + travel * t, CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t)))
        }
        path.append((0.08 + travel + hold, to))
        touch(path)
    }

    /// Sends raw touches through XCTest's own event synthesizer. Unlike XCUICoordinate it never
    /// looks anything up first, so the app never stops to answer.
    /// Each finger is a list of (seconds from the start, screen point); it lifts at its last sample.
    private func touch(_ fingers: [(Double, CGPoint)]...) {
        let recordClass = NSClassFromString("XCSynthesizedEventRecord") as! NSObject.Type
        let pathClass = NSClassFromString("XCPointerEventPath") as! NSObject.Type
        typealias InitRecord = @convention(c) (AnyObject, Selector, NSString, Int) -> AnyObject
        typealias InitPath = @convention(c) (AnyObject, Selector, CGPoint, Double) -> AnyObject
        typealias Move = @convention(c) (AnyObject, Selector, CGPoint, Double) -> Void
        typealias Lift = @convention(c) (AnyObject, Selector, Double) -> Void
        typealias Add = @convention(c) (AnyObject, Selector, AnyObject) -> Void
        typealias Synthesize = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<NSError?>?) -> Bool
        func imp<T>(_ o: AnyObject, _ name: String, _: T.Type) -> (T, Selector) {
            let sel = NSSelectorFromString(name)
            return (unsafeBitCast(o.method(for: sel), to: T.self), sel)
        }
        let record = recordClass.perform(NSSelectorFromString("alloc")).takeUnretainedValue()
        let (initRecord, initRecordSel) = imp(record, "initWithName:interfaceOrientation:", InitRecord.self)
        let event = initRecord(record, initRecordSel, "demo", 1)
        for finger in fingers {
            let path = pathClass.perform(NSSelectorFromString("alloc")).takeUnretainedValue()
            let (initPath, initPathSel) = imp(path, "initForTouchAtPoint:offset:", InitPath.self)
            let p = initPath(path, initPathSel, finger[0].1, finger[0].0)
            let (move, moveSel) = imp(p, "moveToPoint:atOffset:", Move.self)
            for (t, point) in finger.dropFirst() { move(p, moveSel, point, t) }
            let (lift, liftSel) = imp(p, "liftUpAtOffset:", Lift.self)
            lift(p, liftSel, finger.last!.0)
            let (add, addSel) = imp(event, "addPointerEventPath:", Add.self)
            add(event, addSel, p)
        }
        let (synthesize, synthesizeSel) = imp(event, "synthesizeWithError:", Synthesize.self)
        var error: NSError?
        XCTAssertTrue(synthesize(event, synthesizeSel, &error), String(describing: error))
    }

    /// Types by tapping the on-screen keys, like a person would.
    private func type(_ text: String, as key: String) {
        type(text.map { .character($0) }, as: key)
    }

    private enum Key { case character(Character), delete }

    private func type(_ keys: [Key], as field: String) {
        for (n, k) in keys.enumerated() {
            let frame: CGRect
            switch k {
            case .character(let c):
                frame = rect("key.\(field).\(n).\(c)") {
                    self.app.keyboards.keys.matching(NSPredicate(format: "label ==[c] %@", String(c))).firstMatch
                }
            case .delete:
                frame = rect("key.\(field).\(n).delete") { self.app.keyboards.keys["delete"] }
            }
            tap(center(frame))
            pause(0.12)
        }
    }

    // MARK: - Helpers

    /// Replaces XCTest's private wait-for-quiescence with a no-op, for this demo bundle only.
    private func skipIdleWaits() {
        guard let process = NSClassFromString("XCUIApplicationProcess") else { return }
        let one: @convention(block) (AnyObject, Bool) -> Void = { _, _ in }
        let two: @convention(block) (AnyObject, Bool, Bool) -> Void = { _, _, _ in }
        for (name, block) in [("waitForQuiescenceIncludingAnimationsIdle:", one as Any),
                              ("waitForQuiescenceIncludingAnimationsIdle:isPreEvent:", two as Any)] {
            if let method = class_getInstanceMethod(process, NSSelectorFromString(name)) {
                method_setImplementation(method, imp_implementationWithBlock(block))
            }
        }
    }

    private func pause(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    /// A toggle-style button, which may show up as a button or a switch.
    private func colorToggle() -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Color'")).firstMatch
    }

    private func pad(_ name: String) -> XCUIElement { app.otherElements[name].firstMatch }

    private func character() -> XCUIElement {
        app.otherElements.matching(NSPredicate(format: "label BEGINSWITH 'Character'")).firstMatch
    }

    /// Where a pad's knob is, from its spoken value such as "Angry 30, Raised 20".
    private func knob(_ key: String, _ pad: () -> XCUIElement) -> CGPoint {
        let negatives: Set = ["Angry", "Lowered", "Stern", "Closed", "Frown"]
        func reading() -> (Double, Double) {
            let parts = (pad().value as? String ?? "").split(separator: ",").map { $0.split(separator: " ") }
            func axis(_ words: [Substring]) -> Double {
                guard words.count == 2, let amount = Double(words[1]) else { return 0 }
                return (negatives.contains(String(words[0])) ? -1 : 1) * amount / 100
            }
            return parts.count == 2 ? (axis(parts[0]), axis(parts[1])) : (0, 0)
        }
        var cached: (Double, Double)?
        let x = number(key + ".x") { cached = reading(); return cached!.0 }
        let y = number(key + ".y") { cached?.1 ?? reading().1 }
        return CGPoint(x: x, y: y)
    }

    /// Matches PartPad's insets.
    private func padPoint(_ pad: CGRect, _ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: pad.minX + 22 + (x + 1) / 2 * (pad.width - 44),
                y: pad.minY + 24 + (1 - y) / 2 * (pad.height - 48))
    }

    private func segment(_ name: String) {
        tap(center(rect("segment.\(name)") { self.app.segmentedControls.buttons[name] }))
        pause(0.5)
    }

    /// Drags a slider's thumb to a value, so the change is seen rather than jumped to.
    private func slide(_ label: String, to value: Double) {
        let frame = rect("slider.\(label)") { self.app.sliders[label].firstMatch }
        let position = number("slider.\(label).position") { Double(self.app.sliders[label].firstMatch.normalizedSliderPosition) }
        let range: ClosedRange<Double> = ["Frown to smile", "Eyelid angle", "Look left or right", "Raise one brow", "Tilt"].contains(label) ? -1...1 : 0...1
        let target = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
        let inset = 14.0
        func at(_ n: Double) -> CGPoint { CGPoint(x: frame.minX + inset + n * (frame.width - 2 * inset), y: frame.midY) }
        drag(at(position), to: at(target), hold: 0.15, velocity: 380)
        pause(0.25)
    }
}
