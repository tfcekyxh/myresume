import Foundation
// iOS/macOS 上 URLSession 等类型在 Foundation 里；Linux 上被移到了 FoundationNetworking。
// 条件导入让核心网络层也能在 Linux Swift 工具链下做类型检查（CI 的 verify 任务），
// 在 iOS 上 canImport 为 false，不产生任何影响。
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// 与 Web 端 ApiError 对应的错误类型。
struct APIError: Error, LocalizedError {
    let status: Int
    let message: String
    let issues: [String]?

    init(status: Int, message: String, issues: [String]? = nil) {
        self.status = status
        self.message = message
        self.issues = issues
    }

    var errorDescription: String? { message }

    /// 401 表示未登录 / 会话过期，UI 据此跳回登录页。
    var isUnauthorized: Bool { status == 401 }
}

/// 统一的网络客户端，对应 Web 端 lib/api.ts 的 `api()`。
///
/// 关键差异与取舍：
/// - 会话：Web 依赖同源 cookie；URLSession 用共享 HTTPCookieStorage 自动保存并携带
///   `connect.sid`（httpOnly + 30 天 maxAge），行为与浏览器一致。
/// - CSRF：服务端有 Origin 同源校验，但原生请求不带 Origin/Referer，按服务端
///   csrf.ts 的约定「无 Origin 放行为非浏览器客户端」，原生请求天然不受影响。
/// - 地址：Web 用相对路径 `/api`；这里拼 AppConfig.baseURL 的绝对地址。
/// - 二进制：导出与备份下载返回文件字节，单独走 `download`/`uploadBinary`。
final class APIClient {
    static let shared = APIClient()

    /// 共享 cookie 存储：跨请求、跨启动持久化会话（等价浏览器的 cookie jar）。
    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.httpCookieStorage = .shared
        config.httpCookieAcceptPolicy = .always
        config.timeoutIntervalForRequest = 60
        #if DEBUG
        // E2E 测试通过 launchEnvironment 打开内存后端，无需真实服务端。
        if ProcessInfo.processInfo.environment[MockAPIURLProtocol.enabledKey] == "1" {
            MockAPIURLProtocol.reset()
            config.protocolClasses = [MockAPIURLProtocol.self] + (config.protocolClasses ?? [])
        }
        #endif
        return URLSession(configuration: config)
    }()

    private let decoder: JSONDecoder = JSONDecoder()
    private let encoder: JSONEncoder = JSONEncoder()

    private init() {}

    // MARK: - 通用 JSON 请求

    /// 发起 `/api\(path)` 请求并解码 JSON。非 2xx 抛 APIError，401 由上层统一处理。
    func request<T: Decodable>(
        _ path: String,
        method: String = "GET",
        body: (any Encodable)? = nil
    ) async throws -> T {
        let (data, response) = try await send(path, method: method, body: body, jsonContentType: true)
        try ensureOK(data: data, response: response)
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError(
                status: (response as? HTTPURLResponse)?.statusCode ?? -1,
                message: "数据解析失败：\(error.localizedDescription)"
            )
        }
    }

    /// 无返回体的请求（DELETE 的 { ok } 也用它解码 OkResponse）。
    func requestNoBody(_ path: String, method: String, body: (any Encodable)? = nil) async throws {
        let (data, response) = try await send(path, method: method, body: body, jsonContentType: true)
        try ensureOK(data: data, response: response)
    }

    /// 下载二进制（导出 docx/pdf、备份导出）。返回字节与建议文件名。
    func download(_ path: String, method: String = "POST", body: (any Encodable)? = nil) async throws -> (Data, String?) {
        let (data, response) = try await send(path, method: method, body: body, jsonContentType: true)
        try ensureOK(data: data, response: response)
        let filename = suggestedFilename(from: response)
        return (data, filename)
    }

    /// 备份的校验 / 导入：二进制体 + application/octet-stream（对应 express.raw）。
    func uploadBinary<T: Decodable>(_ path: String, data: Data) async throws -> T {
        let url = endpoint(path)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.httpBody = data

        let (responseData, response) = try await perform(request)
        try ensureOK(data: responseData, response: response)
        return try decoder.decode(T.self, from: responseData)
    }

    /// 登录过期时清空本地 cookie（对应浏览器登出）。
    func clearCookies() {
        guard let storage = session.configuration.httpCookieStorage,
              let cookies = storage.cookies else { return }
        for cookie in cookies {
            storage.deleteCookie(cookie)
        }
    }

    // MARK: - 内部

    private func endpoint(_ path: String) -> URL {
        let base = AppConfig.normalizedBaseURL
        let normalizedPath = path.hasPrefix("/") ? path : "/" + path
        return URL(string: base + "/api" + normalizedPath)!
    }

    private func send(
        _ path: String,
        method: String,
        body: (any Encodable)?,
        jsonContentType: Bool
    ) async throws -> (Data, URLResponse) {
        var request = URLRequest(url: endpoint(path))
        request.httpMethod = method
        if jsonContentType {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let body {
            request.httpBody = try encoder.encode(AnyEncodable(body))
        }
        return try await perform(request)
    }

    private func perform(_ request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await session.data(for: request)
        } catch {
            // 网络层错误（连不上服务端、DNS、超时等）统一翻译成中文提示
            throw APIError(status: -1, message: "无法连接服务器：\(error.localizedDescription)")
        }
    }

    private func ensureOK(data: Data, response: URLResponse) throws {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let body = try? decoder.decode(ErrorBody.self, from: data)
            let message = body?.error ?? "请求失败（\(status)）"
            throw APIError(status: status, message: message, issues: body?.issues)
        }
    }

    private func suggestedFilename(from response: URLResponse) -> String? {
        guard let http = response as? HTTPURLResponse,
              let disposition = http.value(forHTTPHeaderField: "Content-Disposition"),
              let range = disposition.range(of: "filename*=UTF-8''") else { return nil }
        let tail = disposition[range.upperBound...]
        let encoded = tail.split(separator: ";").first.map(String.init) ?? String(tail)
        return encoded.removingPercentEncoding
    }
}

/// 类型擦除，让 Encodable 具体值能放进 `any Encodable` 再编码。
private struct AnyEncodable: Encodable {
    let value: any Encodable
    init(_ value: any Encodable) { self.value = value }
    func encode(to encoder: Encoder) throws { try value.encode(to: encoder) }
}
