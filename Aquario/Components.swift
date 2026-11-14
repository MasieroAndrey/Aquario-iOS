import SwiftUI

struct DetailRow: View {
    var title: String
    var value: String
    var icon: String? = nil
    var body: some View {
        LabeledContent {
            Text(value).foregroundStyle(.secondary)
        } label: {
            if let icon { Label(title, systemImage: icon) }
            else { Text(title) }
        }
    }
}

struct SummaryTile: View {
    var title: String
    var subtitle: String
    var detail: String
    var icon: String
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(title, systemImage: icon).font(.headline)
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            if !detail.isEmpty { Text(detail).font(.subheadline) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

struct PrimaryAction: View {
    var title: String
    var icon: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
        }
        .buttonStyle(AquaActionStyle())
    }
}

struct AquaActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var prominent = true

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18)
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(prominent ? AquaTheme.onAccent : AquaTheme.accent)
            .background(prominent ? AquaTheme.accent : AquaTheme.tint, in: shape)
            .contentShape(shape)
            .opacity(enabled ? (configuration.isPressed ? 0.78 : 1) : 0.5)
    }
}

struct DecimalField: View {
    var title: String
    @Binding var value: String
    var signed = false
    var body: some View {
        TextField(title, text: $value)
            .keyboardType(signed ? .numbersAndPunctuation : .decimalPad)
    }
}

struct ChoiceField<Value: RawRepresentable & Hashable>: View where Value.RawValue == String {
    var title: String
    @Binding var selection: Value
    var options: [Value]

    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(options, id: \.self) { option in
                Text(option.rawValue).tag(option)
            }
        }
    }
}

struct NotesField: View {
    @Binding var value: String
    var body: some View { TextField("Observações", text: $value, axis: .vertical).lineLimit(2...5) }
}

struct EditorShell<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let valid: Bool
    let save: () throws -> Void
    @ViewBuilder var content: () -> Content
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form(content: content)
                .scrollContentBackground(.hidden).background(AquaTheme.background).tint(AquaTheme.accent)
                .toolbarBackground(AquaTheme.background, for: .navigationBar)
                .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Salvar") {
                            do { try save(); dismiss() } catch { self.error = error.localizedDescription }
                        }.disabled(!valid)
                    }
                }
                .errorAlert($error)
        }
    }
}

extension View {
    func errorAlert(_ error: Binding<String?>) -> some View {
        alert("Não foi possível concluir", isPresented: Binding(
            get: { error.wrappedValue != nil }, set: { if !$0 { error.wrappedValue = nil } }
        )) { Button("OK") { error.wrappedValue = nil } } message: { Text(error.wrappedValue ?? "") }
    }
}
