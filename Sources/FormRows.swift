import SwiftUI
import UIKit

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

/// Дата: нажал на день в календаре — выбрал, окно закрылось
struct DateRow: View {
    let title: String
    @Binding var date: Date
    /// Последний день, который можно выбрать; nil — без ограничения
    var until: Date? = nil
    @State private var open = false

    var body: some View {
        Button {
            hideKeyboard()
            open = true
        } label: { ValueRow(title: title, value: date.dayNear) }
            .buttonStyle(.plain)
            .sheet(isPresented: $open) {
                CalendarSheet(title: title, selected: date, shown: date, until: until) { day in
                    if let day { date = day }
                }
            }
    }
}

/// Дата, которой может не быть: выбранный день или, например, «Бессрочно»
struct OptionalDateRow: View {
    let title: String
    let emptyTitle: String
    @Binding var date: Date?
    let from: Date
    /// На каком месяце открыть календарь, если дата ещё не выбрана
    let suggested: Date
    var until: Date? = nil
    @State private var open = false

    var body: some View {
        Button {
            hideKeyboard()
            open = true
        } label: { ValueRow(title: title, value: date?.dayMonthSmart ?? emptyTitle) }
            .buttonStyle(.plain)
            .sheet(isPresented: $open) {
                CalendarSheet(title: title, selected: date, shown: date ?? suggested, from: from, until: until,
                              emptyTitle: emptyTitle) { day in
                    withAnimation(.snappy) { date = day }
                }
            }
    }
}

/// Убирает клавиатуру: окна выбора открываются на свободном месте, а после них она не выскакивает снова
@MainActor
func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// Календарь снизу экрана. Нажатие на день сразу выбирает его; вариант без даты — кнопка в заголовке
private struct CalendarSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let selected: Date?
    let shown: Date
    var from: Date? = nil
    var until: Date? = nil
    var emptyTitle: String? = nil
    let onPick: (Date?) -> Void

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(title).font(.title3.weight(.semibold))
                Spacer()
                if let emptyTitle {
                    Button {
                        onPick(nil)
                        dismiss()
                    } label: {
                        Text(emptyTitle)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(selected == nil ? AppTheme.current.onAccent : .white)
                            .padding(.horizontal, 16)
                            .frame(height: 40)
                            .background(Capsule().fill(selected == nil ? accentBlue : .white.opacity(0.12)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(height: 44)
            .padding(.horizontal, 8)
            DayCalendar(selected: selected, shown: shown, from: from, until: until) { day in
                onPick(day)
                dismiss()
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 24)
        .presentationDetents([.height(480)])
        .presentationDragIndicator(.visible)
    }
}

/// Системный календарь. В отличие от DatePicker сообщает только о нажатии на день,
/// поэтому листать месяцы и крутить год можно, не меняя выбранную дату
private struct DayCalendar: UIViewRepresentable {
    let selected: Date?
    let shown: Date
    let from: Date?
    let until: Date?
    let onPick: (Date) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(selected: selected, shown: shown, onPick: onPick) }

    func makeUIView(context: Context) -> UICalendarView {
        let cal = Calendar.current
        let view = UICalendarView()
        view.calendar = cal
        view.locale = Locale(identifier: "ru_RU")
        view.tintColor = UIColor(accentBlue)
        if from != nil || until != nil {
            let start = cal.startOfDay(for: from ?? shown.addingMonths(-60 * 12))
            let end = until ?? cal.date(byAdding: .year, value: 60, to: start) ?? .distantFuture
            view.availableDateRange = DateInterval(start: start, end: max(start, end))
        }
        let selection = UICalendarSelectionSingleDate(delegate: context.coordinator)
        selection.selectedDate = selected.map { cal.dateComponents([.calendar, .era, .year, .month, .day], from: $0) }
        view.selectionBehavior = selection
        view.visibleDateComponents = cal.dateComponents([.calendar, .era, .year, .month], from: max(shown, from ?? shown))
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.required, for: .vertical)
        return view
    }

    func updateUIView(_ view: UICalendarView, context: Context) {}

    final class Coordinator: NSObject, UICalendarSelectionSingleDateDelegate {
        private let selected: Date?
        private let shown: Date
        private let onPick: (Date) -> Void

        init(selected: Date?, shown: Date, onPick: @escaping (Date) -> Void) {
            self.selected = selected
            self.shown = shown
            self.onPick = onPick
        }

        func dateSelection(_ selection: UICalendarSelectionSingleDate, didSelectDate comps: DateComponents?) {
            let cal = Calendar.current
            guard let comps, let day = cal.date(from: DateComponents(year: comps.year, month: comps.month, day: comps.day)) else {
                // Нажали на уже выбранный день: оставляем его
                if let selected { onPick(selected) }
                return
            }
            // Время сохраняем: по нему упорядочены записи одного дня
            let t = cal.dateComponents([.hour, .minute, .second], from: selected ?? shown)
            onPick(cal.date(bySettingHour: t.hour ?? 12, minute: t.minute ?? 0, second: t.second ?? 0, of: day) ?? day)
        }
    }
}

/// Число в строке: ввод прямо справа, нажать можно в любом месте строки
struct NumberRow: View {
    let title: String
    var placeholder: String = "0"
    @Binding var text: String
    let unit: String
    /// Рядом с названием: например, «+460 км» с прошлой заправки
    var note: String = ""
    var noteColor: Color = accentBlue
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 5) {
            Text(title)
            if !note.isEmpty {
                Text(note)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(noteColor)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .padding(.leading, 5)
                    .fixedSize()
            }
            Spacer(minLength: 12)
            TextField(placeholder, text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .focused($focused)
                .accessibilityLabel(title)
            // Без числа единицы нет вовсе: невидимая, она сдвигала бы подсказку от края
            if !text.isEmpty { Text(unit).foregroundStyle(.secondary) }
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

/// Текст в строке: ввод справа, нажать можно в любом месте строки
struct TextRow: View {
    let title: String
    var placeholder: String = "не указан"
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    /// Всё заглавными: госномер, VIN
    var capitals = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
            TextField(placeholder, text: $text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(capitals ? .characters : .sentences)
                .autocorrectionDisabled()
                .multilineTextAlignment(.trailing)
                .focused($focused)
                .accessibilityLabel(title)
        }
        .frame(minHeight: 32)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}

/// Число месяца: нажал на число в сетке — выбрал, окно закрылось
struct DayOfMonthRow: View {
    let title: String
    @Binding var day: Int
    @State private var open = false

    var body: some View {
        Button {
            hideKeyboard()
            open = true
        } label: { ValueRow(title: title, value: "\(day)-е") }
            .buttonStyle(.plain)
            .sheet(isPresented: $open) {
                VStack(alignment: .leading, spacing: 14) {
                    Text(title)
                        .font(.title3.weight(.semibold))
                        .padding(.horizontal, 8)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                        ForEach(1...31, id: \.self) { d in cell(d) }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.top, 28)
                .presentationDetents([.height(360)])
                .presentationDragIndicator(.visible)
            }
    }

    private func cell(_ d: Int) -> some View {
        let on = d == day
        return Button {
            day = d
            open = false
        } label: {
            Text("\(d)")
                .font(.body.weight(on ? .bold : .medium))
                .monospacedDigit()
                .foregroundStyle(on ? AppTheme.current.onAccent : .white)
                .frame(width: 44, height: 44)
                .background(Circle().fill(on ? accentBlue : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(d)-е число")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Ссылка в строке: вставил длинную — видно только название сайта. Не ссылка — текст красный
struct LinkRow: View {
    let title: String
    @Binding var text: String
    @FocusState private var focused: Bool

    private var host: String? {
        guard !focused, let host = shopURL(text)?.host() else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    private var broken: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && shopURL(text) == nil
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
            TextField("Вставить", text: $text)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .multilineTextAlignment(.trailing)
                .foregroundStyle(broken && !focused ? attention : .white)
                .focused($focused)
                .opacity(host == nil ? 1 : 0)
                .overlay(alignment: .trailing) {
                    if let host {
                        Text(host)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityLabel(title)
        }
        .frame(minHeight: 32)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}
