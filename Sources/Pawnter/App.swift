import AppKit
import Carbon.HIToolbox
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = Store.shared
    private var overlay: Overlay!
    private let sounds = Sounds()
    private var item: NSStatusItem!
    private var window: NSWindow?
    private var hotKey: EventHotKeyRef?

    func applicationDidFinishLaunching(_ n: Notification) {
        overlay = Overlay()
        overlay.engine.onCue = { [weak self] in self?.sounds.play($0) }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = Self.menuIcon()
        item.button?.setAccessibilityLabel("Pawnter")
        let menu = NSMenu(); menu.delegate = self; item.menu = menu
        registerHotKey()
        store.onChange = { [weak self] in self?.refresh() }
        refresh()
        if !UserDefaults.standard.bool(forKey: "launchedBefore") {
            UserDefaults.standard.set(true, forKey: "launchedBefore")
            openSettings()
        }
    }

    func applicationWillTerminate(_ n: Notification) { overlay.stop() }
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool { openSettings(); return false }

    private func refresh() {
        sounds.enabled = store.prefs.sound; sounds.volume = store.prefs.volume
        overlay.apply(store.prefs)
        item.button?.appearsDisabled = !store.prefs.enabled
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector, key: String = "", to m: NSMenu? = nil, on: Bool = false, tag: String? = nil) {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.target = self; i.state = on ? .on : .off; i.representedObject = tag
            if key == "c" { i.keyEquivalentModifierMask = [.control, .option, .command] }
            (m ?? menu).addItem(i)
        }
        add(store.prefs.enabled ? "Turn Off" : "Turn On", #selector(toggle), key: "c")
        menu.addItem(.separator())
        for m in Mode.allCases { add(m.label, #selector(pickMode), on: store.prefs.mode == m, tag: m.rawValue) }
        let coats = NSMenu()
        for c in Coat.all + [.custom(base: store.prefs.customBase, eye: store.prefs.customEye, pattern: store.prefs.customPattern)] {
            add(c.name, #selector(pickCoat), to: coats, on: store.prefs.coatID == c.id, tag: c.id)
        }
        let sub = NSMenuItem(title: "Coat", action: nil, keyEquivalent: ""); sub.submenu = coats
        menu.addItem(sub)
        menu.addItem(.separator())
        add("Settings…", #selector(openSettings), key: ",")
        add("Quit Pawnter", #selector(quit), key: "q")
    }

    @objc func toggle() { store.prefs.enabled.toggle() }
    @objc func pickMode(_ i: NSMenuItem) { if let m = (i.representedObject as? String).flatMap(Mode.init) { store.prefs.mode = m } }
    @objc func pickCoat(_ i: NSMenuItem) { if let id = i.representedObject as? String { store.prefs.coatID = id } }
    @objc func quit() { NSApp.terminate(nil) }

    @objc func openSettings() {
        if window == nil {
            let view = SettingsView(store: store) { [weak self] in self?.sounds.play(.meow, force: true) }
            let w = NSWindow(contentViewController: NSHostingController(rootView: view))
            w.title = "Pawnter"; w.styleMask = [.titled, .closable, .miniaturizable]; w.isReleasedWhenClosed = false
            w.center(); window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private static func menuIcon() -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            c.setFillColor(.black)
            c.addPath(oval(9, 7, 7.6, 5.9)); c.fillPath()
            for s in [-1, 1] as [CGFloat] { c.addPath(roundedTriangle(pt(9 + 1.4 * s, 11.5), pt(9 + 6.8 * s, 17.4), pt(9 + 7.4 * s, 7.5), 1)); c.fillPath() }
            c.setBlendMode(.clear)
            for s in [-1, 1] as [CGFloat] { c.addPath(oval(9 + 3.1 * s, 7.6, 1.25, 1.7)); c.fillPath() }
            return true
        }
        img.isTemplate = true
        return img
    }

    // MARK: Hotkey (Control-Option-Command-C). Carbon hotkeys need no permissions.

    private func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, me in
            Unmanaged<AppDelegate>.fromOpaque(me!).takeUnretainedValue().toggle(); return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        RegisterEventHotKey(UInt32(kVK_ANSI_C), UInt32(controlKey | optionKey | cmdKey), EventHotKeyID(signature: 0x5041574E, id: 1), GetApplicationEventTarget(), 0, &hotKey)
    }
}
