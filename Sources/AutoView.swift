import SwiftUI
import SwiftData

/// Раздел «Авто»: пробег, что пора менять, сервисная книжка и траты на машину за месяц
struct AutoView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.addNew) private var addNew
    @Query private var cars: [Car]
    @Query private var items: [ServiceItem]
    @Query private var visits: [ServiceVisit]
    @Query private var expenses: [Expense]
    @Binding var month: Date

    @State private var editCar = false
    @State private var showBook = false
    @State private var editingItem: ServiceItem?
    @State private var editingVisit: ServiceVisit?
    @State private var editingExpense: Expense?

    var body: some View {
        let book = CarBook(car: cars.first, items: items, visits: visits, expenses: expenses)

        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if cars.isEmpty {
                    ScreenHeader(subtitle: "Пока без машины", title: "Авто")
                    EmptyScreen(icon: Image("EmptyAuto"),
                                title: "Машины нет",
                                text: "Добавь её, чтобы следить за пробегом и вовремя менять расходники",
                                button: "Добавить машину") { addNew() }
                } else {
                    ScreenHeader(subtitle: month.monthTitle, title: "Авто", month: $month)
                    summary(book)
                    service(book)
                    bookRow
                    history
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, dockSpace)
            .animation(.snappy, value: visits.count)
            .animation(.snappy, value: items.count)
        }
        .rootScroll()
        .scrollIndicators(.hidden)
        .background(AppBackground())
        .sheet(isPresented: $editCar) { CarEditor(car: cars.first, odometer: book.odometer.current) }
        .sheet(isPresented: $showBook) { ServiceBookView() }
        .sheet(item: $editingItem) { ServiceItemEditor(item: $0) }
        .sheet(item: $editingVisit) { VisitEditor(visit: $0) }
        .sheet(item: $editingExpense) { ExpenseEditor(expense: $0) }
    }

    // MARK: Пробег

    private func summary(_ book: CarBook) -> some View {
        let driven = book.odometer.driven(from: month, to: month.addingMonths(1))
        let spent = monthExpenses.reduce(0) { $0 + $1.amount }
        return Button { editCar = true } label: {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Пробег").font(.subheadline).foregroundStyle(.secondary)
                    Text(book.odometer.current?.km ?? "не указан")
                        .font(.system(size: 38, weight: .bold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                HStack(alignment: .top, spacing: 12) {
                    StatCell(label: "За месяц", value: drivenText(driven))
                    StatCell(label: "Потрачено", value: spent > 0 ? spent.rubWhole : "—")
                    StatCell(label: "Километр", value: perKm(spent, driven?.km))
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Открыть данные машины")
    }

    private func drivenText(_ driven: (km: Double, approx: Bool)?) -> String {
        guard let driven else { return "—" }
        return driven.approx ? "≈ " + max((driven.km / 10).rounded() * 10, 10).km : driven.km.km
    }

    /// Без заправок цена километра ничего не значит
    private func perKm(_ spent: Double, _ driven: Double?) -> String {
        guard let driven, driven > 0, monthExpenses.contains(where: { $0.category == .fuel }) else { return "—" }
        return ((spent / driven * 10).rounded() / 10).rub
    }

    // MARK: Обслуживание

    @ViewBuilder
    private func service(_ book: CarBook) -> some View {
        if items.isEmpty {
            EmptyScreen(icon: Image(systemName: "wrench.and.screwdriver"),
                        title: "Обслуживание",
                        text: "Запиши последнюю замену, и я напомню, когда подойдёт следующая",
                        button: "Записать обслуживание",
                        fills: false) { addNew() }
        } else {
            GlassSection(title: "Обслуживание") {
                ForEach(Array(book.sorted.enumerated()), id: \.element.item.id) { index, row in
                    if index > 0 { RowDivider() }
                    Button { editingItem = row.item } label: { ServiceRow(item: row.item, due: row.due) }
                        .buttonStyle(.plain)
                }
            }
        }
    }

    private var bookRow: some View {
        Button { showBook = true } label: {
            HStack(spacing: 12) {
                SymbolTile(symbol: "book.closed.fill", color: Tint.steel, size: 40)
                Text("Сервисная книжка").font(.body.weight(.medium))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .card(26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: История месяца

    private var monthExpenses: [Expense] {
        expenses.filter {
            CarBook.categories.contains($0.category)
                && Calendar.current.isDate($0.date, equalTo: month, toGranularity: .month)
        }
    }

    private struct Entry: Identifiable {
        let id: UUID
        let date: Date
        let title: String
        let km: Double?
        let amount: Double
        let symbol: String
        let color: Color
        var visit: ServiceVisit?
        var expense: Expense?

        var subtitle: String {
            [date.dayNear, km?.km].compactMap { $0 }.joined(separator: ", ")
        }
    }

    /// Обслуживание и его трата — одна строка
    private var entries: [Entry] {
        let linked = Set(visits.compactMap(\.expenseID))
        let mine = visits
            .filter { Calendar.current.isDate($0.date, equalTo: month, toGranularity: .month) }
            .map { v in
                Entry(id: v.id, date: v.date, title: v.title, km: v.odometer, amount: v.amount,
                      symbol: ExpenseCategory.carService.symbol, color: ExpenseCategory.carService.color, visit: v)
            }
        let other = monthExpenses.filter { !linked.contains($0.id) }.map { e in
            Entry(id: e.id, date: e.date, title: e.note.isEmpty || e.category == .fuel ? e.category.title : e.note,
                  km: e.odometer, amount: e.amount, symbol: e.category.symbol, color: e.category.color, expense: e)
        }
        return (mine + other).sorted { $0.date > $1.date }
    }

    @ViewBuilder
    private var history: some View {
        let list = entries
        if !list.isEmpty {
            GlassSection(title: month.monthName) {
                ForEach(Array(list.enumerated()), id: \.element.id) { index, e in
                    if index > 0 { RowDivider() }
                    Button {
                        editingVisit = e.visit
                        editingExpense = e.expense
                    } label: { entryRow(e) }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) {
                            withAnimation {
                                if let v = e.visit { CarActions.delete(v, in: ctx) }
                                if let x = e.expense {
                                    ctx.delete(x)
                                    try? ctx.save()
                                    Reminders.refresh(ctx)
                                }
                            }
                        } label: { Label("Удалить", systemImage: "trash") }
                    }
                }
            }
        }
    }

    private func entryRow(_ e: Entry) -> some View {
        HStack(spacing: 12) {
            SymbolTile(symbol: e.symbol, color: e.color, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(e.title).font(.body.weight(.medium)).lineLimit(1)
                Text(e.subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if e.amount > 0 {
                Text(e.amount.rub)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(moneyOut)
                    .monospacedDigit()
                    .fixedSize()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

/// Плитка расходника цвета из общей палитры
struct ServiceTile: View {
    let symbol: String
    let colorIndex: Int
    var size: CGFloat = 40

    var body: some View {
        SymbolTile(symbol: symbol, color: DebtAvatar.color(name: symbol, index: colorIndex), size: size)
    }
}

/// Строка обслуживания: сколько осталось. Нажатие открывает расходник
private struct ServiceRow: View {
    let item: ServiceItem
    let due: ServiceDue

    var body: some View {
        HStack(spacing: 12) {
            ServiceTile(symbol: item.symbol, colorIndex: item.colorIndex)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name).font(.body.weight(.medium)).lineLimit(1)
                Text(due.text)
                    .font(.footnote)
                    .foregroundStyle(due.isOverdue ? attention : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                if let progress = due.progress {
                    ServiceProgress(value: progress, overdue: due.isOverdue).padding(.top, 3)
                }
            }
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

struct ServiceProgress: View {
    let value: Double
    let overdue: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.12))
                Capsule().fill(overdue ? attention : accentBlue)
                    .frame(width: geo.size.width * value)
            }
        }
        .frame(height: 4)
        .animation(.snappy, value: value)
    }
}
