import SwiftUI
import SwiftData
import UserNotifications

@main
struct PaymentsApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .environment(\.locale, Locale(identifier: "ru_RU"))
        }
        .modelContainer(Self.store)
    }

    // База в личной папке приложения, не в общей App Group виджетов
    static let store: ModelContainer = {
        let schema = Schema([Payment.self, PaymentRecord.self, Income.self, Expense.self, DebtPerson.self, DebtEntry.self,
                             Goal.self, GoalEntry.self, Car.self, ServiceItem.self, ServiceVisit.self])
        let config = ModelConfiguration(schema: schema, groupContainer: .none)
        return try! ModelContainer(for: schema, configurations: config)
    }()
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    // Показывать уведомление, даже если приложение открыто
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var expenseCategory: ExpenseCategory?
    @State private var debtGave = true
    /// Здесь только передаём дальше: если прочитать раздел в body, при переходе пересчитаются все экраны
    @State private var sections = Sections()
    /// Экраны, которые уже созданы: они живут дальше, чтобы помнить прокрутку и открытые страницы
    @State private var ready: Set<AppTab> = [.payments]
    @State private var filter = PaymentFilter.all
    @State private var month = Date.now.startOfMonth
    @State private var addPayment = false
    @State private var addPaymentDate: Date?
    @State private var addKind = PaymentFilter.all
    @State private var addExpense = false
    @State private var addGoal = false
    @State private var showSettings = false
    @State private var addDebt = false
    @State private var addVisit = false
    @State private var addCar = false
    @AppStorage(AppTheme.storageKey) private var themeID = ""

    var body: some View {
        ZStack {
            AppBackground()
            ForEach(AppTab.allCases) { t in
                if ready.contains(t) { page(t) }
            }
        }
        .gesture(SectionPan(sections: sections))
        .overlay { dock }
        // Смена темы пересоздаёт экраны, чтобы все перекрасились
        .id(themeID)
        .tint(AppTheme.current.accent)
        .environment(\.showAppSettings, AppAction(id: "settings") { showSettings = true })
        .sheet(isPresented: $addPayment) {
            PaymentEditor(payment: nil, suggestedMonth: month, suggestedDate: addPaymentDate, kind: addKind)
                .tint(AppTheme.current.accent)
        }
        .sheet(isPresented: $addExpense) {
            ExpenseEditor(expense: nil, category: expenseCategory)
                .tint(AppTheme.current.accent)
        }
        .sheet(isPresented: $addGoal) {
            GoalEditor(goal: nil)
                .tint(AppTheme.current.accent)
        }
        .sheet(isPresented: $addDebt) {
            DebtEntryEditor(person: nil, gave: debtGave, entry: nil)
                .tint(AppTheme.current.accent)
        }
        .sheet(isPresented: $addVisit) {
            VisitEditor(visit: nil)
                .tint(AppTheme.current.accent)
        }
        .sheet(isPresented: $addCar) {
            CarEditor(car: nil)
                .tint(AppTheme.current.accent)
        }
        .sheet(isPresented: $showSettings, onDismiss: {
            AppIconManager.paused = false
            AppIconManager.apply()
        }) {
            SettingsView()
        }
        .task {
            PaymentActions.migrateIfNeeded(ctx)
            // Темы и значки прошлых версий удалены: приводим к нынешним
            AppTheme.migrate()
            AppIconManager.apply()
            SymbolWarmup.run()
            Ledger.migrateBalanceSnapshots(ctx)
            WidgetSync.applyPending(ctx)
            CarActions.migrateStarts(ctx)
            CarActions.migrateIcons(ctx)
            Payment.migrateSubscriptions(ctx)
            // Остальные экраны готовим заранее, чтобы первый переход был таким же плавным
            try? await Task.sleep(for: .milliseconds(200))
            ready = Set(AppTab.allCases)
            await Reminders.requestAuthorization()
            Reminders.refresh(ctx)
        }
        .onChange(of: phase) { _, p in
            if p == .active {
                if !SharedStore.loadPending().isEmpty {
                    WidgetSync.applyPending(ctx)
                    Reminders.refresh(ctx)
                }
            } else if p == .background {
                WidgetSync.update(ctx)
                AutoBackup.run(ctx)
            }
        }
        .onChange(of: themeID) { _, _ in
            AppIconManager.apply()
            WidgetSync.update(ctx)
        }
        .onOpenURL { handleLink($0) }
    }

    /// Экран раздела. Скрытые стоят со своей стороны и въезжают оттуда при переходе
    private func page(_ t: AppTab) -> some View {
        screen(t)
            .environment(\.addNew, AppAction(id: t.title) { addNew(in: t) })
            .onPreferenceChange(NestedPageKey.self) { [sections] nested in
                MainActor.assumeIsolated {
                    if nested { sections.nested.insert(t) } else { sections.nested.remove(t) }
                }
            }
            .modifier(SectionPlace(page: t, calm: calm, sections: sections))
    }

    @ViewBuilder
    private func screen(_ t: AppTab) -> some View {
        switch t {
        case .payments: PaymentsView(month: $month, filter: $filter)
        case .expenses: ExpensesView(month: $month)
        case .goals: GoalsView()
        case .debts: DebtsView()
        case .auto: AutoView()
        }
    }

    /// Док остаётся внизу, даже когда открыта клавиатура
    private var dock: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
                .allowsHitTesting(false)
            Dock(sections: sections, calm: calm, add: { addNew(in: sections.tab) }, menu: [
                DockAction(title: "Расход", symbol: "basket") { newExpense(nil) },
                DockAction(title: "Платёж", symbol: "calendar") { newPayment(.all) },
                DockAction(title: "Кредит", symbol: "creditcard") { newPayment(.credits) },
                DockAction(title: "Подписка", symbol: "arrow.triangle.2.circlepath") { newPayment(.subscriptions) },
                DockAction(title: "Цель", symbol: "target") { addGoal = true },
                DockAction(title: "Долг", symbol: "person.2") { newDebt(gave: true) },
                DockAction(title: "Обслуживание", symbol: "wrench.and.screwdriver") { newVisit() }
            ])
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .background(alignment: .bottom) {
                // Содержимое гаснет к низу экрана, чтобы строки не читались сквозь стекло
                LinearGradient(stops: [.init(color: AppTheme.current.background.opacity(0), location: 0),
                                       .init(color: AppTheme.current.background.opacity(0.4), location: 0.5),
                                       .init(color: AppTheme.current.background.opacity(0.85), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 130)
                    .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea(.all, edges: .bottom)
    }

    /// Новая запись для раздела: кнопка «+» и кнопки пустых экранов
    private func addNew(in tab: AppTab) {
        switch tab {
        case .payments: newPayment(filter)
        case .expenses: newExpense(nil)
        case .goals: addGoal = true
        case .debts: newDebt(gave: true)
        case .auto: newVisit()
        }
    }

    private func newPayment(_ kind: PaymentFilter) {
        addPaymentDate = nil
        addKind = kind
        addPayment = true
    }

    private func newExpense(_ category: ExpenseCategory?) {
        expenseCategory = category
        addExpense = true
    }

    /// Обслуживание записываем к машине: если её ещё нет, сначала добавляем
    private func newVisit() {
        let cars = (try? ctx.fetchCount(FetchDescriptor<Car>())) ?? 0
        if cars == 0 { addCar = true } else { addVisit = true }
    }

    private func newDebt(gave: Bool) {
        debtGave = gave
        addDebt = true
    }

    /// Ссылки из виджетов
    private func handleLink(_ url: URL) {
        guard url.scheme == DeepLink.scheme else { return }
        let path = ([url.host ?? ""] + url.pathComponents.filter { $0 != "/" }).joined(separator: "/")
        func show(_ t: AppTab) {
            ready.insert(t)
            sections.show(t)
        }
        switch path {
        case "payments":
            show(.payments)
            filter = .all
            month = Date.now.startOfMonth
        case "credits":
            show(.payments)
            filter = .credits
        case "debts": show(.debts)
        case "expenses": show(.expenses)
        case "debt/give", "debt/take":
            show(.debts)
            newDebt(gave: path == "debt/give")
        case "expense/new":
            show(.expenses)
            let cat = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "cat" }?.value
            newExpense(cat.flatMap(ExpenseCategory.init(rawValue:)))
        default: break
        }
    }
}
