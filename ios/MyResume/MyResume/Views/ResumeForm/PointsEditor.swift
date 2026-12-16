import SwiftUI

/// 要点列表编辑，对应 Web 的 PointsField。
/// points 是嵌套的字符串数组，带数字编号；可增删，不排序（与 Web 一致，不支持拖拽）。
struct PointsEditor: View {
    let title: String
    @Binding var points: [String]
    let onChanged: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                Button {
                    points.append("")
                    onChanged()
                } label: {
                    Label("添加要点", systemImage: "plus").font(.caption)
                }
                .buttonStyle(.borderless)
            }

            ForEach(Array(points.indices), id: \.self) { index in
                HStack(alignment: .top, spacing: 8) {
                    Text("\(index + 1).").frame(width: 22, alignment: .trailing)
                    BorderedTextEditor(placeholder: "要点内容", text: Binding(
                        get: { points[index] },
                        set: { points[index] = $0; onChanged() }
                    ), minHeight: 44)
                    Button(role: .destructive) {
                        points.remove(at: index)
                        onChanged()
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
    }
}
