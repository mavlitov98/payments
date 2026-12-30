import SwiftUI
import SwiftData

/// Раздел «Авто»: пробег, сколько осталось до замен и сервисная книжка
struct AutoView: View {
    @Environment(\.addNew) private var addNew
    @Query private var cars: [Car]
    @Query private var items: [ServiceItem]
    @Query private var visits: [ServiceVisit]
    @Query private var expenses: [Expense]

    @State private var editCar = false
    @State private var editMileage = false
    @State private var showBook = false
    @State private var openItem: ServiceItem?

    var body: some View {
        let book = CarBook(car: cars.first, items: items, visits: visits, expenses: expenses)

        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if let car = cars.first {
                    ScreenHeader(subtitle: car.name, title: "Авто", onSubtitle: { editCar = true })
                    mileage(book)
                    service(book)
                    if !visits.isEmpty { bookRow(book) }
                } else {
                    ScreenHeader(subtitle: "Пока без машины", title: "Авто")
                    EmptyScreen(icon: Image("EmptyAuto"),
                                title: "Машины нет",
                                text: "Добавь её, чтобы следить за пробегом и вовремя менять расходники",
                                button: "Добавить машину") { addNew() }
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
        .sheet(isPresented: $editCar) { CarEditor(car: cars.first) }
        .sheet(isPresented: $editMileage) { MileageEditor(last: book.odometer.readings.last) }
        .sheet(isPresented: $showBook) { ServiceBookView() }
        .sheet(item: $openItem) { ServiceItemView(item: $0) }
    }

    private func mileage(_ book: CarBook) -> some View {
        Button { editMileage = true } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Пробег").font(.subheadline).foregroundStyle(.secondary)
                    Text(book.odometer.current?.km ?? "не указан")
                        .font(.system(size: 34, weight: .bold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                Image(systemName: "pencil")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(.white.opacity(0.09)))
            }
            .padding(.leading, 20)
            .padding(.trailing, 14)
            .padding(.vertical, 16)
            .card(26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Обновить пробег")
    }

    @ViewBuilder
    private func service(_ book: CarBook) -> some View {
        if items.isEmpty {
            EmptyScreen(icon: Image(systemName: "wrench.and.screwdriver"),
                        title: "Обслуживание",
                        text: "Запиши последнюю замену, и я напомню, когда подойдёт следующая",
                        button: "Записать обслуживание",
                        fills: false) { addNew() }
        } else {
            GlassSection(title: "Осталось") {
                ForEach(Array(book.sorted.enumerated()), id: \.element.item.id) { index, row in
                    if index > 0 { RowDivider() }
                    Button { openItem = row.item } label: { ServiceRow(item: row.item, due: row.due) }
                        .buttonStyle(.plain)
                }
                CapsuleButton(title: "Записать обслуживание", prominent: true) { addNew() }
                    .padding(.horizontal, 14)
                    .padding(.top, 6)
                    .padding(.bottom, 10)
            }
        }
    }

    private func bookRow(_ book: CarBook) -> some View {
        Button { showBook = true } label: {
            HStack(spacing: 12) {
                SymbolTile(symbol: "book.closed", color: Tint.steel, size: 40)
                Text("Сервисная книжка").font(.body.weight(.medium)).lineLimit(1)
                Spacer(minLength: 8)
                if book.total > 0 {
                    Text(book.total.rubWhole)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .fixedSize()
                }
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

/// Строка расходника: название и сколько осталось. Дата и прошлые замены внутри
private struct ServiceRow: View {
    let item: ServiceItem
    let due: ServiceDue

    private var color: Color {
        if due.isOverdue { return attention }
        return due.progress == nil ? .secondary : .white
    }

    var body: some View {
        HStack(spacing: 12) {
            ServiceTile(symbol: item.symbol, colorIndex: item.colorIndex)
            Text(item.name).font(.body.weight(.medium)).lineLimit(1)
            Spacer(minLength: 8)
            Text(due.short)
                .font(.body.weight(.semibold))
                .foregroundStyle(color)
                .monospacedDigit()
                .contentTransition(.numericText())
                .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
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
        .frame(height: 6)
        .animation(.snappy, value: value)
    }
}
