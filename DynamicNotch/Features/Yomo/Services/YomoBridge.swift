//
//  YomoBridge.swift
//  DynamicNotch
//
//  Integration with Yomo, a clipboard manager for macOS (https://github.com/mgdym7md/Yomo).
//  Yomo posts its activities and Shelf over distributed notifications; this bridge turns them into
//  notch content and sends the user's taps back as commands.
//
//  Protocol v1 (every payload is a property list carrying "v": 1):
//  - app.yomo.island.ping     Yomo → island   reply with hello
//  - app.yomo.island.hello    island → Yomo   sent on launch and in reply to ping
//  - app.yomo.island.event    Yomo → island   id, action ("show" | "live" | "hide"), title, subtitle?, symbol,
//                                             tint (hex)?, image (path)?, app (bundle id)?, duration, count?, clipID?, buttons
//  - app.yomo.island.shelf    Yomo → island   action ("show" | "update" | "hide"), items
//  - app.yomo.island.command  island → Yomo   command, clipID?, query? ("search": Yomo answers with a shelf "update"),
//                                             focusReturned? (paste: false → Yomo copies instead of sending ⌘V)
//

internal import AppKit
import SwiftUI

final class YomoBridge {
    enum Name {
        static let ping = Notification.Name("app.yomo.island.ping")
        static let hello = Notification.Name("app.yomo.island.hello")
        static let event = Notification.Name("app.yomo.island.event")
        static let shelf = Notification.Name("app.yomo.island.shelf")
        static let command = Notification.Name("app.yomo.island.command")
    }

    static let protocolVersion = 1
    static let yomoBundleID = "app.yomo.mac"
    static let senderName = "DynamicNotch"

    struct Activity: Equatable {
        let id: String
        let action: String
        let title: String
        let subtitle: String?
        let symbol: String
        let tintHex: String?
        let imagePath: String?
        let appBundleID: String?
        let duration: TimeInterval
        let count: Int?
        let clipID: String?
        let buttons: [String]

        var tint: Color { Color(yomoHex: tintHex) ?? .white }
    }

    struct ShelfItem: Identifiable, Equatable {
        let id: String
        let kind: String
        let title: String
        let subtitle: String
        let symbol: String
        let tintHex: String?
        let pinned: Bool
        let imagePath: String?
        let filePath: String?
        let text: String?

        var tint: Color { Color(yomoHex: tintHex) ?? .white }
    }

    var onActivity: ((Activity) -> Void)?
    var onShelf: ((_ action: String, _ items: [ShelfItem], _ focusSearch: Bool) -> Void)?

    private let center = DistributedNotificationCenter.default()
    private var observers: [NSObjectProtocol] = []

    func start() {
        guard observers.isEmpty else { return }
        observers = [
            center.addObserver(forName: Name.ping, object: nil, queue: .main) { [weak self] _ in
                self?.sayHello()
            },
            center.addObserver(forName: Name.event, object: Self.yomoBundleID, queue: .main) { [weak self] note in
                guard let activity = Self.parseActivity(note.userInfo) else { return }
                self?.onActivity?(activity)
            },
            center.addObserver(forName: Name.shelf, object: Self.yomoBundleID, queue: .main) { [weak self] note in
                let action = note.userInfo?["action"] as? String ?? "show"
                let focusSearch = note.userInfo?["focusSearch"] as? Bool ?? false
                self?.onShelf?(action, Self.parseShelfItems(note.userInfo), focusSearch)
            },
        ]
        sayHello()
    }

    func stop() {
        observers.forEach(center.removeObserver)
        observers.removeAll()
    }

    deinit {
        stop()
    }

    /// Tells Yomo a Yomo-aware island is running.
    func sayHello() {
        post(Name.hello, ["name": Self.senderName])
    }

    /// Sends a user action (paste, copy, togglePin, snooze, finishMultiClip, …) back to Yomo.
    func send(_ command: String, clipID: String? = nil, extra: [String: Any] = [:]) {
        var info: [String: Any] = extra
        info["command"] = command
        if let clipID { info["clipID"] = clipID }
        post(Name.command, info)
    }

    private func post(_ name: Notification.Name, _ info: [String: Any]) {
        var payload = info
        payload["v"] = Self.protocolVersion
        center.postNotificationName(name, object: Self.senderName, userInfo: payload, deliverImmediately: true)
    }

    // MARK: - Parsing

    static func parseActivity(_ info: [AnyHashable: Any]?) -> Activity? {
        guard let info, let id = info["id"] as? String, !id.isEmpty else { return nil }
        let action = info["action"] as? String ?? "show"
        return Activity(
            id: id,
            action: action,
            title: info["title"] as? String ?? "",
            subtitle: info["subtitle"] as? String,
            symbol: info["symbol"] as? String ?? "doc.on.clipboard",
            tintHex: info["tint"] as? String,
            imagePath: info["image"] as? String,
            appBundleID: info["app"] as? String,
            duration: (info["duration"] as? Double) ?? 2,
            count: info["count"] as? Int,
            clipID: info["clipID"] as? String,
            buttons: info["buttons"] as? [String] ?? []
        )
    }

    static func parseShelfItems(_ info: [AnyHashable: Any]?) -> [ShelfItem] {
        guard let raw = info?["items"] as? [[String: Any]] else { return [] }
        return raw.compactMap { item in
            guard let id = item["id"] as? String else { return nil }
            return ShelfItem(
                id: id,
                kind: item["kind"] as? String ?? "text",
                title: item["title"] as? String ?? "",
                subtitle: item["subtitle"] as? String ?? "",
                symbol: item["symbol"] as? String ?? "doc",
                tintHex: item["tint"] as? String,
                pinned: item["pinned"] as? Bool ?? false,
                imagePath: item["image"] as? String,
                filePath: item["file"] as? String,
                text: item["text"] as? String
            )
        }
    }

    // MARK: - Helpers for views

    static func image(atPath path: String?) -> NSImage? {
        guard let path, FileManager.default.fileExists(atPath: path) else { return nil }
        return NSImage(contentsOfFile: path)
    }

    static func appIcon(bundleID: String?) -> NSImage? {
        guard let bundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    static var yomoIcon: NSImage? { appIcon(bundleID: yomoBundleID) }
}

extension Color {
    /// "#RRGGBB" or "#RRGGBBAA".
    init?(yomoHex hex: String?) {
        guard var value = hex?.trimmingCharacters(in: .whitespaces), value.hasPrefix("#") else { return nil }
        value.removeFirst()
        guard value.count == 6 || value.count == 8, let number = UInt64(value, radix: 16) else { return nil }
        let hasAlpha = value.count == 8
        let r = Double((number >> (hasAlpha ? 24 : 16)) & 0xFF) / 255
        let g = Double((number >> (hasAlpha ? 16 : 8)) & 0xFF) / 255
        let b = Double((number >> (hasAlpha ? 8 : 0)) & 0xFF) / 255
        let a = hasAlpha ? Double(number & 0xFF) / 255 : 1
        self = Color(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}
