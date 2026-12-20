import SwiftUI
import SwiftData

/// Настройка доходов: аванс, зарплата и т.п.
struct IncomesEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @Query(sort: \Income.day) private var incomes: [Income]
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

                ForEach(incomes) { income in
                    IncomeCard(income: income) {
                        withAnimation(.snappy) { ctx.delete(income) }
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
            Text(incomes.isEmpty
                 ? "Добавь аванс и зарплату — покажу, какие платежи оплачивать из какого дохода"
                 : incomes.map { "\($0.name.isEmpty ? "доход" : $0.name.lowercased()) \($0.day)-го" }
                    .joined(separator: " · "))
                .font(.subheadline)
                .foregroundStyle(.secondary)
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

/// Лента чисел 1…31: выбранное — цвета темы, при выборе лента подъезжает к нему
private struct DayStrip: View {
    @Binding var day: Int

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(1...31, id: \.self) { d in
                        let on = d == day
                        Button {
                            withAnimation(.snappy(duration: 0.25)) {
                                day = d
                                proxy.scrollTo(d, anchor: .center)
                            }
                        } label: {
                            Text("\(d)")
                                .font(.subheadline.weight(on ? .bold : .medium))
                                .monospacedDigit()
                                .foregroundStyle(on ? Color(hex: 0x0C0D10) : .white.opacity(0.7))
                                .frame(width: 40, height: 40)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(on ? accentBlue : .white.opacity(0.07)))
                        }
                        .buttonStyle(.plain)
                        .id(d)
                        .accessibilityLabel("\(d)-е число")
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.06),
                                         .init(color: .black, location: 0.94), .init(color: .clear, location: 1)],
                                 startPoint: .leading, endPoint: .trailing))
            .onAppear { proxy.scrollTo(day, anchor: .center) }
        }
        .sensoryFeedback(.selection, trigger: day)
    }
}
