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

    init(car: Car?) {
        self.car = car
        _name = State(initialValue: car?.name ?? "")
        _plate = State(initialValue: car?.plate ?? "")
        _year = State(initialValue: car.flatMap { $0.year > 0 ? String($0.year) : nil } ?? "")
        _vin = State(initialValue: car?.vin ?? "")
        _km = State(initialValue: "")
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
                if car == nil {
                    Section {
                        NumberRow(title: "Пробег", text: $km, unit: "км")
                    }
                    .glassRows()
                }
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
        if let value = parseAmount(km) {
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

// MARK: - Пробег

/// Новый пробег: одно число
struct MileageEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @Query private var cars: [Car]
    let last: OdometerReading?
    @State private var text: String

    init(last: OdometerReading?) {
        self.last = last
        _text = State(initialValue: last.map { amountText($0.km) } ?? "")
    }

    private var value: Double? { parseAmount(text) }

    /// Сколько проехал с прошлой записи
    private var note: (text: String, color: Color) {
        guard let last else { return (" ", .secondary) }
        let day = last.date.dayNear.lowercased()
        let diff = (value ?? last.km) - last.km
        if diff > 0 { return ("+\(diff.km), прошлая запись \(day)", accentBlue) }
        if diff < 0 { return ("меньше прошлой записи: \(last.km.km)", attention) }
        return ("записано \(day)", .secondary)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 10) {
                AmountField(title: "Пробег", text: $text, unit: "км", autofocus: true, always: true)
                Text(note.text)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(note.color)
                    .monospacedDigit()
                    .padding(.horizontal, 16)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .navigationTitle("Новый пробег")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: save) { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .disabled(value == nil)
                        .accessibilityLabel("Сохранить")
                }
            }
        }
        .presentationDetents([.height(210)])
        .presentationBackground(AppTheme.current.background)
    }

    private func save() {
        if let car = cars.first, let value, value != last?.km {
            car.odometer = value
            car.odometerDate = .now
            try? ctx.save()
            Reminders.refresh(ctx)
        }
        dismiss()
    }
}

// MARK: - Расходник

/// Экран расходника: сколько осталось, до какого числа и прошлые замены. Настройка за карандашом
struct ServiceItemView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var cars: [Car]
    @Query private var items: [ServiceItem]
    @Query private var visits: [ServiceVisit]
    @Query private var expenses: [Expense]
    let item: ServiceItem

    @State private var edit = false
    @State private var record = false
    @State private var editingVisit: ServiceVisit?

    /// Пока окно закрывается, удалённый расходник читать уже нельзя
    private var live: ServiceItem? {
        guard !item.isDeleted, item.modelContext != nil else { return nil }
        return item
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let live {
                    VStack(spacing: 22) {
                        status(live)
                        history(live)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 30)
                }
            }
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .navigationTitle(live?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { edit = true } label: { Image(systemName: "pencil") }
                        .accessibilityLabel("Изменить")
                }
            }
            .sheet(isPresented: $edit) { ServiceItemEditor(item: item, onDelete: { dismiss() }) }
            .sheet(isPresented: $record) { VisitEditor(visit: nil, picked: item) }
            .sheet(item: $editingVisit) { VisitEditor(visit: $0) }
        }
    }

    private func status(_ item: ServiceItem) -> some View {
        let due = CarBook(car: cars.first, items: items, visits: visits, expenses: expenses).due(item)
        let text = due.detail
        return VStack(alignment: .leading, spacing: 0) {
            Text(text.label).font(.subheadline).foregroundStyle(.secondary)
            Text(text.value)
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(due.isOverdue ? attention : .white)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, 2)
            if let progress = due.progress {
                ServiceProgress(value: progress, overdue: due.isOverdue).padding(.top, 12)
            }
            if !text.note.isEmpty {
                Text(text.note)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .padding(.top, 9)
            }
            CapsuleButton(title: "Записать замену", prominent: true) { record = true }
                .padding(.top, 16)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(26)
    }

    @ViewBuilder
    private func history(_ item: ServiceItem) -> some View {
        let list = visits.filter { $0.works.contains { $0.id == item.id } }.sorted { $0.date > $1.date }
        if !list.isEmpty {
            GlassSection(title: "Замены") {
                ForEach(Array(list.enumerated()), id: \.element.id) { index, v in
                    if index > 0 {
                        Rectangle().fill(.white.opacity(0.1)).frame(height: 0.5).padding(.leading, 16)
                    }
                    Button { editingVisit = v } label: { visitRow(v, item.id) }
                        .buttonStyle(.plain)
                }
            }
        }
    }

    private func visitRow(_ v: ServiceVisit, _ id: UUID) -> some View {
        let amount = v.priced.first { $0.work.id == id }?.amount ?? 0
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(v.date.dayNear).font(.body.weight(.medium))
                if let km = v.odometer {
                    Text(km.km).font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            Spacer(minLength: 8)
            if amount > 0 {
                Text(amount.rub).font(.body.weight(.semibold)).monospacedDigit().fixedSize()
            }
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

/// Настройка расходника: название, значок и как часто менять. Без `item` — новый свой
struct ServiceItemEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    let item: ServiceItem?
    /// Свой расходник: можно менять значок и цвет
    private let own: Bool
    private let onDelete: () -> Void
    /// Получает созданный расходник
    private let onCreate: (ServiceItem) -> Void

    @State private var name: String
    @State private var symbol: String
    @State private var colorIndex: Int
    @State private var everyKm: String
    @State private var everyMonths: String
    @State private var showLook: Bool
    /// Значок выбран руками, по названию его больше не подбираем
    @State private var symbolByHand: Bool
    @State private var confirmDelete = false

    init(item: ServiceItem?, onDelete: @escaping () -> Void = {}, onCreate: @escaping (ServiceItem) -> Void = { _ in }) {
        self.item = item
        let item = item.flatMap { $0.isDeleted || $0.modelContext == nil ? nil : $0 }
        own = item?.preset.isEmpty ?? true
        self.onDelete = onDelete
        self.onCreate = onCreate
        _name = State(initialValue: item?.name ?? "")
        _symbol = State(initialValue: item?.symbol ?? "wrench.and.screwdriver")
        _colorIndex = State(initialValue: item?.colorIndex ?? 0)
        _everyKm = State(initialValue: item.flatMap { $0.everyKm > 0 ? amountText($0.everyKm) : nil } ?? "")
        _everyMonths = State(initialValue: item.flatMap { $0.everyMonths > 0 ? String($0.everyMonths) : nil } ?? "")
        _showLook = State(initialValue: item == nil)
        _symbolByHand = State(initialValue: item != nil)
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        if own {
                            Button {
                                hideKeyboard()
                                withAnimation(.snappy) { showLook.toggle() }
                            } label: { tile }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Значок и цвет")
                        } else {
                            tile
                        }
                        TextField("Название", text: $name).font(.body.weight(.medium))
                    }
                }
                .glassRows()

                if own, showLook {
                    Section {
                        PersonLookPicker(name: trimmed, icon: pickedSymbol, colorIndex: $colorIndex, icons: ServicePreset.icons)
                            .listRowInsets(EdgeInsets())
                    }
                    .listRowBackground(Color.clear)
                }

                Section {
                    NumberRow(title: "Пробег", placeholder: "не задан", text: $everyKm, unit: "км")
                    NumberRow(title: "Время", placeholder: "не задано", text: $everyMonths, unit: "мес.")
                } header: { formHeader("Менять каждые") }
                .glassRows()

                if let item {
                    Section {
                        Button("Больше не следить", role: .destructive) { confirmDelete = true }
                            .confirmationDialog("Убрать «\(trimmed)» из обслуживания?", isPresented: $confirmDelete,
                                                titleVisibility: .visible) {
                                Button("Убрать", role: .destructive) {
                                    dismiss()
                                    onDelete()
                                    ctx.delete(item)
                                    try? ctx.save()
                                    Reminders.refresh(ctx)
                                }
                            } message: { Text("Записи в сервисной книжке останутся.") }
                    }
                    .glassRows()
                }
            }
            .carForm(item == nil ? "Свой расходник" : "Расходник", canSave: !trimmed.isEmpty,
                     close: { dismiss() }, save: save)
            .onChange(of: name) { _, new in
                guard !symbolByHand, let guess = ServicePreset.guess(new) else { return }
                symbol = guess
            }
        }
    }

    private var tile: some View {
        ServiceTile(symbol: symbol, colorIndex: colorIndex, size: 38).animation(.snappy, value: symbol)
    }

    private var pickedSymbol: Binding<String> {
        Binding(get: { symbol }, set: { symbol = $0; symbolByHand = true })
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

/// Что можно отметить в записи: расходник, готовый вариант или работа, за которой больше не следим
private struct WorkChoice: Identifiable {
    let id: String
    let name: String
    var item: ServiceItem?
    var preset: ServicePreset?
    var work: ServiceVisit.Work?
}

/// Запись обслуживания: пробег, дата и сумма каждой работы. Всё, что выбрали впервые,
/// начинает отслеживаться само, с обычным для него сроком
struct VisitEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @Query private var items: [ServiceItem]
    @Query private var cars: [Car]
    @Query private var visits: [ServiceVisit]
    @Query private var expenses: [Expense]
    let visit: ServiceVisit?
    private let oldWorks: [ServiceVisit.Work]
    private let hadNote: Bool

    @State private var km: String
    @State private var date: Date
    @State private var note: String
    /// Отмеченные работы: id расходника или готового варианта
    @State private var picked: Set<String>
    @State private var sums: [String: String]
    /// Готовые варианты, добавленные через «Другое»
    @State private var extra: [String] = []
    @State private var addOther = false
    @State private var confirmDelete = false
    @FocusState private var focus: String?

    init(visit: ServiceVisit?, picked item: ServiceItem? = nil) {
        self.visit = visit
        // Удалённую запись читать уже нельзя, а окно ещё закрывается
        let visit = visit.flatMap { $0.isDeleted || $0.modelContext == nil ? nil : $0 }
        oldWorks = visit?.works ?? []
        hadNote = !(visit?.note ?? "").isEmpty
        _km = State(initialValue: visit?.odometer.map(amountText) ?? "")
        _date = State(initialValue: visit?.date ?? .now)
        _note = State(initialValue: visit?.note ?? "")
        _picked = State(initialValue: Set((visit?.works.map(\.id.uuidString) ?? []) + (item.map { [$0.id.uuidString] } ?? [])))
        var sums: [String: String] = [:]
        for p in visit?.priced ?? [] where p.amount > 0 {
            sums[p.work.id.uuidString] = groupedAmount(amountText(p.amount))
        }
        _sums = State(initialValue: sums)
    }

    /// Пока ни за чем не следим, предлагаем обычное ТО
    private static let starters = ["engineOil", "oilFilter", "airFilter", "cabinFilter"]

    private func choices(_ book: CarBook) -> [WorkChoice] {
        let tracked = book.sorted.map { WorkChoice(id: $0.item.id.uuidString, name: $0.item.name, item: $0.item) }
        let known = Set(tracked.map(\.id))
        let gone = oldWorks.filter { !known.contains($0.id.uuidString) }
            .map { WorkChoice(id: $0.id.uuidString, name: $0.name, work: $0) }
        let ids = (tracked.isEmpty ? Self.starters : []) + extra
        let used = Set(items.map(\.preset))
        let presets = ServicePreset.all.filter { ids.contains($0.id) && !used.contains($0.id) }
            .map { WorkChoice(id: $0.id, name: $0.name, preset: $0) }
        return tracked + gone + presets
    }

    var body: some View {
        let book = CarBook(car: cars.first, items: items, visits: visits, expenses: expenses)
        let odometer = book.odometer
        let hint = Calendar.current.isDateInToday(date) ? odometer.current : odometer.km(at: date)
        let list = choices(book)
        let chosen = list.filter { picked.contains($0.id) }

        NavigationStack {
            Form {
                Section {
                    NumberRow(title: "Пробег", placeholder: hint.map { $0.rubWholeNumber } ?? "0", text: $km, unit: "км")
                    DateRow(title: "Дата", date: $date, until: .now)
                }
                .glassRows()

                Section {
                    ForEach(list) { workRow($0) }
                    Button {
                        hideKeyboard()
                        addOther = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "plus").font(.body.weight(.semibold)).frame(width: 26)
                            Text("Другое")
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(accentBlue)
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .glassRows()

                Section {
                    HStack {
                        Text("Итого")
                        Spacer(minLength: 12)
                        Text(total(chosen).rub)
                            .fontWeight(.semibold)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }
                    .frame(minHeight: 32)
                    // Комментарий остался у старых записей
                    if hadNote {
                        TextField("Комментарий", text: $note).frame(minHeight: 32)
                    }
                }
                .glassRows()

                if let visit {
                    Section {
                        Button("Удалить запись", role: .destructive) { confirmDelete = true }
                            .confirmationDialog("Удалить запись и её расход?", isPresented: $confirmDelete,
                                                titleVisibility: .visible) {
                                Button("Удалить", role: .destructive) {
                                    dismiss()
                                    CarActions.delete(visit, in: ctx)
                                }
                            }
                    }
                    .glassRows()
                }
            }
            .carForm("Обслуживание", canSave: !chosen.isEmpty,
                     close: { dismiss() }) { save(chosen, odometer.current) }
            .sheet(isPresented: $addOther) {
                OtherWorks(shown: Set(list.compactMap { $0.item?.preset ?? $0.preset?.id })) { id, isPreset in
                    if isPreset { extra.append(id) }
                    picked.insert(id)
                }
            }
        }
    }

    /// Кружок и название отмечают работу, справа её сумма. Место под сумму есть всегда, строка не прыгает
    private func workRow(_ c: WorkChoice) -> some View {
        let on = picked.contains(c.id)
        return HStack(spacing: 12) {
            Button { toggle(c.id) } label: {
                HStack(spacing: 12) {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(on ? accentBlue : Color.white.opacity(0.32))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 26)
                    Text(c.name).foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
            HStack(spacing: 5) {
                TextField("0", text: sum(c.id))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .focused($focus, equals: c.id)
                    .frame(width: 88)
                    .accessibilityLabel("Сумма, \(c.name)")
                Text("₽").foregroundStyle(.secondary)
            }
            .opacity(on ? 1 : 0)
            .allowsHitTesting(on)
            .accessibilityHidden(!on)
        }
        .sensoryFeedback(.selection, trigger: on)
    }

    private func toggle(_ id: String) {
        withAnimation(.snappy) {
            if picked.contains(id) {
                picked.remove(id)
                if focus == id { focus = nil }
            } else {
                picked.insert(id)
                focus = id
            }
        }
    }

    private func sum(_ id: String) -> Binding<String> {
        Binding(get: { sums[id] ?? "" }, set: { sums[id] = groupedAmount($0) })
    }

    private func amount(_ id: String) -> Double { parseAmount(sums[id] ?? "") ?? 0 }

    private func total(_ list: [WorkChoice]) -> Double { list.reduce(0) { $0 + amount($1.id) } }

    private func save(_ chosen: [WorkChoice], _ odometer: Double?) {
        let v = visit ?? ServiceVisit(date: date, works: [])
        v.works = chosen.compactMap { c -> ServiceVisit.Work? in
            let sum = amount(c.id)
            if let i = c.item { return .init(id: i.id, name: i.name, amount: sum) }
            if let w = c.work { return .init(id: w.id, name: w.name, amount: sum) }
            guard let p = c.preset else { return nil }
            let i = ServiceItem(name: p.name, symbol: p.symbol, colorIndex: p.colorIndex, preset: p.id)
            i.everyKm = p.km
            i.everyMonths = p.months
            ctx.insert(i)
            return .init(id: i.id, name: i.name, amount: sum)
        }
        v.date = date
        v.amount = total(chosen)
        // Сегодня пробег можно не вводить: он подсказан в поле. Для прошлых дней без ввода он неизвестен
        v.odometer = parseAmount(km) ?? (visit == nil && Calendar.current.isDateInToday(date) ? odometer : nil)
        v.note = note.trimmingCharacters(in: .whitespaces)
        CarActions.save(v, isNew: visit == nil, in: ctx)
        dismiss()
    }
}

/// «Другое»: готовые расходники, которых ещё нет в записи, и свой
private struct OtherWorks: View {
    @Environment(\.dismiss) private var dismiss
    /// Готовые варианты, которые в записи уже есть
    let shown: Set<String>
    let onPick: (_ id: String, _ isPreset: Bool) -> Void
    @State private var addOwn = false

    private struct Tile: Identifiable {
        let id: String
        let name: String
        let symbol: String
        let colorIndex: Int
    }

    private static let own = "own"

    private var tiles: [Tile] {
        ServicePreset.all.filter { !shown.contains($0.id) }
            .map { Tile(id: $0.id, name: $0.name, symbol: $0.symbol, colorIndex: $0.colorIndex) }
            + [Tile(id: Self.own, name: "Свой", symbol: "plus", colorIndex: 0)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                PickerGrid(items: tiles,
                           isSelected: { _ in false },
                           label: { $0.name },
                           tile: { t in
                               if t.id == Self.own {
                                   SymbolTile(symbol: t.symbol, color: Tint.graphite, size: 48)
                               } else {
                                   ServiceTile(symbol: t.symbol, colorIndex: t.colorIndex, size: 48)
                               }
                           },
                           onPick: { t in
                               if t.id == Self.own { addOwn = true } else { pick(t.id, true) }
                           },
                           columns: 4, lines: 2)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .card(26)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .navigationTitle("Другое")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
            }
            .sheet(isPresented: $addOwn) {
                ServiceItemEditor(item: nil, onCreate: { pick($0.id.uuidString, false) })
            }
        }
    }

    private func pick(_ id: String, _ isPreset: Bool) {
        onPick(id, isPreset)
        dismiss()
    }
}
