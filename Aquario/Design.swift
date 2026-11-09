import SwiftUI
import Charts
import PhotosUI
import AVFoundation

enum AquaTheme {
    static let accent = adaptive(0x087F79, 0x54D6C2)
    static let onAccent = adaptive(0xFFFFFF, 0x082B2B)
    static let background = adaptive(0xF1F6F5, 0x08171D)
    static let surface = adaptive(0xFFFFFF, 0x14272F)
    static let border = adaptive(0xDFE9E6, 0x284049)
    static let ink = adaptive(0x153A43, 0xEDF8F5)
    static let warning = adaptive(0x986400, 0xFFD180)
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
    @ViewBuilder var content: () -> Content
    var body: some View {
        content().frame(maxWidth: .infinity, alignment: .leading).padding(padding)
            .background(AquaTheme.surface, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(AquaTheme.border.opacity(0.7)))
    }
}

struct AquaPage<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22, content: content)
                .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 28)
        }
        .background(AquaTheme.background)
        .foregroundStyle(AquaTheme.ink)
    }
}

struct SectionHeading: View {
    var title: String
    var detail: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title3.bold())
            if let detail { Text(detail).font(.subheadline).foregroundStyle(.secondary) }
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
    var photo: Data?
    var title: String
    var subtitle: String
    var height: CGFloat = 190
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            GeometryReader { geometry in
                if let photo, let image = UIImage(data: photo) {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                } else {
                    LinearGradient(colors: [Color(red: 0.04, green: 0.36, blue: 0.40), Color(red: 0.02, green: 0.12, blue: 0.19)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "water.waves").font(.system(size: 110, weight: .ultraLight))
                        .foregroundStyle(.white.opacity(0.12)).rotationEffect(.degrees(-12))
                        .position(x: geometry.size.width * 0.72, y: geometry.size.height * 0.45)
                }
            }
            LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.title2.bold())
                Text(subtitle).font(.subheadline)
            }.foregroundStyle(.white).padding(20)
        }
        .frame(height: height).clipShape(RoundedRectangle(cornerRadius: 24))
        .accessibilityElement(children: .combine)
    }
}

struct WaterStatusCard: View {
    let tank: Tank
    var body: some View {
        let checks = tank.checks
        let good = checks.filter { $0.result == true && ($0.due ?? .distantPast) > Date() }.count
        let outside = checks.filter { $0.result == false }.count
        let stale = checks.filter { ($0.due ?? .distantFuture) <= Date() }.count
        AquaCard {
            VStack(alignment: .leading, spacing: 14) {
                Label("A água do seu aquário", systemImage: "drop").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                Text(tank.status.0).font(.title2.bold())
                if checks.isEmpty {
                    Text("Defina as metas para acompanhar os resultados.").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text("\(good) de \(checks.count) parâmetros dentro da meta e em dia")
                        .font(.subheadline).foregroundStyle(.secondary)
                    ViewThatFits(in: .horizontal) {
                        HStack { badges(outside: outside, stale: stale) }
                        VStack(alignment: .leading) { badges(outside: outside, stale: stale) }
                    }
                }
            }
        }
    }

    @ViewBuilder private func badges(outside: Int, stale: Int) -> some View {
        if outside > 0 { StatusBadge(title: "\(outside) fora da meta", icon: "exclamationmark.circle", color: AquaTheme.warning) }
        if stale > 0 { StatusBadge(title: "\(stale) vencidos", icon: "clock", color: AquaTheme.warning) }
        if outside == 0 && stale == 0 {
            StatusBadge(title: tank.status.1, icon: tank.status.0 == "Dentro das metas" ? "checkmark.circle" : "info.circle")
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
    var body: some View {
        let latest = tank.tests.filter { $0.readings[parameter] != nil }.max { $0.date < $1.date }
        let reading = latest?.readings[parameter]
        let check = tank.checks.first { $0.id == parameter }
        AquaCard(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Label(parameter.rawValue, systemImage: parameter == .temperature ? "thermometer.medium" : "drop")
                    .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                Text(reading?.label(parameter) ?? "—").font(.system(.title2, design: .rounded, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(tank.goals[tank.phase]?[parameter]?.summary ?? "Meta não definida").font(.caption).foregroundStyle(.secondary)
                if check?.result == false {
                    StatusBadge(title: "Fora da meta", icon: "exclamationmark.circle", color: AquaTheme.warning)
                } else if let due = check?.due, due <= Date() {
                    StatusBadge(title: "Medição vencida", icon: "clock", color: AquaTheme.warning)
                } else if check?.result == true {
                    StatusBadge(title: "Dentro da meta", icon: "checkmark.circle")
                } else {
                    Text(reading == nil ? "Sem leitura" : "Sem comparação conclusiva").font(.caption).foregroundStyle(.secondary)
                }
                NumericSparkline(tests: tank.tests, parameter: parameter).frame(height: 32).accessibilityHidden(true)
                if let latest {
                    Text(latest.date, format: .dateTime.day().month().hour().minute()).font(.caption2).foregroundStyle(.secondary)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .accessibilityElement(children: .combine)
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
                        .foregroundStyle(AquaTheme.accent)
                }
            }.chartXAxis(.hidden).chartYAxis(.hidden).chartYScale(domain: .automatic(includesZero: false))
        }
    }
}

struct ParameterGrid: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let tank: Tank
    var limit: Int? = nil
    @State private var selected: Parameter?
    private var ordered: [Parameter] {
        tank.parameters.sorted {
            func rank(_ parameter: Parameter) -> Int {
                guard let check = tank.checks.first(where: { $0.id == parameter }) else { return 3 }
                if check.result == false { return 0 }
                if (check.due ?? .distantFuture) <= Date() { return 1 }
                return check.result == nil ? 2 : 3
            }
            if rank($0) == rank($1) {
                return (tank.parameters.firstIndex(of: $0) ?? 0) < (tank.parameters.firstIndex(of: $1) ?? 0)
            }
            return rank($0) < rank($1)
        }
    }
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .top), count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 12) {
            ForEach(Array(ordered.prefix(limit ?? ordered.count)), id: \.self) { parameter in
                Button { selected = parameter } label: { ParameterTile(tank: tank, parameter: parameter) }
                    .buttonStyle(.plain)
            }
        }
        .sheet(item: $selected) { parameter in ParameterDetail(tank: tank, parameter: parameter) }
    }
}

struct ParameterDetail: View {
    @Environment(\.dismiss) private var dismiss
    let tank: Tank
    let parameter: Parameter
    var body: some View {
        NavigationStack {
            AquaPage {
                ParameterTile(tank: tank, parameter: parameter)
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
