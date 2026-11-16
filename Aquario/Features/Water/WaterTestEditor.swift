import SwiftUI

enum ReadingChoice: String, CaseIterable {
    case empty = "Não medido", number = "Valor", undetected = "Indetectável", above = "Acima de", below = "Abaixo de"
    var kind: ReadingKind? { ReadingKind(rawValue: rawValue) }
}
struct ReadingDraft {
    var choice = ReadingChoice.empty
    var text = ""
    init(_ reading: Reading? = nil) {
        choice = reading.flatMap { ReadingChoice(rawValue: $0.kind.rawValue) } ?? .empty
        text = reading?.value.map(decimal) ?? ""
    }
    func valid(for parameter: Parameter) -> Bool {
        choice == .empty || choice == .undetected || text.numeric.map { validValue($0, for: parameter) } == true
    }
    func validationMessage(for parameter: Parameter) -> String {
        if text.numeric == nil { return "Digite um número válido, como 7,2." }
        switch parameter {
        case .ph: return "O pH deve estar entre 0 e 14."
        case .temperature: return "A temperatura mínima é −273,15 °C."
        default: return "Digite um valor maior ou igual a zero."
        }
    }

    var reading: Reading? {
        guard let kind = choice.kind else { return nil }
        return Reading(kind: kind, value: kind == .undetected ? nil : text.numeric)
    }
}

private struct ReadingField: View {
    let parameter: Parameter
    @Binding var draft: ReadingDraft

    @ScaledMetric(relativeTo: .body) private var valueWidth = 74

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    name.fixedSize()
                    Spacer(minLength: 4)
                    readingControls.fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: 4) {
                    name
                    readingControls
                }
            }
            if !draft.text.trimmed.isEmpty && !draft.valid(for: parameter) {
                Text(draft.validationMessage(for: parameter))
                    .font(.footnote).foregroundStyle(AquaTheme.warning)
                    .padding(.bottom, 4)
            }
        }
        .padding(.vertical, 4)
    }

    private var name: some View {
        Text(parameter.rawValue).font(.subheadline.weight(.semibold))
    }

    private var readingControls: some View {
        HStack(spacing: 2) {
            if draft.choice != .undetected {
                numericField
            }
            kindMenu
        }
    }

    private var numericField: some View {
        HStack(spacing: 4) {
            if draft.choice == .above || draft.choice == .below {
                Text(draft.choice == .above ? ">" : "<")
                    .foregroundStyle(AquaTheme.accent)
                    .accessibilityHidden(true)
            }
            TextField("Valor", text: Binding(get: { draft.text }, set: { text in
                draft.text = text
                if draft.choice == .empty, !text.trimmed.isEmpty { draft.choice = .number }
            }))
            .keyboardType(parameter == .temperature ? .numbersAndPunctuation : .decimalPad)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .frame(idealWidth: valueWidth)
            .accessibilityLabel("Leitura de \(parameter.rawValue)")
            .accessibilityIdentifier("reading-value-\(parameter.rawValue)")

            if !parameter.unit.isEmpty {
                Text(parameter.unit).font(.caption.weight(.medium)).foregroundStyle(AquaTheme.muted)
                    .fixedSize()
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 44)
        .background(AquaTheme.background, in: RoundedRectangle(cornerRadius: AquaTheme.rowRadius))
    }

    private var kindMenu: some View {
        Menu {
            ForEach(ReadingChoice.allCases, id: \.self) { choice in
                Button {
                    if choice == .empty { draft.text = "" }
                    draft.choice = choice
                } label: {
                    if choice == draft.choice { Label(choice.rawValue, systemImage: "checkmark") }
                    else { Text(choice.rawValue) }
                }
            }
        } label: {
            HStack(spacing: 6) {
                if draft.choice == .undetected {
                    Text(draft.choice.rawValue)
                }
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(AquaTheme.accent)
            .padding(.horizontal, 8)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Tipo de leitura de \(parameter.rawValue)")
        .accessibilityValue(draft.choice.rawValue)
        .accessibilityIdentifier("reading-kind-\(parameter.rawValue)")
    }
}

struct WaterTestEditor: View {
    @Environment(TankStore.self) private var store
    let tank: Tank
    let task: RoutineTask?
    private let singleParameter: Parameter?
    private let onSaved: () -> Void
    @State private var test: WaterTest
    @State private var drafts: [Parameter: ReadingDraft]
    @State private var showingDetails = false

    init(tank: Tank, task: RoutineTask? = nil, test: WaterTest = WaterTest(),
         singleParameter: Parameter? = nil, onSaved: @escaping () -> Void = {}) {
        self.tank = tank
        self.task = task
        self.singleParameter = task == nil ? singleParameter : nil
        self.onSaved = onSaved
        _test = State(initialValue: test)
        var drafts = test.readings.mapValues { ReadingDraft($0) }
        if let singleParameter = self.singleParameter, drafts[singleParameter] == nil {
            var draft = ReadingDraft()
            draft.choice = .number
            drafts[singleParameter] = draft
        }
        _drafts = State(initialValue: drafts)
    }
    private var required: [Parameter] { (task?.testParameters ?? []).filter { tank.parameters.contains($0) } }
    private var parameters: [Parameter] {
        if !required.isEmpty { return required }
        return tank.parameters + Parameter.allCases.filter { test.readings[$0] != nil && !tank.parameters.contains($0) }
    }

    var body: some View {
        let valid = drafts.values.contains { $0.choice != .empty } &&
            drafts.allSatisfy { $0.value.valid(for: $0.key) } &&
            required.allSatisfy { drafts[$0]?.reading != nil }
        if let singleParameter {
            singleReading(singleParameter, valid: valid)
        } else {
            editor(title: "Teste da água", valid: valid) {
                EditorGroup(title: "Medições", spacing: 0) {
                    ForEach(parameters) { parameter in
                        if parameter != parameters.first { Divider() }
                        ReadingField(parameter: parameter, draft: binding(for: parameter))
                    }
                }
                if !required.isEmpty {
                    Text("Preencha todos os parâmetros para concluir a tarefa.")
                        .font(.footnote)
                        .foregroundStyle(AquaTheme.muted)
                }
            }
        }
    }

    private func binding(for parameter: Parameter) -> Binding<ReadingDraft> {
        Binding(get: { drafts[parameter] ?? ReadingDraft() }, set: { drafts[parameter] = $0 })
    }

    private func singleReading(_ parameter: Parameter, valid: Bool) -> some View {
        let draft = binding(for: parameter)
        let hasValue = draft.wrappedValue.choice != .undetected
        return editor(title: parameter.rawValue, valid: valid) {
            VStack(alignment: .leading, spacing: 10) {
                Text(hasValue ? (draft.wrappedValue.choice == .number ? "Valor medido" : "Limite medido") : "Resultado")
                    .font(.headline).accessibilityAddTraits(.isHeader)
                if hasValue {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        TextField("Digite o valor", text: draft.text)
                            .font(.system(.title2, design: .rounded, weight: .semibold))
                            .monospacedDigit()
                            .keyboardType(parameter == .temperature ? .numbersAndPunctuation : .decimalPad)
                            .accessibilityLabel([parameter.rawValue, parameter.unit].filter { !$0.isEmpty }.joined(separator: " "))
                            .accessibilityIdentifier("reading-value-\(parameter.rawValue)")
                        if !parameter.unit.isEmpty {
                            Text(parameter.unit).font(.subheadline.weight(.semibold))
                                .foregroundStyle(AquaTheme.accent)
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 58)
                    .background(AquaTheme.surface, in: RoundedRectangle(cornerRadius: AquaTheme.controlRadius))
                    .overlay {
                        RoundedRectangle(cornerRadius: AquaTheme.controlRadius)
                            .strokeBorder(AquaTheme.border).allowsHitTesting(false)
                    }
                    if !draft.wrappedValue.text.trimmed.isEmpty && !draft.wrappedValue.valid(for: parameter) {
                        Text(draft.wrappedValue.validationMessage(for: parameter))
                            .font(.footnote).foregroundStyle(AquaTheme.warning)
                    }
                }

                Menu {
                    Picker("Tipo de leitura", selection: draft.choice) {
                        ForEach(ReadingChoice.allCases.filter { $0 != .empty }, id: \.self) {
                            Text($0.rawValue).tag($0)
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text(draft.wrappedValue.choice == .number ? "Valor numérico" : draft.wrappedValue.choice.rawValue)
                        Image(systemName: "chevron.down").font(.caption.weight(.semibold)).accessibilityHidden(true)
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AquaTheme.accent)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(AquaTheme.tint, in: Capsule())
                }
                .accessibilityLabel("Tipo de leitura")
                .accessibilityValue(draft.wrappedValue.choice.rawValue)
                .accessibilityIdentifier("reading-kind-\(parameter.rawValue)")
            }
        }
    }

    private func editor<Content: View>(title: String, valid: Bool,
                                       @ViewBuilder content: () -> Content) -> some View {
        let fields = content()
        return EditorShell(title: title, valid: valid, save: save) {
            fields
            recordDetails
        }
    }

    private var recordDetails: some View {
        AquaCard(padding: 12, radius: AquaTheme.cardRadius) {
            DisclosureGroup(isExpanded: $showingDetails) {
                VStack(alignment: .leading, spacing: 12) {
                    DatePicker("Data e hora", selection: $test.date, in: ...Date())
                        .labelsHidden()
                        .accessibilityLabel("Data e hora")
                    Divider()
                    NotesField(value: $test.notes)
                }
                .padding(.top, 12)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Data e observações").font(.subheadline.weight(.semibold))
                    Text(shortDate(test.date))
                        .font(.caption).foregroundStyle(AquaTheme.muted)
                    if !showingDetails, !test.notes.trimmed.isEmpty {
                        Text(test.notes).font(.caption).foregroundStyle(AquaTheme.muted).lineLimit(1)
                    }
                }
                .frame(minHeight: 44, alignment: .leading)
            }
        }
    }

    private func save() throws {
        test.readings = drafts.compactMapValues(\.reading)
        if let task {
            try store.complete(TaskSelection(tankID: tank.id, task: task),
                               log: TaskLog(title: task.title, kind: .test, date: test.date, notes: test.notes),
                               test: test)
        } else {
            try store.update(tank.id) { current in
                if let index = current.tests.firstIndex(where: { $0.id == test.id }) {
                    current.tests[index] = test
                    for logIndex in current.logs.indices where current.logs[logIndex].testID == test.id {
                        current.logs[logIndex].date = test.date
                        current.logs[logIndex].notes = test.notes
                    }
                } else {
                    current.tests.append(test)
                }
            }
        }
        onSaved()
    }
}
