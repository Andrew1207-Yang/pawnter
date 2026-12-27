import SwiftUI

private func binding(_ get: @escaping () -> RGBA, _ set: @escaping (RGBA) -> Void) -> Binding<Color> {
    Binding(get: { Color(cgColor: get().cg) }, set: { c in
        guard let n = NSColor(c).usingColorSpace(.sRGB) else { return }
        set(RGBA(r: n.redComponent, g: n.greenComponent, b: n.blueComponent))
    })
}

private struct Art: View {
    var shapes: [Shape]
    var box: CGRect
    var body: some View {
        SwiftUI.Canvas { ctx, size in
            let k = min(size.width / box.width, size.height / box.height)
            ctx.withCGContext { cg in
                cg.translateBy(x: size.width / 2, y: size.height / 2); cg.scaleBy(x: k, y: -k)
                cg.translateBy(x: -box.midX, y: -box.midY)
                cg.draw(shapes)
            }
        }
    }
}

/// Plays one move on a loop so each can be seen without performing it.
private struct Preview: View {
    var look: Look
    @State private var pose = Pose.sit
    @State private var began = Date()
    private let names: [(Pose, String)] = [(.sit, "Sit"), (.walk, "Walk"), (.swat, "Swat"), (.groom, "Wash"), (.roll, "Roll"), (.hang, "Hang"), (.dizzy, "Dizzy"), (.nap, "Nap")]

    func frame(_ t: Double) -> Frame {
        var f = Frame(pose: pose, time: t, poseTime: t)
        switch pose {
        case .walk: f.stride = t * 1.5
        case .swat: f.swat = CGFloat(max(0, sin(t * 5)))
        case .roll: f.spin = CGFloat(-t * 5)
        case .hang: f.swing = CGFloat(sin(t * 3)) * 0.35; f.target = pt(0, 100)
        case .dizzy: f.fall = CGFloat(min(1, max(0, t.truncatingRemainder(dividingBy: 3.5) * 3 - 1.5)))
        default: f.target = pt(CGFloat(cos(t)) * 60, 60 + CGFloat(sin(t * 0.7)) * 30)
        }
        return f
    }

    var body: some View {
        VStack(spacing: 14) {
            TimelineView(.animation(minimumInterval: 1 / 40)) { tl in
                Art(shapes: CatArt.draw(frame(tl.date.timeIntervalSince(began)), look), box: CGRect(x: -66, y: -14, width: 132, height: 126))
            }
            .frame(height: 210)
            .accessibilityLabel("Preview of your cat")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(names, id: \.0) { p, name in
                    Button { pose = p; began = Date() } label: { Text(name).font(.callout).frame(maxWidth: .infinity).padding(.vertical, 4) }
                        .buttonStyle(.plain)
                        .background(RoundedRectangle(cornerRadius: 7).fill(pose == p ? Color.accentColor.opacity(0.25) : Color.primary.opacity(0.06)))
                        .accessibilityAddTraits(pose == p ? .isSelected : [])
                }
            }
        }
    }
}

struct SettingsView: View {
    @ObservedObject var store: Store
    var meow: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                Preview(look: store.prefs.look)
                Spacer(minLength: 0)
                Toggle("Pawnter is on", isOn: $store.prefs.enabled).toggleStyle(.switch).font(.headline)
                Text("Press ⌃⌥⌘C anywhere to turn it on or off.").font(.callout).foregroundStyle(.secondary)
            }
            .padding(20).frame(width: 270)
            .background(Color(cgColor: store.prefs.accessoryColor.cg).opacity(0.12))
            Divider()
            TabView {
                cat.tabItem { Text("Cat") }
                pointer.tabItem { Text("Pointer") }
                behaviour.tabItem { Text("Behaviour") }
            }
            .padding(14)
        }
        .frame(width: 760, height: 560)
    }

    private var cat: some View {
        Form {
            Section("Coat") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 8) {
                    ForEach(Coat.all + [Coat.custom(base: store.prefs.customBase, eye: store.prefs.customEye, pattern: store.prefs.customPattern)]) { coat in
                        let on = store.prefs.coatID == coat.id
                        Button { store.prefs.coatID = coat.id } label: {
                            VStack(spacing: 2) {
                                Art(shapes: CatArt.head(Look(coat: coat)), box: CGRect(x: -30, y: -19, width: 60, height: 49)).frame(height: 48)
                                Text(coat.name).font(.callout)
                            }
                            .padding(.vertical, 6).frame(maxWidth: .infinity)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(on ? 0.1 : 0.03)))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.accentColor, lineWidth: on ? 2 : 0))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                if store.prefs.coatID == "custom" {
                    ColorPicker("Fur", selection: binding({ store.prefs.customBase }, { store.prefs.customBase = $0 }), supportsOpacity: false)
                    ColorPicker("Eyes", selection: binding({ store.prefs.customEye }, { store.prefs.customEye = $0 }), supportsOpacity: false)
                    Picker("Pattern", selection: $store.prefs.customPattern) { ForEach(Pattern.allCases) { Text($0.label).tag($0) } }
                }
            }
            Section("Style") {
                Slider(value: $store.prefs.size, in: 0.5...2) { Text("Size") }
                Picker("Wearing", selection: $store.prefs.accessory) { ForEach(Accessory.allCases) { Text($0.label).tag($0) } }
                if store.prefs.accessory != .none {
                    ColorPicker("Collar colour", selection: binding({ store.prefs.accessoryColor }, { store.prefs.accessoryColor = $0 }), supportsOpacity: false)
                }
                Picker("Outline", selection: $store.prefs.outline) { ForEach(OutlineStyle.allCases) { Text($0.label).tag($0) } }
            }
        }.formStyle(.grouped)
    }

    private var pointer: some View {
        Form {
            Section {
                Picker("Show", selection: $store.prefs.mode) { ForEach(Mode.allCases) { Text($0.label).tag($0) } }.pickerStyle(.radioGroup)
            }
            if store.prefs.mode != .companion {
                Section {
                    HStack {
                        ForEach(Marker.allCases.filter { store.prefs.mode == .cat || $0 != .none }) { m in
                            let on = store.prefs.effectiveMarker == m
                            Button { store.prefs.marker = m } label: {
                                VStack {
                                    Art(shapes: m.draw(color: store.prefs.markerColor, pressed: false), box: m == .arrow ? CGRect(x: -4, y: -32, width: 34, height: 34) : CGRect(x: -17, y: -17, width: 34, height: 34)).frame(height: 44)
                                    Text(m.label).font(.callout)
                                }
                                .padding(8).frame(maxWidth: .infinity)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(on ? 0.1 : 0.03)))
                                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.accentColor, lineWidth: on ? 2 : 0))
                                .contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    ColorPicker("Colour", selection: binding({ store.prefs.markerColor }, { store.prefs.markerColor = $0 }), supportsOpacity: false)
                    Slider(value: $store.prefs.markerSize, in: 0.7...2.5) { Text("Size") }
                } header: { Text("Click marker") } footer: {
                    Text("Clicks land on the arrow's tip, or the centre of the paw and dot. The marker keeps its shape over text and links.").foregroundStyle(.secondary)
                }
            }
        }.formStyle(.grouped)
    }

    private var behaviour: some View {
        Form {
            Section("Moves") {
                Toggle("Swat when I click", isOn: $store.prefs.moves.swat)
                Toggle("Hang on when I drag", isOn: $store.prefs.moves.hang)
                Toggle("Roll when I scroll", isOn: $store.prefs.moves.roll)
                Toggle("Get dizzy when I shake the mouse", isOn: $store.prefs.moves.dizzy)
                Toggle("Wash when I pause", isOn: $store.prefs.moves.groom)
                Toggle("Nap when I stop", isOn: $store.prefs.moves.nap)
                if store.prefs.moves.nap {
                    Stepper("Nap after \(Int(store.prefs.moves.napDelay)) seconds", value: $store.prefs.moves.napDelay, in: 5...300, step: 5)
                }
            }
            Section("Sound") {
                Toggle("Play sounds", isOn: $store.prefs.sound)
                if store.prefs.sound {
                    Slider(value: $store.prefs.volume, in: 0...1) { Text("Volume") }
                    Button("Hear a meow", action: meow)
                }
            }
            Section("System") {
                Toggle("Hide from screenshots and recordings", isOn: $store.prefs.hideFromCapture)
                Toggle("Open at login", isOn: Binding(get: { store.opensAtLogin }, set: { store.opensAtLogin = $0 }))
                if let e = store.loginError { Text("Couldn't change that: \(e)").foregroundStyle(.red) }
            }
        }.formStyle(.grouped)
    }
}
