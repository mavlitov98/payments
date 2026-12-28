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
                             Goal.self, GoalEntry.self])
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

enum AppTab: Hashable {
    case payments, credits, debts, expenses, add
}

struct RootView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.scenePhase) private var phase
    @State private var expenseCategory: ExpenseCategory?
    @State private var debtGave = true
    @State private var tab: AppTab = .payments
    @State private var month = Date.now.startOfMonth
    @State private var addPayment = false
    @State private var addPaymentDate: Date?
    @State private var addAsCredit = false
    @State private var addExpense = false
    @State private var addGoal = false
    @State private var moneySection = MoneySection.expenses
    @State private var showSettings = false
    @State private var addDebt = false
    @AppStorage(AppTheme.storageKey) private var themeID = ""
    @AppStorage(AppTheme.revisionKey) private var themeRevision = 0

    var body: some View {
        TabView(selection: $tab) {
            Tab("Платежи", image: "TabPayments", value: AppTab.payments) {
                PaymentsView(month: $month)
            }
            Tab("Кредиты", image: "TabCredits", value: AppTab.credits) {
                CreditsView()
            }
            Tab("Долги", image: "TabDebts", value: AppTab.debts) {
                DebtsView()
            }
            Tab("Расходы", image: "TabExpenses", value: AppTab.expenses) {
                ExpensesView(month: $month, section: $moneySection)
            }
            // Отдельная круглая стеклянная кнопка «+» справа от панели вкладок
            Tab("Добавить", systemImage: "plus", value: AppTab.add, role: .search) {
                Color.clear
            }
        }
        // Смена темы пересоздаёт вкладки, чтобы все экраны перекрасились
        .id("\(themeID)-\(themeRevision)")
        .tint(AppTheme.current.accent)
        .environment(\.showAppSettings, { showSettings = true })
        .environment(\.addNew, { addNew(in: tab) })
        .onChange(of: tab) { old, new in
            guard new == .add else { return }
            tab = old
            addNew(in: old)
        }
        .sheet(isPresented: $addPayment) {
            PaymentEditor(payment: nil, suggestedMonth: month, suggestedDate: addPaymentDate, asCredit: addAsCredit)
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
            AppIconManager.apply(.current)
        }) {
            SettingsView()
        }
        .task {
            PaymentActions.migrateIfNeeded(ctx)
            // Значки прошлых версий удалены: после обновления ставим значок темы
            AppIconManager.apply(.current)
            SymbolWarmup.run()
            Ledger.migrateBalanceSnapshots(ctx)
            WidgetSync.applyPending(ctx)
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
        .onChange(of: "\(themeID)-\(themeRevision)") { _, _ in
            AppIconManager.apply(.current)
            WidgetSync.update(ctx)
        }
        .onOpenURL { handleLink($0) }
    }

    /// Новая запись для вкладки: кнопка «+» и кнопки пустых экранов
    private func addNew(in tab: AppTab) {
        switch tab {
        case .expenses where moneySection == .savings:
            addGoal = true
        case .expenses:
            expenseCategory = nil
            addExpense = true
        case .debts:
            debtGave = true
            addDebt = true
        case .credits:
            addPaymentDate = nil
            addAsCredit = true
            addPayment = true
        default:
            addPaymentDate = nil
            addAsCredit = false
            addPayment = true
        }
    }

    /// Ссылки из виджетов
    private func handleLink(_ url: URL) {
        guard url.scheme == DeepLink.scheme else { return }
        let path = ([url.host ?? ""] + url.pathComponents.filter { $0 != "/" }).joined(separator: "/")
        switch path {
        case "payments": tab = .payments; month = Date.now.startOfMonth
        case "credits": tab = .credits
        case "debts": tab = .debts
        case "expenses": tab = .expenses; moneySection = .expenses
        case "debt/give", "debt/take":
            tab = .debts
            debtGave = path == "debt/give"
            addDebt = true
        case "expense/new":
            tab = .expenses
            moneySection = .expenses
            let cat = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "cat" }?.value
            expenseCategory = cat.flatMap(ExpenseCategory.init(rawValue:))
            addExpense = true
        default: break
        }
    }
}
