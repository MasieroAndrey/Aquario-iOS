import Foundation

enum Parameter: String, Codable, CaseIterable, Hashable {
    case temperature = "Temperatura", ph = "pH", gh = "GH", kh = "KH", ammonia = "Amônia", nitrite = "Nitrito", nitrate = "Nitrato"
    case salinity = "Salinidade", alkalinity = "Alcalinidade", calcium = "Cálcio", magnesium = "Magnésio", phosphate = "Fosfato"
    static let fishPlanningParameters: [Self] = [.temperature, .ph, .gh]

    var unit: String {
        switch self {
        case .temperature: return "°C"
        case .ph: return ""
        case .gh: return "°dGH"
        case .kh: return "°dKH"
        case .salinity: return "ppt"
        case .alkalinity: return "dKH"
        default: return "mg/L"
        }
    }
}
enum ReadingKind: String, Codable, CaseIterable {
    case number = "Valor", undetected = "Indetectável", above = "Acima de", below = "Abaixo de"
}
struct Reading: Codable, Equatable {
    var kind: ReadingKind
    var value: Double?

    var numericValue: Double? { kind == .undetected ? 0 : value }
    var isLimit: Bool { kind == .above || kind == .below }

    func label(_ parameter: Parameter) -> String {
        guard let numericValue else { return kind.rawValue }
        return [isLimit ? kind.rawValue : "", decimal(numericValue), parameter.unit].filter { !$0.isEmpty }.joined(separator: " ")
    }
}
struct WaterTest: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var readings: [Parameter: Reading] = [:]
    var notes = ""
}
struct Goal: Codable {
    var minimum: Double?
    var maximum: Double?
    var undetected = false
    var days: Int
    func matches(_ reading: Reading) -> Bool? {
        if undetected {
            if reading.kind == .undetected { return true }
            if reading.kind == .number { return reading.value == 0 }
            return reading.kind == .above ? false : nil
        }
        guard minimum != nil || maximum != nil, let value = reading.numericValue else { return nil }
        switch reading.kind {
        case .number, .undetected:
            return (minimum.map { value >= $0 } ?? true) && (maximum.map { value <= $0 } ?? true)
        case .above:
            if let maximum, value >= maximum { return false }
            if maximum == nil, let minimum, value >= minimum { return true }
        case .below:
            if let minimum, value <= minimum { return false }
            if minimum == nil, let maximum, value <= maximum { return true }
        }
        return nil
    }
}

extension Parameter: Identifiable { var id: Self { self } }

func validValue(_ value: Double, for parameter: Parameter) -> Bool {
    value.isFinite && (parameter == .temperature ? value >= -273.15 : value >= 0) && (parameter != .ph || value <= 14)
}
