import SwiftUI
import SwiftData
import PhotosUI

struct PaymentEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx

    let payment: Payment?
    @Query(sort: \Income.day) private var incomes: [Income]

    @State private var title: String
    @State private var amount: String
    @State private var date: Date
    @State private var monthly: Bool
    @State private var hasEnd: Bool
    @State private var endDate: Date
    @State private var remind: Int
    @State private var pinned: UUID?
    @State private var icon: String
    @State private var image: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var confirmDelete = false
    @State private var rateText: String
    @State private var balanceText: String
    private let initialBalanceText: String

    init(payment: Payment?, suggestedMonth: Date, suggestedDate: Date? = nil, asCredit: Bool = false) {
        self.payment = payment
        let defaultDate: Date = {
            if let suggestedDate { return suggestedDate.noon }
            if Calendar.current.isDate(suggestedMonth, equalTo: .now, toGranularity: .month) { return Date.now.noon }
            return suggestedMonth.noon
        }()
        _title = State(initialValue: payment?.title ?? "")
        _amount = State(initialValue: payment.map { amountText($0.amount) } ?? "")
        _date = State(initialValue: payment?.dueDate ?? defaultDate)
        _monthly = State(initialValue: payment?.isMonthly ?? true)
        _hasEnd = State(initialValue: payment.map { $0.endDate != nil } ?? asCredit)
        _rateText = State(initialValue: payment.flatMap { $0.interestRate > 0 ? amountText($0.interestRate) : nil } ?? "")
        let bal = payment?.balanceOverride.map { amountText(($0 * 100).rounded() / 100) } ?? ""
        _balanceText = State(initialValue: bal)
        initialBalanceText = bal
        _endDate = State(initialValue: payment?.endDate
                         ?? Calendar.current.date(byAdding: .year, value: 1, to: payment?.dueDate ?? defaultDate)
                         ?? defaultDate)
        _remind = State(initialValue: payment?.remindDaysBefore ?? Reminders.defaultRemindDays)
        _pinned = State(initialValue: payment?.pinnedIncomeID)
        _icon = State(initialValue: payment?.icon ?? "cat:credit")
        _image = State(initialValue: payment?.customImage)
    }

    private var endValid: Bool { !(monthly && hasEnd) || Period.of(endDate) >= Period.of(date) }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && parseAmount(amount) != nil && endValid
    }

    /// Итог по кредиту: сколько платежей и на какую сумму
    private var scheduleSummary: String? {
        guard monthly, hasEnd else { return nil }
        guard endValid else { return "Последний платёж не может быть раньше первого" }
        let count = Period.diff(Period.of(date), Period.of(endDate)) + 1
        let total = (parseAmount(amount) ?? 0) * Double(count)
        return "Всего \(count) \(ruPayments(count)) на \(total.rub)"
    }

    /// Ставка и остаток долга — две карточки в стиле поля суммы
    private var creditBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Кредит")
                .font(.headline)
                .foregroundStyle(.primary)
                .padding(.horizontal, 4)
            HStack(spacing: 10) {
                SmallAmountField(title: "Ставка, годовых", text: $rateText, unit: "%")
                SmallAmountField(title: "Остаток долга", placeholder: "авто", text: $balanceText, unit: "₽")
            }
            Text("Остаток — из приложения банка, если хочешь точнее")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
        .padding(.top, 8)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        PaymentIcon(icon: icon, image: image, size: 34)
                        TextField("Название, например ипотека", text: $title)
                            .font(.body.weight(.medium))
                    }
                }
                .glassRows()

                Section {
                    DatePicker(monthly ? "Первый платёж" : "Дата платежа",
                               selection: $date, displayedComponents: .date)
                    Toggle("Каждый месяц", isOn: $monthly.animation(.snappy))
                    if monthly {
                        Toggle("Есть дата окончания", isOn: $hasEnd.animation(.snappy))
                        if hasEnd {
                            DatePicker("Последний платёж", selection: $endDate,
                                       in: date..., displayedComponents: .date)
                        }
                    }
                } header: {
                    AmountField(text: $amount, color: moneyOut).amountHeader()
                } footer: {
                    if let scheduleSummary {
                        Text(scheduleSummary)
                    } else if monthly {
                        Text("Платёж повторяется каждый месяц \(Calendar.current.component(.day, from: date))-го числа")
                    }
                }
                .glassRows()

                Section {
                    Picker("Напомнить", selection: $remind) {
                        Text("Не напоминать").tag(-1)
                        Text("В день платежа").tag(0)
                        Text("За 1 день").tag(1)
                        Text("За 3 дня").tag(3)
                        Text("За неделю").tag(7)
                    }
                } header: {
                    // Блок «Кредит» — над напоминанием, только для платежа с датой окончания
                    if monthly && hasEnd {
                        creditBlock.amountHeader()
                    }
                } footer: {
                    if remind >= 0 { Text("Уведомление придёт в \(Reminders.hour):00. Время меняется в настройках.") }
                }
                .glassRows()

                if !incomes.isEmpty {
                    Section {
                        Picker("Оплачивать из", selection: $pinned) {
                            Text("Автоматически").tag(UUID?.none)
                            ForEach(incomes) { inc in
                                Text("\(inc.name), \(inc.day)-е число").tag(UUID?.some(inc.id))
                            }
                        }
                    } footer: {
                        Text(pinned == nil
                             ? "Приложение само выберет доход так, чтобы везде хватало денег."
                             : "Платёж всегда оплачивается из этого дохода: из последнего его поступления до срока.")
                    }
                    .glassRows()
                }

                Section("Банк") {
                    IconStrip(items: Banks.all,
                              isSelected: { icon == "bank:\($0.id)" },
                              label: { $0.name },
                              tile: { BankTile(bank: $0, size: 44) },
                              onPick: { b in withAnimation(.snappy) { icon = "bank:\(b.id)" } })
                }
                .glassRows()

                Section("Или категория") {
                    IconStrip(items: PaymentCategory.allCases,
                              isSelected: { icon == "cat:\($0.rawValue)" },
                              label: { $0.title },
                              tile: { SymbolTile(symbol: $0.symbol, color: $0.color, size: 44) },
                              onPick: { c in withAnimation(.snappy) { icon = "cat:\(c.rawValue)" } })
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label("Своя картинка из Фото", systemImage: "photo.on.rectangle")
                    }
                }
                .glassRows()

                if let payment {
                    Section {
                        Button("Удалить платёж", role: .destructive) { confirmDelete = true }
                            .confirmationDialog("Удалить «\(payment.title)»?", isPresented: $confirmDelete,
                                                titleVisibility: .visible) {
                                Button("Удалить", role: .destructive) {
                                    PaymentActions.delete(payment, in: ctx)
                                    dismiss()
                                }
                            }
                    }
                    .glassRows()
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(payment == nil ? "Новый платёж" : "Платёж")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .disabled(!canSave)
                        .accessibilityLabel("Сохранить")
                }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let small = downscaled(data) {
                        image = small
                        icon = "custom"
                    }
                }
            }
        }
    }

    private func save() {
        guard let value = parseAmount(amount) else { return }
        let name = title.trimmingCharacters(in: .whitespaces)
        let img = icon == "custom" ? image : nil
        let end: Date? = monthly && hasEnd ? endDate.noon : nil
        let rate = end == nil ? 0 : (parseNumber(rateText) ?? 0)
        let balanceChanged = parseAmount(balanceText) != parseAmount(initialBalanceText)
        let manualBalance = end == nil ? nil : parseAmount(balanceText)
        if let p = payment {
            p.interestRate = rate
            if end == nil {
                p.balanceOverride = nil
            } else if balanceChanged {
                p.balanceOverride = manualBalance
            }
            p.title = name
            p.amount = value
            p.dueDate = date.noon
            p.anchorDay = Calendar.current.component(.day, from: date)
            p.isMonthly = monthly
            p.endDate = end
            p.remindDaysBefore = remind
            p.pinnedIncomeID = pinned
            p.icon = icon
            p.customImage = img
            // Остаток введён «на сегодня»: запоминаем, сколько платежей по графику уже позади
            if end != nil && balanceChanged {
                let id = p.id
                let mine = (try? ctx.fetch(FetchDescriptor<PaymentRecord>(
                    predicate: #Predicate { $0.paymentID == id }))) ?? []
                p.balanceAtPaidCount = p.donePayments(paidPeriods: Set(mine.map(\.period)))
            }
        } else {
            let p = Payment(title: name, amount: value, dueDate: date, isMonthly: monthly, endDate: end,
                            remindDaysBefore: remind, icon: icon, customImage: img)
            p.pinnedIncomeID = pinned
            p.interestRate = rate
            p.balanceOverride = manualBalance
            p.balanceAtPaidCount = p.donePayments(paidPeriods: [])
            ctx.insert(p)
        }
        try? ctx.save()
        Reminders.refresh(ctx)
        dismiss()
    }
}

/// Уменьшаем картинку до 256×256, чтобы не хранить мегабайты
func downscaled(_ data: Data) -> Data? {
    guard let img = UIImage(data: data) else { return nil }
    let side: CGFloat = 256
    let scale = max(side / img.size.width, side / img.size.height)
    let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let out = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
        img.draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2,
                            width: size.width, height: size.height))
    }
    return out.pngData()
}
