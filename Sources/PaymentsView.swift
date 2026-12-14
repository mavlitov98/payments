import SwiftUI
import SwiftData

struct PaymentsView: View {
    @Environment(\.modelContext) private var ctx
    @Query(sort: \Payment.dueDate) private var all: [Payment]
    @State private var month = Date.now.startOfMonth
    @State private var showAdd = false
    @State private var editing: Payment?

    private var isCurrentMonth: Bool {
        Calendar.current.isDate(month, equalTo: .now, toGranularity: .month)
    }
    private var inMonth: [Payment] {
        all.filter { Calendar.current.isDate($0.dueDate, equalTo: month, toGranularity: .month) }
    }
    /// Неоплаченные из прошлых месяцев показываем в текущем
    private var overdue: [Payment] {
        isCurrentMonth ? all.filter { !$0.isPaid && $0.dueDate < month } : []
    }
    private var upcoming: [Payment] { overdue + inMonth.filter { !$0.isPaid } }
    private var paid: [Payment] { inMonth.filter(\.isPaid).sorted { $0.dueDate > $1.dueDate } }
    private var totalSum: Double { (inMonth + overdue).reduce(0) { $0 + $1.amount } }
    private var paidSum: Double { paid.reduce(0) { $0 + $1.amount } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ScreenHeader(title: "Платежи", month: $month, addLabel: "Добавить платёж") { showAdd = true }
                summary

                if upcoming.isEmpty && paid.isEmpty {
                    EmptyCard(symbol: "creditcard",
                              title: "Платежей нет",
                              text: "Нажми +, чтобы добавить кредит или платёж")
                }
                if !upcoming.isEmpty {
                    GlassSection(title: "Предстоящие") { rows(upcoming) }
                }
                if !paid.isEmpty {
                    GlassSection(title: "Оплачено") { rows(paid) }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
            .animation(.snappy, value: all.map(\.isPaid))
        }
        .scrollIndicators(.hidden)
        .background(AppBackground())
        .sheet(isPresented: $showAdd) {
            PaymentEditor(payment: nil, suggestedMonth: month)
        }
        .sheet(item: $editing) { p in
            PaymentEditor(payment: p, suggestedMonth: month)
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Осталось оплатить")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text((totalSum - paidSum).rub)
                    .font(.system(size: 38, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.14))
                    Capsule()
                        .fill(LinearGradient(colors: [Color(hex: 0x4F8CFF), .green],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: totalSum > 0 ? geo.size.width * paidSum / totalSum : 0)
                }
            }
            .frame(height: 8)
            HStack {
                Text("Оплачено \(paidSum.rub)")
                Spacer()
                Text("из \(totalSum.rub)")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    @ViewBuilder
    private func rows(_ items: [Payment]) -> some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, p in
            if index > 0 { RowDivider() }
            PaymentRow(payment: p) {
                withAnimation(.snappy) { PaymentActions.togglePaid(p, in: ctx) }
            }
            .contentShape(Rectangle())
            .onTapGesture { editing = p }
            .contextMenu {
                Button {
                    withAnimation { PaymentActions.togglePaid(p, in: ctx) }
                } label: {
                    Label(p.isPaid ? "Снять отметку" : "Оплачено",
                          systemImage: p.isPaid ? "arrow.uturn.backward" : "checkmark.circle")
                }
                Button { editing = p } label: { Label("Изменить", systemImage: "pencil") }
                Button(role: .destructive) {
                    withAnimation { PaymentActions.delete(p, in: ctx) }
                } label: {
                    Label("Удалить", systemImage: "trash")
                }
            }
        }
    }
}

struct PaymentRow: View {
    let payment: Payment
    let onToggle: () -> Void

    private var urgent: Bool { !payment.isPaid && payment.dueDate.daysFromToday <= 3 }

    var body: some View {
        HStack(spacing: 12) {
            PaymentIcon(icon: payment.icon, image: payment.customImage, size: 42)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(payment.title)
                        .font(.body.weight(.medium))
                        .strikethrough(payment.isPaid)
                        .lineLimit(1)
                    if payment.isMonthly {
                        Image(systemName: "repeat")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 0) {
                    if let bank = payment.bank {
                        Text(bank.name + " · ").foregroundStyle(.secondary)
                    }
                    if payment.isPaid {
                        Text("оплачено").foregroundStyle(.green)
                    } else {
                        Text(payment.dueDate.dueText)
                            .foregroundStyle(urgent ? Color.orange : Color.secondary)
                            .fontWeight(urgent ? .semibold : .regular)
                    }
                }
                .font(.footnote)
                .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text(payment.amount.rub)
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                Text(payment.dueDate.dayMonthShort)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Button(action: onToggle) {
                ZStack {
                    if payment.isPaid {
                        Circle().fill(Color.green)
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                    } else {
                        Circle().strokeBorder(.white.opacity(0.4), lineWidth: 2)
                    }
                }
                .frame(width: 28, height: 28)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(payment.isPaid ? "Снять отметку об оплате" : "Отметить оплаченным")
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .padding(.vertical, 6)
        .opacity(payment.isPaid ? 0.65 : 1)
    }
}
