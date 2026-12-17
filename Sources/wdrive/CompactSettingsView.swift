import AppKit
import SwiftUI

/// The settings window: everything on one page, the tablet first, with the dot grid on it.
struct CompactSettingsView: View {
    @Bindable var model: AppModel

    /// Scrolled away from the top: the fade under the status shows.
    @State private var scrolled = false

    var body: some View {
        VStack(spacing: 0) {
            // Under the title bar, which moves the window and holds the wordmark.
            Color.clear.frame(height: 44)
            // Stays put while the rest scrolls.
            TabletStatus(model: model)
                .frame(maxWidth: SettingsLayout.maxContentWidth)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.top, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Notices(model: model)
                    TabletSurface(model: model)
                    CompactMappingGroup(model: model)
                    PenSection(model: model)
                    GeneralGroup(model: model)
                    VersionFooter()
                }
                .frame(maxWidth: SettingsLayout.maxContentWidth)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 20)
                .background(OverlayScroller())
            }
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > 1 } action: { _, now in scrolled = now }
            // Scrolled, the groups fade out before they reach the status above them.
            .overlay(alignment: .top) {
                LinearGradient(stops: [.init(color: SettingsLayout.paper, location: 0),
                                       .init(color: SettingsLayout.paper.opacity(0.85), location: 0.3),
                                       .init(color: SettingsLayout.paper.opacity(0), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 36)
                    .opacity(scrolled ? 1 : 0)
                    .animation(.easeOut(duration: 0.15), value: scrolled)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .focusEffectDisabled()
        .background(SettingsLayout.paper)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .ignoresSafeArea()
    }
}

/// The wordmark, at the right end of the title bar; the window draws its buttons at the left.
struct CompactTitlebar: View {
    var body: some View {
        Wordmark()
            .frame(height: 21)
            // As far in from the edge as the window buttons are.
            .padding(.trailing, 19)
            // Level with them: the title bar sets this lower.
            .padding(.bottom, 14)
    }

    /// Adds it to a window's title bar, level with the window buttons.
    @MainActor static func install(in window: NSWindow) {
        let host = NSHostingView(rootView: CompactTitlebar())
        host.frame.size = host.fittingSize
        let accessory = NSTitlebarAccessoryViewController()
        accessory.view = host
        accessory.layoutAttribute = .trailing
        window.addTitlebarAccessoryViewController(accessory)
    }
}

/// A symbol button that works in the title bar. The title bar moves the window on any click
/// whose view lets it, and SwiftUI's buttons do; this one doesn't.
struct TitlebarButton: NSViewRepresentable {
    let symbol: String
    let active: Bool
    let help: String
    let action: () -> Void

    func makeNSView(context: Context) -> Control {
        let button = Control()
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.refusesFirstResponder = true
        button.focusRingType = .none
        button.target = context.coordinator
        button.action = #selector(Coordinator.clicked)
        return button
    }

    func updateNSView(_ button: Control, context: Context) {
        context.coordinator.action = action
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: help)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .regular))
        button.contentTintColor = active ? .labelColor : .secondaryLabelColor
        button.toolTip = help
    }

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    final class Coordinator: NSObject {
        var action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }
        @objc @MainActor func clicked() { action() }
    }

    final class Control: NSButton {
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }
}

/// WDRIVER, each letter a weight lighter than the last.
private struct Wordmark: View {
    var body: some View {
        let size: CGFloat = 17.915
        let w = Text("W").font(.system(size: size, weight: .black)).italic().tracking(-2.08)
        let d = Text("D").font(.system(size: size, weight: .bold)).tracking(-1.12)
        let r = Text("R").font(.system(size: size, weight: .semibold)).tracking(-0.7166)
        let i = Text("I").font(.system(size: size, weight: .medium)).tracking(-0.7166)
        let v = Text("V").font(.system(size: size, weight: .regular)).tracking(-0.7166)
        let e = Text("E").font(.system(size: size, weight: .light)).tracking(-0.7166)
        let r2 = Text("R").font(.system(size: size, weight: .thin))
        Text("\(w)\(d)\(r)\(i)\(v)\(e)\(r2)")
            .foregroundStyle(Color(nsColor: Palette.adaptiveInk))
            .opacity(0.29)
            .lineLimit(1)
            .fixedSize()
            .accessibilityLabel("wdrive")
    }
}

private struct CompactMappingGroup: View {
    @Bindable var model: AppModel

    var body: some View {
        SettingsGroup {
            MapToRow(model: model)
            SettingsDivider()
            SettingRow(title: "Proportions") {
                Picker("Proportions", selection: Binding(get: { model.areaMode }, set: { model.areaMode = $0 })) {
                    ForEach(AreaMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .tint(Theme.selection)
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()
            }
            if model.areaMode == .custom {
                SettingsDivider()
                ToggleSettingRow(title: "Keep proportions",
                                 detail: "Drag the area on the tablet to move it, drag an edge or corner to resize, double-click to reset.",
                                 isOn: $model.settings.keepProportions)
            }
            if model.showsArrangement {
                SettingsDivider()
                ArrangeDisplaysRow(model: model)
            }
            SettingsDivider()
            ToggleSettingRow(title: "Left-handed", detail: "The tablet turned around.", isOn: $model.settings.leftHanded)
        }
    }
}
