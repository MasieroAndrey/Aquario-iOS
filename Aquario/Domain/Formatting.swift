import Foundation

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var numeric: Double? {
        let input = trimmed
        guard input.range(of: #"^-?[0-9]+([,.][0-9]+)?$"#, options: .regularExpression) != nil,
              let value = Double(input.replacingOccurrences(of: ",", with: ".")), value.isFinite else { return nil }
        return value
    }
}

func decimal(_ value: Double) -> String {
    value.formatted(.number.locale(Locale(identifier: "pt_BR")).grouping(.never).precision(.fractionLength(0...8)))
}
func shortDate(_ date: Date) -> String {
    date.formatted(.dateTime.day().month().hour().minute().locale(Locale(identifier: "pt_BR")))
}

enum AppError: LocalizedError {
    case invalidBackup, missingTank, invalidPhoto, taskChanged, invalidTaskTest
    var errorDescription: String? {
        switch self {
        case .invalidBackup: return "O arquivo não é um backup válido do Aquario."
        case .missingTank: return "Este aquário não está mais disponível."
        case .invalidPhoto: return "Não foi possível carregar a foto."
        case .taskChanged: return "A tarefa mudou. Abra a agenda para conferir a programação atual."
        case .invalidTaskTest: return "Registre todos os resultados programados para concluir este teste."
        }
    }
}
