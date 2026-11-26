//
//  YomoViews.swift
//  DynamicNotch
//
//  Views for Yomo activities and the Yomo Shelf.
//

import SwiftUI
import UniformTypeIdentifiers

/// Leading artwork for an activity: thumbnail, color swatch, source app icon, or a tinted symbol.
private struct YomoArtwork: View {
    let imagePath: String?
    let appBundleID: String?
    let symbol: String
    let tint: Color
    let isColor: Bool
    let size: CGFloat

    var body: some View {
        Group {
            if let image = YomoBridge.image(atPath: imagePath) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
            } else if isColor {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(tint)
                    .overlay(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).strokeBorder(.white.opacity(0.25)))
                    .frame(width: size, height: size)
            } else if let icon = YomoBridge.appIcon(bundleID: appBundleID) {
                Image(nsImage: icon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size, height: size)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: size, height: size)
                    .background(Circle().fill(tint.opacity(0.18)))
            }
        }
    }
}

/// Compact presentation: artwork on the left wing, status on the right wing.
struct YomoWingsView: View {
    let activity: YomoBridge.Activity
    @Environment(\.isNotchlessScreen) private var isNotchlessScreen

    var body: some View {
        HStack {
            YomoArtwork(imagePath: activity.imagePath, appBundleID: activity.appBundleID, symbol: activity.symbol,
                        tint: activity.tint, isColor: activity.symbol == "paintpalette", size: 20)
            Spacer()
            if let count = activity.count {
                HStack(spacing: 4) {
                    Image(systemName: activity.symbol)
                        .font(.system(size: 12, weight: .semibold))
                    Text("\(count)")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                }
                .foregroundStyle(activity.tint)
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(activity.tint, .white.opacity(0.15))
                    .symbolEffect(.bounce, value: activity.title)
            }
        }
        .padding(.horizontal, isNotchlessScreen ? 12 : 16)
    }
}

/// A card below the notch: artwork, title, subtitle, and optional action buttons.
struct YomoCardView: View {
    let activity: YomoBridge.Activity
    /// When set, the activity's buttons are shown and send commands to Yomo.
    let bridge: YomoBridge?
    let dismiss: @MainActor () -> Void
    @Environment(\.isNotchlessScreen) private var isNotchlessScreen

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                YomoArtwork(imagePath: activity.imagePath, appBundleID: activity.appBundleID, symbol: activity.symbol,
                            tint: activity.tint, isColor: activity.symbol == "paintpalette", size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(activity.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if let subtitle = activity.subtitle {
                        Text(subtitle)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: activity.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(activity.tint)
            }
            if let bridge, !activity.buttons.isEmpty {
                HStack(spacing: 8) {
                    ForEach(activity.buttons, id: \.self) { command in
                        Button {
                            dismiss()
                            if command == "paste" {
                                let focusReturned = YomoFocus.returnToActiveApp()
                                bridge.send(command, clipID: activity.clipID, extra: ["focusReturned": focusReturned])
                            } else {
                                bridge.send(command, clipID: activity.clipID)
                            }
                        } label: {
                            Label(Self.title(for: command), systemImage: Self.symbol(for: command))
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .buttonStyle(PrimaryButtonStyle(width: .infinity, height: 30,
                                                        backgroundColor: command == activity.buttons.first
                                                            ? activity.tint.opacity(0.9) : .gray.opacity(0.3)))
                    }
                }
            }
        }
        .padding(.top, isNotchlessScreen ? 6 : 22)
        .padding(.leading, isNotchlessScreen ? 18 : 36)
        .padding(.trailing, isNotchlessScreen ? 16 : 30)
        .padding(.bottom, 8)
    }

    static func title(for command: String) -> String {
        switch command {
        case "paste": "Paste"
        case "copy": "Copy"
        case "snooze": "Snooze"
        case "finishMultiClip": "Finish"
        case "cancelMultiClip": "Cancel"
        case "open": "Open"
        default: command.capitalized
        }
    }

    static func symbol(for command: String) -> String {
        switch command {
        case "paste": "arrow.turn.down.left"
        case "copy": "doc.on.doc"
        case "snooze": "clock.arrow.circlepath"
        case "finishMultiClip": "checkmark"
        case "cancelMultiClip": "xmark"
        case "open": "arrow.up.forward.app"
        default: "circle"
        }
    }
}

/// The Yomo Shelf inside the island: search the whole history, then click or press Return to paste.
struct YomoShelfView: View {
    @ObservedObject var model: YomoShelfModel
    @Environment(\.isNotchlessScreen) private var isNotchlessScreen
    /// Tells the notch the pointer is over scrollable content, so scrolling isn't taken as a swipe-to-dismiss.
    @Environment(\.onScrubbingChanged) private var onScrubbingChanged
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if let icon = YomoBridge.yomoIcon {
                    Image(nsImage: icon).resizable().frame(width: 18, height: 18)
                }
                searchField
                Button {
                    model.bridge.send("openLibrary")
                    model.dismiss()
                } label: {
                    Image(systemName: "square.grid.2x2")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Open Yomo Library")
                Button { model.dismiss() } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Close (esc)")
            }
            if model.items.isEmpty {
                Text(model.query.isEmpty ? "Pin clips in Yomo to keep them here" : "No clips match “\(model.query)”")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Vertical so both trackpads and mouse wheels scroll it.
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104, maximum: 124), spacing: 10, alignment: .top)],
                                  alignment: .leading, spacing: 10) {
                            ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                                YomoShelfTile(item: item, model: model, isHighlighted: index == model.highlighted)
                                    .id(item.id)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                    .onChange(of: model.highlighted) { _, index in
                        guard model.items.indices.contains(index) else { return }
                        withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(model.items[index].id) }
                    }
                }
                .onHover { onScrubbingChanged($0) }
                .onDisappear { onScrubbingChanged(false) }
            }
        }
        .padding(.top, isNotchlessScreen ? 10 : 24)
        .padding(.horizontal, isNotchlessScreen ? 16 : 32)
        .padding(.bottom, 14)
        .onAppear { focusSearchIfWanted() }
        .onChange(of: model.wantsSearchFocus) { _, _ in focusSearchIfWanted() }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            TextField("Search Yomo", text: $model.query)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(.white)
                .focused($searchFocused)
                .onChange(of: model.query) { _, _ in model.queryChanged() }
                .onSubmit { model.pasteHighlighted() }
                .onKeyPress(.downArrow) { model.moveHighlight(4); return .handled }
                .onKeyPress(.upArrow) { model.moveHighlight(-4); return .handled }
                .onKeyPress(.rightArrow) {
                    guard model.query.isEmpty else { return .ignored }
                    model.moveHighlight(1)
                    return .handled
                }
                .onKeyPress(.leftArrow) {
                    guard model.query.isEmpty else { return .ignored }
                    model.moveHighlight(-1)
                    return .handled
                }
                .onKeyPress(.escape) {
                    if model.query.isEmpty { model.dismiss() } else { model.query = "" }
                    return .handled
                }
            if !model.query.isEmpty {
                Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(searchFocused ? 0.14 : 0.08)))
        .onTapGesture {
            YomoFocus.focusNotchPanel()
            searchFocused = true
        }
    }

    private func focusSearchIfWanted() {
        guard model.wantsSearchFocus else { return }
        model.wantsSearchFocus = false
        YomoFocus.focusNotchPanel()
        DispatchQueue.main.async { searchFocused = true }
    }
}

struct YomoShelfTile: View {
    let item: YomoBridge.ShelfItem
    @ObservedObject var model: YomoShelfModel
    let isHighlighted: Bool
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.08))
                preview
            }
            .frame(width: 104, height: 76)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if item.pinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 8))
                        .padding(4)
                        .background(Circle().fill(.black.opacity(0.6)))
                        .padding(4)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isHighlighted ? Color(yomoHex: "#FF6B4A") ?? .white : .white.opacity(isHovered ? 0.4 : 0.08),
                                  lineWidth: isHighlighted ? 2 : 1)
            )
            .scaleEffect(isHovered ? 1.03 : 1)
            .animation(.spring(response: 0.25), value: isHovered)
            Text(item.title)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: 104, alignment: .leading)
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture { model.paste(item) }
        .onDrag { itemProvider }
        .help("Click to paste · drag into any app")
        .contextMenu {
            Button("Paste") { model.paste(item) }
            Button("Copy") { model.bridge.send("copy", clipID: item.id) }
            Button(item.pinned ? "Unpin" : "Pin") { model.bridge.send("togglePin", clipID: item.id) }
            Button("Show in Yomo") {
                model.dismiss()
                model.bridge.send("open", clipID: item.id)
            }
        }
    }

    @ViewBuilder
    private var preview: some View {
        if let image = YomoBridge.image(atPath: item.imagePath) {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 104, height: 76)
        } else if item.kind == "color" {
            ZStack(alignment: .bottomLeading) {
                item.tint
                Text(item.title)
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .padding(3)
                    .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 3))
                    .padding(5)
            }
        } else if let text = item.text {
            Text(text.prefix(200))
                .font(item.kind == "code" ? .system(size: 8.5, design: .monospaced) : .system(size: 9.5))
                .foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(6)
        } else if let path = item.filePath {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .padding(14)
        } else {
            Image(systemName: item.symbol)
                .font(.system(size: 20))
                .foregroundStyle(item.tint)
        }
    }

    private var itemProvider: NSItemProvider {
        if let path = item.filePath, FileManager.default.fileExists(atPath: path),
           let provider = NSItemProvider(contentsOf: URL(fileURLWithPath: path)) {
            return provider
        }
        if item.kind == "link", let text = item.text, let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return NSItemProvider(object: url as NSURL)
        }
        return NSItemProvider(object: (item.text ?? item.title) as NSString)
    }
}
