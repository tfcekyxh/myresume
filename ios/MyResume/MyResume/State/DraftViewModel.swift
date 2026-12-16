import Foundation
import SwiftUI

/// 草稿编辑视图模型，对应 Web 的 useForm + useDraftAutosave。
/// 负责：加载草稿、保存状态、1 秒防抖整体 PATCH、进入后台强制 flush。
@MainActor
final class DraftViewModel: ObservableObject {
    @Published var data: ResumeData = .empty()
    @Published var photoId: String?
    @Published var photoBase64: String?
    @Published var state: AsyncState = .idle
    @Published var saveStatus: SaveStatus = .idle
    @Published var error: String?

    let resumeId: String

    private var saveTask: Task<Void, Never>?
    private var pendingData: ResumeData?

    init(resumeId: String) {
        self.resumeId = resumeId
    }

    /// 加载草稿详情与照片（对应 ResumeGate 取数 + usePhoto）。
    func load() async {
        state = .busy
        error = nil
        do {
            let record = try await ResumeService.detail(id: resumeId)
            data = record.data
            photoId = record.photoId
            if record.photoId != nil {
                photoBase64 = try? await PhotoService.get(resumeId: resumeId).data
            }
            // 加载完成后才注册防抖，避免初始赋值触发一次无意义保存
            pendingData = nil
        } catch {
            self.error = errorMessage(error)
        }
        state = .done
    }

    /// 字段变化后调用：停止输入 1s 后保存，与 Web 的 DEBOUNCE_MS 一致。
    func scheduleSave() {
        pendingData = data
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled else { return }
            await flush()
        }
    }

    /// 立即保存待落库内容。存档 / 导出 / 进后台前调用，确保拿到最新内容。
    func flush() async {
        saveTask?.cancel()
        guard let payload = pendingData else { return }
        pendingData = nil
        saveStatus = .saving
        do {
            _ = try await ResumeService.saveDraft(id: resumeId, data: payload)
            saveStatus = .saved
            // 保存期间若又有新改动，以新内容为准，别用旧的覆盖回去
            if data != payload && pendingData == nil {
                pendingData = data
            }
        } catch {
            saveStatus = .error
            if pendingData == nil { pendingData = payload }
        }
    }

    /// 上传证件照：先由 UI 压缩成 base64，再走单独接口（照片不走草稿）。
    func uploadPhoto(base64: String) async throws {
        let result = try await PhotoService.upload(resumeId: resumeId, base64: base64)
        photoId = result.id
        photoBase64 = base64
    }

    /// 导入简历确认后整体覆盖（对应 form.reset(data)），随后照常防抖保存。
    func applyImport(_ imported: ResumeData) {
        data = imported
        scheduleSave()
    }

    deinit {
        saveTask?.cancel()
    }
}

enum SaveStatus {
    case idle, saving, saved, error

    var text: String {
        switch self {
        case .idle: return ""
        case .saving: return "保存中…"
        case .saved: return "已保存"
        case .error: return "保存失败，下次修改时会重试"
        }
    }
}
