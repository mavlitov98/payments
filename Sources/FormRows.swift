import SwiftUI

/// Строки форм «новая запись»: название слева, значение справа, без тоглов и подсказок.
/// Общие для всех форм, чтобы платежи, траты, долги и цели выглядели одинаково.

/// Вид строки: название, значение и стрелки «нажми, чтобы выбрать»
struct ValueRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(spacing: 6) {
            Text(title).foregroundStyle(Color.primary)
            Spacer(minLength: 12)
            Text(value).foregroundStyle(.secondary).monospacedDigit()
            Image(systemName: "chevron.up.chevron.down")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .lineLimit(1)
        .frame(minHeight: 32)
        .contentShape(Rectangle())
    }
}

/// Выбор одного варианта из меню
struct MenuRow<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(value: Value, title: String)]

    private var current: String {
        (options.first { $0.value == selection } ?? options.first)?.title ?? ""
    }

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                ForEach(options.indices, id: \.self) { i in Text(options[i].title).tag(options[i].value) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            ValueRow(title: title, value: current)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(current)")
    }
}

/// Дата: календарь открывается поверх формы, строки не сдвигаются
struct DateRow: View {
    let title: String
    @Binding var date: Date
    @State private var open = false

    var body: some View {
        Button { open = true } label: { ValueRow(title: title, value: date.dayMonthSmart) }
            .buttonStyle(.plain)
            .popover(isPresented: $open) {
                DatePicker(title, selection: $date, displayedComponents: .date)
                    .calendarPopover()
            }
    }
}

/// Дата, которой может не быть: «Бессрочно» или выбранный день
struct OptionalDateRow: View {
    let title: String
    let emptyTitle: String
    @Binding var date: Date?
    let from: Date
    /// С какого дня открыть календарь, если дата ещё не выбрана
    let suggested: Date
    @State private var open = false
    @State private var picked = Date.now

    var body: some View {
        Button {
            picked = max(date ?? suggested, from)
            open = true
        } label: {
            ValueRow(title: title, value: date?.dayMonthSmart ?? emptyTitle)
        }
        .buttonStyle(.plain)
        .popover(isPresented: $open) {
            VStack(spacing: 0) {
                DatePicker(title, selection: $picked, in: from..., displayedComponents: .date)
                    .calendarPopover()
                HStack {
                    Button(emptyTitle) { choose(nil) }
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Выбрать") { choose(picked) }
                        .fontWeight(.semibold)
                        .foregroundStyle(accentBlue)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
            }
            .presentationCompactAdaptation(.popover)
        }
    }

    private func choose(_ value: Date?) {
        open = false
        withAnimation(.snappy) { date = value }
    }
}

private extension View {
    func calendarPopover() -> some View {
        datePickerStyle(.graphical)
            .labelsHidden()
            .tint(accentBlue)
            .frame(width: 320, height: 340)
            .padding(12)
            .presentationCompactAdaptation(.popover)
    }
}

/// Число в строке: ввод прямо справа, нажать можно в любом месте строки
struct NumberRow: View {
    let title: String
    var placeholder: String = "0"
    @Binding var text: String
    let unit: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 5) {
            Text(title)
            Spacer(minLength: 12)
            TextField(placeholder, text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .focused($focused)
                .accessibilityLabel(title)
            Text(unit)
                .foregroundStyle(.secondary)
                .opacity(text.isEmpty ? 0 : 1)
        }
        .frame(minHeight: 32)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .onAppear { text = groupedAmount(text) }
        .onChange(of: text) { _, new in
            let g = groupedAmount(new)
            if g != new { text = g }
        }
    }
}
