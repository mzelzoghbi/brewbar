import AppKit
import Observation

enum StudioTool: String, CaseIterable, Sendable {
    case hide, arrow, box, step, label

    var title: String {
        switch self {
        case .hide: L("Hide")
        case .arrow: L("Arrow")
        case .box: L("Box")
        case .step: L("Step")
        case .label: L("Label")
        }
    }

    var icon: LineIcon {
        switch self {
        case .hide: .hide
        case .arrow: .arrow
        case .box: .box
        case .step: .step
        case .label: .label
        }
    }
}

@MainActor @Observable
final class StudioDocument {
    private(set) var image: CGImage
    private(set) var marks: [Mark] = []
    var look = StudioLook()
    var tool = StudioTool.hide
    private(set) var hideMode = HideMode.blur
    /// While the pointer is down.
    var draft: Mark?
    private(set) var isSearching = false

    private var past: [[Mark]] = []
    private var future: [[Mark]] = []
    @ObservationIgnored private var painted: (marks: [Mark], image: CGImage)?

    init(image: CGImage) { self.image = image }

    var size: CGSize { CGSize(width: image.width, height: image.height) }
    var hidden: Int { marks.filter(\.isHiding).count }
    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    func open(_ image: CGImage) {
        self.image = image
        (marks, past, future, painted, draft) = ([], [], [], nil, nil)
    }

    // MARK: Marks

    private func change(_ new: [Mark]) {
        guard new != marks else { return }
        past.append(marks)
        future = []
        marks = new
    }

    func undo() {
        guard let last = past.popLast() else { return }
        future.append(marks)
        marks = last
    }

    func redo() {
        guard let next = future.popLast() else { return }
        past.append(marks)
        marks = next
    }

    func add(_ mark: Mark) { change(marks + [mark]) }
    func remove(_ mark: Mark) { change(renumbered(marks.filter { $0.id != mark.id })) }
    func showEverything() { change(marks.filter { !$0.isHiding }) }

    /// Steps count 1, 2, 3 without holes.
    private func renumbered(_ marks: [Mark]) -> [Mark] {
        var next = 1
        return marks.map { mark in
            guard case .step = mark.kind else { return mark }
            defer { next += 1 }
            var mark = mark
            mark.kind = .step(next)
            return mark
        }
    }

    var nextStep: Int { marks.filter { if case .step = $0.kind { true } else { false } }.count + 1 }

    /// Typing is not worth an undo step for every letter.
    func setLabel(_ id: UUID, _ text: String) {
        guard let index = marks.firstIndex(where: { $0.id == id }) else { return }
        marks[index].kind = .label(text)
    }

    /// Applies to everything hidden, except secrets, which stay solid.
    func setHideMode(_ mode: HideMode) {
        hideMode = mode
        change(marks.map { mark in
            guard case .hide(_, let isSecret) = mark.kind else { return mark }
            var mark = mark
            mark.kind = .hide(mode, isSecret: isSecret)
            return mark
        })
    }

    func findPrivateDetails() async {
        guard !isSearching else { return }
        isSearching = true
        defer { isSearching = false }
        let source = image, areas = await PrivateDetails.find(in: source)
        // Another picture may have been opened meanwhile.
        guard source === image else { return }
        let new = areas.filter { area in !marks.contains { $0.isHiding && $0.rect.contains(area.rect.insetBy(dx: 2, dy: 2)) } }.map { area in
            Mark(kind: .hide(hideMode, isSecret: area.isSecret), start: area.rect.origin, end: CGPoint(x: area.rect.maxX, y: area.rect.maxY))
        }
        change(marks + new)
    }

    // MARK: Output

    private func picture(with extra: Mark? = nil) -> CGImage {
        if let extra { return MarkPainter.paint(marks + [extra], on: image) }
        if let painted, painted.marks == marks { return painted.image }
        let image = MarkPainter.paint(marks, on: image)
        painted = (marks, image)
        return image
    }

    var layout: StudioLayout { StudioRenderer.layout(look, picture: size) }

    func preview(width: CGFloat) -> CGImage? { StudioRenderer.render(picture(with: draft), look: look, width: width) }

    func export() -> CGImage? { StudioRenderer.render(picture(), look: look, width: StudioRenderer.exportWidth(layout, picture: size)) }
}
