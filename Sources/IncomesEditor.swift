import SwiftUI
import SwiftData

/// Настройка доходов: аванс, зарплата и т.п.
struct IncomesEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @Query(sort: [SortDescriptor(\Income.day), SortDescriptor(\Income.createdAt)]) private var incomes: [Income]
    /// true — экран внутри «Настроек» (без своей навигации и кнопки «Готово»)
    var embedded = false

    var body: some View {
        if embedded {
            form
        } else {
            NavigationStack {
                form.toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            try? ctx.save()
                            dismiss()
                        } label: { Image(systemName: "checkmark") }
                            .buttonStyle(.glassProminent)
                            .accessibilityLabel("Готово")
                    }
                }
            }
        }
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                summary

                ForEach(incomes, id: \.persistentModelID) { income in
                    IncomeCard(income: income) {
                        withAnimation(.snappy) { ctx.delete(income) }
                        try? ctx.save()
                    }
                    .transition(.asymmetric(insertion: .scale(scale: 0.96).combined(with: .opacity),
                                            removal: .opacity))
                }

                Button {
                    withAnimation(.snappy) {
                        let isFirst = incomes.isEmpty
                        ctx.insert(Income(name: isFirst ? "Аванс" : "Зарплата",
                                          day: isFirst ? 10 : 25, amount: 0))
                    }
                    // Сразу сохраняем: у новой записи постоянный идентификатор, список не путает карточки
                    try? ctx.save()
                } label: {
                    Label("Добавить доход", systemImage: "plus")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .foregroundStyle(accentBlue)
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(.white.opacity(0.22), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(AppBackground())
        .navigationTitle("Доходы")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { try? ctx.save() }
    }

    /// Итог сверху: сколько в месяц и когда приходит
    private var summary: some View {
        let total = incomes.reduce(0) { $0 + $1.amount }
        return VStack(alignment: .leading, spacing: 2) {
            Text("В месяц")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(total.rub)
                .font(.system(size: 38, weight: .heavy))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.snappy, value: total)
            if incomes.isEmpty {
                Text("Добавь аванс и зарплату — покажу, какие платежи оплачивать из какого дохода")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 8)
    }
}

/// Карточка дохода: название, крупная сумма, лента чисел месяца
private struct IncomeCard: View {
    @Bindable var income: Income
    let onDelete: () -> Void
    @State private var amountInput = ""
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                SymbolTile(symbol: "banknote.fill", color: Tint.green, size: 34)
                TextField("Название", text: $income.name)
                    .font(.body.weight(.semibold))
                Button { confirmDelete = true } label: {
                    Image(systemName: "trash")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Удалить доход")
            }

            AmountField(text: $amountInput)

            VStack(alignment: .leading, spacing: 8) {
                Text("Число месяца")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                DayStrip(day: $income.day)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(.white.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.10)))
        .onAppear { amountInput = income.amount > 0 ? amountText(income.amount) : "" }
        .onChange(of: amountInput) { _, new in income.amount = parseAmount(new) ?? 0 }
        .confirmationDialog("Удалить «\(income.name)»?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Удалить доход", role: .destructive, action: onDelete)
        }
    }
}

/// Лента чисел 1…31 как колесо будильника: число по центру — выбранное,
/// лента защёлкивается на числах и щёлкает на каждом.
/// Число дохода меняет только пользователь (прокрутка пальцем или нажатие):
/// положение ленты при открытии и раскладке экрана в данные не попадает.
private struct DayStrip: View {
    @Binding var day: Int
    /// Число под центром, пока лента крутится; в доход попадает после остановки
    @State private var selected: Int
    @State private var centered: Int
    @State private var userScrolling = false

    private let cell: CGFloat = 44
    private let gap: CGFloat = 6

    init(day: Binding<Int>) {
        _day = day
        _selected = State(initialValue: day.wrappedValue)
        _centered = State(initialValue: day.wrappedValue)
    }

    var body: some View {
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: gap) {
                        ForEach(1...31, id: \.self) { d in
                            dayCell(d, proxy: proxy)
                        }
                    }
                    .scrollTargetLayout()
                }
                // Поля по краям, чтобы и 1, и 31 вставали по центру
                .safeAreaPadding(.horizontal, max(0, (geo.size.width - cell) / 2))
                .scrollTargetBehavior(.viewAligned)
                .onScrollGeometryChange(for: Int.self) { g in
                    dayAt(g.visibleRect.midX)
                } action: { _, d in
                    centered = d
                    if userScrolling { selected = d }
                }
                .onScrollPhaseChange { old, new in
                    userScrolling = new == .interacting || new == .decelerating
                    if userScrolling {
                        selected = centered
                    } else if new == .idle, old == .interacting || old == .decelerating {
                        selected = centered
                        commit()
                    }
                }
                .onAppear { proxy.scrollTo(selected, anchor: .center) }
                .onChange(of: geo.size.width) { _, _ in
                    proxy.scrollTo(selected, anchor: .center)
                }
            }
        }
        .frame(height: cell)
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                     .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                             startPoint: .leading, endPoint: .trailing))
        .sensoryFeedback(.selection, trigger: selected)
        // Экран закрыли, пока лента ещё крутилась (у удалённого дохода данные не трогаем)
        .onDisappear { if userScrolling { commit() } }
    }

    private func dayCell(_ d: Int, proxy: ScrollViewProxy) -> some View {
        let on = d == selected
        return Text("\(d)")
            .font(.body.weight(on ? .bold : .medium))
            .monospacedDigit()
            .foregroundStyle(on ? Color(hex: 0x0C0D10) : .white.opacity(0.75))
            .frame(width: cell, height: cell)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(on ? accentBlue : .white.opacity(0.07)))
            .contentShape(Rectangle())
            .onTapGesture {
                selected = d
                withAnimation(.snappy(duration: 0.3)) { proxy.scrollTo(d, anchor: .center) }
                commit()
            }
            .scrollTransition(.interactive, axis: .horizontal) { view, phase in
                view.scaleEffect(1 - abs(phase.value) * 0.18)
                    .opacity(1 - abs(phase.value) * 0.55)
            }
            .id(d)
            .accessibilityLabel("\(d)-е число")
            .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// Какое число находится в точке x содержимого ленты
    private func dayAt(_ x: CGFloat) -> Int {
        guard x.isFinite else { return selected }
        return min(31, max(1, Int(((x - cell / 2) / (cell + gap)).rounded()) + 1))
    }

    private func commit() {
        if day != selected { withAnimation(.snappy) { day = selected } }
    }
}
