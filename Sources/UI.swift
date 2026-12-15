import SwiftUI

extension EnvironmentValues {
    /// Открыть «Настройки» (показываются поверх всех вкладок)
    @Entry var showAppSettings: () -> Void = {}
}

/// Шапка экрана: подзаголовок (для месяца — меню выбора) над большим заголовком,
/// справа — стрелки месяца (если есть) и шестерёнка настроек
struct ScreenHeader: View {
    let subtitle: String
    let title: String
    var month: Binding<Date>? = nil

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                if let month {
                    MonthMenu(month: month)
                } else {
                    Text(subtitle)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                Text(title)
                    .font(.system(size: 34, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            if let month { MonthSwitcher(month: month) }
            SettingsGear()
        }
        .padding(.top, 8)
    }
}

/// «Январь 2027 ⌄» — меню: вернуться к текущему месяцу или выбрать другой
struct MonthMenu: View {
    @Binding var month: Date

    var body: some View {
        let current = Date.now.startOfMonth
        Menu {
            if !Calendar.current.isDate(month, equalTo: current, toGranularity: .month) {
                Button {
                    withAnimation(.snappy) { month = current }
                } label: {
                    Label("Вернуться к текущему", systemImage: "arrow.uturn.backward")
                }
                Divider()
            }
            ForEach(-6...6, id: \.self) { offset in
                let m = current.addingMonths(offset)
                Button {
                    withAnimation(.snappy) { month = m }
                } label: {
                    if Calendar.current.isDate(m, equalTo: month, toGranularity: .month) {
                        Label(m.monthTitle, systemImage: "checkmark")
                    } else {
                        Text(m.monthTitle)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(month.monthTitle).contentTransition(.numericText())
                Image(systemName: "chevron.down").font(.caption.weight(.bold))
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
        }
        .tint(.secondary)
    }
}

/// Шестерёнка: открывает «Настройки»
struct SettingsGear: View {
    @Environment(\.showAppSettings) private var showSettings

    var body: some View {
        Button { showSettings() } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel("Настройки")
    }
}

struct MonthSwitcher: View {
    @Binding var month: Date

    var body: some View {
        HStack(spacing: 0) {
            Button {
                withAnimation(.snappy) { month = month.addingMonths(-1) }
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 46, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Предыдущий месяц")
            Button {
                withAnimation(.snappy) { month = month.addingMonths(1) }
            } label: {
                Image(systemName: "chevron.right")
                    .frame(width: 46, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Следующий месяц")
        }
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(.white)
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Capsule())
    }
}

/// Заголовок секции + стеклянная карточка со строками
struct GlassSection<Content: View>: View {
    let title: String
    var trailing: String = ""
    var trailingColor: Color = .secondary
    /// Заполненность (0…1) — тонкая полоса под заголовком; nil — без полосы
    var progress: Double? = nil
    var progressColor: Color = accentBlue
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer()
                if !trailing.isEmpty {
                    Text(trailing)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(trailingColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .padding(.horizontal, 4)
            if let progress {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.12))
                        Capsule().fill(progressColor)
                            .frame(width: geo.size.width * min(max(progress, 0), 1))
                    }
                }
                .frame(height: 4)
                .padding(.horizontal, 4)
            }
            VStack(spacing: 0) { content }
                .padding(.vertical, 4)
                .card(26)
        }
    }
}

struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(.white.opacity(0.1))
            .frame(height: 0.5)
            .padding(.leading, 70)
    }
}

struct EmptyCard: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(.secondary)
                .padding(.bottom, 4)
            Text(title).font(.headline)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 26)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .card(26)
    }
}

// MARK: - Выбор значков

/// Плитка с подписью; выбранная — с тонкой синей рамкой, подсветкой и галочкой
struct SelectableTile<Tile: View>: View {
    let selected: Bool
    let label: String
    @ViewBuilder let tile: Tile

    var body: some View {
        VStack(spacing: 6) {
            tile
                .padding(4)
                .background {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(selected ? accentBlue.opacity(0.2) : Color.clear)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(selected ? accentBlue : Color.clear, lineWidth: 1.5)
                }
                .overlay(alignment: .topTrailing) {
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 17))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, accentBlue)
                            .background(Circle().fill(Color(hex: 0x15192B)).padding(1))
                            .offset(x: 6, y: -6)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .scaleEffect(selected ? 1 : 0.92)
            Text(label)
                .font(.caption2.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.white : Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: 66)
        }
        .animation(.snappy, value: selected)
    }
}

/// Горизонтальная лента значков внутри Form
struct IconStrip<Item: Identifiable, Tile: View>: View {
    let items: [Item]
    let isSelected: (Item) -> Bool
    let label: (Item) -> String
    @ViewBuilder let tile: (Item) -> Tile
    let onPick: (Item) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(items) { item in
                        Button { onPick(item) } label: {
                            SelectableTile(selected: isSelected(item), label: label(item)) { tile(item) }
                        }
                        .buttonStyle(.plain)
                        .id(item.id)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)
            .onAppear {
                if let sel = items.first(where: isSelected) {
                    proxy.scrollTo(sel.id, anchor: .center)
                }
            }
        }
        .listRowInsets(EdgeInsets())
    }
}

/// Сетка значков внутри Form
struct PickerGrid<Item: Identifiable, Tile: View>: View {
    let items: [Item]
    let isSelected: (Item) -> Bool
    let label: (Item) -> String
    @ViewBuilder let tile: (Item) -> Tile
    let onPick: (Item) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 5), spacing: 10) {
            ForEach(items) { item in
                Button { onPick(item) } label: {
                    SelectableTile(selected: isSelected(item), label: label(item)) { tile(item) }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 10)
    }
}

extension View {
    /// Карточка контента: размытие + лёгкая подсветка и тонкая светлая рамка.
    /// Liquid Glass оставляем только для кнопок и панелей — стекло на стекле даёт артефакты.
    func card(_ radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let flat = AppTheme.current.isFlat
        return background {
            if flat {
                shape.fill(Color(hex: 0x111114))
            } else {
                shape.fill(.ultraThinMaterial)
                shape.fill(Color.white.opacity(0.05))
            }
        }
        .overlay {
            if flat {
                shape.strokeBorder(Color(hex: 0x26262C), lineWidth: 1)
            } else {
                shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.06)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.8)
            }
        }
        .clipShape(shape)
        .shadow(color: .black.opacity(flat ? 0 : 0.18), radius: 14, y: 8)
    }

    /// Полупрозрачный фон строк Form в стиле приложения
    func glassRows() -> some View {
        listRowBackground(Color.white.opacity(0.07))
    }
}
