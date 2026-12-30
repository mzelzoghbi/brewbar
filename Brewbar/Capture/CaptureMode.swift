enum CaptureMode: String, CaseIterable, Sendable {
    case area, window, screen

    var title: String {
        switch self {
        case .area: L("Area")
        case .window: L("Window")
        case .screen: L("Screen")
        }
    }

    var actionTitle: String {
        switch self {
        case .area: L("Capture area")
        case .window: L("Capture window")
        case .screen: L("Capture screen")
        }
    }

    var icon: LineIcon {
        switch self {
        case .area: .area
        case .window: .window
        case .screen: .screen
        }
    }
}
