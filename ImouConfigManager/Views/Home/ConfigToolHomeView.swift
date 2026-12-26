import SwiftUI

struct TopActionItem: Identifiable {
    let id = UUID()
    let title: String
    let iconName: String
    let iconBg: Color
    let iconFg: Color
    let action: () -> Void
}

enum ActiveRoute: Identifiable, Hashable {
    case selectDevices(DeviceOperationType)
    case deviceDetail(LANDevice, String)
    case ipScanner
    case capacityCalculator
    case subnetCalculator
    case pingTool
    case wifiCheck

    var id: String {
        switch self {
        case .selectDevices(let op): return "select_\(op.rawValue)"
        case .deviceDetail(let dev, _): return "detail_\(dev.id)"
        case .ipScanner: return "ipScanner"
        case .capacityCalculator: return "capacity"
        case .subnetCalculator: return "subnet"
        case .pingTool: return "ping"
        case .wifiCheck: return "wifi"
        }
    }
}

struct ConfigToolHomeView: View {
    @StateObject private var scanner = DHDiscoverService()
    @State private var activeRoute: ActiveRoute?
    @State private var selectedDeviceForPwd: LANDevice?
    @State private var showPwdModal: Bool = false
    @State private var showInitPromptForDevice: LANDevice?
    @State private var routeToInitDevice: LANDevice?
    @State private var alertMessage: String?
    @State private var showAlert: Bool = false
    @State private var horizontalScrollOffset: CGFloat = 0

    var body: some View {
        NavigationView {
            ZStack {
                VStack(spacing: 0) {
                    // Header Gradient giống hệt device_search_top_gradient_bg
                    VStack(spacing: 0) {
                        HStack {
                            Text("Dễ Cấu Hình")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundColor(ImouTheme.c40TextPrimary)
                            Spacer()
                            Text(scanner.currentSubnetInfo.ipAddress)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(ImouTheme.primaryBlue)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color.white.opacity(0.75)))
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 10)

                        // Hàng 1: 4 nút chính cố định
                        HStack(alignment: .top, spacing: 8) {
                            primaryToolButton(
                                title: "Khởi tạo",
                                systemIcon: "power.circle.fill",
                                color: Color(hex: 0x2D68FF)
                            ) {
                                handleOperationTap(.initialize)
                            }

                            primaryToolButton(
                                title: "Sửa đổi IP",
                                systemIcon: "network",
                                color: Color(hex: 0x10B981)
                            ) {
                                handleOperationTap(.modifyIP)
                            }

                            primaryToolButton(
                                title: "Thay đổi mật khẩu",
                                systemIcon: "lock.rotation",
                                color: Color(hex: 0xF59E0B)
                            ) {
                                handleOperationTap(.modifyPassword)
                            }

                            primaryToolButton(
                                title: "Quét IP",
                                systemIcon: "dot.radiowaves.left.and.right",
                                color: Color(hex: 0x8B5CF6)
                            ) {
                                activeRoute = .ipScanner
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.top, 18)
                        .padding(.bottom, 16)

                        // Hàng 2: 8 công cụ cuộn ngang + Page Indicator 2 chấm
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .top, spacing: 0) {
                                secondaryToolButton(title: "Đồng bộ thời gian", systemIcon: "clock.arrow.circlepath") {
                                    handleOperationTap(.syncTime)
                                }
                                secondaryToolButton(title: "Khởi động lại thiết bị", systemIcon: "arrow.clockwise.circle") {
                                    handleOperationTap(.restart)
                                }
                                secondaryToolButton(title: "Đặt lại thiết bị", systemIcon: "arrow.counterclockwise.circle") {
                                    handleOperationTap(.reset)
                                }
                                secondaryToolButton(title: "Nâng cấp thiết bị", systemIcon: "arrow.up.circle") {
                                    handleOperationTap(.upgrade)
                                }
                                secondaryToolButton(title: "Công cụ tính công suất", systemIcon: "externaldrive.badge.checkmark") {
                                    activeRoute = .capacityCalculator
                                }
                                secondaryToolButton(title: "Công cụ tính toán mạng con IP", systemIcon: "square.grid.3x3") {
                                    activeRoute = .subnetCalculator
                                }
                                secondaryToolButton(title: "Ping", systemIcon: "waveform.path.ecg") {
                                    activeRoute = .pingTool
                                }
                                secondaryToolButton(title: "Mạng WiFi", systemIcon: "wifi") {
                                    activeRoute = .wifiCheck
                                }
                            }
                            .padding(.horizontal, 12)
                        }
                        .padding(.bottom, 10)

                        // Indicator 2 chấm giống ly_page_indicator
                        HStack(spacing: 3) {
                            Capsule()
                                .fill(ImouTheme.primaryBlue)
                                .frame(width: 10, height: 3)
                            Circle()
                                .fill(ImouTheme.c41TextSecondary.opacity(0.4))
                                .frame(width: 3, height: 3)
                        }
                        .padding(.bottom, 12)
                    }
                    .background(
                        LinearGradient(
                            colors: [ImouTheme.searchBgTop, ImouTheme.c43White],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    // Thanh trạng thái tìm kiếm (ly_search_tip)
                    HStack(spacing: 8) {
                        if scanner.isScanning {
                            ProgressView()
                                .scaleEffect(0.85)
                        } else {
                            Image(systemName: scanner.devices.isEmpty ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                                .foregroundColor(scanner.devices.isEmpty ? ImouTheme.warningAmber : ImouTheme.successGreen)
                                .font(.system(size: 16))
                        }

                        Text(searchStatusText)
                            .font(.system(size: 14))
                            .foregroundColor(ImouTheme.c41TextSecondary)

                        Spacer()

                        Button {
                            scanner.startScan()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(ImouTheme.c40TextPrimary)
                                .frame(width: 32, height: 32)
                                .background(Circle().fill(ImouTheme.c54Background))
                        }
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 46)
                    .background(Color.white)
                    .overlay(
                        Rectangle()
                            .fill(ImouTheme.dividerColor)
                            .frame(height: 0.5),
                        alignment: .bottom
                    )

                    // Danh sách thiết bị hoặc Trạng thái trống
                    if scanner.devices.isEmpty && !scanner.isScanning {
                        emptyWifiPromptView
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 10) {
                                ForEach(scanner.devices) { device in
                                    Button {
                                        handleDeviceTap(device)
                                    } label: {
                                        DeviceCardRow(device: device)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(12)
                        }
                        .background(ImouTheme.c54Background)
                    }
                }
                .background(ImouTheme.c54Background.ignoresSafeArea())

                // Hidden NavigationLinks for programmatic routing
                NavigationLink(
                    destination: routeDestination,
                    isActive: Binding(
                        get: { activeRoute != nil },
                        set: { if !$0 { activeRoute = nil } }
                    )
                ) { EmptyView() }

                if showPwdModal, let device = selectedDeviceForPwd {
                    InputPasswordModal(
                        title: "Nhập mật khẩu thiết bị",
                        subtitle: "\(device.displayName) (\(device.ip))",
                        isPresented: $showPwdModal
                    ) { pwd in
                        activeRoute = .deviceDetail(device, pwd)
                    }
                }
            }
            .navigationBarHidden(true)
            .onAppear {
                if !scanner.hasFinishedInitialScan && !scanner.isScanning {
                    scanner.startScan()
                }
            }
            .alert("Thông báo", isPresented: $showAlert) {
                Button("Đã hiểu", role: .cancel) {}
            } message: {
                Text(alertMessage ?? "")
            }
            .alert("Thiết bị chưa khởi tạo", isPresented: Binding(
                get: { showInitPromptForDevice != nil },
                set: { if !$0 { showInitPromptForDevice = nil } }
            )) {
                Button("Hủy", role: .cancel) {}
                Button("Khởi tạo ngay") {
                    if let dev = showInitPromptForDevice {
                        routeToInitDevice = dev
                    }
                }
            } message: {
                Text("Thiết bị này chưa được khởi tạo mật khẩu. Bạn có muốn khởi tạo ngay bây giờ không?")
            }
            .background(
                NavigationLink(
                    destination: Group {
                        if let dev = routeToInitDevice {
                            DeviceInitView(devices: [dev]) {
                                routeToInitDevice = nil
                                scanner.startScan()
                            }
                        }
                    },
                    isActive: Binding(
                        get: { routeToInitDevice != nil },
                        set: { if !$0 { routeToInitDevice = nil } }
                    )
                ) { EmptyView() }
            )
        }
        .navigationViewStyle(.stack)
    }

    private var searchStatusText: String {
        if scanner.isScanning {
            if scanner.devices.isEmpty {
                return "Đang tìm kiếm các thiết bị gần đó…"
            }
            return "Đang tìm kiếm… (Đã thấy \(scanner.devices.count) thiết bị)"
        }
        if scanner.devices.isEmpty {
            return "Không tìm thấy thiết bị."
        }
        return "Tìm thấy \(scanner.devices.count) thiết bị"
    }

    private var emptyWifiPromptView: some View {
        ScrollView {
            VStack(spacing: 14) {
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 56))
                    .foregroundColor(ImouTheme.primaryBlue.opacity(0.65))
                    .padding(.top, 48)

                Text("Tại sao không tìm thấy thiết bị nào?")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(ImouTheme.c40TextPrimary)
                    .multilineTextAlignment(.center)

                Text("Vui lòng đảm bảo rằng điện thoại và các thiết bị của bạn được kết nối với cùng một mạng LAN.")
                    .font(.system(size: 14))
                    .foregroundColor(ImouTheme.c41TextSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)

                HStack(spacing: 12) {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Text("Chuyển đổi WLAN")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 20)
                            .frame(height: 42)
                            .background(Capsule().fill(ImouTheme.primaryBlue))
                    }

                    Button {
                        scanner.startScan()
                    } label: {
                        Text("Quét lại")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(ImouTheme.primaryBlue)
                            .padding(.horizontal, 20)
                            .frame(height: 42)
                            .background(
                                Capsule()
                                    .stroke(ImouTheme.primaryBlue, lineWidth: 1.2)
                            )
                    }
                }
                .padding(.top, 8)
            }
            .frame(maxWidth: .infinity)
        }
        .background(ImouTheme.c54Background)
    }

    private func primaryToolButton(title: String, systemIcon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(color.opacity(0.14))
                        .frame(width: 44, height: 44)
                    Image(systemName: systemIcon)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(color)
                }

                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(ImouTheme.c40TextPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private func secondaryToolButton(title: String, systemIcon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 38, height: 38)
                        .shadow(color: Color.black.opacity(0.05), radius: 3, y: 1)
                    Image(systemName: systemIcon)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(ImouTheme.c40TextPrimary)
                }

                Text(title)
                    .font(.system(size: 11))
                    .foregroundColor(ImouTheme.c40TextPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .frame(width: (UIScreen.main.bounds.width - 24) / 4)
        }
        .buttonStyle(.plain)
    }

    private func handleOperationTap(_ op: DeviceOperationType) {
        let eligible: [LANDevice]
        if op == .initialize {
            eligible = scanner.devices.filter { !$0.isInitialized }
        } else {
            eligible = scanner.devices.filter { $0.isInitialized }
        }

        if eligible.isEmpty {
            alertMessage = op == .initialize
                ? "Không có thiết bị nào chưa khởi tạo trong mạng LAN."
                : "Không có thiết bị khả dụng nào đã khởi tạo để thực hiện thao tác này."
            showAlert = true
            return
        }
        activeRoute = .selectDevices(op)
    }

    private func handleDeviceTap(_ device: LANDevice) {
        if !device.isInitialized {
            showInitPromptForDevice = device
        } else {
            selectedDeviceForPwd = device
            showPwdModal = true
        }
    }

    @ViewBuilder
    private var routeDestination: some View {
        switch activeRoute {
        case .selectDevices(let op):
            DeviceSelectListView(
                operation: op,
                allDevices: scanner.devices,
                onCompleteRefresh: {
                    activeRoute = nil
                    scanner.startScan()
                }
            )
        case .deviceDetail(let dev, let pwd):
            DeviceDetailView(device: dev, password: pwd) {
                scanner.startScan()
            }
        case .ipScanner:
            IPScannerView()
        case .capacityCalculator:
            CapacityCalculatorView()
        case .subnetCalculator:
            SubnetCalculatorView()
        case .pingTool:
            PingToolView()
        case .wifiCheck:
            WifiCheckView()
        case .none:
            EmptyView()
        }
    }
}
