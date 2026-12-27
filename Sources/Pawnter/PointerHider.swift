import AppKit

// macOS has no public way for a background app to hide the pointer. These two
// window-server calls are what other pointer apps use. If the app quits or
// crashes, macOS drops its connection and the normal pointer returns.
@_silgen_name("CGSMainConnectionID") private func CGSMainConnectionID() -> Int32
@_silgen_name("CGSSetConnectionProperty") private func CGSSetConnectionProperty(_ cid: Int32, _ target: Int32, _ key: CFString, _ value: CFTypeRef) -> Int32
@_silgen_name("CGCursorIsVisible") private func CGCursorIsVisibleNow() -> Int32

final class PointerHider {
    private var hides = 0
    private var allowed = false
    var isVisible: Bool { CGCursorIsVisibleNow() != 0 }

    func hide() {
        if !allowed {
            let c = CGSMainConnectionID()
            allowed = CGSSetConnectionProperty(c, c, "SetsCursorInBackground" as CFString, kCFBooleanTrue) == 0
        }
        if hides == 0 { CGDisplayHideCursor(CGMainDisplayID()); hides = 1 }
    }

    /// Other apps and the Dock can bring the pointer back, so this is called regularly.
    func keepHidden() {
        guard hides > 0, isVisible else { return }
        // Swap one hide for a fresh one, so the count stays balanced.
        CGDisplayShowCursor(CGMainDisplayID()); CGDisplayHideCursor(CGMainDisplayID())
    }

    func show() {
        while hides > 0 { CGDisplayShowCursor(CGMainDisplayID()); hides -= 1 }
    }
}
