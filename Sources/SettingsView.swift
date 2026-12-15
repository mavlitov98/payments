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
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(color))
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

    private enum Picking { case restore, dolzhok }

    @State private var notifStatus: UNAuthorizationStatus = .notDetermined
    @State private var exportDoc: BackupDocument?
    @State private var showExporter = false
    @State private var picking: Picking?
    @State private var showPicker = false
    @State private var restoreData: Data?
    @State private var confirmRestore = false
    @State private var message: String?

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .midnight }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        Group {
                            if let img = theme.iconPreview {
                                Image(uiImage: img).resizable().scaledToFill()
                            } else {
                                theme.background
                            }
                        }
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Платежи").font(.headline)
                            Text("Все данные хранятся только на этом iPhone")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .glassRows()

                Section("Деньги") {
                    NavigationLink {
                        IncomesEditor(embedded: true)
                    } label: {
                        SettingsLabel(title: "Доходы", symbol: "arrow.down", color: Color(hex: 0x30B05A),
                                      value: incomes.isEmpty ? "не указаны"
                                        : "\(incomes.reduce(0) { $0 + $1.amount }.rubWhole) в месяц")
                    }
                    Toggle(isOn: $balance) {
                        SettingsLabel(title: "Балансировать нагрузку", symbol: "scalemass", color: Color(hex: 0x2F7BFF))
                    }
                }
                .glassRows()

                Section {
                    Picker(selection: $hour) {
                        ForEach(6...22, id: \.self) { Text("\($0):00").tag($0) }
                    } label: {
                        SettingsLabel(title: "Время напоминаний", symbol: "bell.fill", color: Color(hex: 0xFF3B30))
                    }
                    Picker(selection: $defaultRemind) {
                        Text("Не напоминать").tag(-1)
                        Text("В день платежа").tag(0)
                        Text("За 1 день").tag(1)
                        Text("За 3 дня").tag(3)
                        Text("За неделю").tag(7)
                    } label: {
                        SettingsLabel(title: "Новым платежам", symbol: "calendar", color: Color(hex: 0xFF9F0A))
                    }
                    if notifStatus == .denied {
                        Button {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        } label: {
                            SettingsLabel(title: "Уведомления выключены", symbol: "bell.slash.fill",
                                          color: Color(hex: 0x8E8E93), subtitle: "Открыть настройки iOS")
                        }
                    } else {
                        SettingsLabel(title: "Разрешение", symbol: "checkmark", color: Color(hex: 0x8E8E93),
                                      value: notifStatus == .authorized ? "включено" : "не запрошено")
                    }
                } header: {
                    Text("Уведомления")
                } footer: {
                    Text("Напоминания о платежах и сроках долгов приходят в \(hour):00.")
                }
                .glassRows()

                Section("Оформление") {
                    NavigationLink {
                        AppearanceView(embedded: true)
                    } label: {
                        SettingsLabel(title: "Тема", symbol: "paintpalette.fill", color: Color(hex: 0xA34BE0),
                                      value: theme.title)
                    }
                    NavigationLink {
                        AppearanceView(embedded: true)
                    } label: {
                        SettingsLabel(title: "Значок приложения", symbol: "app.fill", color: Color(hex: 0x5856D6),
                                      value: iconFollows ? "как у темы"
                                        : (AppTheme(rawValue: iconRaw) ?? .midnight).title)
                    }
                }
                .glassRows()

                Section {
                    Button { exportBackup() } label: {
                        SettingsLabel(title: "Резервная копия", symbol: "arrow.down.doc.fill", color: Color(hex: 0x0A84FF),
                                      subtitle: lastBackup > 0
                                        ? "последняя \(Date(timeIntervalSince1970: lastBackup).dayMonth)"
                                        : "ещё не делалась")
                    }
                    Button { pick(.restore) } label: {
                        SettingsLabel(title: "Восстановить из копии", symbol: "arrow.counterclockwise",
                                      color: Color(hex: 0x30B0C7))
                    }
                    Button { pick(.dolzhok) } label: {
                        SettingsLabel(title: "Импорт из «Должка»", symbol: "arrow.left.arrow.right",
                                      color: Color(hex: 0xFF9F0A))
                    }
                } header: {
                    Text("Данные")
                } footer: {
                    Text("Копия — один файл со всеми платежами, доходами, расходами, долгами и чеками. Сохрани её в «Файлы» или iCloud Drive, чтобы не потерять данные при переустановке.")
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
                          allowedContentTypes: [.json, .commaSeparatedText, .plainText, .text]) { result in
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

    private func pick(_ what: Picking) {
        picking = what
        showPicker = true
    }

    private func handlePicked(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            message = "Не удалось прочитать файл."
            return
        }
        switch picking {
        case .restore:
            restoreData = data
            confirmRestore = true
        case .dolzhok:
            do {
                let r = try DolzhokImport.run(data, in: ctx)
                var text = "Импорт из «Должка»: добавлено записей \(r.entries), новых людей \(r.people)."
                if r.skipped > 0 { text += " Пропущено повторов: \(r.skipped)." }
                message = text
                Reminders.refresh(ctx)
            } catch {
                message = error.localizedDescription
            }
        case nil:
            break
        }
    }
}
