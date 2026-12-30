import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class StudioWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let settings: SettingsStore
    var onVisibilityChange: (Bool) -> Void = { _ in }

    init(settings: SettingsStore) { self.settings = settings }

    func open(_ image: CGImage, isCapture: Bool) {
        let document = StudioDocument(image: image)
        let window = window ?? makeWindow()
        self.window = window
        window.title = L("Studio")
        window.contentView = NSHostingView(rootView: StudioView(document: document, settings: settings))
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        onVisibilityChange(true)
        if isCapture, settings.choices.findsPrivateDetails { Task { await document.findPrivateDetails() } }
    }

    private func makeWindow() -> NSWindow {
        let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame.size ?? CGSize(width: 1200, height: 800)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: min(1240, visible.width - 80), height: min(800, visible.height - 60)),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: true)
        window.titlebarAppearsTransparent = true
        window.backgroundColor = Token.solid.nsColor
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 820, height: 560)
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("Studio")
        return window
    }

    func windowWillClose(_ notification: Notification) {
        // The picture may be large and private. Let it go.
        window?.contentView = nil
        onVisibilityChange(false)
    }
}

struct StudioView: View {
    @Bindable var document: StudioDocument
    let settings: SettingsStore
    @State private var note: String?
    @State private var isDropTarget = false
    /// Typing keeps the usual undo and copy keys for itself.
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Rectangle().fill(.token(.line)).frame(height: 0.5)
            HStack(spacing: 0) {
                ZStack(alignment: .bottom) {
                    StudioStage(document: document)
                    tools.padding(.bottom, 12)
                }
                .background(.token(.fill))
                Rectangle().fill(.token(.line)).frame(width: 0.5)
                ScrollView { StudioInspector(document: document, isTyping: $isTyping).padding(14) }.frame(width: 292)
            }
        }
        .spoken(in: settings.language)
        .foregroundStyle(.token(.ink))
        .background(.token(.solid))
        .dropDestination(for: URL.self) { urls, _ in urls.first.map(load) ?? false }
    }

    private var toolbar: some View {
        HStack(spacing: 6) {
            Text(verbatim: "\(document.image.width) × \(document.image.height)").captionText()
            if let note { Text(note).captionText().transition(.opacity) }
            Spacer()
            IconButton(icon: .undo, label: L("Undo")) { document.undo() }
                .disabled(!document.canUndo || isTyping).opacity(document.canUndo ? 1 : 0.3).keyboardShortcut("z")
            IconButton(icon: .redo, label: L("Redo")) { document.redo() }
                .disabled(!document.canRedo || isTyping).opacity(document.canRedo ? 1 : 0.3).keyboardShortcut("z", modifiers: [.command, .shift])
            TextButton(title: L("Open picture"), action: open).keyboardShortcut("o")
            ShareLink(item: SharedStudio(document: document), preview: SharePreview("Brewbar")) {
                Text(L("Share")).bodyText(.medium).padding(.horizontal, 13).frame(minHeight: 32)
            }
            .buttonStyle(BrewButtonStyle())
            TextButton(title: L("Save"), action: save).keyboardShortcut("s")
            TextButton(title: L("Copy"), isSelected: true, action: copy).keyboardShortcut("c", modifiers: [.command, .shift])
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
    }

    private var tools: some View {
        HStack(spacing: 2) {
            ForEach(StudioTool.allCases, id: \.self) { tool in
                Button { document.tool = tool } label: {
                    HStack(spacing: 6) {
                        LineIconView(icon: tool.icon)
                        Text(tool.title).bodyText(.medium)
                    }
                    .padding(.horizontal, 10).frame(minHeight: 34)
                }
                .buttonStyle(BrewButtonStyle(kind: document.tool == tool ? .selected : .plain, radius: 10))
                .accessibilityAddTraits(document.tool == tool ? .isSelected : [])
            }
        }
        .padding(4)
        .background(.token(.solid), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 3)
    }

    private func say(_ text: String) {
        note = text
        Task {
            try? await Task.sleep(for: .seconds(3))
            if note == text { note = nil }
        }
    }

    private func copy() {
        guard let image = document.export() else { return }
        PictureFile(image: image).copy()
        say(L("Copied"))
    }

    private func save() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = PictureFile.name() + ".png"
        guard panel.runModal() == .OK, let url = panel.url, let image = document.export() else { return }
        do {
            guard let png = PictureFile(image: image).png else { throw CocoaError(.fileWriteUnknown) }
            try png.write(to: url, options: .atomic)
            say(L("Saved"))
        } catch { say(error.localizedDescription) }
    }

    private func open() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        if panel.runModal() == .OK, let url = panel.url { _ = load(url) }
    }

    private func load(_ url: URL) -> Bool {
        // Turns photos the right way up and keeps very large ones workable.
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: 6000] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else {
            say(L("That file could not be read as a picture."))
            return false
        }
        document.open(image)
        return true
    }
}

/// Draws the full size picture only when something really asks for it.
private struct SharedStudio: Transferable {
    let document: StudioDocument

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .png) { shared in
            guard let image = await shared.document.export() else { throw CocoaError(.fileWriteUnknown) }
            return SentTransferredFile(try PictureFile(image: image).write())
        }
    }
}

/// The live preview. Drawing on it adds marks to the picture.
struct StudioStage: View {
    let document: StudioDocument
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { proxy in
            let layout = document.layout, room = CGSize(width: max(60, proxy.size.width - 36), height: max(60, proxy.size.height - 96))
            let scale = min(room.width / layout.size.width, room.height / layout.size.height)
            let size = CGSize(width: layout.size.width * scale, height: layout.size.height * scale)
            ZStack {
                if document.look.backdrop == .none { Checkers() }
                if let image = document.preview(width: size.width * displayScale) {
                    Image(decorative: image, scale: displayScale).resizable()
                }
            }
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { document.draft = mark($0, layout: layout, scale: scale, isFinal: false) }
                .onEnded { drag in
                    document.draft = nil
                    if let mark = mark(drag, layout: layout, scale: scale, isFinal: true) { document.add(mark) }
                })
            .environment(\.layoutDirection, .leftToRight)
            .position(x: proxy.size.width / 2, y: 18 + room.height / 2)
            .accessibilityElement()
            .accessibilityLabel(L("Your picture")).accessibilityAddTraits(.isImage)
        }
    }

    private func mark(_ drag: DragGesture.Value, layout: StudioLayout, scale: CGFloat, isFinal: Bool) -> Mark? {
        func pixel(_ point: CGPoint) -> CGPoint {
            let point = StudioRenderer.pixel(at: CGPoint(x: point.x / scale, y: point.y / scale), layout: layout, picture: document.size)
            return CGPoint(x: min(max(0, point.x), document.size.width), y: min(max(0, point.y), document.size.height))
        }
        let start = pixel(drag.startLocation), end = pixel(drag.location)
        let isLong = hypot(drag.translation.width, drag.translation.height) >= 6
        return switch document.tool {
        case .hide: isLong ? Mark(kind: .hide(document.hideMode, isSecret: false), start: start, end: end) : nil
        case .arrow: isLong ? Mark(kind: .arrow, start: start, end: end) : nil
        case .box: isLong ? Mark(kind: .box, start: start, end: end) : nil
        case .step: Mark(kind: .step(document.nextStep), start: end, end: end)
        case .label: Mark(kind: .label(L("Label")), start: end, end: end)
        }
    }
}

/// Shows that a backdrop is see-through.
private struct Checkers: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(cgColor: .hex(0xF2F2F4))))
            for row in 0...Int(size.height / 9) {
                for column in 0...Int(size.width / 9) where (row + column) % 2 == 0 {
                    context.fill(Path(CGRect(x: CGFloat(column) * 9, y: CGFloat(row) * 9, width: 9, height: 9)), with: .color(Color(cgColor: .hex(0xD5D6D9))))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct StudioInspector: View {
    @Bindable var document: StudioDocument
    @FocusState.Binding var isTyping: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            privateDetails
            textLayout
            section(L("Backdrop")) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 5), spacing: 7) {
                    ForEach(Backdrop.allCases, id: \.self) { swatch($0) }
                }
                slider(L("Space"), $document.look.space, 0...16)
                slider(L("Shadow"), $document.look.shadow, 0...100)
            }
            section(L("Picture shape")) {
                choice(L("Picture shape"), PictureShape.allCases.map { ($0, $0.title) }, $document.look.shape)
                if document.look.shape == .rounded { slider(L("Corners"), $document.look.corners, 0...48) }
            }
            section(L("Size")) { choice(L("Size"), FrameRatio.allCases.map { ($0, $0.title) }, $document.look.ratio) }
            if !document.marks.isEmpty { marks }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).bodyText(.semibold).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack {
            Text(title).bodyText().lineLimit(1).minimumScaleFactor(0.7).frame(width: 78, alignment: .leading)
            BrewSlider(label: title, value: value, range: range, spoken: Format.number(value.wrappedValue, digits: 0))
        }
    }

    /// Equal parts across the whole width.
    private func choice<Value: Hashable>(_ label: String, _ options: [(Value, String)], _ selection: Binding<Value>) -> some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, title in
                let isSelected = selection.wrappedValue == value
                Button { selection.wrappedValue = value } label: {
                    Text(title).bodyText(.medium).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 2).frame(maxWidth: .infinity, minHeight: 28)
                }
                .buttonStyle(BrewButtonStyle(kind: isSelected ? .selected : .plain, radius: 8))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(.token(.fill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain).accessibilityLabel(label)
    }

    private var privateDetails: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(L("Private details")).bodyText(.semibold).accessibilityAddTraits(.isHeader)
                Spacer()
                Text(document.hidden == 0 ? L("None hidden") : L("%@ hidden", "\(document.hidden)")).captionText()
            }
            choice(L("Private details"), HideMode.allCases.map { ($0, $0.title) }, Binding { document.hideMode } set: { document.setHideMode($0) })
            Button { Task { await document.findPrivateDetails() } } label: {
                HStack(spacing: 6) {
                    LineIconView(icon: .hide)
                    Text(document.isSearching ? L("Looking…") : L("Find emails, cards and keys")).bodyText(.medium).lineLimit(1).minimumScaleFactor(0.8)
                }
                .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(BrewButtonStyle()).disabled(document.isSearching)
            Text(document.hideMode == .solid ? L("Once you export, nobody can recover what Solid covers.")
                : L("Drag on the picture to hide more. Cards, keys and passwords are always covered with Solid, because blur can sometimes be undone."))
                .captionText().fixedSize(horizontal: false, vertical: true)
            Text(L("Always look the picture over before you share it. The search can miss things.")).captionText().fixedSize(horizontal: false, vertical: true)
        }
    }

    private var textLayout: some View {
        section(L("Text layout")) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 7) {
                ForEach(TextLayout.allCases, id: \.self) { layout in
                    let isSelected = document.look.layout == layout
                    Button { document.look.layout = layout } label: {
                        VStack(spacing: 3) {
                            LayoutIcon(layout: layout)
                            Text(layout.title).font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .padding(.vertical, 5).padding(.horizontal, 2).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(BrewButtonStyle(kind: isSelected ? .selected : .filled))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            if document.look.layout != .picture {
                field(L("Headline"), $document.look.title)
                field(L("Supporting line"), $document.look.subtitle)
                choice(L("Typeface"), Typeface.allCases.map { ($0, $0.title) }, $document.look.typeface)
                slider(L("Text size"), $document.look.titleSize, 3...9)
            }
        }
    }

    private func field(_ title: String, _ text: Binding<String>) -> some View {
        TextField(title, text: text, axis: .vertical)
            .textFieldStyle(.plain).bodyText().focused($isTyping).lineLimit(1...3)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(.token(.fill), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func swatch(_ backdrop: Backdrop) -> some View {
        let isSelected = document.look.backdrop == backdrop, shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return Button { document.look.backdrop = backdrop } label: {
            ZStack {
                if let colors = backdrop.colors {
                    LinearGradient(colors: [Color(cgColor: .hex(colors.from)), Color(cgColor: .hex(colors.to))], startPoint: .top, endPoint: .bottom)
                } else if backdrop == .match {
                    Color(cgColor: StudioRenderer.matchColor(document.image))
                } else { Checkers() }
            }
            .frame(height: 36).clipShape(shape).overlay(shape.strokeBorder(.token(.line), lineWidth: 0.5))
        }
        .buttonStyle(BrewButtonStyle(kind: .plain))
        .overlay { if isSelected { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.token(.ink), lineWidth: 2).padding(-3.5) } }
        .accessibilityLabel(backdrop.title).accessibilityAddTraits(isSelected ? .isSelected : []).help(backdrop.title)
    }

    private var marks: some View {
        section(L("On the picture")) {
            ForEach(document.marks.filter { !$0.isHiding }) { mark in
                HStack(spacing: 8) {
                    switch mark.kind {
                    case .label(let text):
                        LineIconView(icon: .label)
                        field(L("Label"), Binding { text } set: { document.setLabel(mark.id, $0) })
                    case .step(let number):
                        LineIconView(icon: .step)
                        Text("\(L("Step")) \(number)").bodyText()
                    case .box:
                        LineIconView(icon: .box)
                        Text(L("Box")).bodyText()
                    default:
                        LineIconView(icon: .arrow)
                        Text(L("Arrow")).bodyText()
                    }
                    Spacer(minLength: 0)
                    IconButton(icon: .remove, label: L("Remove %@", "")) { document.remove(mark) }
                }
            }
            if document.hidden > 0 { TextButton(title: L("Show all hidden details")) { document.showEverything() } }
        }
    }
}

/// The small drawings of each layout, from `LAY` in the design file. A 40 by 28 box.
private struct LayoutIcon: View {
    let layout: TextLayout

    private var drawing: (box: CGRect, lines: String) {
        switch layout {
        case .picture: (CGRect(x: 6, y: 5, width: 28, height: 18), "")
        case .above: (CGRect(x: 8, y: 13, width: 24, height: 12), "M10 5h20M13 9h14")
        case .below: (CGRect(x: 8, y: 3, width: 24, height: 12), "M10 19h20M13 23h14")
        case .left: (CGRect(x: 19, y: 6, width: 18, height: 16), "M4 11h11M4 15h8")
        case .right: (CGRect(x: 3, y: 6, width: 18, height: 16), "M25 11h11M25 15h8")
        case .over: (CGRect(x: 5, y: 3, width: 30, height: 22), "M9 17h16M9 21h11")
        case .poster: (CGRect(x: 6, y: 14, width: 28, height: 14), "M8 5h24M12 9h16")
        }
    }

    var body: some View {
        Canvas { context, _ in
            let style = StrokeStyle(lineWidth: 2, lineCap: .round), drawing = drawing
            context.stroke(Path(roundedRect: drawing.box, cornerRadius: 2), with: .foreground, style: style)
            if !drawing.lines.isEmpty { context.stroke(Path(SVGPath.parse(drawing.lines)), with: .foreground, style: style) }
        }
        .frame(width: 40, height: 28).clipped()
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}
