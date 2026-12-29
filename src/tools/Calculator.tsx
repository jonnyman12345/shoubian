import { useCallback, useEffect, useState } from "react";

function evaluate(input: string): number | null {
  const s = input
    .replace(/×/g, "*")
    .replace(/÷/g, "/")
    .replace(/−/g, "-")
    .replace(/\s+/g, "");
  if (!s) return null;
  let i = 0;

  const peek = () => s[i];
  const parseExpr = (): number | null => {
    let left = parseTerm();
    if (left === null) return null;
    while (peek() === "+" || peek() === "-") {
      const op = s[i++];
      const right = parseTerm();
      if (right === null) return null;
      left = op === "+" ? left + right : left - right;
    }
    return left;
  };
  const parseTerm = (): number | null => {
    let left = parseFactor();
    if (left === null) return null;
    while (peek() === "*" || peek() === "/") {
      const op = s[i++];
      const right = parseFactor();
      if (right === null) return null;
      if (op === "/") {
        if (right === 0) return null;
        left = left / right;
      } else {
        left = left * right;
      }
    }
    return left;
  };
  const parseFactor = (): number | null => {
    let sign = 1;
    while (peek() === "+" || peek() === "-") {
      if (s[i++] === "-") sign = -sign;
    }
    const base = parsePrimary();
    if (base === null) return null;
    return sign * base;
  };
  const parsePrimary = (): number | null => {
    if (peek() === "(") {
      i++;
      const val = parseExpr();
      if (val === null || peek() !== ")") return null;
      i++;
      return val;
    }
    const start = i;
    while (i < s.length && ((s[i] >= "0" && s[i] <= "9") || s[i] === ".")) i++;
    if (start === i) return null;
    const num = Number(s.slice(start, i));
    if (!Number.isFinite(num)) return null;
    if (peek() === "%") {
      i++;
      return num / 100;
    }
    return num;
  };

  const result = parseExpr();
  if (result === null || i !== s.length || !Number.isFinite(result)) return null;
  return result;
}

function fmt(n: number): string {
  if (Math.abs(n) >= 1e12) return n.toExponential(6);
  const r = Math.round(n * 1e10) / 1e10;
  return String(r);
}

const KEYS = [
  ["AC", "⌫", "(", ")"],
  ["7", "8", "9", "÷"],
  ["4", "5", "6", "×"],
  ["1", "2", "3", "−"],
  ["0", ".", "%", "+"],
];

export default function Calculator() {
  const [input, setInput] = useState("");
  const [result, setResult] = useState("");
  const [history, setHistory] = useState<string[]>([]);

  const press = useCallback(
    (key: string) => {
      if (key === "AC") {
        setInput("");
        setResult("");
        return;
      }
      if (key === "⌫") {
        setInput((v) => v.slice(0, -1));
        return;
      }
      if (key === "=") {
        const r = evaluate(input);
        if (r === null) {
          setResult("无法计算");
        } else {
          const text = fmt(r);
          setResult(text);
          setHistory((h) => [`${input} = ${text}`, ...h].slice(0, 20));
        }
        return;
      }
      if (key === "()") {
        const opens = (input.match(/\(/g) || []).length;
        const closes = (input.match(/\)/g) || []).length;
        setInput((v) => v + (opens > closes ? ")" : "("));
        return;
      }
      setInput((v) => v + key);
    },
    [input]
  );

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Enter") press("=");
      else if (e.key === "Escape") press("AC");
      else if (e.key === "Backspace") press("⌫");
      else if ("0123456789.+-*/()%".includes(e.key) && e.key.length === 1) {
        press(e.key.replace("*", "×").replace("/", "÷").replace("-", "−"));
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [press]);

  return (
    <div className="tool-page calc-page">
      <div className="tool-head">
        <div>
          <h2>计算器</h2>
          <p>四则运算、括号、百分比，支持键盘输入</p>
        </div>
      </div>
      <div className="calc-wrap">
        <div className="calc-panel">
          <div className="calc-screen">
            <div className="calc-input">{input || "0"}</div>
            <div className="calc-result">{result}</div>
          </div>
          <div className="calc-grid">
            {KEYS.flat().map((k) => {
              const label = k === "(" ? "()" : k;
              const isOp = ["÷", "×", "−", "+", "%"].includes(k);
              return (
                <button
                  key={label}
                  className={
                    "calc-key" +
                    (k === "AC" ? " danger" : "") +
                    (isOp ? " op" : "") +
                    (k === "=" ? " eq" : "")
                  }
                  onClick={() => press(label === "()" ? "()" : label)}
                >
                  {label}
                </button>
              );
            })}
            <button className="calc-key eq wide" onClick={() => press("=")}>
              =
            </button>
          </div>
        </div>
        <div className="calc-history card">
          <h3>历史记录</h3>
          {history.length === 0 ? (
            <p className="muted">还没有计算记录</p>
          ) : (
            <ul>
              {history.map((h, idx) => (
                <li key={idx}>{h}</li>
              ))}
            </ul>
          )}
        </div>
      </div>
    </div>
  );
}
