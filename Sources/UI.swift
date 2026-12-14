import SwiftUI

/// Шапка экрана как в дизайне: месяц (меню) над большим заголовком, справа стеклянная «+»
struct ScreenHeader: View {
    let title: String
    @Binding var month: Date
    let addLabel: String
    let onAdd: () -> Void

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Menu {
                    ForEach(-6...6, id: \.self) { offset in
                        let m = Date.now.startOfMonth.addingMonths(offset)
                        Button(m.monthTitle) { withAnimation(.snappy) { month = m } }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(month.monthTitle)
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.bold))
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                }
                Text(title)
                    .font(.system(size: 34, weight: .bold))
            }
            Spacer()
            Button(action: onAdd) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel(addLabel)
        }
        .padding(.top, 8)
    }
}

/// Заголовок секции + стеклянная карточка со строками
struct GlassSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.title3.weight(.semibold))
                .padding(.leading, 4)
            VStack(spacing: 0) { content }
                .padding(.vertical, 4)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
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
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 36, weight: .regular))
                .foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}
