import SwiftUI
import AppKit

struct CalendarToolView: View {
    @ObservedObject var store: CalendarStore
    @State private var copied = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

    var body: some View {
        VStack(spacing: 0) {
            topbar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: 0) {
                leftArea
                Rectangle().fill(Color(hex: 0xEDEDF0)).frame(width: 1)
                rightRail
            }
        }
        .background(Color.white)
    }

    private var topbar: some View {
        HStack(spacing: 10) {
            Text("日历").font(.system(size: 19, weight: .semibold))
            Text("月历 · 农历 · 节日").font(.system(size: 12)).foregroundColor(Theme.sub)
            Spacer()
            ChipView(icon: "lock.fill", text: "本机计算 · 不联网")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    private var leftArea: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                monthCard
                footerTip
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0xFAFAFB))
    }

    private var monthCard: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Button { store.previousMonth() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Color(hex: 0x3A3A3C))
                        .frame(width: 30, height: 30)
                        .background(Color.white, in: Circle())
                        .overlay(Circle().stroke(Color(hex: 0xE5E5EA), lineWidth: 1))
                }
                .buttonStyle(.plain)

                Text(store.monthTitle(store.displayedMonth))
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .frame(minWidth: 160, alignment: .center)

                Button { store.nextMonth() } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Color(hex: 0x3A3A3C))
                        .frame(width: 30, height: 30)
                        .background(Color.white, in: Circle())
                        .overlay(Circle().stroke(Color(hex: 0xE5E5EA), lineWidth: 1))
                }
                .buttonStyle(.plain)

                Spacer()

                Button("今天") { store.goToday() }
                    .buttonStyle(GhostButtonStyle(height: 28, fontSize: 11.5))
            }

            HStack(spacing: 6) {
                ForEach(Array(store.weekdayHeaders().enumerated()), id: \.offset) { idx, w in
                    Text(w)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(idx >= 5 ? Color(hex: 0xD9534F) : Color(hex: 0x8A8A90))
                        .frame(maxWidth: .infinity)
                }
            }
            Rectangle().fill(Color(hex: 0xECECF0)).frame(height: 1)

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(store.days()) { cell in
                    dayCell(cell)
                }
            }
        }
        .padding(18)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color(hex: 0xE5E5EA), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.03), radius: 10, x: 0, y: 3)
    }

    private func dayCell(_ cell: CalendarDayCell) -> some View {
        Button {
            store.select(cell.date)
        } label: {
            VStack(spacing: 3) {
                Text(String(cell.day))
                    .font(.system(size: 15, weight: cell.isToday ? .bold : .medium, design: .rounded))
                    .foregroundColor(dayColor(cell))
                    .frame(width: 30, height: 26)
                    .background(cell.isToday ? Color(hex: 0x0071E3) : Color.clear, in: Circle())
                if let f = cell.festival, !f.isEmpty {
                    Text(f)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(Color(hex: 0xD9534F))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else if !cell.lunarText.isEmpty {
                    Text(cell.lunarText)
                        .font(.system(size: 9.5))
                        .foregroundColor(Color(hex: 0x9A9AA0))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else {
                    Text(" ").font(.system(size: 9.5))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(cellBackground(cell), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(cell.isSelected ? Color(hex: 0x0071E3) : Color.clear, lineWidth: 1.4))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func dayColor(_ cell: CalendarDayCell) -> Color {
        if cell.isToday { return .white }
        if !cell.isInMonth { return Color(hex: 0xC7C7CC) }
        if cell.isWeekend { return Color(hex: 0xD9534F) }
        return Color(hex: 0x1D1D1F)
    }

    private func cellBackground(_ cell: CalendarDayCell) -> Color {
        if cell.isSelected && !cell.isToday { return Color(hex: 0xEAF3FF) }
        if cell.isToday { return Color(hex: 0xF3F8FF) }
        return Color.clear
    }

    private var footerTip: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle").font(.system(size: 10))
            Text("日期与农历均在本机计算；点按任意日期可在右侧查看详细信息和复制日期。")
                .font(.system(size: 11))
            Spacer()
        }
        .foregroundColor(Color(hex: 0x9A9AA0))
        .padding(.horizontal, 4)
    }

    private var rightRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("日期详情").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    Text(store.fullDateTitle(store.selectedDate))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Color(hex: 0x1D1D1F))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(store.lunarDescription(store.selectedDate))
                        .font(.system(size: 12))
                        .foregroundColor(Color(hex: 0x6E6E73))
                    if let f = festivalForSelected {
                        Text(f)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(Color(hex: 0xD9534F))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color(hex: 0xFCEBEA), in: Capsule())
                    }
                }

                Rectangle().fill(Color(hex: 0xEBEBEF)).frame(height: 1)

                VStack(alignment: .leading, spacing: 9) {
                    infoRow("ISO 日期", isoString(store.selectedDate))
                    infoRow("星期", weekdayString(store.selectedDate))
                    infoRow("本月天数", String(store.monthDaysCount(store.selectedDate)))
                    infoRow("年中第几天", "\(store.dayOfYear(store.selectedDate)) / \(store.daysInYear(store.selectedDate))")
                    infoRow("周数", "第 \(store.weekOfYear(store.selectedDate)) 周")
                }

                Button(copied ? "已复制日期" : "复制日期") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(store.copyString(store.selectedDate), forType: .string)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { copied = false }
                }
                .buttonStyle(GhostButtonStyle())
                .frame(maxWidth: .infinity)

                Rectangle().fill(Color(hex: 0xEBEBEF)).frame(height: 1)

                VStack(alignment: .leading, spacing: 9) {
                    Text("导航").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    HStack(spacing: 8) {
                        Button("上个月") { store.previousMonth() }
                            .buttonStyle(GhostButtonStyle(height: 28, fontSize: 11.5))
                            .frame(maxWidth: .infinity)
                        Button("下个月") { store.nextMonth() }
                            .buttonStyle(GhostButtonStyle(height: 28, fontSize: 11.5))
                            .frame(maxWidth: .infinity)
                    }
                    Button("回到今天") { store.goToday() }
                        .buttonStyle(PrimaryButtonStyle())
                        .frame(maxWidth: .infinity)
                }

                Rectangle().fill(Color(hex: 0xEBEBEF)).frame(height: 1)

                VStack(alignment: .leading, spacing: 9) {
                    Text("说明").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    noteRow("蓝色圆圈表示今天；浅蓝底表示当前选中的日期。")
                    noteRow("日期下方显示农历日期或节日（元旦、春节、元宵、端午、七夕、中秋、重阳、腊八、除夕、劳动节、国庆等）。")
                    noteRow("周一为一周的开始；周末日期用红色显示。")
                    noteRow("全部在本机计算，不联网、不上传。")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 24)
        }
        .frame(width: 278)
        .background(Color(hex: 0xFAFAFB))
    }

    private var festivalForSelected: String? {
        let g = Calendar(identifier: .gregorian)
        let md = g.dateComponents([.month, .day], from: store.selectedDate)
        let key = "\(md.month ?? 0)-\(md.day ?? 0)"
        let fixed: [String: String] = ["1-1": "元旦", "3-8": "妇女节", "5-1": "劳动节", "6-1": "儿童节", "10-1": "国庆节"]
        if let f = fixed[key] { return L(f) }
        let lunar = Calendar(identifier: .chinese)
        let c = lunar.dateComponents([.month, .day], from: store.selectedDate)
        let lm = c.month ?? 0, ld = c.day ?? 0
        let lunarFixed: [String: String] = ["1-1": "春节", "1-15": "元宵节", "5-5": "端午节", "7-7": "七夕", "8-15": "中秋节", "9-9": "重阳节", "12-8": "腊八节"]
        if let f = lunarFixed["\(lm)-\(ld)"] { return L(f) }
        if let tomorrow = g.date(byAdding: .day, value: 1, to: store.selectedDate) {
            let tc = lunar.dateComponents([.month, .day], from: tomorrow)
            if (tc.month ?? 0) == 1 && (tc.day ?? 0) == 1 { return L("除夕") }
        }
        return nil
    }

    private func isoString(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    private func weekdayString(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: isEnglishUI ? "en_US" : "zh_CN")
        f.dateFormat = "EEEE"
        return f.string(from: date)
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(LocalizedStringKey(title)).font(.system(size: 11)).foregroundColor(Color(hex: 0x8A8A90))
            Spacer()
            Text(value).font(.system(size: 11.5, weight: .medium)).foregroundColor(Color(hex: 0x3A3A3C)).multilineTextAlignment(.trailing)
        }
    }

    private func noteRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Circle().fill(Color(hex: 0xB3B3BA)).frame(width: 3.5, height: 3.5).padding(.top, 5)
            Text(LocalizedStringKey(text))
                .font(.system(size: 11))
                .foregroundColor(Color(hex: 0x7C7C84))
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
