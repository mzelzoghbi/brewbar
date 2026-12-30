import CoreGraphics
import Foundation

/// Reads the path strings used in the design file, so icons in the app are the same drawings.
/// Supports M L H V Z and circular A, absolute and relative, which is all the icons use.
enum SVGPath {
    static func parse(_ text: String) -> CGPath {
        let path = CGMutablePath()
        var numbers: [CGFloat] = []
        var command: Character = "M"
        var current = CGPoint.zero
        var start = CGPoint.zero

        func run() {
            let relative = command.isLowercase
            func point(_ index: Int) -> CGPoint {
                CGPoint(x: numbers[index] + (relative ? current.x : 0), y: numbers[index + 1] + (relative ? current.y : 0))
            }
            switch command.uppercased() {
            case "M" where numbers.count == 2:
                current = point(0)
                start = current
                path.move(to: current)
                command = relative ? "l" : "L"
            case "L" where numbers.count == 2:
                current = point(0)
                path.addLine(to: current)
            case "H" where numbers.count == 1:
                current.x = numbers[0] + (relative ? current.x : 0)
                path.addLine(to: current)
            case "V" where numbers.count == 1:
                current.y = numbers[0] + (relative ? current.y : 0)
                path.addLine(to: current)
            case "A" where numbers.count == 7:
                let end = point(5)
                addArc(to: path, from: current, to: end, radius: numbers[0], large: numbers[3] != 0, sweep: numbers[4] != 0)
                current = end
            default:
                return
            }
            numbers = []
        }

        let scanner = Scanner(string: text)
        scanner.charactersToBeSkipped = CharacterSet(charactersIn: " ,\n")
        while !scanner.isAtEnd {
            if let number = scanner.scanDouble() {
                numbers.append(number)
                run()
            } else if let next = scanner.scanCharacter() {
                command = next
                numbers = []
                if next == "Z" || next == "z" {
                    path.closeSubpath()
                    current = start
                }
            }
        }
        return path
    }

    private static func addArc(to path: CGMutablePath, from: CGPoint, to: CGPoint, radius: CGFloat, large: Bool, sweep: Bool) {
        let dx = (to.x - from.x) / 2, dy = (to.y - from.y) / 2
        let half = hypot(dx, dy)
        guard half > 0 else { return }
        let r = max(radius, half)
        let height = sqrt(max(0, r * r - half * half)) * (large == sweep ? -1 : 1)
        let center = CGPoint(x: from.x + dx - height * dy / half, y: from.y + dy + height * dx / half)
        let first = atan2(from.y - center.y, from.x - center.x)
        var delta = atan2(to.y - center.y, to.x - center.x) - first
        if sweep, delta < 0 { delta += 2 * .pi }
        if !sweep, delta > 0 { delta -= 2 * .pi }
        path.addRelativeArc(center: center, radius: r, startAngle: first, delta: delta)
    }
}
