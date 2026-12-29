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
    @State private var tab: AppTab = .payments
    /// Экраны, которые уже созданы: они живут дальше, чтобы помнить прокрутку и открытые страницы
    @State private var ready: Set<AppTab> = [.payments]
    @State private var taps: [AppTab: Int] = [:]
    @State private var filter = PaymentFilter.all
    @State private var month = Date.now.startOfMonth
    @State private var addPayment = false
    @State private var addPaymentDate: Date?
    @State private var addKind = PaymentFilter.all
    @State private var addExpense = false
    @State private var addGoal = false
    @State private var showSettings = false
    @State private var addDebt = false
    @AppStorage(AppTheme.storageKey) private var themeID = ""

    var body: some View {
        ZStack {
            AppBackground()
            ForEach(AppTab.allCases) { t in
                if ready.contains(t) { page(t) }
            }
        }
        .overlay { dock }
        // Смена темы пересоздаёт экраны, чтобы все перекрасились
        .id(themeID)
        .tint(AppTheme.current.accent)
        .environment(\.showAppSettings, { showSettings = true })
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
            // Остальные экраны готовим заранее, чтобы первый переход был таким же плавным
            try? await Task.sleep(for: .milliseconds(500))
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
        let on = t == tab
        return screen(t)
            .environment(\.tabTap, taps[t, default: 0])
            .environment(\.addNew, { addNew(in: t) })
            .opacity(on ? 1 : 0)
            .offset(x: on || calm ? 0 : t.rawValue < tab.rawValue ? -36 : 36)
            .allowsHitTesting(on)
            .accessibilityHidden(!on)
            .zIndex(on ? 1 : 0)
    }

    @ViewBuilder
    private func screen(_ t: AppTab) -> some View {
        switch t {
        case .payments: PaymentsView(month: $month, filter: $filter)
        case .expenses: ExpensesView(month: $month)
        case .goals: GoalsView()
        case .debts: DebtsView()
        case .auto: AutoView(month: $month)
        }
    }

    /// Док остаётся внизу, даже когда открыта клавиатура
    private var dock: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Dock(tab: tab, select: open, add: { addNew(in: tab) }) {
                // Первый пункт ближе всего к пальцу
                Button { newExpense(nil) } label: { Label("Расход", systemImage: "basket") }
                Button { newPayment(.all) } label: { Label("Платёж", systemImage: "calendar") }
                Button { newPayment(.credits) } label: { Label("Кредит", systemImage: "creditcard") }
                Button { newPayment(.subscriptions) } label: { Label("Подписка", systemImage: "arrow.triangle.2.circlepath") }
                Button { addGoal = true } label: { Label("Цель", systemImage: "target") }
                Button { newDebt(gave: true) } label: { Label("Долг", systemImage: "person.2") }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .ignoresSafeArea(.all, edges: .bottom)
    }

    private func open(_ t: AppTab) {
        if t == tab { return taps[t, default: 0] += 1 }
        ready.insert(t)
        withAnimation(calm ? .easeInOut(duration: 0.2) : .spring(duration: 0.42, bounce: 0.24)) { tab = t }
    }

    /// Новая запись для раздела: кнопка «+» и кнопки пустых экранов
    private func addNew(in tab: AppTab) {
        switch tab {
        case .payments: newPayment(filter)
        case .expenses: newExpense(nil)
        case .goals: addGoal = true
        case .debts: newDebt(gave: true)
        case .auto: newExpense(.fuel)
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
            tab = t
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
