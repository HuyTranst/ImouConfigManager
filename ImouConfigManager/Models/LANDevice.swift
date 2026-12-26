import Foundation

enum DeviceBrand: String, Codable {
    case imou = "Imou"
    case dahua = "Dahua"
}

struct LANDevice: Identifiable, Hashable {
    let id: String // "\(ip)_\(serialNo)" để tránh trùng SN làm mất thiết bị
    var brand: DeviceBrand
    var ip: String
    var subnetMask: String
    var gateway: String
    var dhcpEnabled: Bool
    var mac: String
    var serialNo: String
    var deviceType: String
    var machineName: String
    var deviceClass: String
    var version: String
    var httpPort: Int
    var tcpPort: Int
    var isInitialized: Bool
    var initVal: Int
    var channelCount: Int
    var ipConflict: Bool = false
    var isSameSubnet: Bool = true

    var displayName: String {
        if !deviceType.isEmpty { return deviceType }
        if !machineName.isEmpty { return machineName }
        return "\(brand.rawValue) Camera"
    }
}

enum DeviceOperationType: String, CaseIterable, Identifiable {
    case initialize = "INITIALIZE"
    case modifyIP = "MODIFY_IP"
    case modifyPassword = "MODIFY_PASSWORD"
    case syncTime = "SYNC_TIME"
    case restart = "RESTART"
    case reset = "RESET"
    case upgrade = "UPGRADE"
    case deviceDetail = "DEVICE_DETAIL"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .initialize: return "Khởi tạo"
        case .modifyIP: return "Sửa đổi IP"
        case .modifyPassword: return "Thay đổi mật khẩu"
        case .syncTime: return "Đồng bộ thời gian"
        case .restart: return "Khởi động lại thiết bị"
        case .reset: return "Đặt lại thiết bị"
        case .upgrade: return "Nâng cấp thiết bị"
        case .deviceDetail: return "Chi tiết thiết bị"
        }
    }
}

enum DeviceFunctionType: String, CaseIterable, Identifiable {
    case ipScan = "IP_SCAN"
    case capacityCalculation = "CAPACITY_CALCULATION"
    case subnetCalculation = "SUBNET_CALCULATION"
    case ping = "PING"
    case wifiDetection = "WIFI_DETECTION"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ipScan: return "Quét IP"
        case .capacityCalculation: return "Công cụ tính công suất"
        case .subnetCalculation: return "Công cụ tính toán mạng con IP"
        case .ping: return "Ping"
        case .wifiDetection: return "Mạng WiFi"
        }
    }
}

enum BatchItemState: Equatable {
    case pending
    case running
    case success(String?)
    case failed(String)
}

struct BatchResultItem: Identifiable {
    let id: String
    let device: LANDevice
    var state: BatchItemState
}

enum NightVisionMode: String, CaseIterable, Identifiable {
    case smart = "Smart"
    case fullColor = "FullColor"
    case infrared = "Infrared"
    case off = "Off"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smart: return "Tầm nhìn ban đêm thông minh"
        case .fullColor: return "Tầm nhìn ban đêm có màu"
        case .infrared: return "Tầm nhìn ban đêm hồng ngoại"
        case .off: return "Tắt"
        }
    }

    var descriptionText: String {
        switch self {
        case .smart:
            return "Đèn hồng ngoại (IR) tự động bật trong điều kiện ánh sáng yếu và chế độ xem trực tiếp hiển thị ở màu đen trắng. Khi camera phát hiện đối tượng, đèn chiếu được kích hoạt và các bản ghi hiển thị màu."
        case .fullColor:
            return "Đèn chiếu tự động bật trong điều kiện ánh sáng yếu và chế độ xem trực tiếp hiển thị màu."
        case .infrared:
            return "Đèn hồng ngoại (IR) tự động bật trong điều kiện ánh sáng yếu và chế độ xem trực tiếp hiển thị dưới dạng đơn sắc."
        case .off:
            return "Cả đèn hồng ngoại (IR) và đèn chiếu sẽ tắt. Chất lượng xem trực tiếp phụ thuộc vào ánh sáng xung quanh."
        }
    }
}

struct ChannelInfo: Identifiable {
    let id: Int
    var name: String
    var showName: Bool
    var resolution: String
    var fps: Int
    var bitrate: Int
}
