import SwiftUI
import Darwin

// MARK: - 1. Quét IP (IP Scanner)
struct IPScanHost: Identifiable {
    let id = UUID()
    let ip: String
    let openPorts: [Int]
    let latencyMs: Int
}

struct IPScannerView: View {
    @State private var prefix: String = NetworkInterfaceHelper.currentWiFiInfo().prefix
    @State private var startHost: Int = 1
    @State private var endHost: Int = 254
    @State private var isScanning: Bool = false
    @State private var progress: Double = 0
    @State private var results: [IPScanHost] = []
    @State private var scanTask: Task<Void, Never>?

    private let checkPorts = [80, 37777, 554, 443]

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                HStack {
                    Text("Dải mạng (Prefix)")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(ImouTheme.c40TextPrimary)
                    Spacer()
                    TextField("192.168.1", text: $prefix)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 140)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 8).fill(ImouTheme.c54Background))
                }

                HStack {
                    Text("Từ .\(startHost) đến .\(endHost)")
                        .font(.system(size: 14))
                        .foregroundColor(ImouTheme.c41TextSecondary)
                    Spacer()
                    Button(isScanning ? "Dừng quét" : "Bắt đầu quét") {
                        if isScanning {
                            stopScan()
                        } else {
                            startScan()
                        }
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 18)
                    .frame(height: 36)
                    .background(Capsule().fill(isScanning ? ImouTheme.c30Error : ImouTheme.imouOrange))
                }

                if isScanning {
                    ProgressView(value: progress)
                        .tint(ImouTheme.imouOrange)
                }
            }
            .padding(16)
            .background(Color.white)

            List(results) { host in
                HStack {
                    Image(systemName: "desktopcomputer")
                        .foregroundColor(ImouTheme.primaryBlue)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(host.ip)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                        Text("Cổng mở: \(host.openPorts.map(String.init).joined(separator: ", "))")
                            .font(.system(size: 12))
                            .foregroundColor(ImouTheme.c41TextSecondary)
                    }
                    Spacer()
                    Text("\(host.latencyMs) ms")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(ImouTheme.successGreen)
                }
                .padding(.vertical, 4)
            }
            .listStyle(.plain)
        }
        .background(ImouTheme.c54Background)
        .navigationTitle("Quét IP")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { stopScan() }
    }

    private func startScan() {
        stopScan()
        results = []
        progress = 0
        isScanning = true
        let targetPrefix = prefix
        let s = max(1, min(254, startHost))
        let e = max(s, min(254, endHost))
        let total = Double(e - s + 1)

        scanTask = Task.detached(priority: .userInitiated) {
            var completed = 0
            await withTaskGroup(of: IPScanHost?.self) { group in
                for host in s...e {
                    if Task.isCancelled { break }
                    let ip = "\(targetPrefix).\(host)"
                    group.addTask {
                        await probeHost(ip: ip, ports: checkPorts)
                    }
                    if host % 24 == 0 {
                        for await item in group {
                            completed += 1
                            if let item {
                                await MainActor.run { results.append(item) }
                            }
                            await MainActor.run { progress = Double(completed) / total }
                        }
                    }
                }
                for await item in group {
                    completed += 1
                    if let item {
                        await MainActor.run { results.append(item) }
                    }
                    await MainActor.run { progress = Double(completed) / total }
                }
            }
            await MainActor.run {
                results.sort {
                    (NetworkInterfaceHelper.ipv4ToUInt32($0.ip) ?? 0) < (NetworkInterfaceHelper.ipv4ToUInt32($1.ip) ?? 0)
                }
                isScanning = false
            }
        }
    }

    private func stopScan() {
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
    }

    private func probeHost(ip: String, ports: [Int]) async -> IPScanHost? {
        let start = Date()
        var open: [Int] = []
        for port in ports {
            if tcpConnect(ip: ip, port: UInt16(port), timeoutMs: 250) {
                open.append(port)
            }
        }
        guard !open.isEmpty else { return nil }
        let ms = max(1, Int(Date().timeIntervalSince(start) * 1000))
        return IPScanHost(ip: ip, openPorts: open, latencyMs: ms)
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
