import AppKit
import SwiftUI

/// Building blocks of the settings panel: rounded groups of compact rows in one scrolling
/// column (the same look as Nearfield's settings).
enum SettingsLayout {
    /// The settings window's default size; its width is also the narrowest it gets.
    static let width: CGFloat = 364
    static let height: CGFloat = 763
    /// The narrowest the tuning panels get.
    static let panelMinWidth: CGFloat = 307
    /// In a wide window the column stops growing and stays centred.
    static let maxContentWidth: CGFloat = 640
    /// The dots' paper, under all of the settings window.
    static let paper = Color(nsColor: Palette.adaptivePaper)
}

enum Theme {
    static let groupBackground = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .white.withAlphaComponent(0.045) : .black.withAlphaComponent(0.03)
    })
    static let separator = Color(nsColor: .separatorColor)
    /// The palette's yellow, for controls and live marks in place of the system accent.
    static let accent = Color(nsColor: Palette.adaptiveAccent)
}

extension Text {
    func settingsTitleStyle(color: Color = .primary) -> some View {
        font(.system(size: 13, weight: .medium))
            .foregroundStyle(color)
            .lineLimit(1)
    }

    func settingsDetailStyle() -> some View {
        font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    func settingsValueStyle() -> some View {
        font(.system(size: 11, design: .monospaced))
            .foregroundStyle(.secondary)
    }
}

struct SettingsSection<Content: View>: View {
    let title: String?
    @ViewBuilder var content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(height: 14)
                    .padding(.leading, 8)
                    .padding(.top, 8)
            } else {
                Color.clear.frame(height: 4)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SettingsGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .frame(maxWidth: .infinity)
        .background(Theme.groupBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct SettingsDivider: View {
    var body: some View {
        Rectangle()
            .fill(Theme.separator)
            .frame(height: 1)
            .padding(.horizontal, 12)
    }
}

/// A title with an optional explanation underneath, and a control on the right.
struct SettingRow<Control: View>: View {
    let title: String
    var detail: String?
    var height: CGFloat = 42
    @ViewBuilder var control: Control

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 12) {
                Text(title).settingsTitleStyle()
                Spacer(minLength: 8)
                control
            }
            if let detail {
                Text(detail).settingsDetailStyle()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, detail == nil ? 8 : 10)
        .frame(minHeight: height, alignment: .center)
    }
}

struct ToggleSettingRow: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        SettingRow(title: title, detail: detail, height: 46) {
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.mini)
        }
    }
}

struct PickerSettingRow<Value: Hashable, Options: View>: View {
    let title: String
    @Binding var selection: Value
    @ViewBuilder var options: Options

    var body: some View {
        SettingRow(title: title) {
            Picker(title, selection: $selection) { options }
                .labelsHidden()
                .pickerStyle(.menu)
                // Without a bezel: a tinted one draws its text white, unreadable on a light background.
                .buttonStyle(.borderless)
                .controlSize(.small)
                .fixedSize()
        }
    }
}

struct InfoSettingRow: View {
    let title: String
    let value: String

    var body: some View {
        SettingRow(title: title, height: 36) {
            Text(value)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

/// A slider under its title, with the current value on the right and symbols at both ends.
struct SliderSettingRow: View {
    let title: String
    let valueText: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    /// Snaps to steps of this, and shows them as tick marks.
    var step: Double?
    var lowSymbol: String?
    var highSymbol: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title).settingsTitleStyle()
                Spacer()
                Text(valueText).settingsValueStyle()
            }
            HStack(spacing: 7) {
                if let lowSymbol { Image(systemName: lowSymbol).sliderEndStyle() }
                slider
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(height: 30)
                if let highSymbol { Image(systemName: highSymbol).sliderEndStyle() }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 66)
    }

    @ViewBuilder private var slider: some View {
        if let step {
            Slider(value: $value, in: range, step: step)
        } else {
            Slider(value: $value, in: range)
        }
    }
}

private extension Image {
    func sliderEndStyle() -> some View {
        font(.system(size: 10, weight: .semibold))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(.secondary)
            .frame(width: 12, height: 24)
    }
}

/// A coloured status line above the groups.
struct StatusPill: View {
    let text: String
    let symbol: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
            Text(text).lineLimit(1)
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(color)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Window

/// The system window material picks up the wallpaper tint like System Settings does;
/// a flat window background colour would not.
struct WindowMaterialBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .windowBackground
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

// MARK: - Scrolling

/// Keeps the enclosing NSScrollView's scroller thin and floating, even when macOS would show the
/// wide always-visible one (a mouse plugged in, or "Show scroll bars: Always").
struct OverlayScroller: NSViewRepresentable {
    func makeNSView(context: Context) -> ScrollerView { ScrollerView() }
    func updateNSView(_ nsView: ScrollerView, context: Context) { nsView.applySoon() }

    final class ScrollerView: NSView {
        private var observer: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if observer == nil {
                // AppKit switches every scroll view back when the system preference changes.
                observer = NotificationCenter.default.addObserver(forName: NSScroller.preferredScrollerStyleDidChangeNotification,
                                                                  object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.applySoon() }
                }
            }
            applySoon()
        }

        deinit {
            if let observer { NotificationCenter.default.removeObserver(observer) }
        }

        func applySoon() {
            DispatchQueue.main.async { [weak self] in
                guard let scrollView = self?.enclosingScrollView, scrollView.scrollerStyle != .overlay else { return }
                scrollView.scrollerStyle = .overlay
            }
        }
    }
}
