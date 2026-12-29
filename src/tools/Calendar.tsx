import { useMemo, useState } from "react";
import { Solar } from "lunar-javascript";

const WEEK = ["一", "二", "三", "四", "五", "六", "日"];

function pad(n: number) {
  return String(n).padStart(2, "0");
}

function isoWeek(date: Date): number {
  const d = new Date(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()));
  const dayNum = d.getUTCDay() || 7;
  d.setUTCDate(d.getUTCDate() + 4 - dayNum);
  const yearStart = new Date(Date.UTC(d.getUTCFullYear(), 0, 1));
  return Math.ceil(((d.getTime() - yearStart.getTime()) / 86400000 + 1) / 7);
}

function lunarInfo(y: number, m: number, d: number) {
  try {
    const lunar = Solar.fromYmd(y, m, d).getLunar();
    const day = String(lunar.getDayInChinese());
    const jieQi = lunar.getJieQi();
    const dayNum = lunar.getDay();
    const label = jieQi ? String(jieQi) : dayNum === 1 ? `${lunar.getMonthInChinese()}月` : day;
    return {
      label,
      year: `${lunar.getYearInGanZhi()}年`,
      monthDay: `${lunar.getMonthInChinese()}月${day}`,
      zodiac: String(lunar.getYearShengXiao()),
      full: `农历 ${lunar.getYearInGanZhi()}年 ${lunar.getMonthInChinese()}月${day}`,
    };
  } catch {
    return { label: "", year: "", monthDay: "", zodiac: "", full: "" };
  }
}

export default function Calendar() {
  const today = useMemo(() => new Date(), []);
  const [cursor, setCursor] = useState(() => new Date(today.getFullYear(), today.getMonth(), 1));
  const [selected, setSelected] = useState(today);

  const y = cursor.getFullYear();
  const m = cursor.getMonth();
  const first = new Date(y, m, 1);
  const daysInMonth = new Date(y, m + 1, 0).getDate();
  const offset = (first.getDay() + 6) % 7;
  const cells: (Date | null)[] = [
    ...Array.from({ length: offset }, () => null),
    ...Array.from({ length: daysInMonth }, (_, i) => new Date(y, m, i + 1)),
  ];
  while (cells.length % 7 !== 0) cells.push(null);

  const move = (delta: number) => setCursor(new Date(y, m + delta, 1));
  const isToday = (d: Date) =>
    d.getFullYear() === today.getFullYear() && d.getMonth() === today.getMonth() && d.getDate() === today.getDate();
  const isSelected = (d: Date) =>
    d.getFullYear() === selected.getFullYear() && d.getMonth() === selected.getMonth() && d.getDate() === selected.getDate();

  const info = lunarInfo(selected.getFullYear(), selected.getMonth() + 1, selected.getDate());
  const solarText = `${selected.getFullYear()}年${selected.getMonth() + 1}月${selected.getDate()}日`;
  const weekday = ["星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"][selected.getDay()];

  return (
    <div className="tool-page">
      <div className="tool-head">
        <div>
          <h2>日历</h2>
          <p>公历、农历与节气</p>
        </div>
        <div className="row gap">
          <button className="btn ghost" onClick={() => setCursor(new Date(today.getFullYear(), today.getMonth(), 1))}>
            今天
          </button>
        </div>
      </div>
      <div className="calendar-wrap">
        <div className="card calendar-card">
          <div className="calendar-nav">
            <button className="icon-btn" onClick={() => move(-1)} aria-label="上个月">
              ‹
            </button>
            <div className="calendar-title">
              {y} 年 {m + 1} 月
            </div>
            <button className="icon-btn" onClick={() => move(1)} aria-label="下个月">
              ›
            </button>
          </div>
          <div className="calendar-week">
            {WEEK.map((w) => (
              <div key={w}>{w}</div>
            ))}
          </div>
          <div className="calendar-grid">
            {cells.map((d, idx) => {
              if (!d) return <div key={idx} className="calendar-cell empty" />;
              const l = lunarInfo(d.getFullYear(), d.getMonth() + 1, d.getDate());
              return (
                <button
                  key={idx}
                  className={
                    "calendar-cell" +
                    (isToday(d) ? " today" : "") +
                    (isSelected(d) ? " selected" : "")
                  }
                  onClick={() => setSelected(d)}
                >
                  <span className="solar-num">{d.getDate()}</span>
                  <span className="lunar-label">{l.label}</span>
                </button>
              );
            })}
          </div>
        </div>
        <div className="card detail-card">
          <div className="detail-big">{selected.getDate()}</div>
          <div className="detail-date">{solarText}</div>
          <div className="detail-week">{weekday}</div>
          <div className="divider" />
          <div className="kv">
            <span>农历</span>
            <b>{info.monthDay}</b>
          </div>
          <div className="kv">
            <span>干支</span>
            <b>{info.year}</b>
          </div>
          <div className="kv">
            <span>生肖</span>
            <b>{info.zodiac}</b>
          </div>
          <div className="kv">
            <span>ISO 周</span>
            <b>第 {isoWeek(selected)} 周</b>
          </div>
          <div className="kv">
            <span>年内第</span>
            <b>
              {Math.floor(
                (Date.UTC(selected.getFullYear(), selected.getMonth(), selected.getDate()) -
                  Date.UTC(selected.getFullYear(), 0, 1)) /
                  86400000
              ) + 1}{" "}
              天
            </b>
          </div>
          <p className="muted small" style={{ marginTop: 14 }}>
            农历数据来自 lunar-javascript，节气当日会替换农历日显示。
          </p>
        </div>
      </div>
    </div>
  );
}
