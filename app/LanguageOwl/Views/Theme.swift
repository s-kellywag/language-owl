import SwiftUI
import UIKit

/// "Neon": the one place that holds the design tokens (a dark night sky, neon accents, a drawn wave).
/// No system colors, no `Color.accentColor`, no `.roundedBorder`: every screen draws from here.
extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: 1)
    }
}

enum Theme {
    static let night = Color(hex: 0x0B0620)
    static let night2 = Color(hex: 0x150A33)
    static let surface = Color(hex: 0x1D1242)
    static let raised = Color(hex: 0x2A1A5C)
    static let line = Color(hex: 0x3A2A78)      // decorative only (1.5:1); never the only signal
    static let ink = Color(hex: 0xF6F0FF)
    static let soft = Color(hex: 0xC9BDF0)
    static let dim = Color(hex: 0x9486C4)
    static let pink = Color(hex: 0xFF3D9A)      // primary action, active tab
    /// Pink as small text on the card face (gradient up to #2B1A63): 5.15:1 where `pink` is 4.46:1.
    static let pinkText = Color(hex: 0xFF5CAA)
    static let cyan = Color(hex: 0x22E0FF)      // first track
    static let sun = Color(hex: 0xFFD60A)       // the form being learned
    static let coco = Color(hex: 0x3DFFA2)      // "right"
    static let violet = Color(hex: 0xB78CFF)
    static let orange = Color(hex: 0xFF8A3D)    // "again" / wrong, always with an icon and a word

    static let onPink = Color(hex: 0x1A0520)    // text on a filled neon button is dark, never white
    static let onCoco = Color(hex: 0x052016)

    static let radiusTile: CGFloat = 18
    static let radiusCard: CGFloat = 22
    static let radiusButton: CGFloat = 14

    static var sky: LinearGradient {
        LinearGradient(colors: [night2, night], startPoint: .top, endPoint: .init(x: 0.5, y: 0.7))
    }
}

/// One neon colour per course track, by its place in course.tracks, the same on chips, card edges, topic tiles and bars.
enum TrackStyle {
    static let palette: [Color] = [Theme.cyan, Theme.sun, Theme.coco, Theme.pink, Theme.violet, Theme.orange]
    static func tint(_ index: Int) -> Color { palette[index % palette.count] }
    /// This colour as small text on the card face; only pink needs lightening to reach 4.5:1.
    static func cardText(_ index: Int) -> Color { tint(index) == Theme.pink ? Theme.pinkText : tint(index) }
    /// Text on a filled chip of this colour.
    static func onTint(_ index: Int) -> Color { tint(index) == Theme.pink ? Theme.onPink : Theme.night }
}

extension Course {
    func tint(_ track: String?) -> Color { TrackStyle.tint(trackIndex(track)) }
    func onTint(_ track: String?) -> Color { TrackStyle.onTint(trackIndex(track)) }
}

extension Font {
    /// The system rounded face, heavy: titles, card text, numbers and buttons.
    static func display(_ style: Font.TextStyle = .title2, _ weight: Font.Weight = .heavy) -> Font {
        .system(style, design: .rounded, weight: weight)
    }
}

// MARK: The wave

/// A wave as a drawn shape (never an image): a sine path across the rect.
struct WaveShape: Shape {
    var amplitude: CGFloat = 5
    var wavelength: CGFloat = 40
    var phase: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let midY = rect.midY
        var x: CGFloat = 0
        p.move(to: CGPoint(x: rect.minX, y: midY))
        while x <= rect.width {
            let y = midY + amplitude * sin((x / wavelength) * 2 * .pi + phase)
            p.addLine(to: CGPoint(x: rect.minX + x, y: y))
            x += 2
        }
        return p
    }
}

/// Two lines, pink over cyan. Used at most once per screen as a divider.
struct WaveDivider: View {
    var height: CGFloat = 22
    var body: some View {
        ZStack {
            WaveShape(amplitude: 5, wavelength: 40).stroke(Theme.pink, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .offset(y: -3)
            WaveShape(amplitude: 5, wavelength: 40).stroke(Theme.cyan.opacity(0.85), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .offset(y: 3)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// The weekly-minutes bar: a wave-shaped track with the filled part drawn over it.
struct WaveTrack: View {
    var fraction: Double
    var color: Color = Theme.pink
    var body: some View {
        ZStack {
            WaveShape(amplitude: 6, wavelength: 44).stroke(Theme.line, style: StrokeStyle(lineWidth: 6, lineCap: .round))
            WaveShape(amplitude: 6, wavelength: 44).trim(from: 0, to: max(0, min(1, fraction)))
                .stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
        }
        .frame(height: 20)
        .accessibilityHidden(true)
    }
}

// MARK: Layout helpers

/// Chips and chains that wrap to the next line instead of truncating.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.init(width: width.isFinite ? width : nil, height: nil))
            if x > 0, x + sz.width > width { x = 0; y += rowH + lineSpacing; rowH = 0 }
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
            maxX = max(maxX, x - spacing)
        }
        return CGSize(width: width.isFinite ? width : maxX, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.init(width: bounds.width, height: nil))
            if x > bounds.minX, x + sz.width > bounds.maxX { x = bounds.minX; y += rowH + lineSpacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: .init(width: sz.width, height: sz.height))
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
    }
}

// MARK: Surfaces

struct NightBackground: View {
    var body: some View { Theme.sky.ignoresSafeArea() }
}

extension View {
    /// The night sky behind a screen.
    func nightScreen() -> some View {
        background(NightBackground())
            .preferredColorScheme(.dark)
    }

    /// A flat tile on `surface`.
    func tile(radius: CGFloat = Theme.radiusTile, edge: Color? = nil, glow: Bool = false) -> some View {
        padding(14)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(edge ?? Theme.line, lineWidth: edge == nil ? 1 : 2))
            .shadow(color: glow ? (edge ?? .clear).opacity(0.55) : .clear, radius: glow ? 12 : 0)
    }
}

struct Chip: View {
    let text: String
    var color: Color = Theme.cyan
    var filled = false
    var onFill: Color = Theme.night
    var uppercase = true
    @Environment(\.dynamicTypeSize) private var typeSize
    /// A capsule breaks long wrapped text, so wrapped chips become a rounded rectangle.
    private var wraps: Bool { typeSize.isAccessibilitySize || text.count > 26 }
    var body: some View {
        let shape = AnyShape(wraps ? AnyShape(RoundedRectangle(cornerRadius: 14)) : AnyShape(Capsule()))
        Text(text)
            .font(.system(.caption, design: .rounded, weight: .bold))
            .textCase(uppercase ? .uppercase : nil)
            .tracking(uppercase ? 0.6 : 0)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 10).padding(.vertical, wraps ? 6 : 4)
            .foregroundColor(filled ? onFill : color)
            .background(filled ? color : .clear, in: shape)
            .overlay(shape.stroke(filled ? .clear : color, lineWidth: 1.5))
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct TrackTag: View {
    let text: String
    var color: Color = Theme.cyan
    var body: some View { Chip(text: text, color: color) }
}

// MARK: Buttons

struct NeonButtonStyle: ButtonStyle {
    enum Kind { case primary, fill(Color, Color), outline(Color), quiet }
    var kind: Kind = .primary
    var glow = false
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        let (bg, fg, edge): (Color, Color, Color) = {
            switch kind {
            case .primary: return (Theme.pink, Theme.onPink, Theme.pink)
            case .fill(let c, let t): return (c, t, c)
            case .outline(let c): return (Theme.surface, c, c)
            case .quiet: return (Theme.surface, Theme.ink, Theme.line)
            }
        }()
        configuration.label
            .font(.system(compact ? .subheadline : .body, design: .rounded, weight: .bold))
            .multilineTextAlignment(.center)
            .foregroundColor(fg)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(bg, in: RoundedRectangle(cornerRadius: Theme.radiusButton))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusButton).stroke(edge, lineWidth: 1.5))
            .shadow(color: glow ? Theme.pink.opacity(0.6) : .clear, radius: glow ? 12 : 0)
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

extension ButtonStyle where Self == NeonButtonStyle {
    static var neon: NeonButtonStyle { NeonButtonStyle() }
    static var neonQuiet: NeonButtonStyle { NeonButtonStyle(kind: .quiet) }
    static func neon(_ kind: NeonButtonStyle.Kind, glow: Bool = false, compact: Bool = false) -> NeonButtonStyle {
        NeonButtonStyle(kind: kind, glow: glow, compact: compact)
    }
}

/// Kept for older call sites: the wide button is the neon button.
struct WideButtonStyle: ButtonStyle {
    var prominent = true
    func makeBody(configuration: Configuration) -> some View {
        NeonButtonStyle(kind: prominent ? .primary : .quiet).makeBody(configuration: configuration)
    }
}

// MARK: Text input

/// Our own field: `surface` fill, a hairline that turns pink when focused. No `.roundedBorder`.
struct NeonFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .font(.system(.body, design: .rounded, weight: .semibold))
            .foregroundColor(Theme.ink)
            .padding(12)
            .frame(minHeight: 44)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.line, lineWidth: 1.5))
    }
}

/// A label above a wrapping field, so the prompt never truncates at large text sizes.
struct LabeledField: View {
    let label: String
    @Binding var text: String
    var onFocus: ((Bool) -> Void)?
    @FocusState private var focused: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.subheadline).foregroundColor(Theme.soft).fixedSize(horizontal: false, vertical: true)
            TextField("Answer", text: $text, axis: .vertical)
                .textFieldStyle(NeonFieldStyle())
                .textInputAutocapitalization(.sentences)
                .autocorrectionDisabled()
                .tint(Theme.pink)
                .focused($focused)
                .id("fieldInput")
                .onChange(of: focused) { onFocus?($0) }
                .accessibilityLabel(label)
        }
    }
}

// MARK: Keyboard

enum Keyboard {
    static func hide() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

/// A "Done" button in a solid bar sitting on top of the keyboard. The system keyboard toolbar is translucent and
/// let the button underneath show through, so this bar is drawn by the app on `raised`.
/// Attach once per screen or sheet that has typing.
struct KeyboardDoneBar: ViewModifier {
    var info: String?
    @State private var up = false
    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in up = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in up = false }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if up {
                    HStack {
                        if let info { Text(info).font(.footnote).foregroundColor(Theme.soft).lineLimit(2) }
                        Spacer()
                        Button("Done") { Keyboard.hide() }
                            .font(.system(.body, design: .rounded, weight: .bold))
                            .foregroundColor(Theme.pink)
                            .frame(minWidth: 60, minHeight: 44)
                            .accessibilityLabel("Done, hide the keyboard")
                    }
                    .padding(.horizontal, 16)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)   // a bar, not content: it must not eat the screen at the largest size
                    .background(Theme.raised)
                    .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
                }
            }
    }
}

extension View {
    func keyboardDone(_ info: String? = nil) -> some View { modifier(KeyboardDoneBar(info: info)) }
}

/// While a field is focused, scrolls the view with the given id to `anchor` once the keyboard is up, so the field and
/// the text it relates to sit above the keyboard and the Done bar. Apply it inside the ScrollView's content.
struct ScrollIntoViewWithKeyboard: ViewModifier {
    let id: String
    let isFocused: Bool
    var anchor: UnitPoint = .top

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content
                .onChange(of: isFocused) { f in if f { go(proxy) } }
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                    if isFocused { go(proxy) }
                }
        }
    }

    private func go(_ proxy: ScrollViewProxy) {
        for delay in [0.2, 0.6] {   // again after the keyboard and Done bar have settled
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { withAnimation { proxy.scrollTo(id, anchor: anchor) } }
        }
    }
}

extension View {
    func scrollsIntoViewWithKeyboard(id: String, isFocused: Bool, anchor: UnitPoint = .top) -> some View {
        modifier(ScrollIntoViewWithKeyboard(id: id, isFocused: isFocused, anchor: anchor))
    }
}

/// Tap anywhere outside a text input to hide the keyboard. One recognizer on the window: it never fires for
/// touches on text inputs or controls, and it never cancels them, so buttons keep working.
final class OutsideTapDismisser: NSObject, UIGestureRecognizerDelegate {
    static let shared = OutsideTapDismisser()
    private weak var installedOn: UIWindow?

    func install() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let window = scenes.flatMap(\.windows).first(where: { $0.isKeyWindow }) ?? scenes.first?.windows.first,
              installedOn !== window else { return }
        let g = UITapGestureRecognizer(target: self, action: #selector(tapped))
        g.cancelsTouchesInView = false
        g.delegate = self
        window.addGestureRecognizer(g)
        installedOn = window
    }

    @objc private func tapped() { Keyboard.hide() }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var v: UIView? = touch.view
        while let view = v {
            if view is UITextField || view is UITextView || view is UIControl { return false }
            v = view.superview
        }
        return true
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}

// MARK: System bars

enum Appearance {
    static func install() {
        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = UIColor(red: 20/255, green: 10/255, blue: 48/255, alpha: 0.96)
        tab.shadowColor = UIColor(Theme.line)
        let pink = UIColor(Theme.pink), dim = UIColor(Theme.dim)
        for item in [tab.stackedLayoutAppearance, tab.inlineLayoutAppearance, tab.compactInlineLayoutAppearance] {
            item.normal.iconColor = dim
            item.normal.titleTextAttributes = [.foregroundColor: dim]
            item.selected.iconColor = pink
            item.selected.titleTextAttributes = [.foregroundColor: pink]
        }
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab

        let nav = UINavigationBarAppearance()
        nav.configureWithTransparentBackground()
        let base = UIFont.systemFont(ofSize: 17, weight: .heavy)
        let rounded = base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: 17) } ?? base
        nav.titleTextAttributes = [.foregroundColor: UIColor(Theme.ink), .font: rounded]
        let scrolled = UINavigationBarAppearance()
        scrolled.configureWithOpaqueBackground()
        scrolled.backgroundColor = UIColor(Theme.night2)
        scrolled.shadowColor = UIColor(Theme.line)
        scrolled.titleTextAttributes = nav.titleTextAttributes
        UINavigationBar.appearance().standardAppearance = scrolled
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = scrolled
    }
}
