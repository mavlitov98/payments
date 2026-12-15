import SwiftUI
import SwiftData
import UserNotifications

@main
struct PlatezhiApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .environment(\.locale, Locale(identifier: "ru_RU"))
        }
        .modelContainer(for: [Payment.self, PaymentRecord.self, Income.self, Expense.self, DebtPerson.self, DebtEntry.self])
    }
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
    @State private var tab: AppTab = .payments
    @State private var month = Date.now.startOfMonth
    @State private var addPayment = false
    @State private var addPaymentDate: Date?
    @State private var addAsCredit = false
    @State private var addExpense = false
    @State private var showAppearance = false
    @State private var addDebt = false
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.midnight.rawValue

    var body: some View {
        TabView(selection: $tab) {
            Tab("Платежи", systemImage: "creditcard.fill", value: AppTab.payments) {
                PaymentsView(month: $month)
            }
            Tab("Кредиты", systemImage: "building.columns.fill", value: AppTab.credits) {
                CreditsView()
            }
            Tab("Долги", systemImage: "arrow.left.arrow.right", value: AppTab.debts) {
                DebtsView()
            }
            Tab("Расходы", systemImage: "chart.bar.fill", value: AppTab.expenses) {
                ExpensesView(month: $month)
            }
            // Отдельная круглая стеклянная кнопка «+» справа от панели вкладок
            Tab("Добавить", systemImage: "plus", value: AppTab.add, role: .search) {
                Color.clear
            }
        }
        // Смена темы пересоздаёт вкладки, чтобы все экраны перекрасились
        .id(themeRaw)
        .tint(AppTheme.current.accent)
        .environment(\.openAppearance, { showAppearance = true })
        .onChange(of: tab) { old, new in
            guard new == .add else { return }
            tab = old
            switch old {
            case .expenses:
                addExpense = true
            case .debts:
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
        .sheet(isPresented: $addPayment) {
            PaymentEditor(payment: nil, suggestedMonth: month, suggestedDate: addPaymentDate, asCredit: addAsCredit)
        }
        .sheet(isPresented: $addExpense) {
            ExpenseEditor(expense: nil)
        }
        .sheet(isPresented: $addDebt) {
            DebtEntryEditor(person: nil, gave: true, entry: nil)
        }
        .sheet(isPresented: $showAppearance) {
            AppearanceView()
        }
        .task {
            PaymentActions.migrateIfNeeded(ctx)
            await Reminders.requestAuthorization()
            Reminders.refresh(ctx)
        }
    }
}
