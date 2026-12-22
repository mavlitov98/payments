import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Данные

struct SnapEntry: TimelineEntry {
    let date: Date
    let snap: WidgetSnapshot?
}

struct SnapProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapEntry { SnapEntry(date: .now, snap: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (SnapEntry) -> Void) {
        completion(SnapEntry(date: .now, snap: context.isPreview ? (SharedStore.loadSnapshot() ?? .sample) : SharedStore.loadSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapEntry>) -> Void) {
        let snap = SharedStore.loadSnapshot()
        let cal = Calendar.current
        var entries = [SnapEntry(date: .now, snap: snap)]
        let today = cal.startOfDay(for: .now)
        for d in 1...3 {
            if let day = cal.date(byAdding: .day, value: d, to: today) {
                entries.append(SnapEntry(date: day, snap: snap))
            }
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

// MARK: - Кнопка «Оплачено»

struct MarkPaidIntent: AppIntent {
    static var title: LocalizedStringResource = "Отметить оплаченным"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Платёж") var id: String

    init() {}
    init(id: String) { self.id = id }

    func perform() async throws -> some IntentResult {
        SharedStore.markPaid(id)
        return .result()
    }
}

/// Стрелки месяцев в большом виджете «Предстоящие»
struct ShiftMonthIntent: AppIntent {
    static var title: LocalizedStringResource = "Другой месяц"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Сдвиг") var delta: Int

    init() {}
    init(delta: Int) { self.delta = delta }

    func perform() async throws -> some IntentResult {
        let base = UpcomingMonths.base(SharedStore.loadSnapshot(), now: .now)
        let cur = UpcomingMonths.shown(base: base)
        SharedStore.shownPeriod = min(WPeriod.add(base, UpcomingMonths.maxAhead), max(base, WPeriod.add(cur, delta)))
        return .result()
    }
}

enum UpcomingMonths {
    static let maxAhead = 5

    /// Текущий месяц: по календарю, но не раньше месяца снимка
    static func base(_ s: WidgetSnapshot?, now: Date) -> Int {
        max(WPeriod.of(now), s?.period ?? 0)
    }

    /// Выбранный стрелками месяц в пределах окна
    static func shown(base: Int) -> Int {
        let p = SharedStore.shownPeriod
        return p < base ? base : min(p, WPeriod.add(base, maxAhead))
    }

    /// Платежи месяца p: в текущем ещё и просроченные
    static func items(_ s: WidgetSnapshot, _ p: Int, base: Int) -> [WPayment] {
        s.payments.filter { p == base ? ($0.period == p || ($0.overdue || $0.period < base) && !$0.paid) : $0.period == p && !$0.overdue }
    }
}

// MARK: - Оформление

/// Цвета виджета с учётом темы и режима (цвет, прозрачный, тонированный)
struct Pal {
    let theme: WTheme
    let full: Bool

    init(_ snap: WidgetSnapshot?, _ mode: WidgetRenderingMode) {
        theme = WTheme.of(snap?.theme ?? "midnight")
        full = mode == .fullColor
    }

    var fg: Color { full ? .white : .primary }
    var sub: Color { full ? .white.opacity(0.6) : .secondary }
    var accent: Color { full ? Color(rgb: theme.accent) : .primary }
    var onAccent: Color { full && !theme.accentIsLight ? .white : .black }
    var pos: Color { full ? Color(rgb: 0x7EE2A0) : .primary }
    var neg: Color { full ? Color(rgb: 0xFFC266) : .primary }
    var warn: Color { full ? Color(rgb: 0xFF9F0A) : .primary }
    var red: Color { full ? Color(rgb: 0xFF5A5F) : .primary }
    var glass: Color { full ? (theme.oled ? Color(rgb: 0x1C1C20) : .white.opacity(0.12)) : .white.opacity(0.16) }
    var track: Color { full ? .white.opacity(0.14) : .white.opacity(0.2) }
    var done: Color { full ? Color(rgb: 0x30D158) : .white.opacity(0.2) }
}

struct ThemeBackground: View {
    let theme: WTheme

    var body: some View {
        ZStack {
            Color(rgb: theme.bg)
            if theme.glows.count >= 2 {
                GeometryReader { g in
                    Circle().fill(Color(rgb: theme.glows[0].0))
                        .frame(width: 190, height: 190)
                        .blur(radius: 44)
                        .opacity(theme.glows[0].1)
                        .position(x: 20, y: 10)
                    Circle().fill(Color(rgb: theme.glows[1].0))
                        .frame(width: 190, height: 190)
                        .blur(radius: 44)
                        .opacity(theme.glows[1].1)
                        .position(x: g.size.width - 10, y: g.size.height)
                }
            }
        }
    }
}

extension View {
    func themed(_ snap: WidgetSnapshot?) -> some View {
        containerBackground(for: .widget) { ThemeBackground(theme: WTheme.of(snap?.theme ?? "midnight")) }
    }
}

// MARK: - Мелкие элементы

private let ru = Locale(identifier: "ru_RU")

extension Double {
    var rubW: String { formatted(.currency(code: "RUB").locale(ru).precision(.fractionLength(0))) }
}

extension Date {
    var shortDay: String { formatted(.dateTime.day().month(.abbreviated).locale(ru)).replacingOccurrences(of: ".", with: "") }
    var longDay: String { formatted(.dateTime.day().month(.wide).locale(ru)) }
    var monthName: String {
        let f = DateFormatter()
        f.locale = ru
        f.dateFormat = "LLLL"
        let s = f.string(from: self)
        return s.prefix(1).uppercased() + s.dropFirst()
    }
}

func daysFrom(_ now: Date, to d: Date) -> Int {
    let cal = Calendar.current
    return cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: d)).day ?? 0
}

/// «сегодня», «завтра», «20 дек», «просрочен»
func whenText(_ p: WPayment, now: Date) -> String {
    let n = daysFrom(now, to: p.date)
    if n < 0 { return "просрочен" }
    if n == 0 { return "сегодня" }
    if n == 1 { return "завтра" }
    return p.date.shortDay
}

func whenColor(_ p: WPayment, now: Date, _ pal: Pal) -> Color {
    let n = daysFrom(now, to: p.date)
    if n < 0 { return pal.red }
    if n <= 1 { return pal.warn }
    return pal.sub
}

struct BadgeView: View {
    let badge: WBadge
    let pal: Pal
    var size: CGFloat = 28

    /// Логотип — только в цветном режиме: в тонированном система закрасила бы его целиком
    private var logo: UIImage? {
        guard pal.full, let bank = badge.bank else { return nil }
        return UIImage(named: "bank_\(bank)")
    }

    var body: some View {
        if let logo {
            Image(uiImage: logo)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
        } else {
            plate
        }
    }

    private var plate: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
        // Буква банка — на фирменном цвете; символ категории — цветной глиф на стекле
        let glass = pal.full && badge.symbol != nil
        let tint = Color(rgb: badge.color)
        return ZStack {
            if glass {
                shape.fill(LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.05)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                shape.fill(tint.opacity(0.08))
                shape.strokeBorder(.white.opacity(0.18), lineWidth: 0.8)
            } else {
                shape.fill(pal.full ? tint : .white.opacity(0.18))
            }
            Group {
                if let s = badge.symbol {
                    Image(systemName: s).font(.system(size: size * 0.45, weight: .semibold))
                } else {
                    Text(badge.letter ?? "")
                        .font(.system(size: size * ((badge.letter ?? "").count > 1 ? 0.3 : 0.43), weight: .bold))
                        .minimumScaleFactor(0.6)
                }
            }
            .foregroundStyle(glass ? tint : pal.full ? (badge.darkText ? Color.black : Color.white) : pal.fg)
            .shadow(color: glass ? tint.opacity(0.55) : .clear, radius: size * 0.1)
        }
        .frame(width: size, height: size)
    }
}

struct CheckButton: View {
    let id: String
    let pal: Pal
    var big = false

    var body: some View {
        Button(intent: MarkPaidIntent(id: id)) {
            Image(systemName: "checkmark")
                .font(.system(size: big ? 15 : 12, weight: .bold))
                .foregroundStyle(big ? pal.onAccent : pal.fg)
                .frame(width: big ? 36 : 28, height: big ? 36 : 28)
                .background(Circle().fill(big ? pal.accent : pal.glass))
                .widgetAccentable(big)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Оплачено")
    }
}

struct Bar: View {
    let ratio: Double
    let pal: Pal
    var height: CGFloat = 5

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(pal.track)
                Capsule().fill(pal.accent)
                    .frame(width: max(ratio > 0 ? height : 0, g.size.width * min(1, max(0, ratio))))
                    .widgetAccentable()
            }
        }
        .frame(height: height)
    }
}

struct DoneView: View {
    let text: String
    let pal: Pal

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Circle().fill(pal.done))
                .widgetAccentable()
            Text(text).font(.system(size: 13, weight: .semibold)).foregroundStyle(pal.fg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct EmptyHint: View {
    let text: String
    let pal: Pal

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(pal.sub)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct Pill: View {
    let title: String
    let symbol: String
    let pal: Pal
    var prominent = false
    var wide = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold))
            Text(title).font(.system(size: 12, weight: .semibold))
        }
        .foregroundStyle(prominent ? pal.onAccent : pal.fg)
        .padding(.horizontal, 12)
        .frame(maxWidth: wide ? .infinity : nil)
        .frame(height: wide ? 36 : 30)
        .background(Capsule().fill(prominent ? pal.accent : pal.glass))
        .widgetAccentable(prominent)
    }
}

struct Avatar: View {
    let person: WPerson
    let pal: Pal
    var size: CGFloat = 28

    var body: some View {
        Text(person.letter)
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundStyle(pal.full ? .white : pal.fg)
            .frame(width: size, height: size)
            .background(Circle().fill(pal.full ? Color(rgb: person.color) : .white.opacity(0.2)))
    }
}

/// Строка платежа: значок, название, банк, сумма, срок, кнопка
struct PaymentRow: View {
    let p: WPayment
    let now: Date
    let pal: Pal

    var body: some View {
        HStack(spacing: 10) {
            BadgeView(badge: p.badge, pal: pal)
            VStack(alignment: .leading, spacing: 1) {
                Text(p.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(pal.fg).lineLimit(1)
                Text(p.subtitle).font(.system(size: 11, weight: .medium)).foregroundStyle(pal.sub).lineLimit(1)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 1) {
                Text(p.amount.rubW).font(.system(size: 13, weight: .bold)).monospacedDigit().foregroundStyle(pal.fg)
                Text(whenText(p, now: now)).font(.system(size: 11, weight: .medium)).foregroundStyle(whenColor(p, now: now, pal))
            }
            .fixedSize()
            CheckButton(id: p.id, pal: pal)
        }
        .frame(height: 38)
    }
}

// MARK: - Выборки из снимка

extension WidgetSnapshot {
    /// Неоплаченные по сроку, включая просроченные и следующий месяц
    var unpaid: [WPayment] { payments.filter { !$0.paid }.sorted { $0.date < $1.date } }

    /// Платежи текущего месяца и просроченные
    var monthItems: [WPayment] { payments.filter { $0.overdue || $0.period == period } }

    var monthLeft: Double { monthItems.filter { !$0.paid }.reduce(0) { $0 + $1.amount } }
    var monthPaid: Double { monthItems.filter(\.paid).reduce(0) { $0 + $1.amount } }
    var monthRatio: Double {
        let t = monthLeft + monthPaid
        return t > 0 ? monthPaid / t : 1
    }

    var owedMe: Double { people.filter { $0.balance > 0 }.reduce(0) { $0 + $1.balance } }
    var iOwe: Double { people.filter { $0.balance < 0 }.reduce(0) { $0 - $1.balance } }

    func expenses(on day: Date) -> Double { expDays[Calendar.current.startOfDay(for: day)] ?? 0 }

    /// Снимок устарел, если месяц сменился, а приложение не открывали
    func isCurrent(_ now: Date) -> Bool {
        let c = Calendar.current.dateComponents([.year, .month], from: now)
        return (c.year ?? 0) * 100 + (c.month ?? 0) == period
    }
}

// MARK: - Пример для галереи

extension WidgetSnapshot {
    static var sample: WidgetSnapshot {
        let cal = Calendar.current
        let now = Date.now
        let c = cal.dateComponents([.year, .month], from: now)
        let period = (c.year ?? 2026) * 100 + (c.month ?? 12)
        func day(_ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: now) ?? now }
        func pay(_ t: String, _ sub: String, _ b: WBadge, _ sum: Double, _ d: Int, _ g: String, paid: Bool = false) -> WPayment {
            WPayment(id: UUID().uuidString, paymentID: UUID(), period: period, title: t, subtitle: sub, badge: b,
                     amount: sum, date: day(d), paid: paid, overdue: false, group: g)
        }
        var s = WidgetSnapshot()
        s.period = period
        s.hasIncomes = true
        s.payments = [
            pay("Ипотека", "Сбербанк", WBadge(letter: "С", color: 0x21A038, bank: "sber"), 35437, 1, "Зарплата"),
            pay("Кредитная карта", "Т-Банк", WBadge(letter: "Т", color: 0xFFDD2D, darkText: true, bank: "tbank"), 12500, 3, "Зарплата"),
            pay("Коммуналка", "ЖКХ", WBadge(symbol: "bolt.fill", color: 0xFFD95A), 6840, 5, "Зарплата"),
            pay("Рассрочка", "Альфа-Банк", WBadge(letter: "А", color: 0xEF3124, bank: "alfa"), 8990, 8, "Аванс"),
            pay("Связь", "МТС", WBadge(symbol: "phone.fill", color: 0xC99BFF), 650, 11, "Аванс"),
            pay("Автокредит", "ВТБ", WBadge(letter: "ВТБ", color: 0x0A2896, bank: "vtb"), 21300, -5, "Зарплата", paid: true)
        ]
        s.incomes = [WIncome(title: "Аванс", date: day(8), free: 35360), WIncome(title: "Зарплата", date: day(24), free: 35223)]
        s.people = [
            WPerson(name: "Саит", letter: "С", color: 0x5B95FF, balance: 15000, due: day(13)),
            WPerson(name: "Ремонт кухни", letter: "Р", color: 0xFF9F0A, balance: -40000),
            WPerson(name: "Брат", letter: "Б", color: 0xBF5AF2, balance: -5000, due: day(24))
        ]
        s.expMonth = 38900
        for (i, v) in [1800.0, 640, 2900, 1200, 3400, 900, 1240].enumerated() {
            s.expDays[cal.startOfDay(for: day(i - 6))] = v
        }
        s.expSplit = [
            WCategory(raw: "groceries", title: "Продукты", symbol: "basket.fill", color: 0xC9F36E, sum: 14200),
            WCategory(raw: "cafe", title: "Кафе", symbol: "cup.and.saucer.fill", color: 0xFFA07A, sum: 7600),
            WCategory(raw: "fuel", title: "Бензин", symbol: "fuelpump.fill", color: 0x7FD3FF, sum: 6400),
            WCategory(raw: "taxi", title: "Такси", symbol: "car.side.fill", color: 0xFFD95A, sum: 4300)
        ]
        s.quick = s.expSplit
        s.credits = [
            WCredit(title: "Ипотека", badge: WBadge(letter: "С", color: 0x21A038, bank: "sber"), balance: 3_240_000, monthly: 35437,
                    paidCount: 58, totalCount: 240, end: cal.date(byAdding: .year, value: 15, to: now)),
            WCredit(title: "Автокредит", badge: WBadge(letter: "ВТБ", color: 0x0A2896, bank: "vtb"), balance: 412_000, monthly: 21300,
                    paidCount: 31, totalCount: 60, end: cal.date(byAdding: .year, value: 2, to: now))
        ]
        return s
    }
}
