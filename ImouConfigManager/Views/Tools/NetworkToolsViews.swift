import SwiftUI
import Darwin

// MARK: - 1. Quét IP (IP Scanner - giống IpScanScreen & IpScanningScreen)
struct IPScannerView: View {
    @State private var startIP: String = "\(NetworkInterfaceHelper.currentWiFiInfo().prefix).1"
    @State private var endIP: String = "\(NetworkInterfaceHelper.currentWiFiInfo().prefix).255"
    @State private var errorMsg: String?
    @State private var navigateToScan: Bool = false

    private var parsedRange: (prefix: String, start: Int, end: Int)? {
        guard NetworkInterfaceHelper.isValidIPv4(startIP),
              NetworkInterfaceHelper.isValidIPv4(endIP) else {
            return nil
        }
        let sParts = startIP.split(separator: ".").map(String.init)
        let eParts = endIP.split(separator: ".").map(String.init)
        guard sParts.count == 4, eParts.count == 4,
              sParts.prefix(3).elementsEqual(eParts.prefix(3)),
              let s = Int(sParts[3]), let e = Int(eParts[3]),
              s <= e else {
            return nil
        }
        return (sParts.prefix(3).joined(separator: "."), s, e)
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text("Trình quét IP")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                            .padding(.top, 8)

                        VStack(alignment: .leading, spacing: 14) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("IP bắt đầu")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(ImouTheme.c40TextPrimary)
                                IPSegmentInputView(ipAddress: $startIP)
                            }

                            VStack(alignment: .leading, spacing: 8) {
                                Text("IP kết thúc")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(ImouTheme.c40TextPrimary)
                                IPSegmentInputView(ipAddress: $endIP)
                            }
                        }
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))

                        Text("Mặc định quét toàn bộ dải 1 – 255 trên mạng LAN hiện tại. Các IP đang hoạt động sẽ sáng đèn màu xanh.")
                            .font(.system(size: 13))
                            .foregroundColor(ImouTheme.c41TextSecondary)

                        if let errorMsg {
                            Text(errorMsg)
                                .font(.system(size: 13))
                                .foregroundColor(ImouTheme.c30Error)
                        }
                    }
                    .padding(20)
                }
                .background(ImouTheme.c54Background)

                Button("Bắt đầu quét") {
                    guard parsedRange != nil else {
                        errorMsg = "Vui lòng nhập dải IP hợp lệ (cùng 3 cụm đầu và IP bắt đầu ≤ IP kết thúc)."
                        return
                    }
                    errorMsg = nil
                    navigateToScan = true
                }
                .buttonStyle(ImouPrimaryButtonStyle())
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
                .background(Color.white)
            }

            NavigationLink(
                destination: Group {
                    if let range = parsedRange {
                        IPScanningResultView(
                            prefix: range.prefix,
                            startOctet: range.start,
                            endOctet: range.end
                        )
                    }
                },
                isActive: $navigateToScan
            ) { EmptyView() }
        }
        .navigationTitle("Quét IP")
        .navigationBarTitleDisplayMode(.inline)
    }
}

enum ScannedDeviceKind: String {
    case imou = "Imou"
    case dahua = "Dahua"
    case router = "Router"
    case other = "Thiết bị"

    var iconName: String {
        switch self {
        case .imou: return "video.fill"
        case .dahua: return "web.camera.fill"
        case .router: return "wifi.router.fill"
        case .other: return "desktopcomputer"
        }
    }

    var tintColor: Color {
        switch self {
        case .imou: return ImouTheme.imouOrange
        case .dahua: return ImouTheme.primaryBlue
        case .router: return Color(hex: 0x8B5CF6)
        case .other: return Color(hex: 0x13C69A)
        }
    }

    var bgColor: Color {
        tintColor.opacity(0.12)
    }
}

final class IPGridScannerController: ObservableObject {
    @Published var occupiedOctets: Set<Int> = []
    @Published var deviceKinds: [Int: ScannedDeviceKind] = [:]
    @Published var discoveredDevices: [Int: LANDevice] = [:]
    @Published var scannedCount: Int = 0
    @Published var isScanning: Bool = false

    private let lock = NSLock()
    private var cancelled = false

    func start(prefix: String, startOctet: Int, endOctet: Int) {
        stop()
        DispatchQueue.main.async {
            self.occupiedOctets = []
            self.deviceKinds = [:]
            self.discoveredDevices = [:]
            self.scannedCount = 0
            self.isScanning = true
        }
        lock.lock()
        cancelled = false
        lock.unlock()

        let totalRange = Array(startOctet...endOctet)
        let queue = DispatchQueue(label: "com.imouconfig.ipscan", attributes: .concurrent)
        let semaphore = DispatchSemaphore(value: 32)
        let group = DispatchGroup()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }

            // 1. Gửi broadcast DHIP 37810 song song để nhận diện ngay Imou / Dahua
            self.probeDhipBroadcast(prefix: prefix)

            // 2. Quét từng IP trên toàn dải bằng TCP non-blocking + phân loại Router/Camera/Other
            for octet in totalRange {
                self.lock.lock()
                let isCancelled = self.cancelled
                self.lock.unlock()
                if isCancelled { break }

                semaphore.wait()
                group.enter()
                queue.async {
                    defer {
                        semaphore.signal()
                        group.leave()
                    }
                    self.lock.lock()
                    let aborted = self.cancelled
                    self.lock.unlock()
                    if aborted { return }

                    let ip = "\(prefix).\(octet)"
                    let alive = Self.isHostAliveFast(ip: ip)

                    if alive {
                        // Thử hỏi DHIP unicast nếu chưa có thông tin camera tại octet này
                        var foundDev: LANDevice? = nil
                        if Self.tcpProbeAlive(ip: ip, port: 37777, timeoutMs: 150) || Self.tcpProbeAlive(ip: ip, port: 80, timeoutMs: 150) {
                            foundDev = DHDiscoverService.probeSingleDevice(ip: ip, timeoutSec: 0.45)
                        }

                        let detectedKind: ScannedDeviceKind
                        if let dev = foundDev {
                            detectedKind = (dev.brand == .imou) ? .imou : .dahua
                        } else if Self.isLikelyRouter(ip: ip, octet: octet) {
                            detectedKind = .router
                        } else {
                            detectedKind = .other
                        }

                        DispatchQueue.main.async {
                            self.scannedCount += 1
                            self.occupiedOctets.insert(octet)
                            if let dev = foundDev {
                                self.discoveredDevices[octet] = dev
                                self.deviceKinds[octet] = (dev.brand == .imou) ? .imou : .dahua
                            } else if self.deviceKinds[octet] == nil {
                                self.deviceKinds[octet] = detectedKind
                            }
                        }
                    } else {
                        DispatchQueue.main.async {
                            self.scannedCount += 1
                        }
                    }
                }
            }

            group.wait()
            DispatchQueue.main.async {
                self.isScanning = false
            }
        }
    }

    func stop() {
        lock.lock()
        cancelled = true
        lock.unlock()
        DispatchQueue.main.async {
            self.isScanning = false
        }
    }

    private func probeDhipBroadcast(prefix: String) {
        let sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard sock >= 0 else { return }
        defer { close(sock) }

        var yes: Int32 = 1
        setsockopt(sock, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout<Int32>.size))
        var tv = timeval(tv_sec: 0, tv_usec: 350_000)
        setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        let pkt = DHDiscoverService.buildDhipSearchPacket()
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = UInt16(37810).bigEndian
        inet_pton(AF_INET, "\(prefix).255", &addr.sin_addr)

        pkt.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            _ = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { ptr in
                    sendto(sock, base, pkt.count, 0, ptr, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }

        let localInfo = NetworkInterfaceHelper.currentWiFiInfo()
        var buf = [UInt8](repeating: 0, count: 4096)
        let deadline = Date().addingTimeInterval(1.2)
        while Date() < deadline {
            var sender = sockaddr_in()
            var len = socklen_t(MemoryLayout<sockaddr_in>.size)
            let n = withUnsafeMutablePointer(to: &sender) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { ptr in
                    recvfrom(sock, &buf, buf.count, 0, ptr, &len)
                }
            }
            if n > 32 {
                let data = Data(buf[0..<n])
                let senderIp = String(cString: inet_ntoa(sender.sin_addr))
                let parsed = DHDiscoverService.parseDevice(data: data, senderIp: senderIp, localSubnet: localInfo)
                let targetIp = parsed?.ip ?? senderIp
                let parts = targetIp.split(separator: ".")
                if parts.count == 4,
                   parts.prefix(3).joined(separator: ".") == prefix,
                   let oct = Int(parts[3]) {
                    DispatchQueue.main.async {
                        self.occupiedOctets.insert(oct)
                        if let dev = parsed {
                            self.discoveredDevices[oct] = dev
                            self.deviceKinds[oct] = (dev.brand == .imou) ? .imou : .dahua
                        }
                    }
                }
            }
        }
    }

    private static func isLikelyRouter(ip: String, octet: Int) -> Bool {
        if octet == 1 || octet == 254 {
            return true
        }
        return tcpProbeAlive(ip: ip, port: 53, timeoutMs: 140)
    }

    /// Kiểm tra host online cực nhanh: Port mở HOẶC thiết bị trả về TCP RST (ECONNREFUSED)
    private static func isHostAliveFast(ip: String) -> Bool {
        let ports: [UInt16] = [80, 37777, 443, 554]
        for port in ports {
            if tcpProbeAlive(ip: ip, port: port, timeoutMs: 220) {
                return true
            }
        }
        return false
    }

    private static func tcpProbeAlive(ip: String, port: UInt16, timeoutMs: Int32) -> Bool {
        let sock = socket(AF_INET, SOCK_STREAM, 0)
        guard sock >= 0 else { return false }
        defer { close(sock) }

        let flags = fcntl(sock, F_GETFL, 0)
        _ = fcntl(sock, F_SETFL, flags | O_NONBLOCK)

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        guard inet_pton(AF_INET, ip, &addr.sin_addr) == 1 else {
            return false
        }

        let res = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }

        if res == 0 { return true }
        if errno == ECONNREFUSED { return true }
        if errno != EINPROGRESS { return false }

        var pfd = pollfd(fd: sock, events: Int16(POLLOUT), revents: 0)
        let pollRes = poll(&pfd, 1, timeoutMs)
        if pollRes <= 0 { return false }

        var soError: Int32 = 0
        var len = socklen_t(MemoryLayout<Int32>.size)
        getsockopt(sock, SOL_SOCKET, SO_ERROR, &soError, &len)
        return soError == 0 || soError == ECONNREFUSED
    }
}

struct ScannedHostDetailSheet: View {
    let ip: String
    let kind: ScannedDeviceKind
    let initialDevice: LANDevice?

    @Environment(\.dismiss) private var dismiss
    @State private var device: LANDevice?
    @State private var isProbing: Bool = false

    var body: some View {
        NavigationView {
            List {
                Section("Trạng thái") {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10)
                                .fill(kind.bgColor)
                                .frame(width: 44, height: 44)
                            Image(systemName: kind.iconName)
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundColor(kind.tintColor)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(ip)
                                .font(.system(size: 17, weight: .bold))
                                .foregroundColor(ImouTheme.c40TextPrimary)
                            Text("Loại thiết bị: \(kind.rawValue)")
                                .font(.system(size: 13))
                                .foregroundColor(kind.tintColor)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if isProbing {
                    Section("Đang lấy thông số camera…") {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Đang truy vấn Tên, SN, MAC qua DHIP…")
                                .font(.system(size: 14))
                                .foregroundColor(ImouTheme.c41TextSecondary)
                        }
                    }
                } else if let dev = device {
                    Section("Thông số thiết bị \(dev.brand.rawValue)") {
                        detailRow("Tên thiết bị", dev.displayName)
                        detailRow("Hãng", dev.brand.rawValue)
                        detailRow("Số seri (SN)", dev.serialNo)
                        detailRow("Địa chỉ MAC", dev.mac.isEmpty ? "—" : dev.mac)
                        detailRow("Địa chỉ IP", dev.ip)
                        detailRow("Trạng thái", dev.isInitialized ? "Đã khởi tạo" : "Chưa khởi tạo")
                        if !dev.version.isEmpty {
                            detailRow("Phiên bản", dev.version)
                        }
                    }
                } else if kind == .imou || kind == .dahua {
                    Section {
                        Text("Không nhận được phản hồi thông số chi tiết từ thiết bị này.")
                            .font(.system(size: 14))
                            .foregroundColor(ImouTheme.c41TextSecondary)
                    }
                }
            }
            .navigationTitle("Chi tiết IP")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .onAppear {
                device = initialDevice
                if device == nil && (kind == .imou || kind == .dahua) {
                    isProbing = true
                    Task.detached(priority: .userInitiated) {
                        let fetched = DHDiscoverService.probeSingleDevice(ip: ip, timeoutSec: 1.5)
                        await MainActor.run {
                            self.device = fetched
                            self.isProbing = false
                        }
                    }
                }
            }
        }
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .foregroundColor(ImouTheme.c41TextSecondary)
            Spacer()
            Text(value)
                .foregroundColor(ImouTheme.c40TextPrimary)
                .fontWeight(.medium)
                .textSelection(.enabled)
        }
        .font(.system(size: 14))
    }
}

struct IPScanningResultView: View {
    let prefix: String
    let startOctet: Int
    let endOctet: Int

    @StateObject private var controller = IPGridScannerController()
    @State private var hideOffline: Bool = false
    @State private var inspectedOctet: Int?

    private var allOctets: [Int] { Array(startOctet...endOctet) }
    private var displayedOctets: [Int] {
        hideOffline ? allOctets.filter { controller.occupiedOctets.contains($0) } : allOctets
    }
    private var occupiedCount: Int { controller.occupiedOctets.count }
    private var freeCount: Int { max(0, allOctets.count - occupiedCount) }

    private let occupiedColor = Color(hex: 0x13C69A)
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                // Panel thống kê giống statusPanel trong IpScanningScreen
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(occupiedCount)")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(occupiedColor)
                        Text("IP đã dùng")
                            .font(.system(size: 14))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Rectangle()
                        .fill(ImouTheme.dividerColor)
                        .frame(width: 0.5, height: 40)
                        .padding(.horizontal, 14)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(freeCount)")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                        Text("IP khả dụng")
                            .font(.system(size: 14))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))

                if controller.isScanning {
                    HStack(spacing: 10) {
                        ProgressView(value: Double(controller.scannedCount), total: Double(max(1, allOctets.count)))
                            .tint(occupiedColor)
                        Text("\(min(controller.scannedCount, allOctets.count))/\(allOctets.count)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(ImouTheme.c41TextSecondary)
                    }
                    .padding(.horizontal, 4)
                }

                // Chú thích Icon (Imou / Dahua / Router / Khác)
                HStack(spacing: 14) {
                    legendItem(.imou)
                    legendItem(.dahua)
                    legendItem(.router)
                    legendItem(.other)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))

                // Bảng lưới 7 cột hiển thị đủ 255 ô + nút Ẩn IP offline
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Text("\(prefix).X")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(ImouTheme.c40TextPrimary)

                        Spacer()

                        Button {
                            hideOffline.toggle()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: hideOffline ? "eye.slash.fill" : "eye.fill")
                                    .font(.system(size: 11))
                                Text(hideOffline ? "Hiện tất cả" : "Ẩn IP offline")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundColor(hideOffline ? .white : ImouTheme.primaryBlue)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Capsule().fill(hideOffline ? ImouTheme.primaryBlue : ImouTheme.primaryBlue.opacity(0.12))
                            )
                        }

                        if !controller.isScanning {
                            Button("Quét lại") {
                                controller.start(prefix: prefix, startOctet: startOctet, endOctet: endOctet)
                            }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(occupiedColor)
                        }
                    }

                    if displayedOctets.isEmpty {
                        Text("Chưa có IP nào đang hoạt động.")
                            .font(.system(size: 13))
                            .foregroundColor(ImouTheme.c41TextSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 20)
                    } else {
                        LazyVGrid(columns: columns, spacing: 6) {
                            ForEach(displayedOctets, id: \.self) { octet in
                                let isOccupied = controller.occupiedOctets.contains(octet)
                                let kind = controller.deviceKinds[octet] ?? .other
                                Button {
                                    if isOccupied {
                                        inspectedOctet = octet
                                    }
                                } label: {
                                    VStack(spacing: 2) {
                                        if isOccupied {
                                            Image(systemName: kind.iconName)
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundColor(kind.tintColor)
                                        }
                                        Text("\(octet)")
                                            .font(.system(size: 12, weight: isOccupied ? .bold : .medium))
                                            .foregroundColor(isOccupied ? kind.tintColor : ImouTheme.c41TextSecondary)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(isOccupied ? kind.bgColor : ImouTheme.c54Background)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6)
                                            .stroke(isOccupied ? kind.tintColor : ImouTheme.c54Background, lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(15)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
        .background(ImouTheme.c54Background.ignoresSafeArea())
        .navigationTitle(controller.isScanning ? "Đang quét…" : "Kết quả quét IP")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            controller.start(prefix: prefix, startOctet: startOctet, endOctet: endOctet)
        }
        .onDisappear {
            controller.stop()
        }
        .sheet(isPresented: Binding(
            get: { inspectedOctet != nil },
            set: { if !$0 { inspectedOctet = nil } }
        )) {
            if let oct = inspectedOctet {
                ScannedHostDetailSheet(
                    ip: "\(prefix).\(oct)",
                    kind: controller.deviceKinds[oct] ?? .other,
                    initialDevice: controller.discoveredDevices[oct]
                )
            }
        }
    }

    private func legendItem(_ kind: ScannedDeviceKind) -> some View {
        HStack(spacing: 4) {
            Image(systemName: kind.iconName)
                .font(.system(size: 11))
                .foregroundColor(kind.tintColor)
            Text(kind.rawValue)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(ImouTheme.c40TextPrimary)
        }
    }
}

// MARK: - 2. Công cụ tính công suất (Capacity Calculator)
struct CapacityCalculatorView: View {
    @State private var channelCount: Int = 4
    @State private var resolutionIndex: Int = 1 // 1080P
    @State private var codecIndex: Int = 1 // H.265
    @State private var bitrateKbps: Double = 2048
    @State private var days: Int = 7
    @State private var hoursPerDay: Int = 24

    private let resolutions = ["720P (1MP)", "1080P (2MP)", "3MP / 4MP (2K)", "5MP", "8MP (4K)"]
    private let defaultBitrates: [Double] = [1024, 2048, 3072, 4096, 6144]
    private let codecs = ["H.264", "H.265", "Smart H.265"]
    private let codecFactors: [Double] = [1.0, 0.65, 0.5]

    private var effectiveBitrateKbps: Double {
        bitrateKbps * codecFactors[codecIndex]
    }

    private var totalGigabytes: Double {
        // (kbps / 8) KB/s * 3600 * hoursPerDay * days * channels / 1024 / 1024
        let kbPerSecond = effectiveBitrateKbps / 8.0
        let totalSeconds = Double(hoursPerDay) * 3600.0 * Double(days)
        let totalKB = kbPerSecond * totalSeconds * Double(channelCount)
        return totalKB / (1024.0 * 1024.0)
    }

    private var totalTerabytes: Double {
        totalGigabytes / 1024.0
    }

    var body: some View {
        Form {
            Section("Kết quả ước tính") {
                VStack(spacing: 8) {
                    Text(totalTerabytes >= 1.0
                         ? String(format: "%.2f TB", totalTerabytes)
                         : String(format: "%.1f GB", totalGigabytes))
                        .font(.system(size: 34, weight: .bold))
                        .foregroundColor(ImouTheme.imouOrange)

                    Text("Tổng dung lượng lưu trữ cần thiết (\(channelCount) kênh • \(days) ngày)")
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.c41TextSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }

            Section("Thông số camera") {
                Stepper("Số kênh: \(channelCount)", value: $channelCount, in: 1...64)

                Picker("Độ phân giải", selection: $resolutionIndex) {
                    ForEach(0..<resolutions.count, id: \.self) { i in
                        Text(resolutions[i]).tag(i)
                    }
                }
                .onChange(of: resolutionIndex) { idx in
                    bitrateKbps = defaultBitrates[idx]
                }

                Picker("Chuẩn nén", selection: $codecIndex) {
                    ForEach(0..<codecs.count, id: \.self) { i in
                        Text(codecs[i]).tag(i)
                    }
                }

                VStack(alignment: .leading) {
                    HStack {
                        Text("Tốc độ bit (kb/s)")
                        Spacer()
                        Text("\(Int(bitrateKbps)) kbps")
                            .foregroundColor(ImouTheme.primaryBlue)
                    }
                    Slider(value: $bitrateKbps, in: 256...16384, step: 128)
                        .tint(ImouTheme.imouOrange)
                }
            }

            Section("Thời gian lưu trữ") {
                Stepper("Số ngày lưu trữ: \(days) ngày", value: $days, in: 1...365)
                Stepper("Số giờ ghi hình / ngày: \(hoursPerDay) giờ", value: $hoursPerDay, in: 1...24)
            }
        }
        .navigationTitle("Công cụ tính công suất")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 3. Công cụ tính toán mạng con IP (Subnet Calculator)
struct SubnetCalculatorView: View {
    @State private var ipInput: String = NetworkInterfaceHelper.currentWiFiInfo().ipAddress
    @State private var cidr: Int = 24

    private var maskInt: UInt32 {
        cidr == 0 ? 0 : (0xFFFFFFFF << (32 - cidr))
    }

    private var maskString: String {
        NetworkInterfaceHelper.uint32ToIPv4(maskInt)
    }

    private var wildcardString: String {
        NetworkInterfaceHelper.uint32ToIPv4(~maskInt)
    }

    private var networkString: String {
        guard let ip = NetworkInterfaceHelper.ipv4ToUInt32(ipInput) else { return "—" }
        return NetworkInterfaceHelper.uint32ToIPv4(ip & maskInt)
    }

    private var broadcastString: String {
        guard let ip = NetworkInterfaceHelper.ipv4ToUInt32(ipInput) else { return "—" }
        return NetworkInterfaceHelper.uint32ToIPv4((ip & maskInt) | (~maskInt))
    }

    private var firstHost: String {
        guard let ip = NetworkInterfaceHelper.ipv4ToUInt32(ipInput), cidr < 31 else { return "—" }
        return NetworkInterfaceHelper.uint32ToIPv4((ip & maskInt) + 1)
    }

    private var lastHost: String {
        guard let ip = NetworkInterfaceHelper.ipv4ToUInt32(ipInput), cidr < 31 else { return "—" }
        return NetworkInterfaceHelper.uint32ToIPv4(((ip & maskInt) | (~maskInt)) - 1)
    }

    private var usableHosts: String {
        if cidr >= 31 { return cidr == 32 ? "1" : "2" }
        let count = (UInt64(1) << (32 - cidr)) - 2
        return "\(count)"
    }

    var body: some View {
        Form {
            Section("Đầu vào") {
                HStack {
                    Text("Địa chỉ IP")
                    Spacer()
                    IPSegmentInputView(ipAddress: $ipInput)
                }
                Stepper("CIDR: /\(cidr)", value: $cidr, in: 8...32)
            }

            Section("Kết quả mạng con") {
                resultRow("Mặt nạ mạng", maskString)
                resultRow("Địa chỉ mạng (Network)", networkString)
                resultRow("Địa chỉ Broadcast", broadcastString)
                resultRow("Host khả dụng đầu", firstHost)
                resultRow("Host khả dụng cuối", lastHost)
                resultRow("Số lượng Host khả dụng", usableHosts)
                resultRow("Wildcard Mask", wildcardString)
            }
        }
        .navigationTitle("Công cụ tính toán mạng con IP")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func resultRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .foregroundColor(ImouTheme.c41TextSecondary)
            Spacer()
            Text(value)
                .fontWeight(.medium)
                .foregroundColor(ImouTheme.c40TextPrimary)
                .textSelection(.enabled)
        }
        .font(.system(size: 14))
    }
}

// MARK: - 4. Ping Tool
struct PingToolView: View {
    @State private var hostInput: String = "192.168.1.1"
    @State private var portInput: Int = 80
    @State private var pingCount: Int = 4
    @State private var isRunning: Bool = false
    @State private var logs: [String] = []
    @State private var latencies: [Double] = []
    @State private var failedCount: Int = 0
    @State private var pingTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 12) {
                HStack {
                    Text("Địa chỉ IP / Host")
                        .font(.system(size: 14, weight: .medium))
                    Spacer()
                    TextField("192.168.1.1", text: $hostInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .multilineTextAlignment(.trailing)
                        .frame(width: 170)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 8).fill(ImouTheme.c54Background))
                }

                HStack {
                    Stepper("Số gói: \(pingCount)", value: $pingCount, in: 1...20)
                }

                Button(isRunning ? "Dừng Ping" : "Bắt đầu Ping") {
                    if isRunning {
                        stopPing()
                    } else {
                        startPing()
                    }
                }
                .buttonStyle(ImouPrimaryButtonStyle())
            }
            .padding(16)
            .background(Color.white)

            if !latencies.isEmpty || failedCount > 0 {
                HStack(spacing: 12) {
                    statBox("Min", String(format: "%.1f ms", latencies.min() ?? 0))
                    statBox("Avg", String(format: "%.1f ms", latencies.isEmpty ? 0 : latencies.reduce(0, +) / Double(latencies.count)))
                    statBox("Max", String(format: "%.1f ms", latencies.max() ?? 0))
                    statBox("Mất gói", "\(failedCount)/\(latencies.count + failedCount)")
                }
                .padding(.horizontal, 16)
            }

            List(logs, id: \.self) { line in
                Text(line)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundColor(line.contains("Timeout") ? ImouTheme.c30Error : ImouTheme.c40TextPrimary)
            }
            .listStyle(.plain)
        }
        .background(ImouTheme.c54Background)
        .navigationTitle("Ping")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { stopPing() }
    }

    private func statBox(_ title: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.system(size: 11))
                .foregroundColor(ImouTheme.c41TextSecondary)
            Text(value)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(ImouTheme.c40TextPrimary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
    }

    private func startPing() {
        stopPing()
        logs = []
        latencies = []
        failedCount = 0
        isRunning = true

        let target = hostInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let count = pingCount
        let port = UInt16(portInput)

        pingTask = Task.detached(priority: .userInitiated) {
            for seq in 1...count {
                if Task.isCancelled { break }
                let start = Date()
                let ok = tcpConnect(ip: target, port: port, timeoutMs: 1500)
                let ms = Date().timeIntervalSince(start) * 1000.0
                await MainActor.run {
                    if ok {
                        latencies.append(ms)
                        logs.append(String(format: "#%d %@:%d — %.1f ms", seq, target, port, ms))
                    } else {
                        failedCount += 1
                        logs.append("#\(seq) \(target):\(port) — Timeout")
                    }
                }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
            await MainActor.run { isRunning = false }
        }
    }

    private func stopPing() {
        pingTask?.cancel()
        pingTask = nil
        isRunning = false
    }
}

// MARK: - 5. Mạng WiFi (Wi-Fi Check)
struct WifiCheckView: View {
    @State private var localInfo = NetworkInterfaceHelper.currentWiFiInfo()
    @State private var isTesting: Bool = false
    @State private var pingMs: Double?
    @State private var downloadMbps: Double?
    @State private var uploadMbps: Double?
    @State private var qualityText: String = "Nhấn kiểm tra để đánh giá chất lượng mạng Wi-Fi."

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 10) {
                    Image(systemName: "wifi")
                        .font(.system(size: 46))
                        .foregroundColor(ImouTheme.primaryBlue)

                    Text("IP hiện tại: \(localInfo.ipAddress)")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(ImouTheme.c40TextPrimary)

                    Text("Mặt nạ mạng: \(localInfo.subnetMask)")
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.c41TextSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(20)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))

                HStack(spacing: 12) {
                    metricCard("Ping", pingMs.map { String(format: "%.0f ms", $0) } ?? "—")
                    metricCard("Tải về", downloadMbps.map { String(format: "%.1f Mbps", $0) } ?? "—")
                    metricCard("Tải lên", uploadMbps.map { String(format: "%.1f Mbps", $0) } ?? "—")
                }

                Text(qualityText)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(ImouTheme.c40TextPrimary)
                    .multilineTextAlignment(.center)
                    .padding(16)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))

                Button(isTesting ? "Đang kiểm tra…" : "Bắt đầu kiểm tra") {
                    runWifiTest()
                }
                .buttonStyle(ImouPrimaryButtonStyle(isEnabled: !isTesting))
                .disabled(isTesting)
            }
            .padding(16)
        }
        .background(ImouTheme.c54Background.ignoresSafeArea())
        .navigationTitle("Mạng WiFi")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func metricCard(_ title: String, _ value: String) -> some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.system(size: 12))
                .foregroundColor(ImouTheme.c41TextSecondary)
            Text(value)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(ImouTheme.primaryBlue)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
    }

    private func runWifiTest() {
        localInfo = NetworkInterfaceHelper.currentWiFiInfo()
        isTesting = true
        qualityText = "Việc kiểm tra đang diễn ra, vui lòng kiên nhẫn chờ đợi…"

        Task.detached(priority: .userInitiated) {
            // 1. Đo Ping tới gateway hoặc 1.1.1.1
            let gatewayIP = "\(localInfo.prefix).1"
            let t0 = Date()
            _ = tcpConnect(ip: gatewayIP, port: 80, timeoutMs: 1200)
            let rtt = Date().timeIntervalSince(t0) * 1000.0
            await MainActor.run { pingMs = rtt }

            // 2. Đo tốc độ tải về nhanh
            var dlSpeed = 0.0
            if let url = URL(string: "https://speed.cloudflare.com/__down?bytes=2000000") {
                let start = Date()
                if let (data, _) = try? await URLSession.shared.data(from: url) {
                    let elapsed = max(0.05, Date().timeIntervalSince(start))
                    dlSpeed = (Double(data.count) * 8.0) / elapsed / 1_000_000.0
                }
            }

            // 3. Đo tốc độ tải lên nhanh
            var ulSpeed = 0.0
            if let url = URL(string: "https://speed.cloudflare.com/__up") {
                var req = URLRequest(url: url)
                req.httpMethod = "POST"
                let payload = Data(repeating: 0x55, count: 512_000)
                let start = Date()
                if let (_, resp) = try? await URLSession.shared.upload(for: req, from: payload),
                   (resp as? HTTPURLResponse)?.statusCode == 200 {
                    let elapsed = max(0.05, Date().timeIntervalSince(start))
                    ulSpeed = (Double(payload.count) * 8.0) / elapsed / 1_000_000.0
                }
            }

            await MainActor.run {
                downloadMbps = dlSpeed
                uploadMbps = ulSpeed
                isTesting = false
                if dlSpeed >= 15 && rtt < 60 {
                    qualityText = "Mạng Wi-Fi ổn định, phù hợp để lắp đặt và xem camera mượt mà."
                } else if dlSpeed > 0 {
                    qualityText = "Mạng yếu, khuyến nghị tối ưu hóa mạng hoặc di chuyển đến gần bộ định tuyến hơn."
                } else {
                    qualityText = "Không có kết nối Internet, chỉ hoạt động trong mạng LAN cục bộ."
                }
            }
        }
    }
}

// MARK: - Helper TCP Connect Non-blocking
func tcpConnect(ip: String, port: UInt16, timeoutMs: Int32) -> Bool {
    let sock = socket(AF_INET, SOCK_STREAM, 0)
    guard sock >= 0 else { return false }
    defer { close(sock) }

    let flags = fcntl(sock, F_GETFL, 0)
    _ = fcntl(sock, F_SETFL, flags | O_NONBLOCK)

    var addr = sockaddr_in()
    addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_port = port.bigEndian
    guard inet_pton(AF_INET, ip, &addr.sin_addr) == 1 else {
        return false
    }

    let res = withUnsafePointer(to: &addr) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            connect(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
        }
    }

    if res == 0 { return true }
    if errno != EINPROGRESS { return false }

    var pfd = pollfd(fd: sock, events: Int16(POLLOUT), revents: 0)
    let pollRes = poll(&pfd, 1, timeoutMs)
    if pollRes <= 0 { return false }

    var soError: Int32 = 0
    var len = socklen_t(MemoryLayout<Int32>.size)
    getsockopt(sock, SOL_SOCKET, SO_ERROR, &soError, &len)
    return soError == 0
}
