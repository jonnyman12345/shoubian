import Foundation
import SwiftUI

struct CalendarDayCell: Identifiable, Equatable {
    var id: Date { date }
    let date: Date
    let day: Int
    let isInMonth: Bool
    let isToday: Bool
    let isSelected: Bool
    let lunarText: String
    let festival: String?
    let isWeekend: Bool
}

@MainActor
final class CalendarStore: ObservableObject {
    @Published var displayedMonth: Date
    @Published var selectedDate: Date

    private var greg: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: isEnglishUI ? "en_US" : "zh_CN")
        c.firstWeekday = 2
        c.timeZone = .current
        return c
    }

    private var lunar: Calendar {
        var c = Calendar(identifier: .chinese)
        c.timeZone = .current
        return c
    }

    init() {
        let today = Date()
        selectedDate = today
        let g = Calendar(identifier: .gregorian)
        displayedMonth = g.dateInterval(of: .month, for: today)?.start ?? today
    }

    func monthTitle(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: isEnglishUI ? "en_US" : "zh_CN")
        f.dateFormat = isEnglishUI ? "MMMM yyyy" : "yyyy年M月"
        return f.string(from: date)
    }

    func weekdayHeaders() -> [String] {
        let f = DateFormatter()
        f.locale = Locale(identifier: isEnglishUI ? "en_US" : "zh_CN")
        let symbols = f.veryShortStandaloneWeekdaySymbols ?? ["S", "M", "T", "W", "T", "F", "S"]
        // firstWeekday = 2 (Monday)
        return (0..<7).map { symbols[($0 + 1) % 7] }
    }

    func previousMonth() {
        displayedMonth = greg.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
    }

    func nextMonth() {
        displayedMonth = greg.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
    }

    func goToday() {
        let now = Date()
        selectedDate = now
        displayedMonth = greg.dateInterval(of: .month, for: now)?.start ?? now
    }

    func select(_ date: Date) {
        selectedDate = date
        if !greg.isDate(date, equalTo: displayedMonth, toGranularity: .month) {
            displayedMonth = greg.dateInterval(of: .month, for: date)?.start ?? date
        }
    }

    func days() -> [CalendarDayCell] {
        let g = greg
        let monthStart = g.dateInterval(of: .month, for: displayedMonth)?.start ?? displayedMonth
        let range = g.range(of: .day, in: .month, for: monthStart) ?? (1..<1)
        let weekday = g.component(.weekday, from: monthStart)
        let leading = (weekday - g.firstWeekday + 7) % 7
        let dayCount = range.count
        let total = ((leading + dayCount + 6) / 7) * 7
        let today = Date()
        var out: [CalendarDayCell] = []
        for i in 0..<total {
            let offset = i - leading
            guard let date = g.date(byAdding: .day, value: offset, to: monthStart) else { continue }
            let day = g.component(.day, from: date)
            let inMonth = g.isDate(date, equalTo: monthStart, toGranularity: .month)
            let isToday = g.isDate(date, inSameDayAs: today)
            let isSelected = g.isDate(date, inSameDayAs: selectedDate)
            let wk = g.component(.weekday, from: date)
            let festival = inMonth ? holidayName(for: date) : nil
            out.append(CalendarDayCell(date: date, day: day, isInMonth: inMonth, isToday: isToday,
                                       isSelected: isSelected, lunarText: lunarText(for: date, inMonth: inMonth),
                                       festival: festival, isWeekend: wk == 1 || wk == 7))
        }
        return out
    }

    func fullDateTitle(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: isEnglishUI ? "en_US" : "zh_CN")
        f.dateFormat = isEnglishUI ? "EEEE, MMMM d, yyyy" : "yyyy年M月d日 EEEE"
        return f.string(from: date)
    }

    func lunarDescription(_ date: Date) -> String {
        let comps = lunar.dateComponents([.month, .day], from: date)
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        if isEnglishUI {
            return "Lunar \(lunarMonthEnglish(m)) \(lunarDayEnglish(d))"
        }
        return "农历\(lunarMonthName(m))\(lunarDayName(d))"
    }

    func dayOfYear(_ date: Date) -> Int {
        greg.ordinality(of: .day, in: .year, for: date) ?? 0
    }

    func weekOfYear(_ date: Date) -> Int {
        var iso = Calendar(identifier: .iso8601)
        iso.timeZone = .current
        return iso.component(.weekOfYear, from: date)
    }

    func daysInYear(_ date: Date) -> Int {
        greg.range(of: .day, in: .year, for: date)?.count ?? 365
    }

    func monthDaysCount(_ date: Date) -> Int {
        greg.range(of: .day, in: .month, for: date)?.count ?? 30
    }

    func copyString(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        let wd = DateFormatter()
        wd.locale = Locale(identifier: isEnglishUI ? "en_US" : "zh_CN")
        wd.dateFormat = isEnglishUI ? "EEEE" : "EEEE"
        return "\(f.string(from: date)) \(wd.string(from: date)) \(lunarDescription(date))"
    }

    // MARK: - Lunar helpers

    private func lunarText(for date: Date, inMonth: Bool) -> String {
        guard inMonth else { return "" }
        if let f = holidayName(for: date), !f.isEmpty {
            return isEnglishUI ? "" : f
        }
        if isEnglishUI { return "" }
        let comps = lunar.dateComponents([.month, .day], from: date)
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        if d == 1 { return lunarMonthName(m) }
        return lunarDayName(d)
    }

    private func holidayName(for date: Date) -> String? {
        let g = greg
        let md = g.dateComponents([.month, .day], from: date)
        let key = "\(md.month ?? 0)-\(md.day ?? 0)"
        let fixed: [String: String] = [
            "1-1": "元旦", "3-8": "妇女节", "5-1": "劳动节", "6-1": "儿童节", "10-1": "国庆节"
        ]
        if let f = fixed[key] { return L(f) }
        let comps = lunar.dateComponents([.month, .day], from: date)
        let lm = comps.month ?? 0
        let ld = comps.day ?? 0
        let lunarFixed: [String: String] = [
            "1-1": "春节", "1-15": "元宵节", "5-5": "端午节", "7-7": "七夕", "8-15": "中秋节", "9-9": "重阳节", "12-8": "腊八节"
        ]
        if let f = lunarFixed["\(lm)-\(ld)"] { return L(f) }
        // 除夕：次日为农历正月初一
        if let tomorrow = g.date(byAdding: .day, value: 1, to: date) {
            let tc = lunar.dateComponents([.month, .day], from: tomorrow)
            if (tc.month ?? 0) == 1 && (tc.day ?? 0) == 1 {
                return L("除夕")
            }
        }
        return nil
    }

    private func lunarMonthName(_ m: Int) -> String {
        let names = ["", "正月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "冬月", "腊月"]
        return (1...12).contains(m) ? names[m] : "\(m)月"
    }

    private func lunarDayName(_ d: Int) -> String {
        let names = ["", "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
                     "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
                     "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"]
        return (1...30).contains(d) ? names[d] : "\(d)"
    }

    private func lunarMonthEnglish(_ m: Int) -> String {
        let names = ["", "1st month", "2nd month", "3rd month", "4th month", "5th month", "6th month",
                     "7th month", "8th month", "9th month", "10th month", "11th month", "12th month"]
        return (1...12).contains(m) ? names[m] : "month \(m)"
    }

    private func lunarDayEnglish(_ d: Int) -> String {
        "day \(d)"
    }
}
