import SwiftUI
import SwiftData

struct CalendarView: View {
    @Environment(\.modelContext) private var ctx
    @Query(sort: \Payment.dueDate) private var all: [Payment]
    @Query private var records: [PaymentRecord]
    @Binding var month: Date
    @Binding var selected: Date
    @State private var editing: Payment?

    private let cal = Calendar.current
    private let weekdays = ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]

    private var ledger: Ledger { Ledger(payments: all, records: records) }
    private var inMonth: [Occurrence] { ledger.occurrences(in: Period.of(month)) }
    private var byDay: [Int: [Occurrence]] {
        Dictionary(grouping: inMonth) { cal.component(.day, from: $0.date) }
    }
    private var daysInMonth: Int { cal.range(of: .day, in: .month, for: month)?.count ?? 30 }
    /// Сколько пустых клеток перед 1-м числом (неделя с понедельника)
    private var leading: Int { (cal.component(.weekday, from: month) + 5) % 7 }
    private var selectedItems: [Occurrence] {
        ledger.occurrences(in: Period.of(selected)).filter { cal.isDate($0.date, inSameDayAs: selected) }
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
        .onChange(of: month) { _, m in
            if !cal.isDate(selected, equalTo: m, toGranularity: .month) {
                selected = cal.isDate(m, equalTo: .now, toGranularity: .month) ? cal.startOfDay(for: .now) : m
            }
        }
        .sheet(item: $editing) { p in
            PaymentEditor(payment: p, suggestedMonth: month)
        }
    }

    // MARK: Шапка

    private var header: some View {
        let total = inMonth.reduce(0) { $0 + $1.amount }
        let year = cal.component(.year, from: month) == cal.component(.year, from: .now)
            ? "" : " \(cal.component(.year, from: month))"
        return ScreenHeader(subtitle: inMonth.isEmpty ? "Платежей нет"
                                : "\(inMonth.count) \(ruPayments(inMonth.count)) на \(total.rub)",
                            title: month.monthName + year,
                            month: $month)
    }

    // MARK: Сетка

    private var grid: some View {
        let map = byDay
        return VStack(spacing: 8) {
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
                        dayCell(i - leading + 1, column: i % 7, items: map[i - leading + 1] ?? [])
                    }
                }
            }
            HStack(spacing: 14) {
                legend(overdueRed, "просрочен")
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
    private func dayCell(_ day: Int, column: Int, items: [Occurrence]) -> some View {
        let date = cal.date(byAdding: .day, value: day - 1, to: month) ?? month
        let sum = items.reduce(0) { $0 + $1.amount }
        let allPaid = !items.isEmpty && items.allSatisfy(\.isPaid)
        let delta = date.daysFromToday
        let soon = !allPaid && !items.isEmpty && delta <= 3
        let accent: Color = allPaid ? .green
            : (!items.isEmpty && delta < 0) ? overdueRed
            : soon ? .orange : Color(hex: 0x7FAEFF)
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
        let sub = selectedItems.isEmpty ? "" : sum.rub

        return GlassSection(title: selected.dayWeekdayTitle, trailing: sub) {
                if selectedItems.isEmpty {
                    Text("В этот день платежей нет")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                }
                ForEach(Array(selectedItems.enumerated()), id: \.element.id) { index, o in
                    if index > 0 { RowDivider() }
                    PaymentRow(occurrence: o) {
                        withAnimation(.snappy) { PaymentActions.togglePaid(o, in: ctx) }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { editing = o.payment }
                }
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
