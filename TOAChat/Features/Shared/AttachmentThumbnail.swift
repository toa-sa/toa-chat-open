import SwiftUI
import UIKit

struct AttachmentThumbnail: View {
    let attachment: ChatAttachment
    let size: CGFloat
    let cornerRadius: CGFloat
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(ToaColor.accentSoft)
                    .frame(width: size, height: size)
                    .overlay {
                        Image(systemName: "photo")
                            .font(.system(size: max(14, size * 0.32), weight: .semibold))
                            .foregroundStyle(ToaColor.accent)
                    }
            }
        }
        .task(id: attachment.fileReference ?? attachment.id.uuidString) {
            if let reference = attachment.fileReference, let cached = AttachmentFileStore.cachedImage(reference) {
                image = cached
                return
            }
            guard let data = await attachment.payloadDataAsync(), let decoded = UIImage(data: data) else { return }
            image = decoded
        }
    }
}
