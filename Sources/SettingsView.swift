import SwiftUI
import SwiftData
import UserNotifications
import UniformTypeIdentifiers

/// Иконка-плитка + подпись (+ значение справа), как в настройках iOS
struct SettingsLabel: View {
    let title: String
    let symbol: String
    let color: Color
    var subtitle: String? = nil
    var value: String? = nil

    var body: some View {
        HStack(spacing: 12) {
            SymbolTile(symbol: symbol, color: color, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).foregroundStyle(.white)
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
            }
            if let value {
                Spacer(minLength: 8)
                Text(value).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @Query private var incomes: [Income]

    @AppStorage("balanceLoad") private var balance = true
    @AppStorage(SavingsBook.shareKey) private var savingsShare = SavingsBook.defaultShare
    @AppStorage(Reminders.hourKey) private var hour = 10
    @AppStorage(Reminders.defaultRemindKey) private var defaultRemind = 1
    @AppStorage(Reminders.buildRemindKey) private var buildRemind = 1
    @AppStorage(AppTheme.storageKey) private var themeID = ""
    @AppStorage(Backup.lastBackupKey) private var lastBackup: Double = 0

    @AppStorage(AutoBackup.folderKey) private var autoFolder: Data?
    @AppStorage(AutoBackup.folderNameKey) private var autoFolderName = ""
    @AppStorage(AutoBackup.lastKey) private var autoLast: Double = 0
    @AppStorage(AutoBackup.failedKey) private var autoFailed = false

    @State private var notifStatus: UNAuthorizationStatus = .notDetermined
    @State private var exportDoc: BackupDocument?
    @State private var showExporter = false
    @State private var showPicker = false
    /// Один выбор файлов на экран: папка для автокопии или файл для восстановления
    @State private var pickingFolder = false
    @State private var restoreData: Data?
    @State private var confirmRestore = false
    @State private var message: String?

    private var theme: AppTheme {
        // Читаем ключ, чтобы экран перекрасился вместе с темой
        _ = themeID
        return .current
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        IncomesEditor(embedded: true)
                    } label: {
                        SettingsLabel(title: "Доходы", symbol: "banknote.fill", color: Tint.green,
                                      value: incomes.regular.isEmpty ? "Не указаны"
                                        : "\(incomes.regular.reduce(0) { $0 + $1.amount }.rubWhole) в месяц")
                    }
                    Toggle(isOn: $balance) {
                        SettingsLabel(title: "Балансировать нагрузку", symbol: "scalemass.fill", color: Tint.blue)
                    }
                    Picker(selection: $savingsShare) {
                        Text("30% свободных").tag(0.3)
                        Text("50% свободных").tag(0.5)
                        Text("70% свободных").tag(0.7)
                        Text("90% свободных").tag(0.9)
                    } label: {
                        SettingsLabel(title: "Откладывать", symbol: "target", color: Tint.mint)
                    }
                    .onChange(of: savingsShare) { _, _ in Reminders.refresh(ctx) }
                } header: {
                    Text("Деньги").foregroundStyle(onBackground)
                }
                .glassRows()

                Section {
                    Picker(selection: $hour) {
                        ForEach(6...22, id: \.self) { Text("\($0):00").tag($0) }
                    } label: {
                        SettingsLabel(title: "Время напоминаний", symbol: "bell.badge.fill", color: Tint.red)
                    }
                    Picker(selection: $defaultRemind) {
                        Text("Не напоминать").tag(-1)
                        Text("В день платежа").tag(0)
                        Text("За 1 день").tag(1)
                        Text("За 3 дня").tag(3)
                        Text("За неделю").tag(7)
                    } label: {
                        SettingsLabel(title: "Новым платежам", symbol: "calendar.badge.clock", color: Tint.orange)
                    }
                    if let expires = SharedStore.buildExpires {
                        Picker(selection: $buildRemind) {
                            Text("Не напоминать").tag(-1)
                            Text("За 1 день").tag(1)
                            Text("За 2 дня").tag(2)
                            Text("За 3 дня").tag(3)
                        } label: {
                            // Срок прошёл, а приложение открыто: подпись продлили без переустановки, новой даты мы не знаем
                            SettingsLabel(title: "Обновить сборку", symbol: "arrow.down.app.fill", color: Tint.violet,
                                          subtitle: expires > .now ? "до \(expires.dayMonthTime)" : nil)
                        }
                    }
                    if notifStatus == .denied {
                        Button {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        } label: {
                            SettingsLabel(title: "Уведомления выключены", symbol: "bell.slash.fill",
                                          color: Tint.graphite, subtitle: "Открыть настройки iOS")
                        }
                    } else {
                        SettingsLabel(title: "Разрешение", symbol: "checkmark.seal.fill", color: Tint.mint,
                                      value: notifStatus == .authorized ? "Включено" : "Не запрошено")
                    }
                } header: {
                    Text("Уведомления").foregroundStyle(onBackground)
                }
                .glassRows()

                Section {
                    NavigationLink {
                        AppearanceView()
                    } label: {
                        SettingsLabel(title: "Тема", symbol: "paintpalette.fill", color: Tint.violet,
                                      value: theme.title)
                    }
                } header: {
                    Text("Оформление").foregroundStyle(onBackground)
                }
                .glassRows()

                Section {
                    Toggle(isOn: autoBackupOn) {
                        SettingsLabel(title: "Автокопия", symbol: "arrow.triangle.2.circlepath",
                                      color: Tint.green, subtitle: autoSubtitle)
                    }
                    if autoFolder != nil {
                        Button { pickFolder() } label: {
                            SettingsLabel(title: "Папка", symbol: "folder.fill", color: Tint.blue,
                                          value: autoFolderName)
                        }
                    }
                    Button { exportBackup() } label: {
                        SettingsLabel(title: "Сохранить копию", symbol: "externaldrive.fill", color: Tint.sky,
                                      subtitle: lastBackup > 0
                                        ? "последняя \(Date(timeIntervalSince1970: lastBackup).dayMonth)"
                                        : "ещё не делалась")
                    }
                    Button {
                        pickingFolder = false
                        showPicker = true
                    } label: {
                        SettingsLabel(title: "Восстановить из копии", symbol: "clock.arrow.circlepath",
                                      color: Tint.teal)
                    }
                } header: {
                    Text("Данные").foregroundStyle(onBackground)
                } footer: {
                    if autoFolder != nil {
                        Text("Копия обновляется, когда сворачиваешь приложение. Хранятся последние 7 дней.")
                            .foregroundStyle(onBackground)
                    }
                }
                .glassRows()

                Section {
                    Text(versionText + "\nЗначки деталей: Flaticon, IconOven")
                        .multilineTextAlignment(.center)
                        .font(.footnote)
                        .foregroundStyle(onBackground)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground(theme: theme))
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .accessibilityLabel("Готово")
                }
            }
            .task { await refreshStatus() }
            .onChange(of: hour) { _, _ in Reminders.refresh(ctx) }
            .onChange(of: buildRemind) { _, _ in Reminders.refresh(ctx) }
            .fileExporter(isPresented: $showExporter, document: exportDoc, contentType: .json,
                          defaultFilename: "Платежи, копия \(Date.now.formatted(.iso8601.year().month().day()))") { result in
                if case .success = result {
                    lastBackup = Date.now.timeIntervalSince1970
                    message = "Резервная копия сохранена."
                }
            }
            .fileImporter(isPresented: $showPicker,
                          allowedContentTypes: pickingFolder ? [.folder] : [.json]) { result in
                if pickingFolder { handleFolder(result) } else { handlePicked(result) }
            }
            .confirmationDialog("Заменить все данные копией?", isPresented: $confirmRestore, titleVisibility: .visible) {
                Button("Восстановить", role: .destructive) {
                    guard let data = restoreData else { return }
                    do { message = try Backup.restore(data, in: ctx) } catch { message = error.localizedDescription }
                }
            } message: {
                Text("Всё, что сейчас в приложении, будет заменено данными из файла.")
            }
            .alert("Готово", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(message ?? "")
            }
        }
        // Лист не получает цвет темы от вкладок: задаём сами, чтобы тогл и «Готово» были цвета темы
        .tint(theme.accent)
    }

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        return "Платежи \(v)"
    }

    /// Включение сразу просит папку; если её не выбрать, переключатель останется выключенным
    private var autoBackupOn: Binding<Bool> {
        Binding(get: { autoFolder != nil },
                set: { on in
                    if on { pickFolder() } else { withAnimation { AutoBackup.turnOff() } }
                })
    }

    private var autoSubtitle: String {
        if autoFolder == nil { return "в iCloud Drive или другую папку" }
        if autoFailed { return "не удалось, выбери папку заново" }
        if autoLast == 0 { return "копии ещё нет" }
        let date = Date(timeIntervalSince1970: autoLast)
        let time = date.formatted(.dateTime.hour().minute().locale(Locale(identifier: "ru_RU")))
        return Calendar.current.isDateInToday(date) ? "сегодня в \(time)" : "\(date.dayMonth) в \(time)"
    }

    private func pickFolder() {
        pickingFolder = true
        showPicker = true
    }

    private func handleFolder(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        do {
            try AutoBackup.setFolder(url)
            AutoBackup.run(ctx)
        } catch {
            message = "Не удалось открыть эту папку. Попробуй другую."
        }
    }

    private func refreshStatus() async {
        notifStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private func exportBackup() {
        do {
            exportDoc = BackupDocument(data: try Backup.make(ctx))
            showExporter = true
        } catch {
            message = error.localizedDescription
        }
    }

    private func handlePicked(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            message = "Не удалось прочитать файл."
            return
        }
        restoreData = data
        confirmRestore = true
    }
}
