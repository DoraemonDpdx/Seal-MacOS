import AppKit
import SwiftUI

// The switch, slider and segments come from SilkPlayer's Settings glass, scaled down for Seal and taught
// to work in light appearance too.

extension View {
    func liquidGlass(_ shape: some Shape, tint: Color? = nil, interactive: Bool = false, clear: Bool = false) -> some View {
        glassEffect((clear ? Glass.clear : .regular).tint(tint).interactive(interactive), in: shape)
    }

    /// A pane in the content layer. It is a frosted material rather than Liquid Glass, so the glass
    /// controls inside it are never stacked on more glass.
    func card(radius: CGFloat = 18, padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .background(.ultraThinMaterial, in: .rect(cornerRadius: radius))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.04), .white.opacity(0.14)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(0.10), radius: 10, y: 4)
    }
}

private struct WhiteGlassHead: View {
    var width: CGFloat
    var height: CGFloat
    var lifted = false
    var held = false

    var body: some View {
        Color.clear
            .frame(width: width, height: height)
            .liquidGlass(Capsule(), tint: .white.opacity(held ? 0.05 : 0.55), interactive: true, clear: held)
            .overlay { Capsule().fill(.white.opacity(held ? 0.04 : 0.66)).allowsHitTesting(false) }
            .overlay { Capsule().strokeBorder(.white.opacity(held ? 0.6 : 0.9), lineWidth: held ? 1.2 : 0.8).allowsHitTesting(false) }
            .shadow(color: .black.opacity(held ? 0.20 : 0.26), radius: held ? 9 : (lifted ? 7 : 4), y: held ? 3 : (lifted ? 2 : 1.5))
            .scaleEffect(held ? 1.18 : (lifted ? 1.08 : 1))
            .animation(.spring(response: 0.26, dampingFraction: 0.72), value: held)
    }
}

struct GlassSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double
    var label: String
    @State private var hovering = false
    @State private var dragging = false
    @Environment(\.isEnabled) private var enabled

    private let headWidth: CGFloat = 32
    private let headHeight: CGFloat = 22
    private let trackHeight: CGFloat = 18

    private var span: Double { max(range.upperBound - range.lowerBound, .ulpOfOne) }
    private var fraction: Double { min(1, max(0, (value - range.lowerBound) / span)) }
    private var divisions: Int {
        let count = Int((span / step).rounded())
        return (2...20).contains(count) ? count : 10
    }

    var body: some View {
        GeometryReader { bounds in
            let travel = max(1, bounds.size.width - headWidth)
            let x = travel * CGFloat(fraction)
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.10)).frame(height: trackHeight)
                Capsule().fill(Color.accentColor.opacity(enabled ? 0.9 : 0.3))
                    .frame(width: x + headWidth / 2, height: trackHeight)
                ForEach(1..<divisions, id: \.self) { index in
                    Capsule().fill(.primary.opacity(0.25))
                        .frame(width: 2, height: 8)
                        .offset(x: headWidth / 2 + travel * CGFloat(index) / CGFloat(divisions) - 1)
                }
                WhiteGlassHead(width: headWidth, height: headHeight, lifted: dragging || (hovering && enabled), held: dragging)
                    .offset(x: x)
                    .allowsHitTesting(false)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        dragging = true
                        set(range.lowerBound + span * Double((drag.location.x - headWidth / 2) / travel))
                    }
                    .onEnded { _ in dragging = false }
            )
        }
        .frame(minWidth: 140, maxWidth: 320)
        .frame(height: 26)
        .onHover { hovering = $0 }
        .animation(.spring(response: 0.25, dampingFraction: 0.72), value: dragging)
        .opacity(enabled ? 1 : 0.6)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int(value))")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: set(value + step)
            case .decrement: set(value - step)
            @unknown default: break
            }
        }
    }

    private func set(_ raw: Double) {
        guard enabled else { return }
        let snapped = range.lowerBound + ((raw - range.lowerBound) / step).rounded() * step
        let next = min(range.upperBound, max(range.lowerBound, snapped))
        if next != value { value = next }
    }
}

extension GlassSlider {
    init(_ label: String, value: Binding<Int>, in range: ClosedRange<Int>, step: Int = 1) {
        self.init(value: Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0) }),
                  range: Double(range.lowerBound)...Double(range.upperBound), step: Double(step), label: label)
    }
}

struct GlassSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) { configuration.label }
            Spacer(minLength: 10)
            GlassSwitch(isOn: configuration.$isOn)
        }
    }
}

private struct GlassSwitch: View {
    @Binding var isOn: Bool
    @State private var pressed = false
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    private let trackWidth: CGFloat = 44
    private let trackHeight: CGFloat = 26
    private let inset: CGFloat = 3

    var body: some View {
        let headWidth: CGFloat = pressed ? 31 : 26
        ZStack(alignment: .leading) {
            Capsule().fill(isOn ? Color.accentColor : Color.primary.opacity(0.18))
                .overlay { Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1) }
            WhiteGlassHead(width: headWidth, height: trackHeight - inset * 2,
                           lifted: pressed || (hovering && enabled), held: pressed)
                .offset(x: isOn ? trackWidth - headWidth - inset : inset)
        }
        .frame(width: trackWidth, height: trackHeight)
        .contentShape(Capsule())
        .opacity(enabled ? 1 : 0.5)
        .animation(.spring(response: 0.32, dampingFraction: 0.7), value: isOn)
        .animation(.spring(response: 0.22, dampingFraction: 0.75), value: pressed)
        .onHover { hovering = $0 }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in if enabled { pressed = true } }
                .onEnded { drag in
                    pressed = false
                    guard enabled else { return }
                    if abs(drag.translation.width) < 4 { isOn.toggle() } else { isOn = drag.location.x > trackWidth / 2 }
                }
        )
        .accessibilityElement()
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAction { if enabled { isOn.toggle() } }
    }
}

struct GlassButtonStyle2: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        Content(configuration: configuration, prominent: prominent)
    }

    private struct Content: View {
        let configuration: ButtonStyleConfiguration
        let prominent: Bool
        @State private var hovered = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(prominent ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .padding(.horizontal, 14)
                .frame(minHeight: 30)
                .contentShape(Capsule())
                .liquidGlass(Capsule(), tint: prominent ? Color.accentColor.opacity(0.9)
                             : .primary.opacity(hovered ? 0.12 : 0.04), interactive: true)
                .opacity(enabled ? 1 : 0.4)
                .scaleEffect(configuration.isPressed ? 0.95 : (hovered && enabled ? 1.03 : 1))
                .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.15), value: hovered)
                .onHover { hovered = $0 }
        }
    }
}

extension ButtonStyle where Self == GlassButtonStyle2 {
    static var pill: GlassButtonStyle2 { GlassButtonStyle2() }
    static var pillProminent: GlassButtonStyle2 { GlassButtonStyle2(prominent: true) }
}

/// A round glass button holding one symbol.
struct GlassIconButton: View {
    let title: String
    let symbol: String
    var size: CGFloat = 30
    let action: () -> Void

    init(_ title: String, _ symbol: String, size: CGFloat = 30, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.42, weight: .semibold))
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .liquidGlass(Circle(), interactive: true)
        .help(title)
        .accessibilityLabel(title)
    }
}

struct GlassSegments<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(Value, String)]
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, label in
                let on = value == selection
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) { selection = value }
                } label: {
                    Text(label)
                        .font(.system(size: 12, weight: on ? .semibold : .medium))
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundStyle(on ? AnyShapeStyle(.black) : AnyShapeStyle(.primary))
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, minHeight: 24)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .background {
                    if on {
                        Capsule().fill(.white.opacity(0.95))
                            .shadow(color: .black.opacity(0.22), radius: 3, y: 1.5)
                            .matchedGeometryEffect(id: "pill", in: pill)
                    }
                }
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .liquidGlass(Capsule(), clear: true)
        .frame(maxWidth: 420)
    }
}

/// A glass capsule that opens a menu of choices.
struct GlassMenu<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(Value, String)]

    var body: some View {
        Menu {
            ForEach(options, id: \.0) { value, label in
                Toggle(label, isOn: Binding(get: { selection == value }, set: { if $0 { selection = value } }))
            }
        } label: {
            HStack(spacing: 6) {
                Text(options.first { $0.0 == selection }?.1 ?? "Choose").lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 12)
            .frame(height: 26)
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .liquidGlass(Capsule(), interactive: true)
        .fixedSize()
    }
}

struct GlassField: View {
    let prompt: String
    @Binding var text: String
    var symbol: String?

    var body: some View {
        HStack(spacing: 8) {
            if let symbol { Image(systemName: symbol).foregroundStyle(.secondary) }
            TextField(prompt, text: $text).textFieldStyle(.plain).font(.system(size: 13))
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(.primary.opacity(0.07), in: Capsule())
        .overlay { Capsule().strokeBorder(.primary.opacity(0.10)).allowsHitTesting(false) }
    }
}

/// The window's own background: the desktop through a blur, washed with a soft tint, so the glass has
/// something to refract.
struct Backdrop: View {
    @AppStorage("tint") private var tint = Tint.graphite
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            WindowBlur()
            MeshGradient(width: 3, height: 3, points: [
                [0, 0], [0.5, 0], [1, 0],
                [0, 0.5], [0.6, 0.4], [1, 0.5],
                [0, 1], [0.5, 1], [1, 1],
            ], colors: tint.colors)
            .opacity(scheme == .dark ? 0.30 : 0.26)
        }
        .ignoresSafeArea()
    }
}

enum Tint: String, CaseIterable {
    case graphite, ocean, aurora, sunset

    var colors: [Color] {
        switch self {
        case .ocean: [.blue, .clear, .teal, .clear, .indigo, .clear, .cyan, .clear, .blue]
        case .aurora: [.green, .clear, .purple, .clear, .teal, .clear, .indigo, .clear, .mint]
        case .sunset: [.orange, .clear, .pink, .clear, .red, .clear, .purple, .clear, .orange]
        case .graphite: [.gray, .clear, .clear, .clear, .gray, .clear, .clear, .clear, .gray]
        }
    }
}

private struct WindowBlur: NSViewRepresentable {
    final class Blur: NSVisualEffectView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.isOpaque = false
            window.backgroundColor = .clear
            window.titlebarAppearsTransparent = true
        }
    }

    func makeNSView(context: Context) -> Blur {
        let view = Blur(frame: .zero)
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: Blur, context: Context) {}
}
