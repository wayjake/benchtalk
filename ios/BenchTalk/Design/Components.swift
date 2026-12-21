import SwiftUI

// The shared pieces every screen is built from. Stock SwiftUI where the build
// notes say stock; these are the few views of our own.

// MARK: Elevation

/// Two ink shadows per level, native only (the web keeps its outline ring).
/// 0: none. 1: cards and raised buttons. 2: floating bars. 3: menus and sheets.
struct Elevation: ViewModifier {
    let level: Int

    func body(content: Content) -> some View {
        let (near, far): ((Double, CGFloat, CGFloat), (Double, CGFloat, CGFloat)) = switch level {
        case 2: ((0.06, 3, 2), (0.14, 16, 14))
        case 3: ((0.08, 6, 4), (0.24, 32, 28))
        default: ((0.05, 1, 1), (0.07, 8, 6))
        }
        if level == 0 {
            content
        } else {
            content
                .shadow(color: Palette.ink.opacity(near.0), radius: near.1, y: near.2)
                .shadow(color: Palette.ink.opacity(far.0), radius: far.1, y: far.2)
        }
    }
}

extension View {
    /// Shadows cast by everything in the view, text included. In anything that
    /// scrolls, use `raised(_:in:)` instead.
    func elevation(_ level: Int = 1) -> some View { modifier(Elevation(level: level)) }

    /// A filled background that casts the level's shadows from its shape
    /// alone. Looks the same as `.background(fill, in: shape).elevation()`,
    /// but a shadow from a shape is cheap to draw, where one from the whole
    /// view (text, pictures) is worked out again every frame while a list
    /// scrolls, which made long lists stutter.
    func raised<S: Shape>(_ fill: Color, in shape: S, level: Int = 1) -> some View {
        background { shape.fill(fill).elevation(level) }
    }
}

// MARK: Buttons

/// The one main action on a screen: primary fill, white label.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.btBodyStrong)
            .multilineTextAlignment(.center)
            .foregroundStyle(Palette.onPrimary)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 16)
            .background {
                RoundedRectangle(cornerRadius: 14)
                    .fill(configuration.isPressed ? Palette.primaryHover : Palette.primary)
                    .shadow(color: Palette.primary.opacity(isEnabled ? 0.45 : 0), radius: 10, y: 8)
            }
            .opacity(isEnabled ? 1 : 0.55)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// A second choice: white, raised.
struct RaisedButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.btBodyStrong)
            .multilineTextAlignment(.center)
            .foregroundStyle(Palette.ink)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 16)
            .raised(Palette.surface, in: .rect(cornerRadius: 14))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// A text action: primary label, no fill, still 44pt tall.
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.btBodyStrong)
            .multilineTextAlignment(.center)
            .foregroundStyle(Palette.primary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// An action that can't be undone (Delete account): danger fill, white label.
struct DangerButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.btBodyStrong)
            .multilineTextAlignment(.center)
            .foregroundStyle(Palette.onPrimary)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 16)
            .background(Palette.danger, in: .rect(cornerRadius: 14))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.55)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle { static var btPrimary: Self { .init() } }
extension ButtonStyle where Self == DangerButtonStyle { static var btDanger: Self { .init() } }
extension ButtonStyle where Self == RaisedButtonStyle { static var btRaised: Self { .init() } }
extension ButtonStyle where Self == QuietButtonStyle { static var btQuiet: Self { .init() } }

/// A button label that swaps to a spinner while its action runs.
struct BusyLabel: View {
    let title: String
    let busy: Bool

    var body: some View {
        ZStack {
            Text(title).opacity(busy ? 0 : 1)
            if busy { ProgressView().tint(Palette.onPrimary) }
        }
        .accessibilityLabel(busy ? "\(title), working" : title)
    }
}

// MARK: Cards

/// White, 20pt corners, raised: sections and rows. Not List .insetGrouped,
/// whose row backgrounds can't carry the shadows.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .raised(Palette.surface, in: .rect(cornerRadius: 20))
    }
}

// MARK: Fields

/// An input's frame: 3:1 `field` border, as on the web.
struct FieldFrame: ViewModifier {
    var focused = false

    func body(content: Content) -> some View {
        content
            .font(.btBody)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 50)
            .background(Palette.surface, in: .rect(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(focused ? Palette.primary : Palette.field, lineWidth: focused ? 2 : 1)
            }
    }
}

extension View {
    func fieldFrame(focused: Bool = false) -> some View { modifier(FieldFrame(focused: focused)) }
}

/// An error in words and an icon, never colour alone.
struct ErrorBanner: View {
    let message: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.circle")
            Text(message).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.btLabel)
        .foregroundStyle(Palette.danger)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Palette.dangerSoft, in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isStaticText)
    }
}

/// A small word on a tint: "Owner", "Up to date". Always a word, never colour alone.
struct Chip: View {
    enum Tone { case neutral, primary, success, warning, danger }
    let text: String
    var tone: Tone = .neutral
    var systemImage: String?

    var body: some View {
        let (ink, fill): (Color, Color) = switch tone {
        case .neutral: (Palette.muted, Palette.surface2)
        case .primary: (Palette.primaryInk, Palette.primarySoft)
        case .success: (Palette.success, Palette.successSoft)
        case .warning: (Palette.warning, Palette.warningSoft)
        case .danger: (Palette.danger, Palette.dangerSoft)
        }
        HStack(spacing: 4) {
            if let systemImage { Image(systemName: systemImage).imageScale(.small) }
            Text(text)
        }
        .font(.btCaption)
        .foregroundStyle(ink)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .glassEffect(.regular.tint(fill.opacity(0.8)), in: .capsule)
    }
}

/// A small action in a row (a parent's Invite, a family's Message): a pill, still 44pt tall to tap.
struct PillButtonStyle: ButtonStyle {
    var primary = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.btLabel)
            .foregroundStyle(primary ? Palette.onPrimary : Palette.primaryInk)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(primary ? Palette.primary : Palette.primarySoft, in: .capsule)
            .padding(.vertical, 4)
            .contentShape(.rect)
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.55)
    }
}

// MARK: Brand

/// The logo tile and the Barlow wordmark, "Bench" in ink, "Talk" in primary.
struct Lockup: View {
    var tile: CGFloat = 40

    var body: some View {
        HStack(spacing: 8) {
            Image("BrandMark")
                .resizable()
                .frame(width: tile, height: tile)
            Text("Bench").foregroundStyle(Palette.ink) + Text("Talk").foregroundStyle(Palette.primary)
        }
        .font(.btWordmark(tile * 0.56))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("BenchTalk")
    }
}

// MARK: Grounds

/// Behind the sign-in screens: a soft blue top fading to white.
struct EntryGround: View {
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: Palette.groundEntry, location: 0),
                .init(color: Palette.groundEntryMid, location: 0.4),
                .init(color: Palette.surface, location: 0.75),
            ],
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}

/// Behind a tab's screen: blue at the top to canvas by 520pt; cards are white on it.
struct ScreenGround: View {
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [Palette.groundTop, Palette.canvas], startPoint: .top, endPoint: .bottom)
                .frame(height: 520)
            Palette.canvas
        }
        .ignoresSafeArea()
    }
}

// MARK: Avatars

/// Initials on a tile, for a team or a person.
struct InitialsTile: View {
    let name: String
    var round = false
    var size: CGFloat = 44

    var initials: String {
        let words = name.split(separator: " ").filter { $0.first?.isLetter == true }
        return String(words.prefix(2).compactMap(\.first)).uppercased()
    }

    var body: some View {
        Text(initials)
            .font(size < 40 ? .btCaption : .btLabel)
            .foregroundStyle(round ? Palette.onPrimary : Palette.primaryInk)
            .frame(width: size, height: size)
            .background {
                if round {
                    Circle().fill(LinearGradient(colors: [Palette.pitch, Palette.pitchDark], startPoint: .topLeading, endPoint: .bottomTrailing))
                } else {
                    RoundedRectangle(cornerRadius: size * 0.27).fill(Palette.primarySoft)
                }
            }
            .accessibilityHidden(true)
    }
}

// MARK: Entry screens

/// A sign-in screen's scroll: the content at the top, a footer at the bottom
/// when there's room, and both scroll when there isn't. The footer is part of
/// the content, not a bottom inset, so it never rides up over the form with
/// the keyboard.
struct EntryScroll<Content: View, Footer: View>: View {
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    content
                    Spacer(minLength: 32)
                    footer
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
                .frame(minHeight: proxy.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(EntryGround())
    }
}
