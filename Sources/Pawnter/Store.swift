import AppKit
import ServiceManagement

enum Mode: String, Codable, CaseIterable, Identifiable {
    case cat, companion, pointerOnly
    var id: String { rawValue }
    var label: String { ["cat": "Cat replaces my pointer", "companion": "Cat walks beside my pointer", "pointerOnly": "Custom pointer, no cat"][rawValue]! }
}

struct Prefs: Codable, Equatable {
    var enabled = true
    var mode = Mode.cat
    var coatID = "marmalade"
    var customBase = RGBA(0xC98BA8), customEye = RGBA(0x7FB65A), customPattern = Pattern.tabby
    var outline = OutlineStyle.ink
    var accessory = Accessory.bandana
    var accessoryColor = RGBA(0x2E9C92)
    var size = 0.9
    var marker = Marker.arrow
    var markerColor = RGBA(0xF2A154)
    var markerSize = 1.0
    var sound = false
    var volume = 0.5
    var hideFromCapture = true
    var moves = Moves()

    var coat: Coat {
        coatID == "custom" ? .custom(base: customBase, eye: customEye, pattern: customPattern)
            : Coat.all.first { $0.id == coatID } ?? Coat.all[0]
    }
    var look: Look { Look(coat: coat, outline: outline, accessory: accessory, accessoryColor: accessoryColor) }
    /// With no marker chosen, a pointer-only setup would leave nothing to aim with.
    var effectiveMarker: Marker { mode == .companion ? .none : (mode == .pointerOnly && marker == .none ? .arrow : marker) }
}

final class Store: ObservableObject {
    static let shared = Store()
    private static let key = "prefs"

    @Published var prefs: Prefs {
        didSet {
            guard prefs != oldValue else { return }
            if let d = try? JSONEncoder().encode(prefs) { UserDefaults.standard.set(d, forKey: Store.key) }
            onChange()
        }
    }
    @Published var loginError: String?
    var onChange: () -> Void = {}

    private init() {
        prefs = UserDefaults.standard.data(forKey: Store.key).flatMap { try? JSONDecoder().decode(Prefs.self, from: $0) } ?? Prefs()
    }

    var opensAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                loginError = nil
            } catch { loginError = error.localizedDescription }
        }
    }
}
