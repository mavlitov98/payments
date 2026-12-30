import SwiftUI
import SwiftData
import PhotosUI

private enum PaymentRepeat: Hashable { case once, monthly, yearly }

struct PaymentEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx

    let payment: Payment?
    @Query(sort: \Income.day) private var incomes: [Income]

    @State private var title: String
    @State private var amount: String
    @State private var date: Date
    @State private var repeats: PaymentRepeat
    /// Последний платёж; nil — бессрочно
    @State private var endDate: Date?
    @State private var remind: Int
    /// Конец пробного периода подписки: в этот день спишут первый платёж
    @State private var trialEnd: Date?
    @State private var pinned: UUID?
    @State private var icon: String
    @State private var image: Data?
    /// Значок выбран вручную: по названию больше не подбираем
    @State private var iconByHand: Bool
    /// Отметка «Подписка»: от неё, а не от значка зависит, попадёт ли платёж в «Подписки»
    @State private var subscription: Bool
    @State private var subscriptionByHand: Bool
    @State private var pickIcon = false
    @State private var confirmDelete = false
    @State private var rateText: String
    @State private var balanceText: String
    private let initialBalanceText: String
    private let defaultIcon: String
    private let kind: PaymentFilter

    init(payment: Payment?, suggestedMonth: Date, suggestedDate: Date? = nil, kind: PaymentFilter = .all) {
        self.payment = payment
        self.kind = kind
        _trialEnd = State(initialValue: payment?.trialEnd)
        let defaultDate: Date = {
            if let suggestedDate { return suggestedDate.noon }
            if Calendar.current.isDate(suggestedMonth, equalTo: .now, toGranularity: .month) { return Date.now.noon }
            return suggestedMonth.noon
        }()
        _title = State(initialValue: payment?.title ?? "")
        _amount = State(initialValue: payment.map { amountText($0.amount) } ?? "")
        _date = State(initialValue: payment?.dueDate ?? defaultDate)
        _repeats = State(initialValue: payment.map { $0.isMonthly ? .monthly : $0.isYearly ? .yearly : .once } ?? .monthly)
        _rateText = State(initialValue: payment.flatMap { $0.interestRate > 0 ? amountText($0.interestRate) : nil } ?? "")
        let bal = payment?.balanceOverride.map { amountText(($0 * 100).rounded() / 100) } ?? ""
        _balanceText = State(initialValue: bal)
        initialBalanceText = bal
        _endDate = State(initialValue: payment == nil && kind == .credits ? Self.yearAfter(defaultDate) : payment?.endDate)
        _remind = State(initialValue: payment?.remindDaysBefore ?? Reminders.defaultRemindDays)
        _pinned = State(initialValue: payment?.pinnedIncomeID)
        defaultIcon = kind == .credits ? "cat:credit" : kind == .subscriptions ? "cat:subscription" : "cat:other"
        _icon = State(initialValue: payment?.icon ?? defaultIcon)
        _iconByHand = State(initialValue: payment != nil)
        _image = State(initialValue: payment?.customImage)
        _subscription = State(initialValue: payment?.markedSubscription ?? (kind == .subscriptions))
        _subscriptionByHand = State(initialValue: payment != nil || kind == .subscriptions)
    }

    private static func yearAfter(_ d: Date) -> Date {
        Calendar.current.date(byAdding: .year, value: 1, to: d) ?? d
    }

    /// Платёж с датой окончания — кредит: у него есть ставка и остаток
    private var isCredit: Bool { repeats == .monthly && endDate != nil }

    /// Подпиской может быть регулярный платёж без срока окончания
    private var canBeSubscription: Bool { repeats != .once && endDate == nil }
    private var isSubscription: Bool { canBeSubscription && subscription }

    private var screenTitle: String {
        if isSubscription { return payment == nil ? "Новая подписка" : "Подписка" }
        return payment == nil ? (kind == .credits ? "Новый кредит" : "Новый платёж") : "Платёж"
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && parseAmount(amount) != nil
    }

    private var remindOptions: [(value: Int, title: String)] {
        [(-1, "Не напоминать"), (0, "В день платежа"), (1, "За 1 день"), (3, "За 3 дня"), (7, "За неделю")]
    }

    private var incomeOptions: [(value: UUID?, title: String)] {
        var out: [(value: UUID?, title: String)] = [(nil, "Автоматически")]
        for inc in incomes.regular { out.append((inc.id, "\(inc.name), \(inc.day)-е")) }
        return out
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        Button {
                            hideKeyboard()
                            pickIcon = true
                        } label: {
                            PaymentIcon(icon: icon, image: image, size: 38)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Выбрать значок")
                        TextField("Название", text: $title)
                            .font(.body.weight(.medium))
                    }
                } header: {
                    AmountField(text: $amount, color: moneyOut, autofocus: payment == nil).amountHeader()
                }
                .glassRows()

                Section {
                    DateRow(title: "Дата", date: $date)
                    MenuRow(title: "Повтор", selection: $repeats.animation(.snappy),
                            options: [(.once, "Не повторять"), (.monthly, "Каждый месяц"), (.yearly, "Каждый год")])
                    if canBeSubscription {
                        Toggle("Подписка", isOn: Binding { subscription } set: { on in
                            subscriptionByHand = true
                            withAnimation(.snappy) { subscription = on }
                        })
                    }
                    if isSubscription {
                        OptionalDateRow(title: "Пробный до", emptyTitle: "Нет", date: $trialEnd.animation(.snappy),
                                        from: .now, suggested: .now)
                    }
                    if repeats == .monthly && !isSubscription {
                        OptionalDateRow(title: "Дата окончания", emptyTitle: "Бессрочно", date: $endDate,
                                        from: date, suggested: Self.yearAfter(date))
                    }
                    MenuRow(title: "Напомнить", selection: $remind, options: remindOptions)
                    if !incomes.regular.isEmpty {
                        MenuRow(title: "Оплачивать из", selection: $pinned, options: incomeOptions)
                    }
                }
                .glassRows()

                if isCredit {
                    Section {
                        NumberRow(title: "Ставка", text: $rateText, unit: "%")
                        NumberRow(title: "Остаток долга", placeholder: "авто", text: $balanceText, unit: "₽")
                    }
                    .glassRows()
                }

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
            .listSectionSpacing(14)
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(screenTitle)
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
            .onChange(of: icon) { _, new in
                guard !subscriptionByHand else { return }
                withAnimation(.snappy) { subscription = new == "cat:subscription" }
            }
            .onChange(of: title) { _, new in
                guard !iconByHand else { return }
                let guess = IconGuess.icon(for: new) ?? defaultIcon
                if guess != icon { withAnimation(.snappy) { icon = guess } }
            }
            .onChange(of: trialEnd) { _, new in
                // Первый раз спишут, когда кончится пробный период
                if let new { date = new }
            }
            .onChange(of: date) { _, new in
                if let trial = trialEnd, !Calendar.current.isDate(trial, inSameDayAs: new) { trialEnd = nil }
                // Первый платёж не может быть позже последнего
                if let end = endDate, Period.of(end) < Period.of(new) { endDate = Self.yearAfter(new) }
            }
            .sheet(isPresented: $pickIcon) {
                PaymentIconPicker(icon: icon) { newIcon, newImage in
                    if let newImage { image = newImage }
                    iconByHand = true
                    withAnimation(.snappy) { icon = newIcon }
                }
            }
        }
    }

    private func save() {
        guard let value = parseAmount(amount) else { return }
        let name = title.trimmingCharacters(in: .whitespaces)
        let img = icon == "custom" ? image : nil
        let monthly = repeats == .monthly
        let end: Date? = monthly ? endDate?.noon : nil
        let rate = end == nil ? 0 : (parseNumber(rateText) ?? 0)
        let balanceChanged = parseAmount(balanceText) != parseAmount(initialBalanceText)
        let manualBalance = end == nil ? nil : parseAmount(balanceText)
        let trial = isSubscription ? trialEnd?.noon : nil
        if let p = payment {
            if isSubscription, value != p.amount {
                p.previousAmount = value > p.amount ? p.amount : nil
                p.priceChangedAt = value > p.amount ? .now : nil
            }
            p.markedSubscription = isSubscription
            p.trialEnd = trial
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
            p.isYearly = repeats == .yearly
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
            p.isYearly = repeats == .yearly
            p.markedSubscription = isSubscription
            p.trialEnd = trial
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

/// Значок платежа: категория, банк или своя картинка. Нажал — выбрал, окно закрылось
private struct PaymentIconPicker: View {
    @Environment(\.dismiss) private var dismiss
    let icon: String
    let onPick: (String, Data?) -> Void
    @State private var photoItem: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Категория").font(.title3.weight(.semibold)).padding(.horizontal, 4)
                    PickerGrid(items: PaymentCategory.allCases,
                               isSelected: { icon == "cat:\($0.rawValue)" },
                               label: { $0.title },
                               tile: { SymbolTile(symbol: $0.symbol, color: $0.color, size: 44) },
                               onPick: { pick("cat:\($0.rawValue)") })
                    Text("Банк").font(.title3.weight(.semibold)).padding(.horizontal, 4).padding(.top, 12)
                    PickerGrid(items: Banks.all,
                               isSelected: { icon == "bank:\($0.id)" },
                               label: { $0.name },
                               tile: { BankTile(bank: $0, size: 44) },
                               onPick: { pick("bank:\($0.id)") })
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .navigationTitle("Значок")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
                ToolbarItem(placement: .primaryAction) {
                    PhotosPicker(selection: $photoItem, matching: .images) { Image(systemName: "photo") }
                        .accessibilityLabel("Своя картинка")
                }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let small = downscaled(data) {
                        pick("custom", small)
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func pick(_ icon: String, _ image: Data? = nil) {
        onPick(icon, image)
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
