#if !WDRIVE_RELEASE
import AppKit
import SwiftUI

/// Development builds only: live controls for the dots, under a preview of them.
@MainActor
final class DotTuningWindow: NSObject, NSWindowDelegate {
    static let shared = DotTuningWindow()

    var model: AppModel!
    private var window: NSWindow?

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func makeWindow() -> NSWindow {
        let model = model!
        let host = NSHostingView(rootView: DotTuningView(pen: { model.driver.live }))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 340, height: 640),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        // Same chrome as the settings window.
        AppWindows.applyChrome(window)
        window.title = "Dots"
        window.contentView = host
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentMinSize = NSSize(width: SettingsLayout.panelMinWidth, height: 420)
        if !window.setFrameUsingName("DotsPanel") { window.center() }
        window.setFrameAutosaveName("DotsPanel")
        return window
    }

    func windowWillClose(_ notification: Notification) {
        AppWindows.didClose(window)
    }
}

private struct DotTuningView: View {
    @Bindable private var store = DotStore.shared
    let pen: () -> LiveState
    @AppStorage("dotsPreviewHeight") private var previewHeight = 180.0
    @State private var dragStartHeight: Double?

    var body: some View {
        VStack(spacing: 0) {
            header
            resizeHandle
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("The dots stir as the pointer passes over them, wherever it is on your displays. Press the header to raise a hill: pen pressure sets how big it gets, and a Force Touch trackpad works too.")
                        .settingsDetailStyle()
                        .padding(.horizontal, 8)
                    TuningControls(tuning: $store.tuning)
                }
                .frame(maxWidth: SettingsLayout.maxContentWidth)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 20)
                .background(OverlayScroller())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { WindowMaterialBackground() }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .ignoresSafeArea()
    }

    /// The dots under the title. They also move the window when dragged: the header fills the title bar.
    private var header: some View {
        SettingsLayout.paper
            .overlay { DotSurface(tuning: store.tuning, pen: pen) }
            .frame(height: previewHeight)
            .overlay(alignment: .bottom) {
                Text("Dots")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color(nsColor: Palette.adaptiveInk))
                    .lineLimit(1)
                    .frame(maxWidth: SettingsLayout.maxContentWidth, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                    .allowsHitTesting(false)
            }
    }

    /// Drag to make the preview taller or shorter.
    private var resizeHandle: some View {
        Capsule()
            .fill(Color.secondary.opacity(0.35))
            .frame(width: 36, height: 4)
            .frame(maxWidth: .infinity)
            .frame(height: 10)
            .contentShape(Rectangle())
            .pointerStyle(.frameResize(position: .bottom))
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { drag in
                    let start = dragStartHeight ?? previewHeight
                    dragStartHeight = start
                    previewHeight = min(max(start + drag.translation.height, 80), 600)
                }
                .onEnded { _ in dragStartHeight = nil })
    }
}

/// Every parameter, in its sections, and the way back to the defaults.
struct TuningControls<Tuning: Tunable>: View {
    @Binding var tuning: Tuning
    var defaults = Tuning()

    var body: some View {
        ForEach(Tuning.sections, id: \.title) { section in
            SettingsSection(section.title) {
                SettingsGroup {
                    ForEach(Array(section.parameters.enumerated()), id: \.element.id) { i, p in
                        if i > 0 { SettingsDivider() }
                        control(p)
                    }
                }
            }
        }
        SettingsSection {
            SettingsGroup {
                SettingRow(title: "Defaults") {
                    Button("Reset") { tuning = defaults }
                        .controlSize(.small)
                        .disabled(tuning == defaults)
                }
            }
        }
    }

    @ViewBuilder
    private func control(_ p: TuningParameter<Tuning>) -> some View {
        let value = Binding(get: { tuning[keyPath: p.keyPath] }, set: { tuning[keyPath: p.keyPath] = $0 })
        if let choices = p.choices {
            PickerSettingRow(title: p.title, selection: value) {
                ForEach(choices.indices, id: \.self) { Text(choices[$0]).tag(Double($0)) }
            }
        } else {
            SliderSettingRow(title: p.title, valueText: p.format(value.wrappedValue), value: value,
                             range: p.range, step: p.step)
        }
    }
}
#endif
