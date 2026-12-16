import SwiftUI

/// 证件照字段，对应 Web 的 PhotoField + compressPhoto。
/// 选图后用 PhotoCompressor 居中裁剪压缩成 base64，再走单独上传接口。
struct PhotoField: View {
    @ObservedObject var draft: DraftViewModel
    @State private var showPhotoPicker = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(spacing: 8) {
            Text("证件照").font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)

            ZStack {
                if let base64 = draft.photoBase64,
                   let data = Data(base64Encoded: base64),
                   let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 90, height: 100)
                        .clipped()
                } else {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.12))
                        .frame(width: 90, height: 100)
                        .overlay {
                            Image(systemName: "person.crop.rectangle").foregroundStyle(.secondary)
                        }
                }
                if busy { ProgressView().tint(.white) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))

            Button("选择照片") { showPhotoPicker = true }
                .font(.caption)
                .buttonStyle(.bordered)
                .disabled(busy)

            if let error {
                Text(error).font(.caption2).foregroundStyle(.red).frame(width: 110)
            }
        }
        .sheet(isPresented: $showPhotoPicker) {
            PhotoPicker { image in
                Task { await upload(image) }
            }
        }
    }

    private func upload(_ image: UIImage) async {
        busy = true
        error = nil
        do {
            let base64 = try PhotoCompressor.compress(image: image)
            try await draft.uploadPhoto(base64: base64)
        } catch {
            self.error = errorMessage(error)
        }
        busy = false
    }
}
