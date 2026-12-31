import Foundation

// Sun position after the US Naval Observatory's low precision formulas, as used by PrayTimes.org.
// The same engine as Zak's app Arkan. Two passes: the second looks at the sun at each time's own estimate.

private func rad(_ degrees: Double) -> Double { degrees * .pi / 180 }
private func deg(_ radians: Double) -> Double { radians * 180 / .pi }
private func dsin(_ x: Double) -> Double { sin(rad(x)) }
private func dcos(_ x: Double) -> Double { cos(rad(x)) }

private func wrap(_ a: Double, _ b: Double) -> Double {
    let value = a - b * (a / b).rounded(.down)
    return value < 0 ? value + b : value
}

enum Prayer: String, CaseIterable, Codable, Identifiable, Sendable {
    case fajr, sunrise, dhuhr, asr, maghrib, isha
    var id: Self { self }

    /// Sunrise is shown, but it is not a prayer: no alert, and never the next prayer.
    static let prayers: [Prayer] = [.fajr, .dhuhr, .asr, .maghrib, .isha]

    var title: String {
        switch self {
        case .fajr: L("Fajr")
        case .sunrise: L("Sunrise")
        case .dhuhr: L("Dhuhr")
        case .asr: L("Asr")
        case .maghrib: L("Maghrib")
        case .isha: L("Isha")
        }
    }

    var arabicTitle: String {
        switch self {
        case .fajr: "الفجر"
        case .sunrise: "الشروق"
        case .dhuhr: "الظهر"
        case .asr: "العصر"
        case .maghrib: "المغرب"
        case .isha: "العشاء"
        }
    }
}

struct PrayerMethod: Equatable, Sendable {
    enum Isha: Equatable, Sendable {
        case angle(Double)
        /// Minutes after Maghrib, with a different value in Ramadan where the authority uses one.
        case minutes(Double, ramadan: Double)
    }

    var name: String
    var arabic: String
    var fajr: Double
    var isha: Isha
    @MainActor var title: String { Language.current == .arabic ? arabic : name }
    /// Minutes the authority adds on top of the calculation.
    var offsets: [Prayer: Int] = [:]

    static let egypt = PrayerMethod(name: "Egyptian General Authority of Survey", arabic: "الهيئة المصرية العامة للمساحة", fajr: 19.5, isha: .angle(17.5))
    static let makkah = PrayerMethod(name: "Umm al-Qura", arabic: "أم القرى", fajr: 18.5, isha: .minutes(90, ramadan: 120))
    static let dubai = PrayerMethod(name: "Dubai", arabic: "دبي", fajr: 18.2, isha: .angle(18.2), offsets: [.dhuhr: 3, .maghrib: 3])
    static let kuwait = PrayerMethod(name: "Kuwait", arabic: "الكويت", fajr: 18, isha: .angle(17.5))
    static let qatar = PrayerMethod(name: "Qatar", arabic: "قطر", fajr: 18, isha: .minutes(90, ramadan: 90))
    static let jordan = PrayerMethod(name: "Jordan", arabic: "الأردن", fajr: 18, isha: .angle(18))
    static let morocco = PrayerMethod(name: "Morocco", arabic: "المغرب", fajr: 19, isha: .angle(17), offsets: [.dhuhr: 5, .maghrib: 5])
    static let tunisia = PrayerMethod(name: "Tunisia", arabic: "تونس", fajr: 18, isha: .angle(18))
    static let karachi = PrayerMethod(name: "Karachi", arabic: "كراتشي", fajr: 18, isha: .angle(18))
    static let league = PrayerMethod(name: "Muslim World League", arabic: "رابطة العالم الإسلامي", fajr: 18, isha: .angle(17))
    static let turkey = PrayerMethod(name: "Diyanet", arabic: "رئاسة الشؤون الدينية التركية", fajr: 18, isha: .angle(17))
    static let america = PrayerMethod(name: "ISNA", arabic: "الجمعية الإسلامية لأمريكا الشمالية", fajr: 15, isha: .angle(15))
    static let asia = PrayerMethod(name: "MUIS / Kemenag", arabic: "MUIS / Kemenag", fajr: 20, isha: .angle(18))
}

struct PrayerDay: Equatable, Sendable {
    var times: [Prayer: Date]
    subscript(_ prayer: Prayer) -> Date { times[prayer]! }
}

enum PrayerEngine {
    private static func sun(_ julian: Double) -> (declination: Double, equation: Double) {
        let d = julian - 2451545
        let g = wrap(357.529 + 0.98560028 * d, 360), q = wrap(280.459 + 0.98564736 * d, 360)
        let l = wrap(q + 1.915 * dsin(g) + 0.020 * dsin(2 * g), 360), e = 23.439 - 0.00000036 * d
        let ascension = deg(atan2(dcos(e) * dsin(l), dcos(l))) / 15
        return (deg(asin(dsin(e) * dsin(l))), q / 15 - wrap(ascension, 24))
    }

    static func isRamadan(_ noon: Date) -> Bool {
        var hijri = Calendar(identifier: .islamicUmmAlQura)
        hijri.timeZone = .gmt
        return hijri.component(.month, from: noon) == 9
    }

    /// The times of the city's own calendar day that contains `date`.
    static func day(containing date: Date, city: PrayerCity, method: PrayerMethod, hanafi: Bool = false,
                    adjust: [Prayer: Int] = [:]) -> PrayerDay {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = city.timeZone
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let midnight = utc.date(from: local.dateComponents([.year, .month, .day], from: date))!
        let julian = midnight.timeIntervalSince1970 / 86400 + 2440587.5 - city.longitude / 360
        let latitude = city.latitude

        func noon(_ t: Double) -> Double { wrap(12 - sun(julian + t / 24).equation, 24) }
        func time(angle: Double, _ t: Double, before: Bool = false) -> Double {
            let declination = sun(julian + t / 24).declination
            let cosine = (-dsin(angle) - dsin(declination) * dsin(latitude)) / (dcos(declination) * dcos(latitude))
            let hours = deg(acos(cosine)) / 15
            return noon(t) + (before ? -hours : hours)
        }

        var fajr = 5.0, sunrise = 6.0, dhuhr = 12.0, asr = 13.0, sunset = 18.0, isha = 18.0
        for _ in 0..<2 {
            let shadow = (hanafi ? 2.0 : 1) + tan(rad(abs(latitude - sun(julian + asr / 24).declination)))
            (fajr, sunrise, dhuhr, asr) = (time(angle: method.fajr, fajr, before: true), time(angle: 0.833, sunrise, before: true),
                                           noon(dhuhr), time(angle: -deg(atan(1 / shadow)), asr))
            let previous = isha
            sunset = time(angle: 0.833, sunset)
            isha = switch method.isha {
            case .angle(let angle): time(angle: angle, previous)
            case .minutes(let minutes, let ramadan):
                sunset + (isRamadan(midnight.addingTimeInterval(43200)) ? ramadan : minutes) / 60
            }
        }

        // Far north the sun may never get that low. Then use a share of the night.
        let night = wrap(sunrise - sunset, 24)
        let earliest = sunrise - method.fajr / 60 * night
        if fajr.isNaN || fajr < earliest { fajr = earliest }
        if case .angle(let angle) = method.isha {
            let latest = sunset + angle / 60 * night
            if isha.isNaN || isha > latest { isha = latest }
        }

        let hours: [Prayer: Double] = [.fajr: fajr, .sunrise: sunrise, .dhuhr: dhuhr, .asr: asr, .maghrib: sunset, .isha: isha]
        return PrayerDay(times: Dictionary(uniqueKeysWithValues: hours.map { prayer, hour in
            // Round to the minute, as every published timetable does.
            let seconds = ((midnight.timeIntervalSince1970 + (hour - city.longitude / 15) * 3600) / 60).rounded() * 60
            let minutes = (adjust[prayer] ?? 0) + (method.offsets[prayer] ?? 0)
            return (prayer, Date(timeIntervalSince1970: seconds + Double(minutes) * 60))
        }))
    }
}
