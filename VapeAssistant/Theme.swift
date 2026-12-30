import SwiftUI
import UIKit

// MARK: - Couleurs

/// Couleurs de l'interface. Tout reste ardoise, comme l'icône :
/// la seule couleur vive est celle du liquide.
enum Theme {
    static let ground = dynamic(0xE3EAED, 0x161B1E)
    static let surface = dynamic(0xF7F9FA, 0x20272B)
    static let ink = dynamic(0x1B2226, 0xEDF2F4)
    static let onInk = dynamic(0xF7F9FA, 0x1B2226)
    static let muted = dynamic(0x55646D, 0x9DAEB7)
    static let line = dynamic(0xCFD8DC, 0x3A454B)
    static let accent = dynamic(0x44606F, 0x8FAEBF)
    static let bar = dynamic(0x5F7C8F, 0x7F9DAF)
    static let warning = dynamic(0x9A4A06, 0xF0AE5C)
    static let barOver = dynamic(0xB4540A, 0xE39A45)
    
    /// Couleurs fixes de l'écran de bienvenue, reprises de l'icône.
    static let iconDark = Color(hex: 0x1B2226)
    static let iconLiquid = Color(hex: 0x7E97A8)
    
    /// Liquide inconnu dans le tank.
    static let unknownLiquid = Color(hex: 0x4F6B7D)
    
    static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(UIColor(hex: hex))
    }
}

// MARK: - Boutons

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.onInk)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, 12)
            .background(Theme.ink, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(Theme.ink)
            .frame(minHeight: 52)
            .padding(.horizontal, 18)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.line, lineWidth: 1)
            )
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

// MARK: - Listes et formulaires

struct ThemedList<Content: View>: View {
    @ViewBuilder let content: () -> Content
    
    var body: some View {
        List {
            Group(content: content)
                .listRowBackground(Theme.surface)
        }
        .scrollContentBackground(.hidden)
        .tint(Theme.accent)
        .background(Theme.ground.ignoresSafeArea())
    }
}

struct ThemedForm<Content: View>: View {
    @ViewBuilder let content: () -> Content
    
    var body: some View {
        Form {
            Group(content: content)
                .listRowBackground(Theme.surface)
        }
        .scrollContentBackground(.hidden)
        .tint(Theme.accent)
        .background(Theme.ground.ignoresSafeArea())
    }
}

/// Ligne « intitulé, valeur » utilisée sur l'accueil et le suivi.
struct FactRow: View {
    let title: String
    let value: String
    var valueColor: Color = Theme.ink
    var showsChevron = false
    @Environment(\.dynamicTypeSize) private var typeSize
    
    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 12))
        
        HStack(spacing: 8) {
            layout {
                Text(title)
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(value)
                    .fontWeight(.semibold)
                    .foregroundStyle(valueColor)
                    .multilineTextAlignment(isLarge ? .leading : .trailing)
            }
            .padding(.vertical, isLarge ? 10 : 0)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
            }
        }
        .font(.subheadline)
        .frame(minHeight: 46)
        .contentShape(Rectangle())
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.line).frame(height: 1)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Formes dessinées

/// Surface du liquide : la vague de l'icône.
struct LiquidWave: Shape {
    var phase: Double
    var amplitude: CGFloat = 6
    /// `true` pour le remplissage, `false` pour la ligne seule.
    var closed: Bool
    
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let wavelength = max(rect.width / 2, 1)
        for x in stride(from: rect.minX - 4, through: rect.maxX + 4, by: 4) {
            let y = rect.minY + amplitude * CGFloat(sin(Double(x / wavelength) * 2 * .pi + phase))
            if x == rect.minX - 4 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        if closed {
            path.addLine(to: CGPoint(x: rect.maxX + 8, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX - 8, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}

/// Liquide animé, immobile si « Réduire les animations » est actif.
struct LiquidFill: View {
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let period = 9.0
            let time = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period)
            let phase = reduceMotion ? 0 : time / period * 2 * .pi
            ZStack {
                LiquidWave(phase: phase, closed: true).fill(color)
                LiquidWave(phase: phase, closed: false).stroke(.white, lineWidth: 3)
            }
        }
        .accessibilityHidden(true)
    }
}

struct VialShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var body = Path()
        body.move(to: CGPoint(x: w * 0.32, y: 0))
        body.addLine(to: CGPoint(x: w * 0.68, y: 0))
        body.addLine(to: CGPoint(x: w * 0.68, y: h * 0.17))
        body.addLine(to: CGPoint(x: w, y: h * 0.32))
        body.addLine(to: CGPoint(x: w, y: h * 0.9))
        body.addQuadCurve(to: CGPoint(x: w * 0.8, y: h), control: CGPoint(x: w, y: h))
        body.addLine(to: CGPoint(x: w * 0.2, y: h))
        body.addQuadCurve(to: CGPoint(x: 0, y: h * 0.9), control: CGPoint(x: 0, y: h))
        body.addLine(to: CGPoint(x: 0, y: h * 0.32))
        body.addLine(to: CGPoint(x: w * 0.32, y: h * 0.17))
        body.closeSubpath()
        return body.offsetBy(dx: rect.minX, dy: rect.minY)
    }
}

struct CoilGlyph: View {
    var body: some View {
        ZStack {
            HStack(spacing: 5) {
                Capsule().frame(width: 1.6)
                Capsule().frame(width: 1.6)
            }
            RoundedRectangle(cornerRadius: 2.5)
                .fill(Theme.ground)
                .overlay(RoundedRectangle(cornerRadius: 2.5).strokeBorder(Theme.bar, lineWidth: 1.6))
                .frame(height: 17)
            VStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { _ in Capsule().frame(width: 7, height: 1.4) }
            }
        }
        .foregroundStyle(Theme.bar)
        .frame(width: 14, height: 25)
    }
}

struct BoxGlyph: View {
    var body: some View {
        Image(systemName: "shippingbox")
            .font(.system(size: 20))
            .foregroundStyle(Theme.bar)
            .frame(height: 25)
    }
}

/// Répète un dessin par unité en stock, jusqu'à six.
struct StockGlyphs<Glyph: View>: View {
    let count: Int
    @ViewBuilder let glyph: () -> Glyph
    
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<min(max(count, 0), 6), id: \.self) { _ in glyph() }
        }
        .accessibilityHidden(true)
    }
}
