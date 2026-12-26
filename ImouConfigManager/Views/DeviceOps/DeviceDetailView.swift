import SwiftUI

struct DeviceDetailView: View {
    let device: LANDevice
    let password: String
    let onRefreshNeeded: () -> Void

    @State private var rpcSession: RPC2Session?
    @State private var channels: [ChannelInfo] = []
    @State private var isLoading: Bool = true
    @State private var loginError: String?
    @State private var privateTCPEnabled: Bool = false
    @State private var statusBanner: String?
    @State private var activeSubRoute: DetailSubRoute?
    @State private var showRestartConfirm: Bool = false
    @State private var showResetConfirm: Bool = false

    enum DetailSubRoute: Identifiable {
        case modifyIP
        case changePassword
        case syncTime
        case channelEdit(ChannelInfo)
        case nightVision

        var id: String {
            switch self {
            case .modifyIP: return "ip"
            case .changePassword: return "pwd"
            case .syncTime: return "sync"
            case .channelEdit(let ch): return "ch_\(ch.id)"
            case .nightVision: return "nv"
            }
        }
    }

    var body: some View {
        ZStack {
            List {
                if let loginError {
                    Section {
                        Text(loginError)
                            .foregroundColor(ImouTheme.c30Error)
                            .font(.system(size: 14))
                    }
                }

                if let statusBanner {
                    Section {
                        Text(statusBanner)
                            .foregroundColor(ImouTheme.successGreen)
                            .font(.system(size: 14))
                    }
                }

                Section("Thông tin thiết bị") {
                    infoRow("Tên thiết bị", device.displayName)
                    infoRow("Hãng", device.brand.rawValue)
                    infoRow("Số seri (SN)", device.serialNo)
                    infoRow("Địa chỉ IP", device.ip)
                    infoRow("Mặt nạ mạng", device.subnetMask)
                    infoRow("Cổng mặc định", device.gateway)
                    infoRow("MAC", device.mac)
                    if !device.version.isEmpty {
                        infoRow("Phiên bản", device.version)
                    }
                }

                Section("Kênh") {
                    if isLoading {
                        HStack {
                            ProgressView()
                            Text("Đang tải thông tin kênh…")
                                .font(.system(size: 14))
                                .foregroundColor(ImouTheme.c41TextSecondary)
                        }
                    } else {
                        ForEach(channels) { ch in
                            Button {
                                activeSubRoute = .channelEdit(ch)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(ch.name)
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundColor(ImouTheme.c40TextPrimary)
                                        Text("Kênh \(ch.id + 1) • \(ch.resolution)")
                                            .font(.system(size: 12))
                                            .foregroundColor(ImouTheme.c41TextSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 12))
                                        .foregroundColor(ImouTheme.c41TextSecondary)
                                }
                            }
                        }
                    }
                }

                Section("Cấu hình nhanh") {
                    Button("Sửa đổi IP") { activeSubRoute = .modifyIP }
                    Button("Thay đổi mật khẩu") { activeSubRoute = .changePassword }
                    Button("Đồng bộ thời gian") { activeSubRoute = .syncTime }
                    Button("Tầm nhìn ban đêm cơ bản") { activeSubRoute = .nightVision }
                }

                Section(footer: Text("Vui lòng mở giao thức này một cách thận trọng, vì bản thân dịch vụ này tiềm ẩn rủi ro bảo mật.")) {
                    Toggle("Giao thức TCP riêng", isOn: $privateTCPEnabled)
                        .onChange(of: privateTCPEnabled) { newVal in
                            guard let rpc = rpcSession else { return }
                            Task {
                                do {
                                    try await DahuaRPC2Client.shared.setPrivateTCP(rpc: rpc, enabled: newVal)
                                    await MainActor.run {
                                        statusBanner = "Chế độ giao thức riêng TCP đã được thay đổi, thiết bị sẽ khởi động lại trong thời gian ngắn nữa."
                                    }
                                } catch {
                                    await MainActor.run {
                                        loginError = error.localizedDescription
                                    }
                                }
                            }
                        }
                }

                Section("Điều khiển hệ thống") {
                    Button("Khởi động lại thiết bị") { showRestartConfirm = true }
                    Button("Đặt lại thiết bị", role: .destructive) { showResetConfirm = true }
                }
            }

            NavigationLink(
                destination: subRouteDestination,
                isActive: Binding(
                    get: { activeSubRoute != nil },
                    set: { if !$0 { activeSubRoute = nil } }
                )
            ) { EmptyView() }
        }
        .navigationTitle("Chi tiết thiết bị")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            connectToDevice()
        }
        .alert("Khởi động lại thiết bị", isPresented: $showRestartConfirm) {
            Button("Hủy", role: .cancel) {}
            Button("Khởi động lại") {
                guard let rpc = rpcSession else { return }
                Task {
                    try? await DahuaRPC2Client.shared.reboot(rpc: rpc)
                    await MainActor.run {
                        statusBanner = "Đã gửi lệnh khởi động lại thiết bị."
                    }
                }
            }
        }
        .alert("Đặt lại thiết bị", isPresented: $showResetConfirm) {
            Button("Hủy", role: .cancel) {}
            Button("Đặt lại", role: .destructive) {
                guard let rpc = rpcSession else { return }
                Task {
                    try? await DahuaRPC2Client.shared.resetSystem(rpc: rpc)
                    await MainActor.run {
                        statusBanner = "Đã gửi lệnh đặt lại thiết bị về mặc định."
                    }
                }
            }
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .foregroundColor(ImouTheme.c41TextSecondary)
            Spacer()
            Text(value.isEmpty ? "—" : value)
                .foregroundColor(ImouTheme.c40TextPrimary)
                .textSelection(.enabled)
        }
        .font(.system(size: 14))
    }

    private func connectToDevice() {
        Task {
            do {
                let rpc = try await DahuaRPC2Client.shared.login(ip: device.ip, port: device.httpPort, password: password)
                let fetchedChannels = await DahuaRPC2Client.shared.getChannelTitles(rpc: rpc)
                await MainActor.run {
                    self.rpcSession = rpc
                    self.channels = fetchedChannels
                    self.isLoading = false
                    self.loginError = nil
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.loginError = error.localizedDescription
                }
            }
        }
    }

    @ViewBuilder
    private var subRouteDestination: some View {
        switch activeSubRoute {
        case .modifyIP:
            DeviceModifyIPView(devices: [device], password: password, onDone: onRefreshNeeded)
        case .changePassword:
            DeviceChangePasswordView(devices: [device], oldPassword: password, onDone: onRefreshNeeded)
        case .syncTime:
            DeviceSyncTimeView(devices: [device], password: password, onDone: onRefreshNeeded)
        case .channelEdit(let ch):
            ChannelEditView(channel: ch, rpc: rpcSession) { updatedName in
                if let idx = channels.firstIndex(where: { $0.id == ch.id }) {
                    channels[idx].name = updatedName
                }
            }
        case .nightVision:
            NightVisionView(rpc: rpcSession)
        case .none:
            EmptyView()
        }
    }
}

struct ChannelEditView: View {
    let channel: ChannelInfo
    let rpc: RPC2Session?
    let onSaved: (String) -> Void

    @State private var name: String = ""
    @State private var isSaving: Bool = false
    @State private var message: String?

    var body: some View {
        Form {
            Section("Tên Kênh") {
                TextField("Nhập tên kênh", text: $name)
            }
            if let message {
                Section {
                    Text(message)
                        .foregroundColor(ImouTheme.primaryBlue)
                }
            }
            Section {
                Button(isSaving ? "Đang lưu…" : "Lưu thay đổi") {
                    guard let rpc else { return }
                    isSaving = true
                    Task {
                        do {
                            try await DahuaRPC2Client.shared.setChannelTitle(rpc: rpc, channelIndex: channel.id, name: name)
                            await MainActor.run {
                                isSaving = false
                                message = "Đã cập nhật tên kênh."
                                onSaved(name)
                            }
                        } catch {
                            await MainActor.run {
                                isSaving = false
                                message = error.localizedDescription
                            }
                        }
                    }
                }
                .disabled(isSaving || rpc == nil)
            }
        }
        .navigationTitle("Chỉnh sửa Kênh \(channel.id + 1)")
        .onAppear { name = channel.name }
    }
}

struct NightVisionView: View {
    let rpc: RPC2Session?
    @State private var selectedMode: NightVisionMode = .smart
    @State private var statusMsg: String?

    var body: some View {
        List {
            ForEach(NightVisionMode.allCases) { mode in
                Button {
                    selectedMode = mode
                    guard let rpc else { return }
                    Task {
                        do {
                            try await DahuaRPC2Client.shared.setNightVision(rpc: rpc, mode: mode)
                            await MainActor.run {
                                statusMsg = "Đã áp dụng chế độ: \(mode.title)"
                            }
                        } catch {
                            await MainActor.run {
                                statusMsg = error.localizedDescription
                            }
                        }
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(mode.title)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(ImouTheme.c40TextPrimary)
                            Spacer()
                            if selectedMode == mode {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(ImouTheme.imouOrange)
                            }
                        }
                        Text(mode.descriptionText)
                            .font(.system(size: 13))
                            .foregroundColor(ImouTheme.c41TextSecondary)
                    }
                    .padding(.vertical, 6)
                }
            }

            if let statusMsg {
                Section {
                    Text(statusMsg)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.primaryBlue)
                }
            }
        }
        .navigationTitle("Tầm nhìn ban đêm cơ bản")
    }
}
