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

// MARK: - Новый расходник

/// «Что меняем»: готовые расходники и «Свой». Уже добавленные отмечены галочкой
struct ServicePresetPicker: View {
    @Environment(\.dismiss) private var dismiss
    let items: [ServiceItem]
    let odometer: Double?
    @State private var path: [String] = []

    var body: some View {
        let added = Set(items.map(\.preset))
        NavigationStack(path: $path) {
            ScrollView {
                PickerGrid(items: ServicePreset.all,
                           isSelected: { added.contains($0.id) },
                           label: { $0.name },
                           tile: { p in
                               if p.id == ServicePreset.own {
                                   SymbolTile(symbol: p.symbol, color: .white, size: 52)
                               } else {
                                   ServiceTile(symbol: p.symbol, colorIndex: p.colorIndex, size: 52)
                               }
                           },
                           onPick: { p in if !added.contains(p.id) { path = [p.id] } },
                           columns: 4, lines: 2)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .navigationTitle("Что меняем")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
            }
            .navigationDestination(for: String.self) { id in
                if let preset = ServicePreset.all.first(where: { $0.id == id }) {
                    ServiceItemForm(preset: preset, odometer: odometer) { dismiss() }
                }
            }
        }
    }
}

/// Уже созданный расходник в отдельном окне
struct ServiceItemEditor: View {
    @Environment(\.dismiss) private var dismiss
    let item: ServiceItem
    let hasVisits: Bool
    let odometer: Double?

    var body: some View {
        NavigationStack {
            ServiceItemForm(item: item, hasVisits: hasVisits, odometer: odometer) { dismiss() }
        }
    }
}

private struct ServiceItemForm: View {
    @Environment(\.modelContext) private var ctx
    let item: ServiceItem?
    let preset: String
    /// Замены уже записаны: последнюю знаем из них
    let hasVisits: Bool
    let odometer: Double?
    let done: () -> Void

    @State private var name: String
    @State private var symbol: String
    @State private var colorIndex: Int
    @State private var lastKm: String
    @State private var lastDate: Date?
    @State private var everyKm: String
    @State private var everyMonths: String
    @State private var confirmDelete = false

    init(preset: ServicePreset, odometer: Double?, done: @escaping () -> Void) {
        let own = preset.id == ServicePreset.own
        item = nil
        self.preset = own ? "" : preset.id
        hasVisits = false
        self.odometer = odometer
        self.done = done
        _name = State(initialValue: own ? "" : preset.name)
        _symbol = State(initialValue: own ? ServicePreset.icons[0].symbol : preset.symbol)
        _colorIndex = State(initialValue: preset.colorIndex)
        _lastKm = State(initialValue: "")
        _lastDate = State(initialValue: nil)
        _everyKm = State(initialValue: preset.km > 0 ? amountText(preset.km) : "")
        _everyMonths = State(initialValue: preset.months > 0 ? String(preset.months) : "")
    }

    init(item: ServiceItem, hasVisits: Bool, odometer: Double?, done: @escaping () -> Void) {
        self.item = item
        preset = item.preset
        self.hasVisits = hasVisits
        self.odometer = odometer
        self.done = done
        _name = State(initialValue: item.name)
        _symbol = State(initialValue: item.symbol)
        _colorIndex = State(initialValue: item.colorIndex)
        _lastKm = State(initialValue: item.startKm.map(amountText) ?? "")
        _lastDate = State(initialValue: item.startDate)
        _everyKm = State(initialValue: item.everyKm > 0 ? amountText(item.everyKm) : "")
        _everyMonths = State(initialValue: item.everyMonths > 0 ? String(item.everyMonths) : "")
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    ServiceTile(symbol: symbol, colorIndex: colorIndex, size: 38)
                        .animation(.snappy, value: symbol)
                    TextField("Название", text: $name).font(.body.weight(.medium))
                }
            }
            .glassRows()

            if preset.isEmpty {
                Section {
                    PersonLookPicker(name: trimmed, icon: $symbol, colorIndex: $colorIndex, icons: ServicePreset.icons)
                        .listRowInsets(EdgeInsets())
                }
                .listRowBackground(Color.clear)
            }

            if !hasVisits {
                Section {
                    NumberRow(title: "Пробег", placeholder: odometer.map { $0.rubWholeNumber } ?? "0",
                              text: $lastKm, unit: "км")
                    OptionalDateRow(title: "Дата", emptyTitle: "Не помню", date: $lastDate,
                                    from: Date.now.addingMonths(-30 * 12), suggested: .now, until: .now)
                } header: { header("Последняя замена") }
                .glassRows()
            }

            Section {
                NumberRow(title: "Каждые", placeholder: "не важно", text: $everyKm, unit: "км")
                NumberRow(title: "Или через", placeholder: "не важно", text: $everyMonths, unit: "мес.")
            } header: { header("Повторять") }
            .glassRows()

            if let item {
                Section {
                    Button("Удалить", role: .destructive) { confirmDelete = true }
                        .confirmationDialog("Удалить «\(item.name)»?", isPresented: $confirmDelete,
                                            titleVisibility: .visible) {
                            Button("Удалить", role: .destructive) {
                                ctx.delete(item)
                                try? ctx.save()
                                Reminders.refresh(ctx)
                                done()
                            }
                        } message: { Text("Записи в сервисной книжке останутся.") }
                }
                .glassRows()
            }
        }
        .carForm(item == nil ? "Новый расходник" : "Расходник", canSave: !trimmed.isEmpty,
                 close: item == nil ? nil : done, save: save)
    }

    private func header(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(onBackground)
            .textCase(nil)
    }

    private func save() {
        let i = item ?? ServiceItem(name: trimmed, symbol: symbol, colorIndex: colorIndex, preset: preset)
        i.name = trimmed
        i.symbol = symbol
        i.colorIndex = colorIndex
        i.everyKm = parseAmount(everyKm) ?? 0
        i.everyMonths = Int(min(parseAmount(everyMonths) ?? 0, 600))
        if !hasVisits {
            i.startKm = parseAmount(lastKm)
            i.startDate = lastDate?.noon
        }
        if item == nil { ctx.insert(i) }
        try? ctx.save()
        Reminders.refresh(ctx)
        done()
    }
}

// MARK: - Отметка о замене

struct VisitEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @Query(sort: \ServiceItem.createdAt) private var items: [ServiceItem]
    @Query private var cars: [Car]
    @Query private var visits: [ServiceVisit]
    @Query private var expenses: [Expense]
    let visit: ServiceVisit?
    /// Расходник, у которого нажали кружок
    let main: ServiceItem?

    @State private var amount: String
    @State private var km: String
    @State private var date: Date
    @State private var note: String
    @State private var picked: Set<UUID>
    @State private var confirmDelete = false

    init(visit: ServiceVisit?, main: ServiceItem?) {
        self.visit = visit
        self.main = main
        _amount = State(initialValue: visit.flatMap { $0.amount > 0 ? amountText($0.amount) : nil } ?? "")
        _km = State(initialValue: visit?.odometer.map(amountText) ?? "")
        _date = State(initialValue: visit?.date ?? .now)
        _note = State(initialValue: visit?.note ?? "")
        _picked = State(initialValue: Set(visit?.works.map(\.id) ?? main.map { [$0.id] } ?? []))
    }

    /// Работы записи: выбранные расходники и те, что с тех пор удалили из списка
    private var works: [ServiceVisit.Work] {
        let known = Set(items.map(\.id))
        let removed = (visit?.works ?? []).filter { !known.contains($0.id) }
        // Главный расходник — первым: по нему называется запись
        let chosen = items.filter { picked.contains($0.id) }
            .sorted { a, b in a.id == main?.id && b.id != main?.id }
        return chosen.map { .init(id: $0.id, name: $0.name) } + removed
    }

    var body: some View {
        let odometer = CarBook(car: cars.first, items: items, visits: visits, expenses: expenses).odometer.current
        let others = items.filter { $0.id != main?.id }

        NavigationStack {
            Form {
                Section {
                    NumberRow(title: "Пробег", placeholder: odometer.map { $0.rubWholeNumber } ?? "0", text: $km, unit: "км")
                    DateRow(title: "Дата", date: $date, until: .now)
                } header: {
                    AmountField(text: $amount, color: moneyOut, autofocus: visit == nil).amountHeader()
                }
                .glassRows()

                if !others.isEmpty {
                    Section {
                        PickerGrid(items: others,
                                   isSelected: { picked.contains($0.id) },
                                   label: { $0.name },
                                   tile: { ServiceTile(symbol: $0.symbol, colorIndex: $0.colorIndex, size: 44) },
                                   onPick: { i in
                                       if picked.contains(i.id) { picked.remove(i.id) } else { picked.insert(i.id) }
                                   },
                                   columns: 4, lines: 2)
                            .listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8))
                    } header: {
                        Text(main == nil ? "Что сделано" : "Заодно поменял")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(onBackground)
                            .textCase(nil)
                    }
                    .glassRows()
                }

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
            .carForm(main?.name ?? "Обслуживание", canSave: !works.isEmpty, close: { dismiss() }) { save(odometer) }
        }
    }

    private func save(_ odometer: Double?) {
        let v = visit ?? ServiceVisit(date: date, works: [])
        v.works = works
        v.date = date
        v.amount = parseAmount(amount) ?? 0
        // Пробег не ввели: для сегодняшней замены берём последний известный, он и подсказан в поле
        v.odometer = parseAmount(km) ?? (visit == nil && Calendar.current.isDateInToday(date) ? odometer : nil)
        v.note = note.trimmingCharacters(in: .whitespaces)
        CarActions.save(v, isNew: visit == nil, in: ctx)
        dismiss()
    }
}
