import SwiftUI
import UIKit

/// Заливка цветных плиток-значков в приложении и виджетах: оттенок плотнее исходного,
/// чтобы белый рисунок на нём читался
enum TileFill {
    static func gradient(_ color: Color) -> LinearGradient {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
            .getRed(&r, green: &g, blue: &b, alpha: &a)
        let top = deep(Double(r), Double(g), Double(b))
        return LinearGradient(colors: [Color(red: top.r, green: top.g, blue: top.b),
                                       Color(red: top.r * 0.76, green: top.g * 0.76, blue: top.b * 0.76)],
                              startPoint: .top, endPoint: .bottom)
    }

    /// Добавляет насыщенность и темнит, пока белое на цвете не станет заметным
    static func deep(_ r: Double, _ g: Double, _ b: Double) -> (r: Double, g: Double, b: Double) {
        let grey = (r + g + b) / 3
        let boost = max(r, g, b) - min(r, g, b) < 0.12 ? 1 : 1.5
        func vivid(_ v: Double) -> Double { min(1, max(0, grey + (v - grey) * boost)) }
        var c = (r: vivid(r), g: vivid(g), b: vivid(b))
        while contrastWithWhite(c) < 2.4 { c = (c.r * 0.97, c.g * 0.97, c.b * 0.97) }
        return c
    }

    static func contrastWithWhite(_ c: (r: Double, g: Double, b: Double)) -> Double {
        func f(_ x: Double) -> Double { x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        return 1.05 / (0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b) + 0.05)
    }
}
