import Foundation

struct PrayerCity: Equatable, Identifiable, Sendable {
    /// The English name. Saved in settings, so never change one.
    var id: String
    var arabic: String
    var latitude: Double
    var longitude: Double
    var zone: String
    var method: PrayerMethod

    var title: String { Language.current == .arabic ? arabic : id }
    var timeZone: TimeZone { TimeZone(identifier: zone) ?? .gmt }

    static func named(_ id: String) -> PrayerCity { all.first { $0.id == id } ?? all[0] }

    /// The first city in the Mac's own time zone, so most people never have to choose.
    static var nearby: PrayerCity { all.first { $0.zone == TimeZone.current.identifier } ?? all[0] }

    static let all: [PrayerCity] = [
        .init(id: "Cairo", arabic: "القاهرة", latitude: 30.0444, longitude: 31.2357, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Alexandria", arabic: "الإسكندرية", latitude: 31.2001, longitude: 29.9187, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Giza", arabic: "الجيزة", latitude: 30.0131, longitude: 31.2089, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Ismailia", arabic: "الإسماعيلية", latitude: 30.6043, longitude: 32.2723, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Port Said", arabic: "بورسعيد", latitude: 31.2653, longitude: 32.3019, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Suez", arabic: "السويس", latitude: 29.9668, longitude: 32.5498, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Mansoura", arabic: "المنصورة", latitude: 31.0409, longitude: 31.3785, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Tanta", arabic: "طنطا", latitude: 30.7865, longitude: 31.0004, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Zagazig", arabic: "الزقازيق", latitude: 30.5877, longitude: 31.502, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Damietta", arabic: "دمياط", latitude: 31.4165, longitude: 31.8133, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Fayoum", arabic: "الفيوم", latitude: 29.3084, longitude: 30.8428, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Minya", arabic: "المنيا", latitude: 28.1099, longitude: 30.7503, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Assiut", arabic: "أسيوط", latitude: 27.181, longitude: 31.1837, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Sohag", arabic: "سوهاج", latitude: 26.557, longitude: 31.6948, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Qena", arabic: "قنا", latitude: 26.1551, longitude: 32.716, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Luxor", arabic: "الأقصر", latitude: 25.6872, longitude: 32.6396, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Aswan", arabic: "أسوان", latitude: 24.0889, longitude: 32.8998, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Hurghada", arabic: "الغردقة", latitude: 27.2579, longitude: 33.8116, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Sharm El Sheikh", arabic: "شرم الشيخ", latitude: 27.9158, longitude: 34.33, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Marsa Matrouh", arabic: "مرسى مطروح", latitude: 31.3543, longitude: 27.2373, zone: "Africa/Cairo", method: .egypt),
        .init(id: "Makkah", arabic: "مكة المكرمة", latitude: 21.4225, longitude: 39.8262, zone: "Asia/Riyadh", method: .makkah),
        .init(id: "Madinah", arabic: "المدينة المنورة", latitude: 24.4686, longitude: 39.6142, zone: "Asia/Riyadh", method: .makkah),
        .init(id: "Riyadh", arabic: "الرياض", latitude: 24.7136, longitude: 46.6753, zone: "Asia/Riyadh", method: .makkah),
        .init(id: "Jeddah", arabic: "جدة", latitude: 21.4858, longitude: 39.1925, zone: "Asia/Riyadh", method: .makkah),
        .init(id: "Dammam", arabic: "الدمام", latitude: 26.4207, longitude: 50.0888, zone: "Asia/Riyadh", method: .makkah),
        .init(id: "Abha", arabic: "أبها", latitude: 18.2164, longitude: 42.5053, zone: "Asia/Riyadh", method: .makkah),
        .init(id: "Tabuk", arabic: "تبوك", latitude: 28.3838, longitude: 36.555, zone: "Asia/Riyadh", method: .makkah),
        .init(id: "Dubai", arabic: "دبي", latitude: 25.2048, longitude: 55.2708, zone: "Asia/Dubai", method: .dubai),
        .init(id: "Abu Dhabi", arabic: "أبوظبي", latitude: 24.4539, longitude: 54.3773, zone: "Asia/Dubai", method: .dubai),
        .init(id: "Sharjah", arabic: "الشارقة", latitude: 25.3463, longitude: 55.4209, zone: "Asia/Dubai", method: .dubai),
        .init(id: "Kuwait City", arabic: "الكويت", latitude: 29.3759, longitude: 47.9774, zone: "Asia/Kuwait", method: .kuwait),
        .init(id: "Doha", arabic: "الدوحة", latitude: 25.2854, longitude: 51.531, zone: "Asia/Qatar", method: .qatar),
        .init(id: "Manama", arabic: "المنامة", latitude: 26.2285, longitude: 50.586, zone: "Asia/Bahrain", method: .makkah),
        .init(id: "Muscat", arabic: "مسقط", latitude: 23.588, longitude: 58.3829, zone: "Asia/Muscat", method: .makkah),
        .init(id: "Sanaa", arabic: "صنعاء", latitude: 15.3694, longitude: 44.191, zone: "Asia/Aden", method: .makkah),
        .init(id: "Amman", arabic: "عمّان", latitude: 31.9539, longitude: 35.9106, zone: "Asia/Amman", method: .jordan),
        .init(id: "Jerusalem", arabic: "القدس", latitude: 31.7683, longitude: 35.2137, zone: "Asia/Hebron", method: .egypt),
        .init(id: "Gaza", arabic: "غزة", latitude: 31.5017, longitude: 34.4668, zone: "Asia/Gaza", method: .egypt),
        .init(id: "Beirut", arabic: "بيروت", latitude: 33.8938, longitude: 35.5018, zone: "Asia/Beirut", method: .egypt),
        .init(id: "Damascus", arabic: "دمشق", latitude: 33.5138, longitude: 36.2765, zone: "Asia/Damascus", method: .egypt),
        .init(id: "Baghdad", arabic: "بغداد", latitude: 33.3152, longitude: 44.3661, zone: "Asia/Baghdad", method: .league),
        .init(id: "Khartoum", arabic: "الخرطوم", latitude: 15.5007, longitude: 32.5599, zone: "Africa/Khartoum", method: .egypt),
        .init(id: "Tripoli", arabic: "طرابلس", latitude: 32.8872, longitude: 13.1913, zone: "Africa/Tripoli", method: .egypt),
        .init(id: "Tunis", arabic: "تونس", latitude: 36.8065, longitude: 10.1815, zone: "Africa/Tunis", method: .tunisia),
        .init(id: "Algiers", arabic: "الجزائر", latitude: 36.7538, longitude: 3.0588, zone: "Africa/Algiers", method: .tunisia),
        .init(id: "Casablanca", arabic: "الدار البيضاء", latitude: 33.5731, longitude: -7.5898, zone: "Africa/Casablanca", method: .morocco),
        .init(id: "Rabat", arabic: "الرباط", latitude: 34.0209, longitude: -6.8416, zone: "Africa/Casablanca", method: .morocco),
        .init(id: "Istanbul", arabic: "إسطنبول", latitude: 41.0082, longitude: 28.9784, zone: "Europe/Istanbul", method: .turkey),
        .init(id: "Ankara", arabic: "أنقرة", latitude: 39.9334, longitude: 32.8597, zone: "Europe/Istanbul", method: .turkey),
        .init(id: "Karachi", arabic: "كراتشي", latitude: 24.8607, longitude: 67.0011, zone: "Asia/Karachi", method: .karachi),
        .init(id: "Lahore", arabic: "لاهور", latitude: 31.5204, longitude: 74.3587, zone: "Asia/Karachi", method: .karachi),
        .init(id: "Islamabad", arabic: "إسلام آباد", latitude: 33.6844, longitude: 73.0479, zone: "Asia/Karachi", method: .karachi),
        .init(id: "Delhi", arabic: "دلهي", latitude: 28.6139, longitude: 77.209, zone: "Asia/Kolkata", method: .karachi),
        .init(id: "Mumbai", arabic: "مومباي", latitude: 19.076, longitude: 72.8777, zone: "Asia/Kolkata", method: .karachi),
        .init(id: "Dhaka", arabic: "دكا", latitude: 23.8103, longitude: 90.4125, zone: "Asia/Dhaka", method: .karachi),
        .init(id: "Jakarta", arabic: "جاكرتا", latitude: -6.2088, longitude: 106.8456, zone: "Asia/Jakarta", method: .asia),
        .init(id: "Kuala Lumpur", arabic: "كوالالمبور", latitude: 3.139, longitude: 101.6869, zone: "Asia/Kuala_Lumpur", method: .asia),
        .init(id: "Singapore", arabic: "سنغافورة", latitude: 1.3521, longitude: 103.8198, zone: "Asia/Singapore", method: .asia),
        .init(id: "Lagos", arabic: "لاغوس", latitude: 6.5244, longitude: 3.3792, zone: "Africa/Lagos", method: .league),
        .init(id: "London", arabic: "لندن", latitude: 51.5074, longitude: -0.1278, zone: "Europe/London", method: .league),
        .init(id: "Paris", arabic: "باريس", latitude: 48.8566, longitude: 2.3522, zone: "Europe/Paris", method: .league),
        .init(id: "Berlin", arabic: "برلين", latitude: 52.52, longitude: 13.405, zone: "Europe/Berlin", method: .league),
        .init(id: "Rome", arabic: "روما", latitude: 41.9028, longitude: 12.4964, zone: "Europe/Rome", method: .league),
        .init(id: "Madrid", arabic: "مدريد", latitude: 40.4168, longitude: -3.7038, zone: "Europe/Madrid", method: .league),
        .init(id: "Amsterdam", arabic: "أمستردام", latitude: 52.3676, longitude: 4.9041, zone: "Europe/Amsterdam", method: .league),
        .init(id: "New York", arabic: "نيويورك", latitude: 40.7128, longitude: -74.006, zone: "America/New_York", method: .america),
        .init(id: "Toronto", arabic: "تورونتو", latitude: 43.6532, longitude: -79.3832, zone: "America/New_York", method: .america),
        .init(id: "Chicago", arabic: "شيكاغو", latitude: 41.8781, longitude: -87.6298, zone: "America/Chicago", method: .america),
        .init(id: "Los Angeles", arabic: "لوس أنجلوس", latitude: 34.0522, longitude: -118.2437, zone: "America/Los_Angeles", method: .america),
        .init(id: "Sydney", arabic: "سيدني", latitude: -33.8688, longitude: 151.2093, zone: "Australia/Sydney", method: .league),
    ]
}
