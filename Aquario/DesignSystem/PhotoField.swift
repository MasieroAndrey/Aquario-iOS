import SwiftUI
import PhotosUI
import AVFoundation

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
                Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 180).clipShape(RoundedRectangle(cornerRadius: AquaTheme.cardRadius))
            }
            PhotosPicker(selection: $selection, matching: .images) {
                HStack(spacing: 10) {
                    AquaIcon(symbol: "photo.badge.plus")
                    Text(title).font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AquaTheme.muted)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if allowsCamera && UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Tirar foto", systemImage: "camera") { requestCamera() }
                    .font(.subheadline.weight(.medium))
                    .frame(minHeight: 44)
                    .disabled(loading)
            }
            if loading { ProgressView("Preparando foto") }
            if data != nil {
                Button("Remover foto", role: .destructive) { selection = nil; data = nil }
                    .font(.subheadline.weight(.medium))
                    .frame(minHeight: 44)
            }
            if let error { Text(error).font(.footnote).foregroundStyle(AquaTheme.warning) }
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
