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
    @AppStorage(Reminders.hourKey) private var hour = 10
    @AppStorage(Reminders.defaultRemindKey) private var defaultRemind = 1
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.midnight.rawValue
    @AppStorage(AppTheme.iconFollowsKey) private var iconFollows = true
    @AppStorage(AppTheme.iconKey) private var iconRaw = AppTheme.midnight.rawValue
    @AppStorage(Backup.lastBackupKey) private var lastBackup: Double = 0

    @State private var notifStatus: UNAuthorizationStatus = .notDetermined
    @State private var exportDoc: BackupDocument?
    @State private var showExporter = false
    @State private var showPicker = false
    @State private var restoreData: Data?
    @State private var confirmRestore = false
    @State private var message: String?

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .midnight }

    var body: some View {
        NavigationStack {
            Form {
                Section("Деньги") {
                    NavigationLink {
                        IncomesEditor(embedded: true)
                    } label: {
                        SettingsLabel(title: "Доходы", symbol: "banknote.fill", color: Tint.green,
                                      value: incomes.isEmpty ? "Не указаны"
                                        : "\(incomes.reduce(0) { $0 + $1.amount }.rubWhole) в месяц")
                    }
                    Toggle(isOn: $balance) {
                        SettingsLabel(title: "Балансировать нагрузку", symbol: "scalemass.fill", color: Tint.blue)
                    }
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
                    Text("Уведомления")
                }
                .glassRows()

                Section("Оформление") {
                    NavigationLink {
                        AppearanceView(embedded: true)
                    } label: {
                        SettingsLabel(title: "Тема", symbol: "paintpalette.fill", color: Tint.violet,
                                      value: theme.title)
                    }
                    NavigationLink {
                        AppearanceView(embedded: true)
                    } label: {
                        SettingsLabel(title: "Значок приложения", symbol: "apps.iphone", color: Tint.indigo,
                                      value: iconFollows ? "Как у темы"
                                        : (AppTheme(rawValue: iconRaw) ?? .midnight).title)
                    }
                }
                .glassRows()

                Section {
                    Button { exportBackup() } label: {
                        SettingsLabel(title: "Резервная копия", symbol: "externaldrive.fill", color: Tint.sky,
                                      subtitle: lastBackup > 0
                                        ? "последняя \(Date(timeIntervalSince1970: lastBackup).dayMonth)"
                                        : "ещё не делалась")
                    }
                    Button { showPicker = true } label: {
                        SettingsLabel(title: "Восстановить из копии", symbol: "clock.arrow.circlepath",
                                      color: Tint.teal)
                    }
                } header: {
                    Text("Данные")
                }
                .glassRows()

                Section {
                    Text(versionText)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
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
            .fileExporter(isPresented: $showExporter, document: exportDoc, contentType: .json,
                          defaultFilename: "Платежи, копия \(Date.now.formatted(.iso8601.year().month().day()))") { result in
                if case .success = result {
                    lastBackup = Date.now.timeIntervalSince1970
                    message = "Резервная копия сохранена."
                }
            }
            .fileImporter(isPresented: $showPicker,
                          allowedContentTypes: [.json]) { result in
                handlePicked(result)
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
        let b = info?["CFBundleVersion"] as? String ?? "1"
        return "Платежи \(v), сборка \(b)"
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
