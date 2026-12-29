import SwiftUI
import SwiftData

private extension View {
    /// Общий вид форм раздела: фон темы, крестик слева, галочка справа
    func carForm(_ title: String, canSave: Bool, close: (() -> Void)?, save: @escaping () -> Void) -> some View {
        listSectionSpacing(14)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let close {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(action: close) { Image(systemName: "xmark") }
                            .accessibilityLabel("Закрыть")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: save) { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .disabled(!canSave)
                        .accessibilityLabel("Сохранить")
                }
            }
    }
}

// MARK: - Машина

struct CarEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    let car: Car?
    @State private var name: String
    @State private var plate: String
    @State private var year: String
    @State private var vin: String
    @State private var km: String
    @State private var confirmDelete = false
    private let initialKm: Double?

    init(car: Car?, odometer: Double?) {
        self.car = car
        _name = State(initialValue: car?.name ?? "")
        _plate = State(initialValue: car?.plate ?? "")
        _year = State(initialValue: car.flatMap { $0.year > 0 ? String($0.year) : nil } ?? "")
        _vin = State(initialValue: car?.vin ?? "")
        _km = State(initialValue: odometer.map(amountText) ?? "")
        initialKm = odometer
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        SymbolTile(symbol: "car.fill", color: Tint.steel, size: 38)
                        TextField("Марка и модель", text: $name).font(.body.weight(.medium))
                    }
                }
                .glassRows()
                Section {
                    NumberRow(title: "Пробег", text: $km, unit: "км")
                }
                .glassRows()
                Section {
                    TextRow(title: "Госномер", text: $plate, capitals: true)
                    TextRow(title: "Год", text: $year, keyboard: .numberPad)
                    TextRow(title: "VIN", text: $vin, capitals: true)
                }
                .glassRows()
                if car != nil {
                    Section {
                        Button("Удалить машину", role: .destructive) { confirmDelete = true }
                            .confirmationDialog("Удалить машину и историю обслуживания?", isPresented: $confirmDelete,
                                                titleVisibility: .visible) {
                                Button("Удалить", role: .destructive) {
                                    CarActions.deleteCar(in: ctx)
                                    dismiss()
                                }
                            }
                    }
                    .glassRows()
                }
            }
            .carForm(car == nil ? "Новая машина" : "Машина", canSave: !trimmed.isEmpty,
                     close: { dismiss() }, save: save)
        }
    }

    private func save() {
        let c = car ?? Car(name: trimmed)
        c.name = trimmed
        c.plate = plate.trimmingCharacters(in: .whitespaces)
        c.year = Int(year.filter(\.isNumber).prefix(4)) ?? 0
        c.vin = vin.trimmingCharacters(in: .whitespaces)
        if let value = parseAmount(km), value != initialKm {
            c.odometer = value
            c.odometerDate = .now
        }
        if car == nil { ctx.insert(c) }
        try? ctx.save()
        Reminders.refresh(ctx)
        dismiss()
    }
}

private func formHeader(_ text: String) -> some View {
    Text(text)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(onBackground)
        .textCase(nil)
}

// MARK: - Расходник

/// Расходник: когда менять, прошлые замены и срок. Без `item` — новый свой
struct ServiceItemEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @Query private var cars: [Car]
    @Query private var items: [ServiceItem]
    @Query private var visits: [ServiceVisit]
    @Query private var expenses: [Expense]
    let item: ServiceItem?
    /// Свой расходник: можно менять значок и цвет
    private let own: Bool
    /// Получает созданный расходник
    private let onCreate: (ServiceItem) -> Void

    @State private var name: String
    @State private var symbol: String
    @State private var colorIndex: Int
    @State private var everyKm: String
    @State private var everyMonths: String
    @State private var record = false
    @State private var editingVisit: ServiceVisit?
    @State private var confirmDelete = false

    init(item: ServiceItem?, onCreate: @escaping (ServiceItem) -> Void = { _ in }) {
        self.item = item
        own = item?.preset.isEmpty ?? true
        self.onCreate = onCreate
        _name = State(initialValue: item?.name ?? "")
        _symbol = State(initialValue: item?.symbol ?? ServicePreset.icons[0].symbol)
        _colorIndex = State(initialValue: item?.colorIndex ?? 0)
        _everyKm = State(initialValue: item.flatMap { $0.everyKm > 0 ? amountText($0.everyKm) : nil } ?? "")
        _everyMonths = State(initialValue: item.flatMap { $0.everyMonths > 0 ? String($0.everyMonths) : nil } ?? "")
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        ServiceTile(symbol: symbol, colorIndex: colorIndex, size: 38)
                            .animation(.snappy, value: symbol)
                        TextField("Название", text: $name).font(.body.weight(.medium))
                    }
                    if let live { status(live) }
                }
                .glassRows()

                if own {
                    Section {
                        PersonLookPicker(name: trimmed, icon: $symbol, colorIndex: $colorIndex, icons: ServicePreset.icons)
                            .listRowInsets(EdgeInsets())
                    }
                    .listRowBackground(Color.clear)
                }

                Section {
                    NumberRow(title: "Каждые", placeholder: "не важно", text: $everyKm, unit: "км")
                    NumberRow(title: "Или через", placeholder: "не важно", text: $everyMonths, unit: "мес.")
                } header: { formHeader("Менять") }
                .glassRows()

                if let item = live {
                    history(item)
                    Section {
                        Button("Больше не следить", role: .destructive) { confirmDelete = true }
                            .confirmationDialog("Убрать «\(item.name)» из обслуживания?", isPresented: $confirmDelete,
                                                titleVisibility: .visible) {
                                Button("Убрать", role: .destructive) {
                                    ctx.delete(item)
                                    try? ctx.save()
                                    Reminders.refresh(ctx)
                                    dismiss()
                                }
                            } message: { Text("Записи в сервисной книжке останутся.") }
                    }
                    .glassRows()
                }
            }
            .carForm(item == nil ? "Свой расходник" : "Расходник", canSave: !trimmed.isEmpty,
                     close: { dismiss() }, save: save)
            .sheet(isPresented: $record) { VisitEditor(visit: nil, picked: item) }
            .sheet(item: $editingVisit) { VisitEditor(visit: $0) }
        }
    }

    /// Пока окно закрывается, удалённый расходник читать уже нельзя
    private var live: ServiceItem? {
        guard let item, !item.isDeleted, item.modelContext != nil else { return nil }
        return item
    }

    /// Срок считается по сохранённому интервалу
    private func status(_ item: ServiceItem) -> some View {
        let due = CarBook(car: cars.first, items: items, visits: visits, expenses: expenses).due(item)
        return VStack(alignment: .leading, spacing: 10) {
            Text(due.text.prefix(1).uppercased() + due.text.dropFirst())
                .foregroundStyle(due.isOverdue ? attention : .white)
                .monospacedDigit()
            if let progress = due.progress { ServiceProgress(value: progress, overdue: due.isOverdue) }
            CapsuleButton(title: "Отметить замену", prominent: true) { record = true }
                .padding(.top, 4)
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private func history(_ item: ServiceItem) -> some View {
        let list = visits.filter { $0.works.contains { $0.id == item.id } }.sorted { $0.date > $1.date }
        if !list.isEmpty {
            Section {
                ForEach(list) { v in
                    Button { editingVisit = v } label: {
                        HStack {
                            Text(v.date.dayMonthSmart).foregroundStyle(Color.primary)
                            Spacer(minLength: 12)
                            Text(v.odometer?.km ?? "").foregroundStyle(.secondary).monospacedDigit()
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } header: { formHeader("Замены") }
            .glassRows()
        }
    }

    private func save() {
        let i = item ?? ServiceItem(name: trimmed, symbol: symbol, colorIndex: colorIndex)
        i.name = trimmed
        i.symbol = symbol
        i.colorIndex = colorIndex
        i.everyKm = parseAmount(everyKm) ?? 0
        i.everyMonths = Int(min(parseAmount(everyMonths) ?? 0, 600))
        if item == nil { ctx.insert(i) }
        try? ctx.save()
        Reminders.refresh(ctx)
        if item == nil { onCreate(i) }
        dismiss()
    }
}

// MARK: - Обслуживание

/// Запись обслуживания: что сделали, на каком пробеге и когда. Всё, что выбрали впервые,
/// начинает отслеживаться само, с обычным для него сроком
struct VisitEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @Query(sort: \ServiceItem.createdAt) private var items: [ServiceItem]
    @Query private var cars: [Car]
    @Query private var visits: [ServiceVisit]
    @Query private var expenses: [Expense]
    let visit: ServiceVisit?

    @State private var amount: String
    @State private var km: String
    @State private var date: Date
    @State private var note: String
    /// id плиток: расходник или готовый вариант
    @State private var picked: Set<String>
    @State private var addOwn = false
    @State private var confirmDelete = false

    init(visit: ServiceVisit?, picked item: ServiceItem? = nil) {
        self.visit = visit
        _amount = State(initialValue: visit.flatMap { $0.amount > 0 ? amountText($0.amount) : nil } ?? "")
        _km = State(initialValue: visit?.odometer.map(amountText) ?? "")
        _date = State(initialValue: visit?.date ?? .now)
        _note = State(initialValue: visit?.note ?? "")
        _picked = State(initialValue: Set((visit?.works.map(\.id) ?? []).map(\.uuidString) + (item.map { [$0.id.uuidString] } ?? [])))
    }

    private struct Choice: Identifiable {
        let id: String
        let name: String
        let symbol: String
        let colorIndex: Int
        var item: ServiceItem?
        var preset: ServicePreset?
    }

    private static let own = "own"

    /// Сначала то, за чем уже следим, потом остальные готовые варианты и «Свой»
    private var choices: [Choice] {
        let known = Set(items.map(\.preset))
        return items.map { Choice(id: $0.id.uuidString, name: $0.name, symbol: $0.symbol, colorIndex: $0.colorIndex, item: $0) }
            + ServicePreset.all.filter { !known.contains($0.id) }
                .map { Choice(id: $0.id, name: $0.name, symbol: $0.symbol, colorIndex: $0.colorIndex, preset: $0) }
            + [Choice(id: Self.own, name: "Свой", symbol: "plus", colorIndex: 0)]
    }

    /// Работы, расходники которых с тех пор убрали из списка
    private var removed: [ServiceVisit.Work] {
        let known = Set(items.map(\.id))
        return (visit?.works ?? []).filter { !known.contains($0.id) }
    }

    private var canSave: Bool {
        !removed.isEmpty || choices.contains { picked.contains($0.id) }
    }

    var body: some View {
        let odometer = CarBook(car: cars.first, items: items, visits: visits, expenses: expenses).odometer
        let hint = Calendar.current.isDateInToday(date) ? odometer.current : odometer.km(at: date)

        NavigationStack {
            Form {
                Section {
                    PickerGrid(items: choices,
                               isSelected: { picked.contains($0.id) },
                               label: { $0.name },
                               tile: { c in
                                   if c.id == Self.own {
                                       SymbolTile(symbol: c.symbol, color: .white, size: 44)
                                   } else {
                                       ServiceTile(symbol: c.symbol, colorIndex: c.colorIndex, size: 44)
                                   }
                               },
                               onPick: pick,
                               columns: 4, lines: 2)
                        .listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8))
                } header: {
                    AmountField(text: $amount, color: moneyOut).amountHeader()
                }
                .glassRows()

                Section {
                    NumberRow(title: "Пробег", placeholder: hint.map { $0.rubWholeNumber } ?? "0", text: $km, unit: "км")
                    DateRow(title: "Дата", date: $date, until: .now)
                }
                .glassRows()

                Section {
                    TextField("Комментарий", text: $note)
                        .font(.body.weight(.medium))
                        .frame(minHeight: 32)
                }
                .glassRows()

                if let visit {
                    Section {
                        Button("Удалить запись", role: .destructive) { confirmDelete = true }
                            .confirmationDialog("Удалить запись и её расход?", isPresented: $confirmDelete,
                                                titleVisibility: .visible) {
                                Button("Удалить", role: .destructive) {
                                    CarActions.delete(visit, in: ctx)
                                    dismiss()
                                }
                            }
                    }
                    .glassRows()
                }
            }
            .carForm(visit == nil ? "Новое обслуживание" : "Обслуживание", canSave: canSave,
                     close: { dismiss() }) { save(odometer.current) }
            .sheet(isPresented: $addOwn) {
                ServiceItemEditor(item: nil) { picked.insert($0.id.uuidString) }
            }
        }
    }

    private func pick(_ c: Choice) {
        hideKeyboard()
        if c.id == Self.own {
            addOwn = true
        } else if picked.contains(c.id) {
            picked.remove(c.id)
        } else {
            picked.insert(c.id)
        }
    }

    private func save(_ odometer: Double?) {
        let v = visit ?? ServiceVisit(date: date, works: [])
        v.works = choices.filter { picked.contains($0.id) }.compactMap { c -> ServiceVisit.Work? in
            if let i = c.item { return .init(id: i.id, name: i.name) }
            guard let p = c.preset else { return nil }
            let i = ServiceItem(name: p.name, symbol: p.symbol, colorIndex: p.colorIndex, preset: p.id)
            i.everyKm = p.km
            i.everyMonths = p.months
            ctx.insert(i)
            return .init(id: i.id, name: i.name)
        } + removed
        v.date = date
        v.amount = parseAmount(amount) ?? 0
        // Сегодня пробег можно не вводить: он подсказан в поле. Для прошлых дней без ввода он неизвестен
        v.odometer = parseAmount(km) ?? (visit == nil && Calendar.current.isDateInToday(date) ? odometer : nil)
        v.note = note.trimmingCharacters(in: .whitespaces)
        CarActions.save(v, isNew: visit == nil, in: ctx)
        dismiss()
    }
}
