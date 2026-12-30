import CoreGraphics
import Foundation
import Vision

/// Finds things people do not mean to share. Pure text work, so it can be tested without a picture.
enum PrivateDetails {
    struct Match: Equatable, Sendable {
        var range: Range<String.Index>
        /// Cards, keys and passwords. These are always covered with a solid block.
        var isSecret: Bool
    }

    private static let patterns: [(pattern: String, isSecret: Bool, group: Int, check: @Sendable (String) -> Bool)] = [
        // Password: something
        (#"(?i)(?:password|passcode|passwd|pwd|secret|كلمة المرور|كلمة السر|mot de passe|passwort|contraseña)\s*[:=]\s*(\S+)"#, true, 1, { _ in true }),
        // Keys with a known beginning
        (#"\b(?:sk|pk|rk|key|ghp|gho|ghs|github_pat|glpat|xox[abprs]|AKIA|ASIA|AIza|eyJ)[A-Za-z0-9_\-\.]{12,}"#, true, 0, { _ in true }),
        // Long mixed strings nobody types by hand
        (#"(?<![\w/.@])[A-Za-z0-9_\-+]{24,}={0,2}(?![\w/@])"#, true, 0, looksRandom),
        // Bank accounts
        (#"\b[A-Z]{2}\d{2}(?: ?[A-Z0-9]{4}){2,7}(?: ?[A-Z0-9]{1,4})?\b"#, true, 0, isIBAN),
        // Cards in groups of four count even when one digit was read wrong
        (#"(?<!\d)\d{4}[ \-]\d{4}[ \-]\d{4}[ \-]\d{1,7}(?!\d)"#, true, 0, { _ in true }),
        (#"(?<!\d)\d{4}[ \-]\d{6}[ \-]\d{4,5}(?!\d)"#, true, 0, { _ in true }),
        (#"(?<![\d.])\d{13,19}(?![\d.])"#, true, 0, passesLuhn),
        (#"[A-Za-z0-9._%+\-]+ ?@ ?[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}"#, false, 0, { _ in true }),
        // Phone numbers: international, or local ones that start with 0 or an area code in brackets
        (#"(?<![\w.])\+\d[\d \-().]{7,17}\d(?!\w)"#, false, 0, isPhone),
        (#"(?<![\w.,:/\-])0\d[\d \-]{7,12}\d(?![\w.,:/])"#, false, 0, isPhone),
        (#"\(\d{3}\) ?\d{3}[ \-]\d{4}(?!\w)"#, false, 0, { _ in true }),
    ]

    static func find(in text: String) -> [Match] {
        var found: [Match] = []
        for (pattern, isSecret, group, check) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for result in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let range = Range(result.range(at: group), in: text), check(String(text[range])),
                      !found.contains(where: { $0.range.overlaps(range) }) else { continue }
                found.append(Match(range: range, isSecret: isSecret))
            }
        }
        return found.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    private static func digits(_ text: String) -> [Int] { text.compactMap(\.wholeNumberValue) }

    @Sendable static func passesLuhn(_ text: String) -> Bool {
        let sum = digits(text).reversed().enumerated().reduce(0) { sum, item in
            let value = item.offset % 2 == 1 ? item.element * 2 : item.element
            return sum + (value > 9 ? value - 9 : value)
        }
        return sum > 0 && sum % 10 == 0
    }

    @Sendable static func isIBAN(_ text: String) -> Bool {
        let plain = text.filter { $0 != " " }
        guard (15...34).contains(plain.count) else { return false }
        return (plain.dropFirst(4) + plain.prefix(4)).reduce(0) { rest, character in
            guard let value = character.wholeNumberValue ?? character.asciiValue.map({ Int($0) - 55 }) else { return rest }
            return (rest * (value > 9 ? 100 : 10) + value) % 97
        } == 1
    }

    @Sendable static func isPhone(_ text: String) -> Bool { (9...15).contains(digits(text).count) }

    @Sendable static func looksRandom(_ text: String) -> Bool {
        let hasDigit = text.contains(where: \.isNumber), hasLower = text.contains(where: \.isLowercase), hasUpper = text.contains(where: \.isUppercase)
        let isHex = text.allSatisfy(\.isHexDigit)
        return hasDigit && (hasLower && hasUpper || isHex && (hasLower || hasUpper)) && Set(text).count >= 8
    }

    struct Area: Equatable, Sendable {
        /// Pixels from the top left.
        var rect: CGRect
        var isSecret: Bool
    }

    /// Reads the picture on this Mac and returns what to hide.
    static func find(in image: CGImage) async -> [Area] {
        await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            // Correction turns keys and numbers into words.
            request.usesLanguageCorrection = false
            request.automaticallyDetectsLanguage = true
            guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil else { return [] }
            let size = CGSize(width: image.width, height: image.height)
            return (request.results ?? []).flatMap { line -> [Area] in
                guard let text = line.topCandidates(1).first else { return [] }
                return find(in: text.string).map { match in
                    // Vision guesses positions inside a line, so cover a little more than it says.
                    let box = (try? text.boundingBox(for: match.range))??.boundingBox ?? line.boundingBox
                    let rect = CGRect(x: box.minX * size.width, y: (1 - box.maxY) * size.height, width: box.width * size.width, height: box.height * size.height)
                    return Area(rect: rect.insetBy(dx: -rect.height * 0.45, dy: -rect.height * 0.18), isSecret: match.isSecret)
                }
            }
        }.value
    }
}
