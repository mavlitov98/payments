import Foundation
import SwiftData
import UIKit

/// Автоматическая копия: при сворачивании приложения кладёт файл в выбранную папку.
/// Один файл на день, хранятся последние 7 — если данные испортятся, есть к чему вернуться.
@MainActor
enum AutoBackup {
    nonisolated static let folderKey = "autoBackupFolder"
    nonisolated static let folderNameKey = "autoBackupFolderName"
    nonisolated static let lastKey = "autoBackupLast"
    nonisolated static let failedKey = "autoBackupFailed"

    private nonisolated static let prefix = "Платежи, автокопия "
    private nonisolated static let keep = 7
    private static let queue = DispatchQueue(label: "auto-backup", qos: .userInitiated)

    /// Запоминает папку, чтобы доступ сохранился после перезапуска
    static func setFolder(_ url: URL) throws {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let bookmark = try url.bookmarkData()
        let name = (try? url.resourceValues(forKeys: [.localizedNameKey]))?.localizedName ?? url.lastPathComponent
        let d = UserDefaults.standard
        d.set(bookmark, forKey: folderKey)
        d.set(name, forKey: folderNameKey)
        d.set(0.0, forKey: lastKey)
        d.set(false, forKey: failedKey)
    }

    /// Готовые копии в папке остаются
    static func turnOff() {
        for key in [folderKey, folderNameKey, lastKey, failedKey] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    static func run(_ ctx: ModelContext) {
        // Пустую базу не копируем: после переустановки она затёрла бы хорошие копии
        guard let bookmark = UserDefaults.standard.data(forKey: folderKey), !Backup.isEmpty(ctx) else { return }
        guard let data = try? Backup.make(ctx) else {
            UserDefaults.standard.set(true, forKey: failedKey)
            return
        }

        // Просим у iOS время дописать файл после сворачивания
        let time = ExtraTime()

        queue.async {
            let result = Result { try write(data, bookmark: bookmark) }
            DispatchQueue.main.async {
                let d = UserDefaults.standard
                // Пока писали, папку могли сменить или выключить копирование
                if d.data(forKey: folderKey) == bookmark {
                    switch result {
                    case .success(let renewed):
                        if let renewed { d.set(renewed, forKey: folderKey) }
                        d.set(Date.now.timeIntervalSince1970, forKey: lastKey)
                        d.set(false, forKey: failedKey)
                    case .failure:
                        d.set(true, forKey: failedKey)
                    }
                }
                time.end()
            }
        }
    }

    /// Возвращает обновлённую закладку, если прежняя устарела
    private nonisolated static func write(_ data: Data, bookmark: Data) throws -> Data? {
        var stale = false
        let folder = try URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &stale)
        let access = folder.startAccessingSecurityScopedResource()
        defer { if access { folder.stopAccessingSecurityScopedResource() } }

        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: .now)
        let day = String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        let target = folder.appendingPathComponent("\(prefix)\(day).json")

        var coordError: NSError?
        var writeError: Error?
        NSFileCoordinator().coordinate(writingItemAt: target, options: .forReplacing, error: &coordError) { url in
            do { try data.write(to: url, options: .atomic) } catch { writeError = error }
        }
        if let error = coordError ?? writeError { throw error }

        removeOld(in: folder)
        return stale ? try? folder.bookmarkData() : nil
    }

    /// Удаляет только свои файлы старше последних семи
    private nonisolated static func removeOld(in folder: URL) {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let own = files
            .filter { $0.lastPathComponent.hasPrefix(prefix) && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        for old in own.dropFirst(keep) {
            NSFileCoordinator().coordinate(writingItemAt: old, options: .forDeleting, error: nil) { url in
                try? FileManager.default.removeItem(at: url)
            }
        }
    }
}

/// Дополнительное время в фоне; заканчивается один раз
@MainActor
private final class ExtraTime {
    private var id = UIBackgroundTaskIdentifier.invalid

    init() {
        id = UIApplication.shared.beginBackgroundTask(withName: "auto-backup") { [weak self] in
            MainActor.assumeIsolated { self?.end() }
        }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
