import SwiftUI
import SwiftData

struct CalendarView: View {
    @Environment(\.modelContext) private var ctx
    @Query(sort: \Payment.dueDate) private var all: [Payment]
    @State private var month = Date.now.startOfMonth
    @State private var selected = Calendar.current.startOfDay(for: .now)
    @State private var showAdd = false
    @State private var editing: Payment?

    private let cal = Calendar.current
    private let weekdays = ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]

    private var inMonth: [Payment] {
        all.filter { cal.isDate($0.dueDate, equalTo: month, toGranularity: .month) }
    }
    private var byDay: [Int: [Payment]] {
        Dictionary(grouping: inMonth) { cal.component(.day, from: $0.dueDate) }
    }
    private var daysInMonth: Int { cal.range(of: .day, in: .month, for: month)?.count ?? 30 }
    /// Сколько пустых клеток перед 1-м числом (неделя с понедельника)
    private var leading: Int { (cal.component(.weekday, from: month) + 5) % 7 }
    private var selectedItems: [Payment] {
        all.filter { cal.isDate($0.dueDate, inSameDayAs: selected) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                grid
                dayList
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
            .animation(.snappy, value: selected)
        }
        .scrollIndicators(.hidden)
        .background(AppBackground())
        .sheet(isPresented: $showAdd) {
            PaymentEditor(payment: nil, suggestedMonth: month, suggestedDate: selected)
        }
        .sheet(item: $editing) { p in
            PaymentEditor(payment: p, suggestedMonth: month)
        }
    }

    // MARK: Шапка

    private var header: some View {
        let total = inMonth.reduce(0) { $0 + $1.amount }
        return HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text(inMonth.isEmpty ? "Платежей нет"
                     : "\(inMonth.count) \(ruPayments(inMonth.count)) · \(total.rub)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(month.monthName)
                    .font(.system(size: 34, weight: .bold))
                    .contentTransition(.opacity)
            }
            Spacer()
            HStack(spacing: 0) {
                Button { shiftMonth(-1) } label: {
                    Image(systemName: "chevron.left").frame(width: 40, height: 40)
                }
                .accessibilityLabel("Предыдущий месяц")
                Button { shiftMonth(1) } label: {
                    Image(systemName: "chevron.right").frame(width: 40, height: 40)
                }
                .accessibilityLabel("Следующий месяц")
            }
            .font(.system(size: 17, weight: .semibold))
            .buttonStyle(.plain)
            .padding(.horizontal, 2)
            .glassEffect(.regular.interactive(), in: Capsule())

            Button { showAdd = true } label: {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Добавить платёж")
        }
        .padding(.top, 8)
    }

    private func shiftMonth(_ n: Int) {
        withAnimation(.snappy) {
            month = month.addingMonths(n)
            selected = cal.isDate(month, equalTo: .now, toGranularity: .month)
                ? cal.startOfDay(for: .now) : month
        }
    }

    // MARK: Сетка

    private var grid: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { i, w in
                    Text(w)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(i >= 5 ? Color(hex: 0xFF8C8C).opacity(0.9) : .secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(0..<(leading + daysInMonth), id: \.self) { i in
                    if i < leading {
                        Color.clear.frame(height: 52)
                    } else {
                        dayCell(i - leading + 1, column: i % 7)
                    }
                }
            }
            HStack(spacing: 14) {
                legend(.orange, "скоро")
                legend(Color(hex: 0x7FAEFF), "предстоит")
                legend(.green, "оплачено")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .padding(.top, 4)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 14)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text)
        }
    }

    @ViewBuilder
    private func dayCell(_ day: Int, column: Int) -> some View {
        let date = cal.date(byAdding: .day, value: day - 1, to: month) ?? month
        let items = byDay[day] ?? []
        let sum = items.reduce(0) { $0 + $1.amount }
        let allPaid = !items.isEmpty && items.allSatisfy(\.isPaid)
        let delta = date.daysFromToday
        let soon = !allPaid && !items.isEmpty && delta <= 3
        let accent: Color = allPaid ? .green : soon ? .orange : Color(hex: 0x7FAEFF)
        let isSelected = cal.isDate(date, inSameDayAs: selected)
        let isToday = delta == 0
        let numberColor: Color = isSelected ? .white
            : delta < 0 ? .white.opacity(0.45)
            : column >= 5 ? Color(hex: 0xFFAAAA) : .white

        Button {
            selected = date
        } label: {
            VStack(spacing: 3) {
                Text("\(day)")
                    .font(.system(size: 15, weight: isToday || isSelected ? .bold : .medium))
                    .foregroundStyle(numberColor)
                if !items.isEmpty {
                    Text(shortSum(sum))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(isSelected ? .white : accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .padding(.top, 7)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .top)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isSelected ? Color(hex: 0x2F7BFF) : items.isEmpty ? Color.clear : accent.opacity(0.16))
                    .shadow(color: isSelected ? Color(hex: 0x2F7BFF).opacity(0.45) : .clear, radius: 9, y: 5)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(isToday ? Color.white.opacity(0.55) : isSelected ? Color.white.opacity(0.35) : Color.clear,
                                  lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(date.dayMonth)" + (items.isEmpty ? "" : ", \(sum.rub)"))
    }

    // MARK: Платежи выбранного дня

    private var dayList: some View {
        let sum = selectedItems.reduce(0) { $0 + $1.amount }
        let delta = selected.daysFromToday
        let rel = delta >= 0 ? selected.dueText : ""
        let sub = [rel, selectedItems.isEmpty ? "" : sum.rub].filter { !$0.isEmpty }.joined(separator: " · ")

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(selected.dayWeekdayTitle)
                    .font(.title3.weight(.semibold))
                Spacer()
                Text(sub)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                if selectedItems.isEmpty {
                    Text("В этот день платежей нет")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                }
                ForEach(Array(selectedItems.enumerated()), id: \.element.id) { index, p in
                    if index > 0 { RowDivider() }
                    PaymentRow(payment: p) {
                        withAnimation(.snappy) { PaymentActions.togglePaid(p, in: ctx) }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { editing = p }
                }
            }
            .padding(.vertical, 4)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
    }
}

/// 32 400 → "32,4к", 650 → "650"
func shortSum(_ v: Double) -> String {
    guard v >= 1000 else { return String(Int(v.rounded())) }
    let k = (v / 100).rounded() / 10
    var s = String(format: "%.1f", k).replacingOccurrences(of: ".", with: ",")
    if s.hasSuffix(",0") { s.removeLast(2) }
    return s + "к"
}

func ruPayments(_ n: Int) -> String {
    let n10 = n % 10, n100 = n % 100
    if n10 == 1 && n100 != 11 { return "платёж" }
    if (2...4).contains(n10) && !(12...14).contains(n100) { return "платежа" }
    return "платежей"
}

extension Date {
    /// "Декабрь"
    var monthName: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "LLLL"
        let s = f.string(from: self)
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    /// "15 декабря, вторник"
    var dayWeekdayTitle: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "d MMMM, EEEE"
        return f.string(from: self)
    }
}
