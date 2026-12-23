import AppKit
import SwiftUI
import Testing
@testable import CmuxRemoteLayerKit

// Throwaway: never merged. Each suite runs in a process of its own.
@MainActor func diagClass(_ app: NSApplication) -> String { String(cString: object_getClassName(app)) }

@Suite(.serialized) @MainActor struct ZZWhoObservesTests {
    @Test func whoObserves() async throws {
        let app = NSApplication.shared
        var last = diagClass(app)
        print("DIAG start \(last)")
        func step(_ name: String, _ body: () throws -> Void) rethrows {
            try body()
            _ = CFRunLoopRunInMode(.defaultMode, 0.02, false)
            let now = diagClass(app)
            if now != last { print("DIAG after \(name): \(last) -> \(now) info=\(String(describing: app.observationInfo.map { Unmanaged<AnyObject>.fromOpaque($0).takeUnretainedValue() }))"); last = now }
        }
        var keep: [Any] = []
        step("RemoteLayerWindow") { keep.append(RemoteLayerWindow(size: NSSize(width: 100, height: 100))) }
        let window = RemoteLayerWindow(size: NSSize(width: 300, height: 200))
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
        window.contentView = content
        func add(_ name: String, _ view: NSView) { step(name) { view.frame = content.bounds; content.addSubview(view); window.orderFrontRegardless(); view.layoutSubtreeIfNeeded(); content.display() } }
        add("NSButton", NSButton(title: "a", target: nil, action: nil))
        add("NSSlider", NSSlider())
        add("NSScrollView", NSScrollView())
        add("NSTextField", NSTextField(string: "x"))
        step("edit field") { _ = window.makeFirstResponder(content.subviews.last) }
        let text = NSTextView(); text.string = "Some text"
        add("NSTextView", text)
        step("text first responder") { _ = window.makeFirstResponder(text) }
        step("NSTextView.defaultMenu.update") { NSTextView.defaultMenu?.update() }
        let image = NSImageView(); image.isEditable = true
        add("NSImageView editable", image)
        add("NSPopUpButton", NSPopUpButton())
        add("NSVisualEffectView", NSVisualEffectView())
        add("NSHostingView Text", NSHostingView(rootView: Text("a")))
        add("NSHostingView controls", NSHostingView(rootView: VStack { Button("a") {}; TextField("t", text: .constant("x")); Toggle("t", isOn: .constant(true)) }))
        step("appearance") { app.appearance = NSAppearance(named: .darkAqua) }
        step("accessibility") { RemoteLayerAccessibility.enableClientAccessibility(app) }
        step("policy") { app.setActivationPolicy(.accessory) }
        step("surface") { let s = RemoteLayerSurface(view: NSView()); s.pause(false); keep.append(s) }
        print("DIAG end \(diagClass(app))")
        withExtendedLifetime(keep) {}
    }
}

@Suite(.serialized) @MainActor struct ZZObservedAppTests {
    @Test func observedApp() {
        let app = NSApplication.shared
        var first = 0, second = 0
        let a = app.observe(\.effectiveAppearance) { _, _ in first += 1 }
        print("DIAG observed class \(diagClass(app)) adopt=\(RemoteLayerApplication.adopt(app))")
        app.appearance = NSAppearance(named: .darkAqua)
        print("DIAG kvo only: first=\(first)")
        object_setClass(app, RemoteLayerApplication.self)
        app.appearance = NSAppearance(named: .aqua)
        print("DIAG setClass over KVO: class \(diagClass(app)) first=\(first) is=\(app is RemoteLayerApplication)")
        let b = app.observe(\.effectiveAppearance) { _, _ in second += 1 }
        app.appearance = NSAppearance(named: .darkAqua)
        print("DIAG second observer: class \(diagClass(app)) first=\(first) second=\(second)")
        a.invalidate()
        app.appearance = NSAppearance(named: .aqua)
        print("DIAG first gone: class \(diagClass(app)) first=\(first) second=\(second)")
        b.invalidate()
        app.appearance = nil
        print("DIAG both gone: class \(diagClass(app)) first=\(first) second=\(second) is=\(app is RemoteLayerApplication)")
    }
    @Test func helperAfterAnObservedApp() {
        print("DIAG helper: class before \(diagClass(.shared))")
    }
}

@Suite(.serialized) @MainActor struct ZZTwoPanesTests {
    static func signals(_ surfaces: Int) -> [Int] {
        _ = RemoteLayerApplication.shared
        let keepAlive = Timer(timeInterval: 3600, repeats: false) { _ in }
        RunLoop.main.add(keepAlive, forMode: .default)
        defer { keepAlive.invalidate() }
        var counts = Array(repeating: 0, count: surfaces)
        var open: [RemoteLayerSurface] = []
        for i in 0..<surfaces {
            let surface = RemoteLayerSurface(view: NSView())
            surface.bind { if case .frame = $0 { counts[i] += 1 } }
            surface.pause(false)
            open.append(surface)
            _ = CFRunLoopRunInMode(.defaultMode, 0.005, false)
        }
        _ = CFRunLoopRunInMode(.defaultMode, 1, false)
        counts = counts.map { _ in 0 }
        _ = CFRunLoopRunInMode(.defaultMode, 1, false)  // a second with nothing happening
        open.forEach { $0.close() }
        return counts
    }
    @Test func frames() { for n in [1, 2, 3] { print("DIAG idle second, \(n) pane(s): frames \(Self.signals(n))") } }
}
