import SwiftUI

struct DetailRow: View {
    var title: String
    var value: String
    var icon: String? = nil
    var body: some View {
        LabeledContent {
            Text(value).foregroundStyle(AquaTheme.muted)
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
        HStack(alignment: .top, spacing: 12) {
            AquaIcon(symbol: icon)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(subtitle).font(.subheadline).foregroundStyle(AquaTheme.muted)
                if !detail.isEmpty { Text(detail).font(.subheadline) }
            }
            .fixedSize(horizontal: false, vertical: true)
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
        let shape = RoundedRectangle(cornerRadius: AquaTheme.controlRadius)
        let foreground = prominent ? AquaTheme.actionInk : AquaTheme.accent
        let fill = prominent ? AquaTheme.accent : AquaTheme.tint
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(foreground)
            .background(fill, in: shape)
            .overlay {
                if configuration.isPressed {
                    shape.fill(foreground.opacity(0.10)).allowsHitTesting(false)
                } else if !prominent {
                    shape.strokeBorder(AquaTheme.border).allowsHitTesting(false)
                }
            }
            .contentShape(shape)
            .opacity(enabled ? 1 : 0.5)
    }
}

struct DecimalField: View {
    var title: String
    @Binding var value: String
    var signed = false
    var prompt: String? = nil
    var body: some View {
        TextField(title, text: $value, prompt: prompt.map { Text($0) })
            .keyboardType(signed ? .numbersAndPunctuation : .decimalPad)
            .accessibilityLabel(title)
    }
}

struct ChoiceField<Value: RawRepresentable & Hashable>: View where Value.RawValue == String {
    var title: String
    @Binding var selection: Value
    var options: [Value]

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                ForEach(options, id: \.self) { option in
                    Text(option.rawValue).tag(option)
                }
            }
        } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    Text(title).fixedSize()
                    Spacer(minLength: 0)
                    selectedValue.fixedSize()
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                    selectedValue
                }
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(AquaTheme.ink)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .accessibilityValue(selection.rawValue)
    }

    private var selectedValue: some View {
        HStack(spacing: 6) {
            Text(selection.rawValue)
            Image(systemName: "chevron.down")
                .font(.caption2.weight(.semibold))
                .accessibilityHidden(true)
        }
        .foregroundStyle(AquaTheme.accent)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(AquaTheme.tint, in: RoundedRectangle(cornerRadius: AquaTheme.rowRadius))
    }
}

struct NotesField: View {
    @Binding var value: String
    var body: some View { TextField("Observações", text: $value, axis: .vertical).lineLimit(2...5) }
}

struct EditorGroup<Content: View>: View {
    let title: String
    var spacing: CGFloat = 12
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AquaTheme.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 3)
            AquaCard(padding: 12, radius: AquaTheme.controlRadius) {
                VStack(alignment: .leading, spacing: spacing, content: content)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct EditorFieldPair<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var widthClass
    @ViewBuilder var content: () -> Content

    var body: some View {
        let vertical = typeSize >= .xxxLarge && widthClass != .regular
        let layout = vertical
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        layout(content)
    }
}

struct EditorField<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AquaTheme.muted)
                .accessibilityHidden(true)
            content()
                .font(.body)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(AquaTheme.background, in: RoundedRectangle(cornerRadius: AquaTheme.rowRadius))
                .overlay {
                    RoundedRectangle(cornerRadius: AquaTheme.rowRadius).strokeBorder(AquaTheme.border)
                        .allowsHitTesting(false)
                }
        }
    }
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
            AquaPage(content: content)
                .scrollDismissesKeyboard(.interactively)
                .tint(AquaTheme.accent)
                .toolbarBackground(AquaTheme.surface, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Salvar") {
                            do { try save(); dismiss() } catch { self.error = error.localizedDescription }
                        }
                        .fontWeight(.semibold)
                        .disabled(!valid)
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

struct AquaFilterStyle: ButtonStyle {
    var selected = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(minHeight: 44)
            .foregroundStyle(selected ? AquaTheme.accent : AquaTheme.ink)
            .background(selected ? AquaTheme.tint : AquaTheme.surface, in: .rect(cornerRadius: AquaTheme.controlRadius))
            .overlay {
                RoundedRectangle(cornerRadius: AquaTheme.controlRadius)
                    .strokeBorder(AquaTheme.border, lineWidth: selected ? 0 : 1)
            }
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
