import Foundation
import CryptoKit

struct RPC2Session {
    let ip: String
    let port: Int
    let sessionId: String
    let username: String
}

enum SavedPasswordStore {
    private static let key = "ImouConfig_LastPassword"

    static var lastPassword: String {
        get { UserDefaults.standard.string(forKey: key) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

final class DahuaRPC2Client {
    static let shared = DahuaRPC2Client()

    private let session: URLSession
    private var requestCounter: Int = 1

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 6.0
        config.timeoutIntervalForResource = 12.0
        self.session = URLSession(configuration: config)
    }

    private func nextId() -> Int {
        requestCounter += 1
        return requestCounter
    }

    private func md5Hex(_ input: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02X", $0) }.joined()
    }

    func login(ip: String, port: Int = 80, username: String = "admin", password: String) async throws -> RPC2Session {
        let url = URL(string: "http://\(ip):\(port)/RPC2_Login")!

        // Bước 1: Yêu cầu challenge (realm + random)
        let step1Body: [String: Any] = [
            "method": "global.login",
            "params": [
                "userName": username,
                "password": "",
                "clientType": "Web3.0"
            ],
            "id": nextId()
        ]

        let step1Resp = try await postJSON(url: url, body: step1Body)
        guard let params = step1Resp["params"] as? [String: Any],
              let realm = params["realm"] as? String,
              let random = params["random"] as? String,
              let sessionStr = step1Resp["session"] as? String else {
            throw NSError(domain: "RPC2", code: -1, userInfo: [NSLocalizedDescriptionKey: "Thiết bị không phản hồi giao thức RPC2."])
        }

        // Bước 2: Mã hóa challenge Dahua: MD5(userName:random:MD5(userName:realm:password))
        let ha1 = md5Hex("\(username):\(realm):\(password)")
        let responseHash = md5Hex("\(username):\(random):\(ha1)")

        let step2Body: [String: Any] = [
            "method": "global.login",
            "params": [
                "userName": username,
                "password": responseHash,
                "clientType": "Web3.0",
                "authorityType": "Default",
                "passwordType": "Default"
            ],
            "id": nextId(),
            "session": sessionStr
        ]

        let step2Resp = try await postJSON(url: url, body: step2Body)
        if let result = step2Resp["result"] as? Bool, result {
            let activeSession = (step2Resp["session"] as? String) ?? sessionStr
            SavedPasswordStore.lastPassword = password
            return RPC2Session(ip: ip, port: port, sessionId: activeSession, username: username)
        }

        let errorInfo = step2Resp["error"] as? [String: Any]
        let code = (errorInfo?["code"] as? Int) ?? -1
        if code == 268632069 || code == 268632068 {
            throw NSError(domain: "RPC2", code: code, userInfo: [NSLocalizedDescriptionKey: "Lỗi tài khoản hoặc mật khẩu. Vui lòng kiểm tra trạng thái thiết bị của bạn và thử lại."])
        }
        throw NSError(domain: "RPC2", code: code, userInfo: [NSLocalizedDescriptionKey: "Đăng nhập thiết bị thất bại (Mã \(code))."])
    }

    func modifyPassword(rpc: RPC2Session, oldPassword: String, newPassword: String) async throws {
        let url = URL(string: "http://\(rpc.ip):\(rpc.port)/RPC2")!
        let body: [String: Any] = [
            "method": "userManager.modifyPassword",
            "params": [
                "name": rpc.username,
                "password": newPassword,
                "passwordOld": oldPassword
            ],
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let resp = try await postJSON(url: url, body: body)
        guard (resp["result"] as? Bool) == true else {
            throw NSError(domain: "RPC2", code: -2, userInfo: [NSLocalizedDescriptionKey: "Thay đổi mật khẩu thất bại."])
        }
        SavedPasswordStore.lastPassword = newPassword
    }

    func syncTime(rpc: RPC2Session, date: Date, enableNTPPlus7: Bool = true) async throws {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        if enableNTPPlus7 {
            formatter.timeZone = TimeZone(secondsFromGMT: 7 * 3600)
        }
        let timeStr = formatter.string(from: date)

        let url = URL(string: "http://\(rpc.ip):\(rpc.port)/RPC2")!

        if enableNTPPlus7 {
            // 1. Đặt múi giờ UTC+07:00 (Index 20 trên chuẩn Dahua/Imou: Bangkok, Hanoi, Jakarta)
            let tzBody: [String: Any] = [
                "method": "configManager.setConfig",
                "params": [
                    "name": "Locales",
                    "table": [
                        "TimeZone": 20
                    ]
                ],
                "id": nextId(),
                "session": rpc.sessionId
            ]
            _ = try? await postJSON(url: url, body: tzBody)

            // 2. Bật đồng bộ NTP tự động
            let ntpBody: [String: Any] = [
                "method": "configManager.setConfig",
                "params": [
                    "name": "NTP",
                    "table": [
                        "Enable": true,
                        "Address": "pool.ntp.org",
                        "Port": 123,
                        "UpdatePeriod": 60,
                        "TimeZone": 20
                    ]
                ],
                "id": nextId(),
                "session": rpc.sessionId
            ]
            _ = try? await postJSON(url: url, body: ntpBody)
        }

        // 3. Đồng bộ thời gian ngay lập tức
        let body: [String: Any] = [
            "method": "global.setCurrentTime",
            "params": ["time": timeStr],
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let resp = try await postJSON(url: url, body: body)
        guard (resp["result"] as? Bool) == true else {
            throw NSError(domain: "RPC2", code: -3, userInfo: [NSLocalizedDescriptionKey: "Đồng bộ thời gian thất bại."])
        }
    }

    func reboot(rpc: RPC2Session) async throws {
        let url = URL(string: "http://\(rpc.ip):\(rpc.port)/RPC2")!
        let body: [String: Any] = [
            "method": "magicBox.reboot",
            "params": NSNull(),
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let resp = try await postJSON(url: url, body: body)
        guard (resp["result"] as? Bool) == true else {
            throw NSError(domain: "RPC2", code: -4, userInfo: [NSLocalizedDescriptionKey: "Khởi động lại thiết bị thất bại."])
        }
    }

    func resetSystem(rpc: RPC2Session) async throws {
        let url = URL(string: "http://\(rpc.ip):\(rpc.port)/RPC2")!
        let body: [String: Any] = [
            "method": "magicBox.resetSystem",
            "params": ["type": "All"],
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let resp = try await postJSON(url: url, body: body)
        if (resp["result"] as? Bool) == true { return }

        // Fallback configManager.restore
        let fallbackBody: [String: Any] = [
            "method": "configManager.restore",
            "params": ["name": "All"],
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let fallbackResp = try await postJSON(url: url, body: fallbackBody)
        guard (fallbackResp["result"] as? Bool) == true else {
            throw NSError(domain: "RPC2", code: -5, userInfo: [NSLocalizedDescriptionKey: "Đặt lại thiết bị thất bại."])
        }
    }

    func getChannelTitles(rpc: RPC2Session) async -> [ChannelInfo] {
        let url = URL(string: "http://\(rpc.ip):\(rpc.port)/RPC2")!
        let body: [String: Any] = [
            "method": "configManager.getConfig",
            "params": ["name": "ChannelTitle"],
            "id": nextId(),
            "session": rpc.sessionId
        ]
        guard let resp = try? await postJSON(url: url, body: body),
              let params = resp["params"] as? [String: Any],
              let table = params["table"] as? [[String: Any]] else {
            return [ChannelInfo(id: 0, name: "Camera 1", showName: true, resolution: "1920x1080", fps: 25, bitrate: 2048)]
        }

        return table.enumerated().map { idx, item in
            let name = (item["Name"] as? String) ?? "Kênh \(idx + 1)"
            return ChannelInfo(id: idx, name: name, showName: true, resolution: "1920x1080", fps: 25, bitrate: 2048)
        }
    }

    func setChannelTitle(rpc: RPC2Session, channelIndex: Int, name: String) async throws {
        let url = URL(string: "http://\(rpc.ip):\(rpc.port)/RPC2")!
        let body: [String: Any] = [
            "method": "configManager.setConfig",
            "params": [
                "name": "ChannelTitle",
                "table": [
                    ["Name": name]
                ],
                "options": ["channel": channelIndex]
            ],
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let resp = try await postJSON(url: url, body: body)
        guard (resp["result"] as? Bool) == true else {
            throw NSError(domain: "RPC2", code: -6, userInfo: [NSLocalizedDescriptionKey: "Lưu tên kênh thất bại."])
        }
    }

    func setNightVision(rpc: RPC2Session, mode: NightVisionMode) async throws {
        let url = URL(string: "http://\(rpc.ip):\(rpc.port)/RPC2")!
        let body: [String: Any] = [
            "method": "configManager.setConfig",
            "params": [
                "name": "Lighting",
                "table": [
                    ["Mode": mode.rawValue]
                ]
            ],
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let resp = try await postJSON(url: url, body: body)
        guard (resp["result"] as? Bool) == true else {
            throw NSError(domain: "RPC2", code: -7, userInfo: [NSLocalizedDescriptionKey: "Cấu hình tầm nhìn ban đêm thất bại."])
        }
    }

    func setPrivateTCP(rpc: RPC2Session, enabled: Bool) async throws {
        let url = URL(string: "http://\(rpc.ip):\(rpc.port)/RPC2")!
        let body: [String: Any] = [
            "method": "configManager.setConfig",
            "params": [
                "name": "PrivateProtocol",
                "table": ["Enable": enabled]
            ],
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let resp = try await postJSON(url: url, body: body)
        guard (resp["result"] as? Bool) == true else {
            throw NSError(domain: "RPC2", code: -8, userInfo: [NSLocalizedDescriptionKey: "Thao tác không hợp lệ hoặc thiết bị không hỗ trợ."])
        }
    }

    func uploadFirmware(rpc: RPC2Session, fileData: Data) async throws {
        let url = URL(string: "http://\(rpc.ip):\(rpc.port)/RPC2_Upload?session=\(rpc.sessionId)")!
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        req.httpBody = fileData
        req.timeoutInterval = 60

        let (_, response) = try await session.data(for: req)
        if let httpResp = response as? HTTPURLResponse, !(200...299).contains(httpResp.statusCode) {
            throw NSError(domain: "RPC2", code: httpResp.statusCode, userInfo: [NSLocalizedDescriptionKey: "Nâng cấp thiết bị thất bại (HTTP \(httpResp.statusCode))."])
        }
    }

    private func postJSON(url: URL, body: [String: Any]) async throws -> [String: Any] {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])

        let (data, _) = try await session.data(for: req)
        guard let obj = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
            throw NSError(domain: "RPC2", code: -99, userInfo: [NSLocalizedDescriptionKey: "Dữ liệu phản hồi không hợp lệ."])
        }
        return obj
    }
}
