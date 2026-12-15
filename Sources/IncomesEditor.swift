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
            Form {
                if incomes.isEmpty {
                    Section {
                        Text("Добавь доходы: например, аванс 10-го и зарплату 25-го. Приложение покажет, какие платежи оплачивать из какого дохода.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .glassRows()
                }

                ForEach(incomes) { income in
                    Section {
                        IncomeRows(income: income)
                        Button("Удалить доход", role: .destructive) {
                            withAnimation { ctx.delete(income) }
                        }
                    }
                    .glassRows()
                }

                Section {
                    Button {
                        withAnimation {
                            let isFirst = incomes.isEmpty
                            ctx.insert(Income(name: isFirst ? "Аванс" : "Зарплата",
                                              day: isFirst ? 10 : 25, amount: 0))
                        }
                    } label: {
                        Label("Добавить доход", systemImage: "plus.circle.fill")
                    }
                }
                .glassRows()
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("Доходы")
            .navigationBarTitleDisplayMode(.inline)
            .onDisappear { try? ctx.save() }
    }
}

private struct IncomeRows: View {
    @Bindable var income: Income

    var body: some View {
        HStack(spacing: 12) {
            SymbolTile(symbol: "arrow.down.circle.fill", color: .green, size: 34)
            TextField("Название", text: $income.name)
                .font(.body.weight(.medium))
        }
        Stepper(value: $income.day, in: 1...31) {
            HStack {
                Text("Число месяца")
                Spacer()
                Text("\(income.day)").fontWeight(.semibold).monospacedDigit()
            }
        }
        HStack(spacing: 6) {
            Text("Сумма")
            Spacer()
            TextField("0", value: $income.amount, format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.body.weight(.semibold))
                .monospacedDigit()
            Text("₽").foregroundStyle(.secondary)
        }
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Оставлять себе")
                Text("не тратить на платежи")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            TextField("0", value: $income.reserve, format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
            Text("₽").foregroundStyle(.secondary)
        }
    }
}
