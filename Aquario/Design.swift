import SwiftUI
import Charts
import PhotosUI
import AVFoundation

enum AquaTheme {
    static let accent = adaptive(0x175A4D, 0xA4E3CA)
    static let onAccent = adaptive(0xFFFFFF, 0x0D342B)
    static let background = adaptive(0xF2F3EC, 0x101B19)
    static let tint = adaptive(0xE0EBDF, 0x264139)
    static let water = adaptive(0x285B79, 0xAFDAF6)
    static let waterTint = adaptive(0xE1EEF2, 0x243C4A)
    static let surface = adaptive(0xFCFDF8, 0x192824)
    static let border = adaptive(0xD8E0D6, 0x344840)
    static let ink = adaptive(0x172F29, 0xF0F6ED)
    static let muted = adaptive(0x51665D, 0xAFC3B8)
    static let warning = adaptive(0x855316, 0xFFD180)
    static let warmTint = adaptive(0xF5EADB, 0x403426)

    static let feature = LinearGradient(colors: [Color(red: 0.07, green: 0.27, blue: 0.24),
                                                  Color(red: 0.04, green: 0.15, blue: 0.16)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing)
    static let mint = Color(red: 0.72, green: 0.91, blue: 0.81)

    static func title(_ style: Font.TextStyle) -> Font {
        .system(style, design: .serif, weight: .semibold)
    }

    static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
}

struct AquaCard<Content: View>: View {
    var padding: CGFloat = 20
    var fill = AquaTheme.surface
    var radius: CGFloat = 22
    @ViewBuilder var content: () -> Content
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        content().frame(maxWidth: .infinity, alignment: .leading).padding(padding)
            .background(fill, in: shape)
            .overlay { shape.strokeBorder(AquaTheme.border.opacity(0.85)).allowsHitTesting(false) }
    }
}

struct AquaPage<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20, content: content)
                .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 36)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(AquaTheme.background.ignoresSafeArea())
        .foregroundStyle(AquaTheme.ink)
    }
}

struct PageHeading<Action: View>: View {
    let title: String
    var detail: String? = nil
    var compact = false
    @ViewBuilder var action: () -> Action

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 12) {
                heading.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                action()
            }
            VStack(alignment: .leading, spacing: 4) {
                heading
                action()
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(AquaTheme.title(compact ? .title2 : .largeTitle))
                .accessibilityAddTraits(.isHeader)
            if let detail { Text(detail).font(.subheadline).foregroundStyle(AquaTheme.muted) }
        }
    }
}

extension PageHeading where Action == EmptyView {
    init(title: String, detail: String? = nil) {
        self.init(title: title, detail: detail, action: { EmptyView() })
    }
}

struct EmptyCard: View {
    let title: String
    let icon: String
    let detail: String

    var body: some View {
        AquaCard(padding: 16) {
            HStack(alignment: .top, spacing: 12) {
                AquaIcon(symbol: icon)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
            }.accessibilityElement(children: .combine)
        }
    }
}

struct AquaIcon: View {
    let symbol: String
    var color = AquaTheme.accent
    var fill = AquaTheme.tint

    var body: some View {
        Image(systemName: symbol)
            .font(.body.weight(.semibold))
            .foregroundStyle(color)
            .frame(width: 36, height: 36)
            .background(fill, in: RoundedRectangle(cornerRadius: 11))
            .accessibilityHidden(true)
    }
}

struct AquaIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(.body.weight(.semibold))
            .frame(width: 44, height: 44)
            .foregroundStyle(AquaTheme.accent)
            .background(AquaTheme.tint, in: Circle())
            .contentShape(Circle())
            .opacity(configuration.isPressed ? 0.76 : 1)
    }
}

struct SectionHeading: View {
    var title: String
    var detail: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(AquaTheme.title(.title2)).accessibilityAddTraits(.isHeader)
            if let detail { Text(detail).font(.subheadline).foregroundStyle(AquaTheme.muted) }
        }
    }
}

struct StatusBadge: View {
    var title: String
    var icon: String = "circle.fill"
    var color: Color = AquaTheme.accent
    var body: some View {
        Label(title, systemImage: icon).font(.caption.weight(.semibold))
            .foregroundStyle(color).padding(.horizontal, 10).padding(.vertical, 7)
            .background(color.opacity(0.12), in: Capsule())
    }
}

struct AquariumCover: View {
    let tank: Tank
    var height: CGFloat = 218
    var detail: String? = nil
    var showsTankDetails = true

    private static let planted = coverImage(named: "preview-planted")
    private static let reef = coverImage(named: "preview-reef")

    private var image: UIImage? {
        if let photo = tank.coverPhoto, let image = UIImage(data: photo) { return image }
        return tank.kind == .fresh ? Self.planted : Self.reef
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let detail {
                Text(detail)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AquaTheme.mint)
            }
            Spacer(minLength: 54)
            Text(tank.name).font(AquaTheme.title(.largeTitle)).accessibilityAddTraits(.isHeader)
            if showsTankDetails {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { metadata.fixedSize(horizontal: true, vertical: false) }
                    VStack(alignment: .leading, spacing: 8) { metadata }
                }
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: height, alignment: .bottomLeading)
        .background {
            GeometryReader { geometry in
                ZStack {
                    AquaTheme.feature
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                    }
                    LinearGradient(stops: [
                        .init(color: .black.opacity(0.63), location: 0),
                        .init(color: .black.opacity(0.10), location: 0.30),
                        .init(color: Color(red: 0.02, green: 0.09, blue: 0.07).opacity(0.83), location: 0.71),
                        .init(color: Color(red: 0.02, green: 0.09, blue: 0.07).opacity(0.96), location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }
            }.accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var metadata: some View {
        Text("\(tank.kind.rawValue) · \(decimal(tank.gross)) L")
            .font(.subheadline.weight(.medium))
        Text(tank.phase.rawValue)
            .font(.caption.weight(.semibold))
            .foregroundStyle(AquaTheme.mint)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(.white.opacity(0.14), in: Capsule())
    }

    private static func coverImage(named name: String) -> UIImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "jpg") else { return nil }
        return UIImage(contentsOfFile: url.path)
    }
}

struct DashboardTile: View {
    let title: String
    let icon: String
    var detail: String? = nil
    var color = AquaTheme.accent
    var fill = AquaTheme.tint

    var body: some View {
        AquaCard(padding: 16, fill: fill) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: icon)
                        .font(.title2.weight(.medium)).foregroundStyle(color)
                        .accessibilityHidden(true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold)).foregroundStyle(AquaTheme.accent)
                        .accessibilityHidden(true)
                }
                Text(title).font(AquaTheme.title(.title3))
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(AquaTheme.muted)
                }
            }.frame(minHeight: 84, maxHeight: .infinity, alignment: .topLeading)
        }
        .accessibilityElement(children: .combine)
    }
}

private extension Parameter {
    var symbol: String {
        switch self {
        case .temperature: "thermometer.medium"
        case .ph: "testtube.2"
        case .salinity: "water.waves"
        case .gh, .kh, .alkalinity: "gauge.with.dots.needle.33percent"
        default: "drop"
        }
    }
}

struct WaterStatusCard: View {
    let tank: Tank

    var body: some View {
        let status = tank.waterStatus
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(status.title).font(AquaTheme.title(.title))
                    Text(status.detail).font(.subheadline).foregroundStyle(AquaTheme.mint)
                }
                Spacer(minLength: 0)
                AquaIcon(symbol: status.symbol, color: status.highlight, fill: .white.opacity(0.12))
            }
            if let next = tank.nextMeasurement {
                Rectangle().fill(.white.opacity(0.18)).frame(height: 1)
                Label(next, systemImage: "clock")
                    .font(.caption.weight(.medium)).foregroundStyle(AquaTheme.mint)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .foregroundStyle(.white)
        .background {
            ZStack(alignment: .trailing) {
                AquaTheme.feature
                Image(systemName: "water.waves")
                    .font(.system(size: 94, weight: .ultraLight))
                    .foregroundStyle(.white.opacity(0.09))
                    .rotationEffect(.degrees(-16))
                    .offset(x: 18, y: 13)
            }.accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .accessibilityElement(children: .combine)
    }
}

extension Tank.WaterStatus {
    var symbol: String {
        switch self {
        case .outside: "exclamationmark.circle"
        case .overdue: "clock"
        case .missing, .unconfigured: "drop"
        case .healthy: "checkmark.circle"
        }
    }

    var color: Color {
        switch self {
        case .outside, .overdue: AquaTheme.warning
        case .missing, .unconfigured, .healthy: AquaTheme.accent
        }
    }

    var highlight: Color {
        switch self {
        case .outside, .overdue: Color(red: 1, green: 0.82, blue: 0.60)
        case .missing, .unconfigured, .healthy: AquaTheme.mint
        }
    }
}

extension Goal {
    var summary: String {
        if undetected { return "Meta · indetectável" }
        if let minimum, let maximum { return "Meta · \(decimal(minimum))–\(decimal(maximum))" }
        if let maximum { return "Meta · até \(decimal(maximum))" }
        if let minimum { return "Meta · a partir de \(decimal(minimum))" }
        return "Meta não definida"
    }
}

struct ParameterTile: View {
    let tank: Tank
    let parameter: Parameter
    var check: Tank.Check? = nil
    var opensDetail = false
    var body: some View {
        let latest = tank.latestTest(for: parameter)
        let reading = latest?.readings[parameter]
        let goal = tank.goals[tank.phase]?[parameter]
        AquaCard(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 6) {
                    AquaIcon(symbol: parameter.symbol, color: AquaTheme.water, fill: AquaTheme.waterTint)
                    Spacer(minLength: 0)
                    if opensDetail {
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.semibold)).foregroundStyle(AquaTheme.muted)
                            .accessibilityHidden(true)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(parameter.rawValue).font(.subheadline.weight(.semibold)).foregroundStyle(AquaTheme.muted)
                    if let reading {
                        if reading.kind == .number, let value = reading.value {
                            numericReading(value)
                        } else {
                            Text(reading.label(parameter)).font(AquaTheme.title(.title3))
                        }
                    } else {
                        Text("Sem leitura").font(.subheadline).foregroundStyle(AquaTheme.muted)
                    }
                }
                if let goal {
                    Text(goal.summary).font(.caption).foregroundStyle(AquaTheme.muted)
                }
                if check?.result == false {
                    StatusBadge(title: "Fora da meta", icon: "exclamationmark.circle", color: AquaTheme.warning)
                } else if let due = check?.due, due <= Date() {
                    StatusBadge(title: "Medição vencida", icon: "clock", color: AquaTheme.warning)
                } else if check?.result == true {
                    StatusBadge(title: "Dentro da meta", icon: "checkmark.circle")
                } else if reading != nil, goal != nil {
                    Text("Resultado inconclusivo").font(.caption).foregroundStyle(AquaTheme.muted)
                }
                NumericSparkline(tests: tank.tests, parameter: parameter).accessibilityHidden(true)
                if let latest {
                    Text(shortDate(latest.date)).font(.caption2).foregroundStyle(AquaTheme.muted)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .accessibilityElement(children: .combine)
    }

    private func numericReading(_ value: Double) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 4) { measurement(value) }
            VStack(alignment: .leading, spacing: 3) { measurement(value) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Reading(kind: .number, value: value).label(parameter))
    }

    @ViewBuilder private func measurement(_ value: Double) -> some View {
        Text(decimal(value)).font(AquaTheme.title(.title)).monospacedDigit()
        if !parameter.unit.isEmpty {
            Text(parameter.unit).font(.caption.weight(.medium)).foregroundStyle(AquaTheme.muted)
        }
    }
}

struct NumericSparkline: View {
    var tests: [WaterTest]
    var parameter: Parameter
    var body: some View {
        let values = tests.filter { $0.readings[parameter]?.kind == .number }.sorted { $0.date < $1.date }.suffix(12)
        if values.count > 1 {
            Chart(Array(values)) { test in
                if let value = test.readings[parameter]?.value {
                    LineMark(x: .value("Data", test.date), y: .value("Valor", value))
                        .foregroundStyle(AquaTheme.water)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
            }.frame(height: 28).chartXAxis(.hidden).chartYAxis(.hidden).chartYScale(domain: .automatic(includesZero: false))
        }
    }
}

struct ParameterGrid: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let tank: Tank
    var limit: Int? = nil
    var readingsOnly = false
    @State private var selected: Parameter?

    var body: some View {
        let checks = Dictionary(uniqueKeysWithValues: tank.checks.map { ($0.id, $0) })
        let now = Date()
        let ordered = tank.parameters.enumerated().filter { _, parameter in
            !readingsOnly || tank.latestTest(for: parameter) != nil
        }.sorted {
            (rank(checks[$0.element], now: now), $0.offset) < (rank(checks[$1.element], now: now), $1.offset)
        }.map(\.element)
        let columns = typeSize >= .xxxLarge ? 1 : 2
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: columns), spacing: 10) {
            ForEach(Array(ordered.prefix(limit ?? ordered.count)), id: \.self) { parameter in
                Button { selected = parameter } label: {
                    ParameterTile(tank: tank, parameter: parameter, check: checks[parameter], opensDetail: true)
                }.buttonStyle(.plain)
            }
        }
        .sheet(item: $selected) { parameter in ParameterDetail(tank: tank, parameter: parameter) }
    }
    private func rank(_ check: Tank.Check?, now: Date) -> Int {
        guard let check else { return 3 }
        if check.result == false { return 0 }
        if (check.due ?? .distantFuture) <= now { return 1 }
        return check.result == nil ? 2 : 3
    }

}

struct ParameterDetail: View {
    @Environment(\.dismiss) private var dismiss
    let tank: Tank
    let parameter: Parameter
    var body: some View {
        NavigationStack {
            AquaPage {
                ParameterTile(tank: tank, parameter: parameter, check: tank.checks.first { $0.id == parameter })
                AquaCard { ParameterChart(tests: tank.tests, parameter: parameter) }
                SectionHeading(title: "Histórico")
                ForEach(tank.tests.filter { $0.readings[parameter] != nil }.sorted { $0.date > $1.date }) { test in
                    AquaCard { DetailRow(title: shortDate(test.date), value: test.readings[parameter]?.label(parameter) ?? "") }
                }
            }.navigationTitle(parameter.rawValue)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
        }
    }
}

struct PhotoField: View {
    var title: String
    @Binding var data: Data?
    @Binding var loading: Bool
    var allowsCamera = false
    @State private var selection: PhotosPickerItem?
    @State private var error: String?
    @State private var showCamera = false
    @State private var showCameraSettings = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 180).clipShape(RoundedRectangle(cornerRadius: 16))
            }
            PhotosPicker(selection: $selection, matching: .images) { Label(title, systemImage: "photo.badge.plus") }
            if allowsCamera && UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Tirar foto", systemImage: "camera") { requestCamera() }
                    .disabled(loading)
            }
            if loading { ProgressView("Preparando foto") }
            if data != nil { Button("Remover foto", role: .destructive) { selection = nil; data = nil } }
            if let error { Text(error).font(.footnote).foregroundStyle(.secondary) }
        }
        .task(id: selection) {
            guard let selection else { loading = false; return }
            loading = true
            error = nil
            do {
                guard let bytes = try await selection.loadTransferable(type: Data.self), let image = UIImage(data: bytes) else { throw AppError.invalidPhoto }
                let result = try resizedPhoto(image)
                if !Task.isCancelled { data = result }
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
            if !Task.isCancelled { loading = false }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraCapture { image in
                guard let image else { return }
                do {
                    data = try resizedPhoto(image)
                    error = nil
                } catch {
                    self.error = error.localizedDescription
                }
            }
            .ignoresSafeArea()
        }
        .alert("Acesso à câmera", isPresented: $showCameraSettings) {
            Button("Abrir Ajustes") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Permita o acesso à câmera nos Ajustes para fotografar o aquário.")
        }
    }

    private func requestCamera() {
        selection = nil
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            showCamera = true
        case .notDetermined:
            Task {
                let allowed = await AVCaptureDevice.requestAccess(for: .video)
                if allowed { showCamera = true } else { showCameraSettings = true }
            }
        default:
            showCameraSettings = true
        }
    }

    private func resizedPhoto(_ image: UIImage) throws -> Data {
        let scale = min(1, 1200 / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let result = resized.jpegData(compressionQuality: 0.8) else { throw AppError.invalidPhoto }
        return result
    }
}

struct CameraCapture: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onCapture: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let controller = UIImagePickerController()
        controller.sourceType = .camera
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        var parent: CameraCapture

        init(parent: CameraCapture) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.onCapture(info[.originalImage] as? UIImage)
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onCapture(nil)
            parent.dismiss()
        }
    }
}
