import SwiftUI
import SwiftData

/// «План» цели: сколько откладывать, график до финиша и способ расчёта
struct GoalPlan: View {
    @Environment(\.modelContext) private var ctx
    let goal: Goal
    let book: SavingsBook
    @State private var amount: String
    @State private var why: WhySlot?

    private struct WhySlot: Identifiable {
        let slot: PlanSlot
        let budget: SavingsHint.Budget
        var id: String { slot.key }
    }

    init(goal: Goal, book: SavingsBook) {
        self.goal = goal
        self.book = book
        _amount = State(initialValue: goal.fixedAmount > 0 ? amountText(goal.fixedAmount) : "")
    }

    private var forecast: GoalForecast? { book.forecasts[goal.id] }
    private var steps: [PlanShare] { forecast?.steps ?? [] }

    private var mode: Binding<Bool> {
        Binding(get: { goal.isFixed }, set: { fixed in
            guard fixed != goal.isFixed else { return }
            withAnimation(.snappy) {
                GoalActions.setFixed(goal, fixed, start: book.suggestedFixed(goal), in: ctx)
                amount = amountText(goal.fixedAmount)
            }
        })
    }

    var body: some View {
        GlassSection(title: "План") {
            VStack(alignment: .leading, spacing: 16) {
                if !book.isReady(goal) {
                    ThemeSegmented(selection: mode,
                                   options: [(value: false, title: "Умный расчёт"), (value: true, title: "Своя сумма")])
                    // Оба режима лежат друг на друге: высота одна, и при переключении ничего не прыгает
                    VStack(alignment: .leading, spacing: 10) {
                        ZStack(alignment: .leading) {
                            smartBlock.modeShown(!goal.isFixed)
                            fixedBlock.modeShown(goal.isFixed)
                        }
                        note
                    }
                    PlanChart(steps: steps, saved: book.saved(goal), target: goal.isJar ? nil : goal.target,
                              deadline: goal.deadline)
                    if !goal.isJar && (goal.deadline != nil || forecast?.finish == nil) { outcome }
                    Rectangle().fill(.white.opacity(0.1)).frame(height: 0.5)
                }
                row("Приоритет", goal.priority.title)
                if let deadline = goal.deadline { row("Нужно к", deadline.planDate) }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
        .animation(.snappy, value: goal.isFixed)
        .animation(.snappy, value: goal.fixedAmount)
        .onChange(of: amount) { _, text in
            guard goal.isFixed, let value = parseAmount(text), value != goal.fixedAmount else { return }
            goal.fixedAmount = value
        }
        // Сохраняем и обновляем напоминания, когда сумму перестали менять
        .task(id: goal.fixedAmount) {
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled && ctx.hasChanges { GoalActions.finish(ctx) }
        }
        .onDisappear { if ctx.hasChanges { GoalActions.finish(ctx) } }
        .sheet(item: $why) { WhySheet(slot: $0.slot, budget: $0.budget, book: book) }
    }

    // MARK: Сколько откладывать

    @ViewBuilder
    private var smartBlock: some View {
        if let first = steps.first, !goal.isFixed {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(first.slot.name), \(first.slot.date.dayMonth)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("Отложить \(first.amount.rubWhole)")
                        .font(.title2.weight(.bold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if let budget = book.budgets[first.slot.key] {
                    Button { why = WhySlot(slot: first.slot, budget: budget) } label: {
                        Image(systemName: "questionmark")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(accentBlue)
                            .frame(width: 48, height: 48)
                            .background(Circle().fill(.white.opacity(0.11)))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Откуда эта сумма")
                }
            }
        } else {
            Text(book.hasIncomes ? "Свободных денег на эту цель пока не остаётся"
                                 : "Добавь доходы в настройках, и я посчитаю план")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }

    private var fixedBlock: some View {
        HStack(spacing: 10) {
            stepButton("minus", "Меньше на 1000 рублей") { max(1_000, ($0 / 1_000).rounded(.up) * 1_000 - 1_000) }
            SmallAmountField(title: "С каждого дохода", text: $amount, unit: "₽")
            stepButton("plus", "Больше на 1000 рублей") { ($0 / 1_000).rounded(.down) * 1_000 + 1_000 }
        }
    }

    /// Хватает ли денег. Строка есть всегда, меняется только текст
    private var note: some View {
        let short = book.shortage(goal)
        let budget = steps.first.flatMap { book.budgets[$0.slot.key] }
        let text: String
        if let short {
            text = "\(short.slot.date.dayMonth) не хватит \(short.lack.rubWhole) свободных денег"
        } else if let budget {
            text = goal.isFixed ? "Свободных денег на это хватает"
                                : "Свободно \(budget.rest.rubWhole) после платежей и трат"
        } else {
            text = " "
        }
        return Text(text)
            .font(.footnote)
            .foregroundStyle(short == nil ? Color.secondary : attention)
            .monospacedDigit()
            .contentTransition(.opacity)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    private func set(_ value: Double) {
        withAnimation(.snappy) {
            goal.fixedAmount = value
            amount = amountText(value)
        }
    }

    private func stepButton(_ symbol: String, _ label: String, _ next: @escaping (Double) -> Double) -> some View {
        Button { set(next(goal.fixedAmount)) } label: {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .frame(width: 48, height: 48)
                .background(Circle().fill(.white.opacity(0.11)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: Итог

    /// Место под кнопку есть всегда: успеваешь или нет, высота одна
    private var outcome: some View {
        HStack(spacing: 12) {
            Text(termText)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isLate || forecast?.finish == nil ? attention : Color.green)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 0)
            if let late = book.lateness(goal) {
                if late.raiseHelps {
                    catchUp("Выше приоритет") { GoalActions.raisePriority(goal, in: ctx) }
                } else if let per = late.perIncome {
                    catchUp("Успеть: \(per.rubWhole)") {
                        GoalActions.setFixed(goal, true, start: per, in: ctx)
                        set(per)
                    }
                    .accessibilityHint("Откладывать столько с каждого дохода, чтобы успеть к сроку")
                }
            }
        }
        .frame(minHeight: 44)
    }

    private var isLate: Bool { book.lateness(goal) != nil }

    private var termText: String {
        guard book.hasIncomes else { return " " }
        guard let deadline = goal.deadline else { return steps.isEmpty ? " " : "Копить больше 10 лет" }
        guard let finish = forecast?.finish else { return "К \(deadline.planDate) не успеваешь" }
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: finish), to: cal.startOfDay(for: deadline)).day ?? 0
        if days == 0 { return "Ровно к сроку" }
        return "На \(Self.span(abs(days))) \(days > 0 ? "раньше" : "позже") срока"
    }

    private func catchUp(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { action() } } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .foregroundStyle(accentBlue)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(Capsule().fill(.white.opacity(0.11)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .transition(.opacity)
    }

    private static func span(_ days: Int) -> String {
        let months = days / 30
        guard months > 0 else { return "\(days) \(ruDays(days))" }
        let n10 = months % 10, n100 = months % 100
        if n10 == 1 && n100 != 11 { return "\(months) месяц" }
        if (2...4).contains(n10) && !(12...14).contains(n100) { return "\(months) месяца" }
        return "\(months) месяцев"
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value).fontWeight(.semibold).monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

private extension View {
    /// Скрытый режим остаётся в разметке и держит высоту, но не нажимается и не читается
    func modeShown(_ shown: Bool) -> some View {
        opacity(shown ? 1 : 0)
            .allowsHitTesting(shown)
            .disabled(!shown)
            .accessibilityHidden(!shown)
    }
}

private extension Date {
    /// «10 февраля», а если до даты больше года — «10 февраля 2028»
    var planDate: String {
        daysFromToday < 330 ? dayMonth : "\(dayMonth) \(Calendar.current.component(.year, from: self))"
    }
}

// MARK: - График

/// Лесенка: накопленное растёт в дни доходов. Нажатие в любом месте выбирает ближайший взнос.
private struct PlanChart: View {
    let steps: [PlanShare]
    let saved: Double
    /// nil — копилка: показываем ближайшие полгода
    let target: Double?
    let deadline: Date?
    @State private var picked = 0

    private struct Point: Identifiable {
        let id: Int
        let x: Double       // 0…1
        let total: Double
        let step: PlanShare
    }

    private let height: CGFloat = 130

    var body: some View {
        let today = Calendar.current.startOfDay(for: .now)
        let shown = target == nil ? Array(steps.prefix { $0.slot.date.daysFromToday <= 183 }) : steps
        let last = max(shown.last?.slot.date ?? today, today)
        // Срок рисуем, если он рядом с финишем, иначе лесенка сожмётся в угол
        let toLast = last.timeIntervalSince(today), toDeadline = deadline.map { $0.timeIntervalSince(today) } ?? 0
        let showDeadline = toDeadline > 0 && toLast > toDeadline / 2
        let span = max(showDeadline ? max(toLast, toDeadline) : toLast, 86_400)
        let points = Self.points(shown, saved: saved, today: today, span: span)
        let top = max(target ?? points.last?.total ?? 1, 1)
        let index = min(picked, max(points.count - 1, 0))
        let current = points.isEmpty ? nil : points[index]
        // Когда взносов много, точки сливаются: оставляем только выбранную
        let dots = points.count > 14 ? [points[index]] : points

        VStack(alignment: .leading, spacing: 8) {
            caption(current).padding(.bottom, 8)
            GeometryReader { geo in
                let w: CGFloat = max(geo.size.width, 1)
                ZStack(alignment: .topLeading) {
                    StairShape(levels: Self.levels(points, saved: saved, top: top), filled: true)
                        .fill(accentBlue.opacity(0.2))
                        .frame(width: w)
                    if target != nil {
                        HLine().stroke(.white.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
                            .frame(width: w, height: 1)
                    }
                    if showDeadline {
                        VLine().stroke(attention, style: StrokeStyle(lineWidth: 2, dash: [5, 5]))
                            .frame(width: 2, height: height)
                            .offset(x: w * CGFloat(toDeadline / span) - 1)
                    }
                    StairShape(levels: Self.levels(points, saved: saved, top: top), filled: false)
                        .stroke(accentBlue, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                        .frame(width: w)
                    ForEach(dots) { p in
                        Circle()
                            .fill(p.id == index ? Color.white : Color(hex: 0x0C0D10))
                            .overlay(Circle().strokeBorder(accentBlue, lineWidth: 2.5))
                            .frame(width: 13, height: 13)
                            .scaleEffect(p.id == index ? 1.2 : 1)
                            .offset(x: w * CGFloat(p.x) - 6.5, y: height * CGFloat(1 - p.total / top) - 6.5)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(width: geo.size.width, height: height, alignment: .topLeading)
                .contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { tap in
                    let x = Double(tap.location.x / w)
                    guard let near = points.min(by: { abs($0.x - x) < abs($1.x - x) }) else { return }
                    withAnimation(.snappy(duration: 0.25)) { picked = near.id }
                })
            }
            .frame(height: height)
            .padding(.horizontal, 7)
            axis(finish: points.last, last: last)
        }
        .animation(.snappy, value: points.map(\.total))
        .sensoryFeedback(.selection, trigger: picked)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("График накопления")
        .accessibilityValue(current.map(text) ?? "Пока нет взносов")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: picked = min(index + 1, max(points.count - 1, 0))
            case .decrement: picked = max(index - 1, 0)
            @unknown default: break
            }
        }
    }

    /// Дата финиша стоит под последней точкой; у левого края она вытесняет «сегодня»
    private func axis(finish: Point?, last: Date) -> some View {
        GeometryReader { geo in
            let w = geo.size.width
            let label: CGFloat = 130
            let x = 7 + max(w - 14, 1) * CGFloat(finish?.x ?? 1)
            let atEdge = x > w - label / 2
            ZStack(alignment: .topLeading) {
                if finish == nil || x > label / 2 + 60 {
                    Text("сегодня")
                }
                if finish != nil {
                    Text(last.planDate)
                        .fontWeight(.semibold)
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                        .frame(width: label, alignment: atEdge ? .trailing : .center)
                        .offset(x: atEdge ? w - label : max(x - label / 2, 0))
                }
            }
            .lineLimit(1)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(height: 16)
    }

    private func text(_ p: Point) -> String {
        "\(p.step.slot.date.planDate): +\(p.step.amount.rubWhole), станет \(p.total.rubWhole)"
    }

    private func caption(_ p: Point?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let p {
                Text(p.step.slot.date.planDate).foregroundStyle(.secondary)
                Text("+\(p.step.amount.rubWhole)").fontWeight(.semibold).foregroundStyle(accentBlue)
                Spacer(minLength: 8)
                Text("всего").foregroundStyle(.secondary)
                Text(p.total.rubWhole).fontWeight(.semibold)
            } else {
                Text(" ")
            }
        }
        .font(.subheadline)
        .monospacedDigit()
        .contentTransition(.numericText())
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private static func points(_ steps: [PlanShare], saved: Double, today: Date, span: TimeInterval) -> [Point] {
        var total = saved
        return steps.enumerated().map { i, s in
            total += s.amount
            // Ставим точку на тот же шаг, где у лесенки подъём, иначе она съезжает с линии
            let cells = Double(StairLevels.count)
            let x = min(max(s.slot.date.timeIntervalSince(today) / span, 0), 1)
            return Point(id: i, x: (x * cells - 1e-6).rounded(.up) / cells, total: total, step: s)
        }
    }

    /// Высоты лесенки в равных промежутках: их число постоянное, поэтому график плавно перетекает
    private static func levels(_ points: [Point], saved: Double, top: Double) -> StairLevels {
        var k = 0, value = saved
        var out: [Double] = []
        for i in 0...StairLevels.count {
            let x = Double(i) / Double(StairLevels.count)
            while k < points.count && points[k].x <= x + 1e-9 {
                value = points[k].total
                k += 1
            }
            out.append(min(value / top, 1))
        }
        return StairLevels(values: out)
    }
}

private struct StairLevels: VectorArithmetic {
    static let count = 150
    var values: [Double]

    static var zero: StairLevels { StairLevels(values: []) }

    private static func merge(_ a: StairLevels, _ b: StairLevels, _ sign: Double) -> StairLevels {
        let count: Int = max(a.values.count, b.values.count)
        var out: [Double] = Array(repeating: 0, count: count)
        for i in a.values.indices { out[i] = a.values[i] }
        for i in b.values.indices { out[i] += sign * b.values[i] }
        return StairLevels(values: out)
    }

    static func + (a: StairLevels, b: StairLevels) -> StairLevels { merge(a, b, 1) }
    static func - (a: StairLevels, b: StairLevels) -> StairLevels { merge(a, b, -1) }
    mutating func scale(by rhs: Double) { values = values.map { $0 * rhs } }
    var magnitudeSquared: Double { values.reduce(0) { $0 + $1 * $1 } }
}

private struct StairShape: Shape {
    var levels: StairLevels
    let filled: Bool

    var animatableData: StairLevels {
        get { levels }
        set { levels = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let v = levels.values
        guard v.count > 1 else { return path }
        func at(_ i: Int) -> CGPoint {
            CGPoint(x: rect.minX + rect.width * CGFloat(i) / CGFloat(v.count - 1),
                    y: rect.maxY - rect.height * CGFloat(v[i]))
        }
        path.move(to: filled ? CGPoint(x: rect.minX, y: rect.maxY) : at(0))
        for i in v.indices {
            // Ступенька вертикальная: сначала вбок на прежней высоте, потом вверх
            if i > 0 { path.addLine(to: CGPoint(x: at(i).x, y: at(i - 1).y)) }
            path.addLine(to: at(i))
        }
        if filled {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}

private struct HLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.minX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

private struct VLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
    }
}

// MARK: - Откуда сумма

private struct WhySheet: View {
    @Environment(\.dismiss) private var dismiss
    let slot: PlanSlot
    let budget: SavingsHint.Budget
    let book: SavingsBook

    /// Сколько с этого дохода идёт на каждую цель
    private var parts: [(title: String, amount: Double)] {
        book.active.compactMap { g in
            book.forecasts[g.id]?.steps.first { $0.slot.key == slot.key }.map { (g.title, $0.amount) }
        }
    }

    var body: some View {
        let daily = budget.days > 0 ? budget.spending / Double(budget.days) : 0
        let sum = parts.reduce(0) { $0 + $1.amount }
        NavigationStack {
            Form {
                Section {
                    row("\(slot.name), \(slot.date.dayMonth)", budget.income.rubWhole)
                    if budget.extra >= 1 { row("Разовые доходы", "+\(budget.extra.rubWhole)") }
                    row("Платежи", "−\(budget.payments.rubWhole)", note: "с этого дохода", color: moneyOut)
                    row("На жизнь", "−\(budget.spending.rubWhole)",
                        note: "\(budget.days) \(ruDays(budget.days)) примерно по \(daily.rubWhole)", color: moneyOut)
                    if budget.reserve >= 1 {
                        row("Придержать", "−\(budget.reserve.rubWhole)", note: "на следующем доходе не хватит", color: moneyOut)
                    }
                    row("Свободно", budget.rest.rubWhole)
                    if budget.rest > 0 {
                        row("Можно отложить", budget.amount.rubWhole,
                            note: "\(Int((budget.share * 100).rounded()))% свободных, с округлением вниз")
                    }
                }
                .glassRows()

                Section {
                    ForEach(Array(parts.enumerated()), id: \.offset) { _, p in row(p.title, p.amount.rubWhole) }
                } header: {
                    Text("Куда пойдут").foregroundStyle(onBackground)
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if let hint = book.hint, hint.slot.key == slot.key, hint.difference != 0 {
                            Text("Потратил на \(abs(hint.difference).rubWhole) \(hint.difference > 0 ? "меньше" : "больше") обычного, поэтому сумма другая")
                        } else if sum < budget.amount - 0.5 {
                            Text("Меньше, чем можно: целям больше не нужно или часть уже отложена")
                        }
                        if book.isRough {
                            Text("Трат записано меньше чем за два месяца, поэтому сумма на жизнь примерная")
                        }
                    }
                    .foregroundStyle(onBackground)
                }
                .glassRows()
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("Откуда эта сумма")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
            }
        }
        .tint(AppTheme.current.accent)
        .presentationDetents([.large])
    }

    private func row(_ title: String, _ value: String, note: String = "", color: Color = .white) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if !note.isEmpty { Text(note).font(.footnote).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 8)
            Text(value).fontWeight(.semibold).monospacedDigit().foregroundStyle(color).lineLimit(1)
        }
    }
}
