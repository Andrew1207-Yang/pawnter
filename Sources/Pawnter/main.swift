import AppKit

if let code = Tool.run(CommandLine.arguments) { exit(code) }

// A second copy would hide the pointer twice and draw two cats.
if let id = Bundle.main.bundleIdentifier,
   let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0 != .current }) {
    other.activate(); exit(0)
}
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
