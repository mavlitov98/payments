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
                    if goal.isFixed {
                        fixedBlock.transition(.opacity)
                    } else {
                        smartBlock.transition(.opacity)
                    }
                    if !steps.isEmpty {
                        PlanChart(steps: steps, saved: book.saved(goal), target: goal.isJar ? nil : goal.target,
                                  deadline: goal.deadline)
                    }
                    if !goal.isJar { outcome }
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

    // MARK: Умный расчёт

    @ViewBuilder
    private var smartBlock: some View {
        if let first = steps.first {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(first.slot.name), \(first.slot.date.dayMonth)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("Отложить \(first.amount.rubWhole)")
                    .font(.title2.weight(.bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let budget = book.budgets[first.slot.key] {
                    Button { why = WhySlot(slot: first.slot, budget: budget) } label: {
                        Text("Откуда эта сумма?")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(accentBlue)
                            .frame(minHeight: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        } else {
            Text(book.hasIncomes ? "Свободных денег на эту цель пока не остаётся. Можно выбрать свою сумму."
                                 : "Добавь доходы в настройках, и я посчитаю план.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Своя сумма

    private var fixedBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                stepButton("minus", "Меньше на 1000 рублей") { max(1_000, ($0 / 1_000).rounded(.up) * 1_000 - 1_000) }
                SmallAmountField(title: "С каждого дохода", text: $amount, unit: "₽")
                stepButton("plus", "Больше на 1000 рублей") { ($0 / 1_000).rounded(.down) * 1_000 + 1_000 }
            }
            if let per = book.perIncome(goal), let deadline = goal.deadline, abs(per - goal.fixedAmount) > 0.5 {
                CapsuleButton(title: "Успеть к \(deadline.dayMonth): по \(per.rubWhole)", prominent: false) { set(per) }
            }
            if let short = book.shortage(goal) {
                Text("\(short.slot.name), \(short.slot.date.dayMonth): "
                     + (short.rest >= 100 ? "свободно около \(short.rest.rubWhole). " : "свободных денег не останется. ")
                     + "Придётся тратить меньше обычного на \(short.lack.rubWhole)")
                    .font(.footnote)
                    .foregroundStyle(moneyOut)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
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

    private var outcome: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let finish = forecast?.finish {
                Text("Накопишь \(finish.planDate)")
                    .font(.headline)
                    .contentTransition(.numericText())
                if let deadline = goal.deadline {
                    let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: finish),
                                                               to: Calendar.current.startOfDay(for: deadline)).day ?? 0
                    Text(days == 0 ? "Ровно к сроку" : "На \(Self.span(abs(days))) \(days > 0 ? "раньше" : "позже") срока")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(days >= 0 ? Color.green : moneyOut)
                }
            } else if !steps.isEmpty {
                Text("Так копить больше 10 лет").font(.headline).foregroundStyle(moneyOut)
            }
        }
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

        if !points.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                caption(points[index])
                GeometryReader { geo in
                    let w: CGFloat = max(geo.size.width - 12, 1)
                    ZStack(alignment: .topLeading) {
                        StairShape(levels: Self.levels(points, saved: saved, top: top), filled: true)
                            .fill(accentBlue.opacity(0.2))
                            .frame(width: w)
                        if target != nil {
                            HLine().stroke(.white.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
                                .frame(height: 1)
                        }
                        if showDeadline {
                            VLine().stroke(moneyOut, style: StrokeStyle(lineWidth: 2, dash: [5, 5]))
                                .frame(width: 2, height: height)
                                .offset(x: w * CGFloat(toDeadline / span) - 1)
                        }
                        StairShape(levels: Self.levels(points, saved: saved, top: top), filled: false)
                            .stroke(accentBlue, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                            .frame(width: w)
                        // Когда взносов много, точки сливаются: оставляем только выбранную
                        ForEach(points.count > 14 ? [points[index]] : points) { p in
                            Circle()
                                .fill(p.id == index ? Color.white : Color.black.opacity(0.7))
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
                HStack {
                    Text("сегодня")
                    Spacer()
                    Text(showDeadline && toDeadline >= toLast ? "срок \(deadline?.dayMonth ?? "")" : last.planDate)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .animation(.snappy, value: points.map(\.total))
            .sensoryFeedback(.selection, trigger: picked)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("График накопления")
            .accessibilityValue(text(points[index]))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: picked = min(index + 1, points.count - 1)
                case .decrement: picked = max(index - 1, 0)
                @unknown default: break
                }
            }
        }
    }

    private func text(_ p: Point) -> String {
        "\(p.step.slot.date.planDate): +\(p.step.amount.rubWhole), станет \(p.total.rubWhole)"
    }

    private func caption(_ p: Point) -> some View {
        Text(text(p))
            .font(.footnote.weight(.medium))
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .contentTransition(.numericText())
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    private static func points(_ steps: [PlanShare], saved: Double, today: Date, span: TimeInterval) -> [Point] {
        var total = saved
        return steps.enumerated().map { i, s in
            total += s.amount
            return Point(id: i, x: min(max(s.slot.date.timeIntervalSince(today) / span, 0), 1), total: total, step: s)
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
                    Text("Куда пойдут")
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
