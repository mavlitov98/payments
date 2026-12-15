import SwiftUI
import SwiftData

struct CreditsView: View {
    @Query(sort: \Payment.dueDate) private var payments: [Payment]
    @Query private var records: [PaymentRecord]

    var body: some View {
        let ledger = Ledger(payments: payments, records: records)
        let credits = payments.filter(\.isCredit)
            .filter { $0.remainingCount(paid: ledger.paidCount($0)) > 0 }
            .sorted { $0.balance(paid: ledger.paidCount($0)) > $1.balance(paid: ledger.paidCount($1)) }
        let closed = payments.filter(\.isCredit)
            .filter { $0.remainingCount(paid: ledger.paidCount($0)) == 0 }

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(credits.isEmpty ? "Нет активных" : "\(credits.count) \(ruCredits(credits.count))")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                        Text("Кредиты").font(.system(size: 34, weight: .bold))
                    }
                    .padding(.top, 8)
                    .frame(height: 88, alignment: .bottom)

                    if credits.isEmpty {
                        EmptyCard(symbol: "building.columns",
                                  title: "Кредитов нет",
                                  text: "Добавь платёж и включи «Есть дата окончания», чтобы он стал кредитом")
                    } else {
                        CreditsSummary(credits: credits, ledger: ledger)
                        ForEach(credits) { p in
                            NavigationLink(value: p) {
                                CreditCard(payment: p, paid: ledger.paidCount(p))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if !closed.isEmpty {
                        GlassSection(title: "Закрытые") {
                            ForEach(Array(closed.enumerated()), id: \.element.id) { i, p in
                                if i > 0 { RowDivider() }
                                HStack(spacing: 12) {
                                    PaymentIcon(icon: p.icon, image: p.customImage, size: 36)
                                    Text(p.title).font(.body.weight(.medium))
                                    Spacer()
                                    Label("выплачен", systemImage: "checkmark.seal.fill")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(.green)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Payment.self) { p in
                CreditDetailView(payment: p)
            }
        }
    }
}

func ruCredits(_ n: Int) -> String {
    let n10 = n % 10, n100 = n % 100
    if n10 == 1 && n100 != 11 { return "кредит" }
    if (2...4).contains(n10) && !(12...14).contains(n100) { return "кредита" }
    return "кредитов"
}

/// Маленькая подпись + значение
struct StatCell: View {
    let label: String
    let value: String
    var color: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CreditsSummary: View {
    let credits: [Payment]
    let ledger: Ledger

    var body: some View {
        let debt = credits.reduce(0) { $0 + $1.balance(paid: ledger.paidCount($1)) }
        let monthly = credits.reduce(0) { $0 + $1.amount }
        let interest = credits.reduce(0) { $0 + $1.remainingInterest(paid: ledger.paidCount($1)) }
        let noRate = credits.contains { $0.interestRate <= 0 && $0.balanceOverride == nil }
        let last = credits.compactMap(\.lastPaymentDate).max()

        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Общий долг")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(debt.rubWhole)
                    .font(.system(size: 36, weight: .bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    StatCell(label: "Платежи в месяц", value: monthly.rubWhole)
                    StatCell(label: "Переплата впереди", value: interest.rubWhole, color: .orange)
                }
                GridRow {
                    StatCell(label: "Без кредитов с", value: last?.monthTitle ?? "—")
                    StatCell(label: "Активных", value: "\(credits.count)")
                }
            }
            if noRate {
                Label("Укажи ставку в кредитах, чтобы точно посчитать долг и переплату",
                      systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(28)
    }
}

struct CreditCard: View {
    let payment: Payment
    let paid: Int

    var body: some View {
        let total = payment.totalCount ?? 1
        let done = min(paid, total)
        let left = total - done
        let balance = payment.balance(paid: paid)
        let interest = payment.remainingInterest(paid: paid)

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                PaymentIcon(icon: payment.icon, image: payment.customImage, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(payment.title).font(.headline).lineLimit(1)
                    Text(payment.subtitle).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                Text(payment.interestRate > 0 ? percentText(payment.interestRate) : "ставка?")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(payment.interestRate > 0 ? Color.white : Color.orange)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(.white.opacity(0.12)))
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Остаток долга").font(.footnote).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(done) из \(total)")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Text(balance.rubWhole)
                    .font(.title2.weight(.bold))
                    .monospacedDigit()
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.12))
                        Capsule().fill(accentBlue)
                            .frame(width: geo.size.width * Double(done) / Double(max(total, 1)))
                    }
                }
                .frame(height: 6)
            }

            HStack {
                StatCell(label: "Платёж", value: payment.amount.rubWhole)
                StatCell(label: "Осталось", value: termText(left))
                StatCell(label: "Переплата", value: interest.rubWhole, color: .orange)
            }
        }
        .padding(18)
        .card(26)
        .contentShape(Rectangle())
    }
}

// MARK: - Экран кредита и калькулятор досрочного погашения

struct CreditDetailView: View {
    @Environment(\.modelContext) private var ctx
    @Query private var records: [PaymentRecord]
    @Bindable var payment: Payment

    @State private var lumpText = ""
    @State private var regular = false
    @State private var mode: RepayMode = .term
    @State private var editing = false
    @State private var confirmApply = false
    @State private var appliedNote: String?

    private var paid: Int { records.filter { $0.paymentID == payment.id }.count }

    var body: some View {
        let paidCount = paid
        let n = payment.remainingCount(paid: paidCount)
        let balance = payment.balance(paid: paidCount)
        let r = payment.monthlyRate
        let base = Loan.simulate(balance: balance, rate: r, payment: payment.amount, months: n)
        let extra = min(parseAmount(lumpText) ?? 0, balance)

        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                overview(balance: balance, n: n, base: base)

                if payment.interestRate <= 0 {
                    Button { editing = true } label: {
                        Label("Укажи процентную ставку, чтобы посчитать переплату и досрочное погашение",
                              systemImage: "percent")
                            .font(.subheadline)
                            .multilineTextAlignment(.leading)
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .card(22)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.orange)
                }

                structure(balance: balance, base: base)

                calculator(balance: balance, n: n, base: base, extra: extra)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
            .animation(.snappy, value: mode)
            .animation(.snappy, value: regular)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(AppBackground())
        .navigationTitle(payment.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Изменить") { editing = true }
            }
        }
        .sheet(isPresented: $editing) {
            PaymentEditor(payment: payment, suggestedMonth: .now)
        }
    }

    // Сводка по кредиту
    private func overview(balance: Double, n: Int, base: Loan.Result) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                PaymentIcon(icon: payment.icon, image: payment.customImage, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Остаток долга").font(.subheadline).foregroundStyle(.secondary)
                    Text(balance.rubWhole)
                        .font(.system(size: 30, weight: .bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    StatCell(label: "Платёж", value: payment.amount.rub)
                    StatCell(label: "Ставка",
                             value: payment.interestRate > 0 ? percentText(payment.interestRate) + " годовых" : "не указана",
                             color: payment.interestRate > 0 ? .primary : .orange)
                }
                GridRow {
                    StatCell(label: "Осталось", value: "\(n) \(ruPayments(n))")
                    StatCell(label: "Последний платёж", value: payment.lastPaymentDate?.monthTitle ?? "—")
                }
            }
            if payment.balanceOverride == nil {
                Text("Остаток рассчитан по ставке и графику. Точную сумму можно ввести в «Изменить» из приложения банка.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(28)
    }

    // Из чего состоят оставшиеся выплаты
    private func structure(balance: Double, base: Loan.Result) -> some View {
        let total = max(base.total, 1)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Осталось заплатить").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                Text(base.total.rubWhole).font(.headline).monospacedDigit()
            }
            GeometryReader { geo in
                HStack(spacing: 2) {
                    Rectangle().fill(accentBlue)
                        .frame(width: max(2, (geo.size.width - 2) * balance / total))
                    Rectangle().fill(Color.orange)
                }
            }
            .frame(height: 10)
            .clipShape(Capsule())
            HStack {
                legend(accentBlue, "Долг", balance.rubWhole)
                Spacer()
                legend(.orange, "Проценты", base.interest.rubWhole)
            }
        }
        .padding(20)
        .card(26)
    }

    private func legend(_ color: Color, _ title: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title).foregroundStyle(.secondary)
            Text(value).fontWeight(.semibold).monospacedDigit()
        }
        .font(.footnote)
    }

    // Калькулятор досрочного погашения
    private func calculator(balance: Double, n: Int, base: Loan.Result, extra: Double) -> some View {
        let r = payment.monthlyRate
        let lump = regular ? 0 : extra
        let monthlyExtra = regular ? extra : 0
        let res = Loan.simulate(balance: balance, rate: r, payment: payment.amount, months: n,
                                lump: lump, extra: monthlyExtra, mode: mode)
        let other = Loan.simulate(balance: balance, rate: r, payment: payment.amount, months: n,
                                  lump: lump, extra: monthlyExtra, mode: mode == .term ? .payment : .term)
        let saved = base.interest - res.interest
        let otherSaved = base.interest - other.interest
        let hasInput = extra > 0

        return VStack(alignment: .leading, spacing: 10) {
            Text("Досрочное погашение")
                .font(.title3.weight(.semibold))
                .padding(.horizontal, 4)

            VStack(alignment: .leading, spacing: 16) {
                Picker("Как вносить", selection: $regular) {
                    Text("Разово").tag(false)
                    Text("Каждый месяц").tag(true)
                }
                .pickerStyle(.segmented)

                HStack(spacing: 6) {
                    Text(regular ? "Сверх платежа" : "Сумма")
                    Spacer()
                    TextField("0", text: $lumpText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                    Text("₽").font(.title3).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .frame(height: 52)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.08)))

                Picker("Что уменьшить", selection: $mode) {
                    ForEach(RepayMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)

                if hasInput && r > 0 {
                    VStack(spacing: 10) {
                        resultRow("Срок", from: termText(base.months), to: termText(res.months),
                                  better: res.months < base.months)
                        resultRow("Платёж", from: payment.amount.rubWhole, to: res.payment.rubWhole,
                                  better: res.payment < payment.amount - 0.5)
                        resultRow("Последний платёж",
                                  from: lastDate(base.months)?.monthTitle ?? "—",
                                  to: lastDate(res.months)?.monthTitle ?? "—",
                                  better: res.months < base.months)
                        resultRow("Переплата", from: base.interest.rubWhole, to: res.interest.rubWhole,
                                  better: res.interest < base.interest)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Экономия на процентах").font(.subheadline).foregroundStyle(.secondary)
                        Text(saved.rubWhole)
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(.green)
                            .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.green.opacity(0.12)))

                    if abs(saved - otherSaved) >= 1 {
                        let better = saved >= otherSaved ? mode : (mode == .term ? RepayMode.payment : .term)
                        Label("«\(better.title)» выгоднее на \(abs(saved - otherSaved).rubWhole)",
                              systemImage: "lightbulb.fill")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    if !regular {
                        Button {
                            confirmApply = true
                        } label: {
                            Text("Я внёс досрочный платёж")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                        }
                        .buttonStyle(.glassProminent)
                        .confirmationDialog("Записать досрочное погашение \(lump.rubWhole)?",
                                            isPresented: $confirmApply, titleVisibility: .visible) {
                            Button("Записать: \(mode.title.lowercased())") {
                                apply(balance: balance, n: n, lump: lump, result: res)
                            }
                        } message: {
                            Text(mode == .term
                                 ? "Остаток долга уменьшится, последний платёж сдвинется на \(lastDate(res.months)?.monthTitle ?? "—")."
                                 : "Остаток долга уменьшится, ежемесячный платёж станет \(res.payment.rub).")
                        }
                    }
                } else if hasInput {
                    Text("Укажи ставку кредита, чтобы посчитать эффект")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                } else {
                    Text(regular
                         ? "Сколько готов вносить каждый месяц сверх обычного платежа — посчитаю, когда закончится кредит и сколько сэкономишь."
                         : "Введи сумму — покажу новый срок или платёж и экономию на процентах.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let appliedNote {
                    Label(appliedNote, systemImage: "checkmark.circle.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.green)
                }
            }
            .padding(18)
            .card(26)
        }
    }

    private func resultRow(_ title: String, from: String, to: String, better: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            if from != to {
                Text(from)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .strikethrough()
                    .monospacedDigit()
                Image(systemName: "arrow.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
            Text(to)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(better ? Color.green : Color.primary)
                .monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    /// Дата последнего платежа, если осталось m платежей начиная со следующего неоплаченного
    private func lastDate(_ m: Int) -> Date? {
        guard let last = payment.lastPeriod else { return nil }
        let n = payment.remainingCount(paid: paid)
        let next = Period.add(last, -(n - 1))
        guard m > 0 else { return nil }
        return payment.date(in: Period.add(next, m - 1))
    }

    private func apply(balance: Double, n: Int, lump: Double, result: Loan.Result) {
        payment.balanceOverride = max(0, balance - lump)
        payment.balanceAtPaidCount = paid
        if mode == .term, let last = payment.lastPeriod {
            let next = Period.add(last, -(n - 1))
            let newLast = max(Period.add(next, max(result.months, 1) - 1), payment.startPeriod)
            payment.endDate = payment.date(in: newLast)
            appliedNote = "Записано: последний платёж теперь \(payment.date(in: newLast).monthTitle)"
        } else {
            payment.amount = (result.payment * 100).rounded() / 100
            appliedNote = "Записано: новый платёж \(payment.amount.rub)"
        }
        lumpText = ""
        try? ctx.save()
        Reminders.refresh(ctx)
    }
}
