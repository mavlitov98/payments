import SwiftUI
import SwiftData
import PDFKit

/// Сервисная книжка: предпросмотр PDF и отправка
struct ServiceBookView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var cars: [Car]
    @Query private var items: [ServiceItem]
    @Query private var visits: [ServiceVisit]
    @Query private var expenses: [Expense]
    @State private var withSums = true
    @State private var file: URL?

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Group {
                    if let file {
                        PDFPreview(url: file)
                    } else {
                        Color.clear
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                ThemeSegmented(selection: $withSums, options: [(true, "С суммами"), (false, "Без сумм")])
                if let file {
                    ShareLink(item: file) {
                        Label("Поделиться PDF", systemImage: "square.and.arrow.up")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(AppTheme.current.onAccent)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(Capsule().fill(accentBlue))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(AppBackground())
            .navigationTitle("Сервисная книжка")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
            }
            .task(id: withSums) { file = make() }
        }
    }

    private func make() -> URL? {
        guard let car = cars.first else { return nil }
        let book = CarBook(car: car, items: items, visits: visits, expenses: expenses)
        let about = [car.name, car.year > 0 ? String(car.year) : "", car.plate].filter { !$0.isEmpty }
        let pdf = ServiceBookPDF(about: about.joined(separator: ", "), vin: car.vin,
                                 odometer: book.odometer.current, rows: book.history, withSums: withSums)
        // Разные имена: предпросмотр видит, что файл сменился
        let folder = FileManager.default.temporaryDirectory.appending(path: withSums ? "book" : "book-short")
        let name = car.name.components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|")).joined(separator: " ")
        let url = folder.appending(path: "Сервисная книжка \(name).pdf")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try pdf.data().write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}

private struct PDFPreview: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.backgroundColor = .clear
        view.displayMode = .singlePageContinuous
        view.pageShadowsEnabled = false
        view.autoScales = true
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        guard view.document?.documentURL != url else { return }
        view.document = PDFDocument(url: url)
        view.autoScales = true
    }
}

/// Рисует книжку на листах A4: шапка, таблица, итог и номера страниц
struct ServiceBookPDF {
    let about: String
    let vin: String
    let odometer: Double?
    let rows: [CarBook.Row]
    let withSums: Bool

    private let page = CGRect(x: 0, y: 0, width: 595, height: 842)
    private let margin: CGFloat = 44
    private let ink = UIColor(red: 0.07, green: 0.07, blue: 0.08, alpha: 1)
    private let gray = UIColor(red: 0.33, green: 0.33, blue: 0.36, alpha: 1)
    private let line = UIColor(red: 0.85, green: 0.85, blue: 0.87, alpha: 1)
    private let cellFont = UIFont.systemFont(ofSize: 11)

    private var right: CGFloat { page.width - margin }
    private var kmX: CGFloat { margin + 78 }
    private var worksX: CGFloat { margin + 150 }
    private var worksWidth: CGFloat { (withSums ? right - 90 : right) - worksX }
    private var bottom: CGFloat { page.height - 64 }

    func data() -> Data {
        let sheets = split()
        return UIGraphicsPDFRenderer(bounds: page).pdfData { pdf in
            for (i, sheet) in sheets.enumerated() {
                pdf.beginPage()
                var y = i == 0 ? header() : margin
                y = tableHead(y)
                for row in sheet { y = draw(row, at: y) }
                if i == sheets.count - 1 { total(y) }
                text("\(i + 1) из \(sheets.count)", x: margin, y: page.height - 40, width: right - margin,
                     font: .systemFont(ofSize: 9), color: gray, align: .center)
            }
        }
    }

    // MARK: Разбивка на листы

    private func split() -> [[CarBook.Row]] {
        var sheets: [[CarBook.Row]] = [[]]
        var y = margin + 78 + 24
        for row in rows {
            let h = height(row)
            // Внизу оставляем место под итог
            if y + h > bottom - 36, !(sheets.last?.isEmpty ?? true) {
                sheets.append([])
                y = margin + 24
            }
            sheets[sheets.count - 1].append(row)
            y += h
        }
        return sheets
    }

    private func height(_ row: CarBook.Row) -> CGFloat {
        let box = (row.works as NSString).boundingRect(
            with: CGSize(width: worksWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: cellFont], context: nil)
        return ceil(max(box.height, 14)) + 18
    }

    // MARK: Рисование

    private func header() -> CGFloat {
        let half = (right - margin) * 0.62
        text("Сервисная книжка", x: margin, y: margin, width: half, font: .systemFont(ofSize: 22, weight: .bold), color: ink)
        text(about, x: margin, y: margin + 31, width: half, font: .systemFont(ofSize: 12), color: gray)
        if !vin.isEmpty {
            text("VIN \(vin)", x: margin, y: margin + 48, width: half, font: .systemFont(ofSize: 10), color: gray)
        }
        let x = margin + half, w = right - x
        if let odometer {
            text(odometer.km, x: x, y: margin + 5, width: w, font: .systemFont(ofSize: 16, weight: .bold), color: ink, align: .right)
        }
        text("\(Date.now.dayMonth) \(Calendar.current.component(.year, from: .now))", x: x, y: margin + 31, width: w,
             font: .systemFont(ofSize: 11), color: gray, align: .right)
        return margin + 78
    }

    private func tableHead(_ y: CGFloat) -> CGFloat {
        let font = UIFont.systemFont(ofSize: 9, weight: .semibold)
        text("Дата", x: margin, y: y, width: 74, font: font, color: gray)
        text("Пробег", x: kmX, y: y, width: 68, font: font, color: gray)
        text("Работы", x: worksX, y: y, width: worksWidth, font: font, color: gray)
        if withSums { text("Сумма, ₽", x: right - 80, y: y, width: 80, font: font, color: gray, align: .right) }
        return y + 24
    }

    private func draw(_ row: CarBook.Row, at y: CGFloat) -> CGFloat {
        rule(y)
        let top = y + 9
        text(Self.day.string(from: row.date), x: margin, y: top, width: 74, font: cellFont, color: gray)
        text(row.km?.rubWholeNumber ?? "—", x: kmX, y: top, width: 68, font: .systemFont(ofSize: 11, weight: .semibold), color: ink)
        text(row.works, x: worksX, y: top, width: worksWidth, font: cellFont, color: ink)
        if withSums {
            text(row.amount > 0 ? row.amount.rubWholeNumber : "—", x: right - 80, y: top, width: 80,
                 font: cellFont, color: ink, align: .right)
        }
        return y + height(row)
    }

    private func total(_ y: CGFloat) {
        rule(y)
        let font = UIFont.systemFont(ofSize: 12, weight: .bold)
        text("Записей: \(rows.count)", x: margin, y: y + 11, width: 200, font: font, color: ink)
        if withSums {
            text(rows.reduce(0) { $0 + $1.amount }.rubWhole, x: right - 160, y: y + 11, width: 160,
                 font: font, color: ink, align: .right)
        }
    }

    private func rule(_ y: CGFloat) {
        line.setFill()
        UIRectFill(CGRect(x: margin, y: y, width: right - margin, height: 0.5))
    }

    private func text(_ s: String, x: CGFloat, y: CGFloat, width: CGFloat, font: UIFont, color: UIColor,
                      align: NSTextAlignment = .left) {
        let style = NSMutableParagraphStyle()
        style.alignment = align
        (s as NSString).draw(with: CGRect(x: x, y: y, width: width, height: page.height),
                             options: [.usesLineFragmentOrigin, .usesFontLeading],
                             attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style], context: nil)
    }

    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "dd.MM.yyyy"
        return f
    }()
}
