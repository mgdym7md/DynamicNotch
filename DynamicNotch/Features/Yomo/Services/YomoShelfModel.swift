//
//  YomoShelfModel.swift
//  DynamicNotch
//
//  State for the Yomo Shelf shown in the island: items, search, keyboard highlight.
//

internal import AppKit
import Combine
import os
import SwiftUI

@MainActor
final class YomoShelfModel: ObservableObject {
    @Published var items: [YomoBridge.ShelfItem] = []
    @Published var query = ""
    @Published var highlighted = 0
    /// Set when the Shelf was opened from the keyboard: the search field takes focus right away.
    @Published var wantsSearchFocus = false

    let bridge: YomoBridge
    var close: () -> Void = {}
    private var searchWork: DispatchWorkItem?

    init(bridge: YomoBridge) {
        self.bridge = bridge
    }

    /// Asks Yomo to search the whole history (debounced); results arrive as a shelf "update".
    func queryChanged() {
        highlighted = 0
        searchWork?.cancel()
        let query = self.query
        let work = DispatchWorkItem { [weak self] in
            self?.bridge.send("search", extra: ["query": query])
        }
        searchWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    func moveHighlight(_ delta: Int) {
        guard !items.isEmpty else { return }
        highlighted = max(0, min(items.count - 1, highlighted + delta))
    }

    /// Pastes a clip into the app the user is working in.
    func paste(_ item: YomoBridge.ShelfItem) {
        close()
        let focusReturned = YomoFocus.returnToActiveApp()
        // If focus couldn't be returned, Yomo copies instead of sending a ⌘V into the island (which would beep).
        bridge.send("paste", clipID: item.id, extra: ["focusReturned": focusReturned])
    }

    func pasteHighlighted() {
        guard items.indices.contains(highlighted) else { return }
        paste(items[highlighted])
    }

    func dismiss() {
        close()
        YomoFocus.returnToActiveApp()
    }
}

/// The notch panel becomes the key window when clicked (a non-activating panel that can become key), which takes
/// keyboard focus away from the text field the user was typing in. Before Yomo pastes, give it back.
///
/// Real key status is tracked from window notifications: `OverlayPanelWindow` overrides `isKeyWindow` to always
/// report true, so it can't be asked directly.
@MainActor
enum YomoFocus {
    private static var keyPanels = Set<ObjectIdentifier>()
    private static var observers: [NSObjectProtocol] = []
    private static let log = Logger(subsystem: "com.Jackson.DynamicNotch", category: "Yomo")

    static func startTracking() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { note in
            guard let window = note.object as? OverlayPanelWindow else { return }
            MainActor.assumeIsolated { keyPanels.insert(ObjectIdentifier(window)) }
        })
        observers.append(center.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { note in
            guard let window = note.object as? OverlayPanelWindow else { return }
            MainActor.assumeIsolated { _ = keyPanels.remove(ObjectIdentifier(window)) }
        })
    }

    static var notchHasFocus: Bool { !keyPanels.isEmpty }

    /// Returns true when keyboard focus is (back) with the user's app, so Yomo's ⌘V will land there.
    @discardableResult
    static func returnToActiveApp() -> Bool {
        guard notchHasFocus else { return true }
        let panels = NSApp.windows.compactMap { $0 as? OverlayPanelWindow }.filter { keyPanels.contains(ObjectIdentifier($0)) }
        for panel in panels where panel.isVisible {
            // Ordering the key window out hands key status back to the active app's window; bring the panel back
            // without making it key. Happens while the shelf is closing, so there's nothing to see.
            panel.orderOut(nil)
            panel.orderFrontRegardless()
        }
        let returned = !notchHasFocus
        log.notice("focus returned to the active app: \(returned, privacy: .public)")
        return returned
    }

    /// Makes the notch panel key so the Shelf's search field can take typing.
    static func focusNotchPanel() {
        let panel = NSApp.windows.first { window in
            window is OverlayPanelWindow && window.isVisible && window.level == OverlayWindowLevel.interactiveNotch
        }
        panel?.makeKey()
    }
}
