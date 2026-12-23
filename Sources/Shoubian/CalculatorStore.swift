import Foundation
import SwiftUI

struct CalcHistoryItem: Identifiable, Equatable {
    let id = UUID()
    let expression: String
    let result: String
}

enum CalculatorEngine {
    static func evaluate(_ raw: String) -> Double? {
        let normalized = raw
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: " ", with: "")
        guard !normalized.isEmpty else { return nil }
        var parser = Parser(chars: Array(normalized))
        return parser.parse()
    }

    static func format(_ value: Double) -> String {
        guard value.isFinite else { return "错误" }
        if abs(value) < 1e-12 { return "0" }
        if abs(value) < 1e15 && abs(value - value.rounded()) < 1e-9 {
            return String(Int64(value.rounded()))
        }
        return String(format: "%.10g", value)
    }

    private struct Parser {
        let chars: [Character]
        var pos = 0

        mutating func parse() -> Double? {
            guard let v = parseExpression(), pos == chars.count, v.isFinite else { return nil }
            return v
        }

        private mutating func parseExpression() -> Double? {
            guard var left = parseTerm() else { return nil }
            while pos < chars.count, chars[pos] == "+" || chars[pos] == "-" {
                let op = chars[pos]; pos += 1
                guard let right = parseTerm() else { return nil }
                left = op == "+" ? left + right : left - right
            }
            return left
        }

        private mutating func parseTerm() -> Double? {
            guard var left = parseFactor() else { return nil }
            while pos < chars.count, chars[pos] == "*" || chars[pos] == "/" {
                let op = chars[pos]; pos += 1
                guard let right = parseFactor() else { return nil }
                if op == "/" {
                    if abs(right) < 1e-15 { return nil }
                    left = left / right
                } else {
                    left = left * right
                }
            }
            return left
        }

        private mutating func parseFactor() -> Double? {
            guard var value = parsePrimary() else { return nil }
            while pos < chars.count, chars[pos] == "%" {
                pos += 1
                value = value / 100
            }
            return value
        }

        private mutating func parsePrimary() -> Double? {
            guard pos < chars.count else { return nil }
            if chars[pos] == "(" {
                pos += 1
                guard let v = parseExpression(), pos < chars.count, chars[pos] == ")" else { return nil }
                pos += 1
                return v
            }
            if chars[pos] == "-" || chars[pos] == "+" {
                let sign: Double = chars[pos] == "-" ? -1 : 1
                pos += 1
                guard let v = parsePrimary() else { return nil }
                return sign * v
            }
            var text = ""
            var sawDot = false
            while pos < chars.count {
                let c = chars[pos]
                if c.isNumber {
                    text.append(c); pos += 1
                } else if c == "." && !sawDot {
                    sawDot = true; text.append(c); pos += 1
                } else {
                    break
                }
            }
            guard !text.isEmpty, text != ".", let v = Double(text) else { return nil }
            return v
        }
    }
}

@MainActor
final class CalculatorStore: ObservableObject {
    @Published var input = "0"
    @Published var history: [CalcHistoryItem] = []
    @Published var justEvaluated = false
    @Published var errorMessage: String?

    var liveResult: String? {
        guard input != "0" else { return nil }
        guard let v = CalculatorEngine.evaluate(input) else { return nil }
        let s = CalculatorEngine.format(v)
        return s == input ? nil : s
    }

    func tap(_ key: String) {
        errorMessage = nil
        switch key {
        case "AC":
            input = "0"
            justEvaluated = false
            return
        case "⌫":
            if justEvaluated {
                input = "0"
                justEvaluated = false
                return
            }
            input.removeLast()
            if input.isEmpty { input = "0" }
            return
        case "=":
            guard let v = CalculatorEngine.evaluate(input) else {
                errorMessage = L("表达式不完整或无法计算")
                return
            }
            let result = CalculatorEngine.format(v)
            history.insert(CalcHistoryItem(expression: input, result: result), at: 0)
            if history.count > 30 { history.removeLast(history.count - 30) }
            input = result
            justEvaluated = true
            return
        case "+", "−", "×", "÷":
            justEvaluated = false
            if let last = input.last, "+−×÷".contains(last) {
                input.removeLast()
                if input.isEmpty { input = "0" } else { input.append(key) }
            } else {
                if input == "0" && key == "−" {
                    input = "−"
                } else if input == "−" {
                    // keep single minus
                } else {
                    input.append(key)
                }
            }
            return
        case "%":
            justEvaluated = false
            if let last = input.last, (last.isNumber || last == "%" || last == ")") {
                input.append("%")
            }
            return
        case ".":
            if justEvaluated { input = "0."; justEvaluated = false; return }
            let lastNumber = input.split(whereSeparator: { "+−×÷".contains($0) }).last ?? ""
            if lastNumber.contains(".") { return }
            if let last = input.last, "+−×÷".contains(last) || input.isEmpty {
                input.append("0.")
            } else {
                input.append(".")
            }
            return
        case "±":
            if input == "0" { return }
            if input.hasPrefix("−") { input.removeFirst() }
            else { input = "−" + input }
            justEvaluated = false
            return
        default:
            if justEvaluated { input = key; justEvaluated = false; return }
            if input == "0" { input = key } else if input == "−" { input = "−" + key } else { input.append(key) }
        }
    }

    func clearHistory() { history.removeAll() }
}
