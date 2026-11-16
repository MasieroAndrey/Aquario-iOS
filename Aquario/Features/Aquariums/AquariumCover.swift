import SwiftUI

struct AquariumPhoto: View {
    let kind: TankKind
    let photo: Data?

    private static let planted = bundledImage("preview-planted")
    private static let reef = bundledImage("preview-reef")

    var body: some View {
        GeometryReader { geometry in
            if let image = photo.flatMap({ UIImage(data: $0) }) ?? (kind == .fresh ? Self.planted : Self.reef) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
            } else {
                AquaTheme.tint.overlay {
                    Image(systemName: "water.waves").font(.largeTitle).foregroundStyle(AquaTheme.accent)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private static func bundledImage(_ name: String) -> UIImage? {
        Bundle.main.url(forResource: name, withExtension: "jpg").flatMap { UIImage(contentsOfFile: $0.path) }
    }
}
