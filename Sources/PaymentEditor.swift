import SwiftUI
import SwiftData
import PhotosUI

struct PaymentEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx

    let payment: Payment?

    @State private var title: String
    @State private var amount: String
    @State private var date: Date
    @State private var monthly: Bool
    @State private var remind: Int
    @State private var icon: String
    @State private var image: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var confirmDelete = false

    init(payment: Payment?, suggestedMonth: Date, suggestedDate: Date? = nil) {
        self.payment = payment
        let defaultDate: Date = {
            if let suggestedDate { return suggestedDate.noon }
            if Calendar.current.isDate(suggestedMonth, equalTo: .now, toGranularity: .month) { return Date.now.noon }
            return suggestedMonth.noon
        }()
        _title = State(initialValue: payment?.title ?? "")
        _amount = State(initialValue: payment.map { amountText($0.amount) } ?? "")
        _date = State(initialValue: payment?.dueDate ?? defaultDate)
        _monthly = State(initialValue: payment?.isMonthly ?? true)
        _remind = State(initialValue: payment?.remindDaysBefore ?? 1)
        _icon = State(initialValue: payment?.icon ?? "cat:credit")
        _image = State(initialValue: payment?.customImage)
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && parseAmount(amount) != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        PaymentIcon(icon: icon, image: image, size: 34)
                        TextField("Название, например ипотека", text: $title)
                            .font(.body.weight(.medium))
                    }
                    HStack(spacing: 6) {
                        Text("Сумма")
                        Spacer()
                        TextField("0", text: $amount)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                        Text("₽").font(.title3).foregroundStyle(.secondary)
                    }
                }
                .glassRows()

                Section {
                    DatePicker("Дата платежа", selection: $date, displayedComponents: .date)
                    Toggle("Каждый месяц", isOn: $monthly)
                    Picker("Напомнить", selection: $remind) {
                        Text("Не напоминать").tag(-1)
                        Text("В день платежа").tag(0)
                        Text("За 1 день").tag(1)
                        Text("За 3 дня").tag(3)
                        Text("За неделю").tag(7)
                    }
                } footer: {
                    if remind >= 0 { Text("Уведомление придёт в \(Reminders.hour):00") }
                }
                .glassRows()

                Section("Банк") {
                    IconStrip(items: Banks.all,
                              isSelected: { icon == "bank:\($0.id)" },
                              label: { $0.name },
                              tile: { BankTile(bank: $0, size: 44) },
                              onPick: { b in withAnimation(.snappy) { icon = "bank:\(b.id)" } })
                }
                .glassRows()

                Section("Или категория") {
                    IconStrip(items: PaymentCategory.allCases,
                              isSelected: { icon == "cat:\($0.rawValue)" },
                              label: { $0.title },
                              tile: { SymbolTile(symbol: $0.symbol, color: $0.color, size: 44) },
                              onPick: { c in withAnimation(.snappy) { icon = "cat:\(c.rawValue)" } })
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label("Своя картинка из Фото", systemImage: "photo.on.rectangle")
                    }
                }
                .glassRows()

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
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(payment == nil ? "Новый платёж" : "Платёж")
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
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let small = downscaled(data) {
                        image = small
                        icon = "custom"
                    }
                }
            }
        }
    }

    private func save() {
        guard let value = parseAmount(amount) else { return }
        let name = title.trimmingCharacters(in: .whitespaces)
        let img = icon == "custom" ? image : nil
        if let p = payment {
            p.title = name
            p.amount = value
            p.dueDate = date.noon
            p.anchorDay = Calendar.current.component(.day, from: date)
            p.isMonthly = monthly
            p.remindDaysBefore = remind
            p.icon = icon
            p.customImage = img
            Reminders.schedule(p)
        } else {
            let p = Payment(title: name, amount: value, dueDate: date, isMonthly: monthly,
                            remindDaysBefore: remind, icon: icon, customImage: img)
            ctx.insert(p)
            Reminders.schedule(p)
        }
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
