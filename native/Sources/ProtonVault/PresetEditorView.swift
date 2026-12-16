import SwiftUI
import AppKit

struct Editor: View {
    @State var preset: Preset
    let save: (Preset) -> Void
    let cancel: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var section = "Essentials"
    @State private var runners = EditorRunner.installed()
    @State private var defaults: [String:String] = [:]
    @State private var original: Preset?
    @State private var copied = false
    @State private var confirmReset = false
    private let sections = ["Essentials","Display & input","Advanced"]
    private let icons = ["slider.horizontal.3","display","terminal"]
    private var parser: LaunchOptionEditor? { LaunchOptionEditor(preset.launch_options) }
    private var runner: EditorRunner? { runners.first { $0.id == preset.compat_tool } }
    private var backend: String { parser?.value("CX_GRAPHICS_BACKEND") ?? defaults["CX_GRAPHICS_BACKEND"] ?? "auto" }
    private var visualAvailable: Bool { parser != nil && runner != nil }
    private var canSave: Bool {
        !preset.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty &&
        !preset.executable_name.contains("/") && !preset.executable_name.contains("\\")
    }
    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if section != "Advanced" && !visualAvailable {
                        notice("Visual controls unavailable", runner == nil ? "Select an installed NotProton runner to configure its supported settings." : "This launch string contains a custom command or shell syntax. Use Advanced to edit it without losing arguments.")
                    }
                    if section == "Essentials" { essentials }
                    else if section == "Display & input" { display }
                    else { advanced }
                }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
                .id(section).modifier(TabContentFade())
            }
            Divider()
            footer
        }.frame(width: 720, height: 740)
        .onAppear {
            if original == nil { original = preset }
            refreshDefaults()
        }
        .onChange(of: preset.launch_options) { _ in copied = false }
        .confirmationDialog("Restore the original preset?", isPresented: $confirmReset) {
            Button("Restore original", role: .destructive) {
                if let original { preset = original; refreshDefaults() }
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Discard your changes in this editor only. Your saved preset is not modified.") }
    }
    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                GameArt(game: Game(id:preset.appid,name:preset.game_name),size:52)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Edit preset").font(.title2.bold())
                    Text(preset.game_name).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button { confirmReset = true } label: { Label("Reset", systemImage:"arrow.counterclockwise") }
                    .buttonStyle(VaultActionStyle())
            }
            GeometryReader { proxy in
                let gap: CGFloat = 5
                let width = max(0,(proxy.size.width-gap*2)/3)
                let index = sections.firstIndex(of:section) ?? 0
                ZStack(alignment:.leading) {
                    RoundedRectangle(cornerRadius:8).fill(Color.accentColor)
                        .frame(width:width,height:42).offset(x:CGFloat(index)*(width+gap))
                        .animation(reduceMotion ? nil : .easeInOut(duration:0.22),value:index)
                        .allowsHitTesting(false)
                    HStack(spacing:gap) {
                        ForEach(sections.indices,id:\.self) { i in
                            Button { section = sections[i] } label: {
                                Label(sections[i],systemImage:icons[i])
                                    .font(.callout.weight(.medium))
                                    .foregroundStyle(index == i ? Color.white : Color.primary)
                                    .frame(width:width,height:42).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                                .accessibilityAddTraits(index == i ? .isSelected : [])
                        }
                    }
                }
            }.frame(height:42).padding(5)
                .background(Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:12))
        }.padding(22)
    }
    private var essentials: some View {
        VStack(alignment:.leading,spacing:18) {
            panel("General",icon:"tag") {
                Text("Preset name").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                TextField("e.g. Balanced performance",text:$preset.name)
                    .textFieldStyle(.roundedBorder).controlSize(.large)
                Text("Compatibility runner").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                Picker("Compatibility runner",selection:Binding(get:{ preset.compat_tool },set:{ tool in
                    guard tool != preset.compat_tool else { return }
                    preset.compat_tool = tool
                    preset.default_snapshot = nil
                    refreshDefaults()
                })) {
                    Text("Default compatibility tool").tag("")
                    ForEach(runners) { r in Text(r.title).tag(r.id) }
                    if !preset.compat_tool.isEmpty && runner == nil { Text(preset.compat_tool+" (unavailable)").tag(preset.compat_tool) }
                }.labelsHidden().controlSize(.large)
                Text("Changing runners may require a prefix rebuild through NotProton.").font(.caption).foregroundStyle(.secondary)
            }
            panel("CPU emulation",icon:"cpu") {
                if runner?.arm == true {
                    choices("Emulator",key:"CX_X86_EMULATOR",options:[("Default",nil),("FEX","fex"),("CrossArch","crossarch")])
                    toggleRow("Reduced x87 precision", "May improve performance; can affect precision.", key:"FEX_X87REDUCEDPRECISION")
                } else if runner?.flavor == "rosetta" {
                    Label("Rosetta · selected by compatibility runner",systemImage:"cpu").font(.callout)
                } else { Text("Select a supported runner.").foregroundStyle(.secondary) }
            }
            panel("Graphics & performance",icon:"speedometer") {
                choices("Graphics backend",key:"CX_GRAPHICS_BACKEND",options:[("Default",nil),("DXMT","dxmt"),("D3DMetal","d3dmetal"),("DXVK","dxvk"),("WineD3D","wined3d")].filter { $0.1 != "d3dmetal" || runner?.metal == true })
                toggleRow("MSync","Wine synchronization.",key:"WINEMSYNC")
                toggleRow("DLSS → MetalFX","Available for compatible D3DMetal games.",key:"D3DM_ENABLE_METALFX",available:runner?.metal == true && backend == "d3dmetal")
                toggleRow("Metal HUD","Show Metal performance statistics.",key:"MTL_HUD_ENABLED")
            }
        }
    }
    private var display: some View {
        VStack(alignment:.leading,spacing:18) {
            panel("Display",icon:"display") {
                toggleRow("High resolution","Enable Retina rendering.",key:"NOTPROTON_RETINA")
                toggleRow("Don't scale Windows DPI","Keep Windows DPI scaling unchanged.",key:"NOTPROTON_RETINA_DPI",inverted:true)
            }
            panel("Controller input",icon:"gamecontroller") {
                toggleRow("Direct controller access","May interfere with Steam Input.",key:"NOTPROTON_RAW_CONTROLLERS")
                toggleRow("Disable hidraw","Disable Wine's hidraw controller access.",key:"NOTPROTON_DISABLE_HIDRAW")
            }
            panel("Other options",icon:"gearshape") {
                toggleRow("Disable macOS Game Mode","Request that NotProton disable Game Mode.",key:"NOTPROTON_GAME_MODE",inverted:true)
                toggleRow("MFXSwitch default provider","Requires the locally installed plugin.",key:"NOTPROTON_MFXSWITCH_DEFAULT",available:runner?.plugin == true)
            }
        }
    }
    private var advanced: some View {
        VStack(alignment:.leading,spacing:18) {
            panel("Launch options",icon:"terminal") {
                Text("Visual controls preserve custom launch arguments.").font(.callout).foregroundStyle(.secondary)
                TextEditor(text:$preset.launch_options)
                    .font(.system(.body,design:.monospaced)).scrollContentBackground(.hidden)
                    .padding(10).frame(minHeight:135)
                    .background(Color.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:8))
                if parser == nil { notice("Custom launch syntax","Visual editing is disabled to avoid rewriting your command.") }
                Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(preset.launch_options,forType:.string); copied = true } label: {
                    Label(copied ? "Copied" : "Copy Launch Options",systemImage:copied ? "checkmark" : "doc.on.doc")
                }.buttonStyle(VaultActionStyle())
            }
            panel("Executable reference",icon:"doc") {
                TextField("Game.exe (optional)",text:$preset.executable_name).textFieldStyle(.roundedBorder).controlSize(.large)
                Text("Reference metadata only. Does not change the game's executable.").font(.caption).foregroundStyle(.secondary)
            }
            panel("Captured defaults",icon:"archivebox") {
                Text("Save current runner defaults with this preset.").font(.callout).foregroundStyle(.secondary)
                Button("Capture current local defaults") {
                    preset.default_snapshot = PresetSummary.localDefaults(preset.compat_tool); refreshDefaults()
                }.buttonStyle(VaultActionStyle())
                PresetSummaryView(preset:preset)
            }
        }
    }
    private var footer: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Label("Launch options preview",systemImage:"terminal").font(.caption.weight(.semibold))
                Spacer()
                Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(preset.launch_options,forType:.string); copied = true } label: { Label(copied ? "Copied" : "Copy",systemImage:copied ? "checkmark" : "doc.on.doc") }.buttonStyle(.plain)
            }
            Text(preset.launch_options.isEmpty ? "No explicit launch options" : preset.launch_options)
                .font(.system(.caption,design:.monospaced)).lineLimit(2).textSelection(.enabled)
                .frame(maxWidth:.infinity,alignment:.leading).padding(10)
                .background(Color.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:8))
            HStack(spacing:12) {
                Label("Steam settings unchanged",systemImage:"lock.shield").font(.caption).foregroundStyle(.secondary)
                Spacer(minLength:5)
                Button("Cancel",action:cancel).buttonStyle(VaultActionStyle()).keyboardShortcut(.cancelAction)
                Button("Save preset") {
                    var result = preset
                    if result.default_snapshot == nil, runner != nil { result.default_snapshot = defaults }
                    save(result)
                }.buttonStyle(VaultActionStyle(primary:true)).keyboardShortcut(.defaultAction).disabled(!canSave)
            }
        }.padding(20)
    }
    private func refreshDefaults() { defaults = preset.default_snapshot ?? PresetSummary.localDefaults(preset.compat_tool) }
    private func update(_ key:String,_ value:String?) {
        guard visualAvailable, let parser else { return }
        preset.launch_options = parser.updating(key,to:value)
    }
    private func choices(_ title:String,key:String,options:[(String,String?)]) -> some View {
        VStack(alignment:.leading,spacing:9) {
            Text(title).font(.callout.weight(.semibold))
            let current = parser?.value(key)
            LazyVGrid(columns:[GridItem(.adaptive(minimum:91),spacing:8)],alignment:.leading,spacing:8) {
                ForEach(options.indices,id:\.self) { i in
                    let selected = current == options[i].1
                    Button { update(key,options[i].1) } label: {
                        Text(options[i].0).font(.callout.weight(.medium)).frame(maxWidth:.infinity,minHeight:38)
                            .foregroundStyle(selected ? Color.white : Color.primary)
                            .background(selected ? Color.accentColor : Color.primary.opacity(0.06),in:RoundedRectangle(cornerRadius:8))
                            .contentShape(Rectangle())
                            .animation(reduceMotion ? nil : .easeInOut(duration:0.18),value:selected)
                    }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                }
            }.disabled(!visualAvailable)
            if let effective = defaults[key], current == nil { Text("Current default: "+effective).font(.caption).foregroundStyle(Color.accentColor) }
            if let current, !options.contains(where: { $0.1 == current }) { Text("Custom value: "+current).font(.caption).foregroundStyle(.orange) }
        }
    }
    private func toggleRow(_ title:String,_ subtitle:String,key:String,inverted:Bool=false,available:Bool=true) -> some View {
        let raw = parser?.value(key)
        let effective = raw ?? defaults[key]
        let on = inverted ? "0" : "1"
        let off = inverted ? "1" : "0"
        let status = effective == on ? "Enabled" : effective == off ? "Disabled" : "Unknown"
        let accent: Color = raw == nil ? .accentColor : status == "Enabled" ? .green : status == "Disabled" ? .secondary : .orange
        return HStack(spacing:12) {
            RoundedRectangle(cornerRadius:2).fill(accent).frame(width:3,height:34)
            VStack(alignment:.leading,spacing:4) {
                Text(title).font(.callout.weight(.semibold))
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
                Text(available ? (raw == nil ? "Default · "+status : status) : "Unavailable for this configuration")
                    .font(.caption2.weight(.medium)).foregroundStyle(available ? accent : Color.secondary)
            }
            Spacer(minLength:8)
            Picker(title,selection:Binding(get:{ raw ?? "default" },set:{ update(key,$0 == "default" ? nil : $0) })) {
                Text("Default").tag("default")
                Text("On").tag(on)
                Text("Off").tag(off)
                if let raw, !["0","1"].contains(raw) { Text("Custom").tag(raw) }
            }.pickerStyle(.segmented).labelsHidden().frame(width:170)
                .disabled(!available || !visualAvailable)
                .animation(reduceMotion ? nil : .easeInOut(duration:0.16),value:raw)
        }.padding(10).background(Color.primary.opacity(0.035),in:RoundedRectangle(cornerRadius:9))
    }
    private func notice(_ title:String,_ message:String) -> some View {
        HStack(alignment:.top,spacing:10) {
            Image(systemName:"exclamationmark.triangle").foregroundStyle(.orange)
            VStack(alignment:.leading,spacing:4) { Text(title).font(.headline); Text(message).font(.callout).foregroundStyle(.secondary) }
        }.frame(maxWidth:.infinity,alignment:.leading).padding(14).background(Color.orange.opacity(0.07),in:RoundedRectangle(cornerRadius:10))
    }
    private func panel<C:View>(_ title:String,icon:String,@ViewBuilder content:()->C) -> some View {
        VStack(alignment:.leading,spacing:13) {
            Label(title,systemImage:icon).font(.headline)
            content()
        }.padding(17).frame(maxWidth:.infinity,alignment:.leading)
            .background(VaultTheme.surface,in:RoundedRectangle(cornerRadius:13))
            .overlay(RoundedRectangle(cornerRadius:13).strokeBorder(Color.primary.opacity(0.09)))
    }
}
