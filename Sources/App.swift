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
        .modelContainer(for: [Payment.self, Expense.self])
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

struct RootView: View {
    @Query private var payments: [Payment]

    var body: some View {
        TabView {
            Tab("Платежи", systemImage: "creditcard.fill") {
                PaymentsView()
            }
            Tab("Календарь", systemImage: "calendar") {
                CalendarView()
            }
            Tab("Расходы", systemImage: "chart.bar.fill") {
                ExpensesView()
            }
        }
        .task {
            await Reminders.requestAuthorization()
            for p in payments where !p.isPaid { Reminders.schedule(p) }
        }
    }
}
