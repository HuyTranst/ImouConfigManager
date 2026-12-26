import SwiftUI

struct DeviceSelectListView: View {
    let operation: DeviceOperationType
    let allDevices: [LANDevice]
    let onCompleteRefresh: () -> Void

    @State private var selectedIds: Set<String> = []
    @State private var showPwdModal: Bool = false
    @State private var verifiedPassword: String = ""
    @State private var navigateNext: Bool = false
    @State private var batchItems: [BatchResultItem] = []
    @State private var showBatchResult: Bool = false
    @State private var showResetConfirm: Bool = false
    @State private var alertMessage: String?

    private var filteredDevices: [LANDevice] {
        if operation == .initialize {
            return allDevices.filter { !$0.isInitialized }
        }
        return allDevices.filter { $0.isInitialized }
    }

    private var selectedDevices: [LANDevice] {
        filteredDevices.filter { selectedIds.contains($0.id) }
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                List(filteredDevices) { device in
                    Button {
                        toggleSelection(device)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: selectedIds.contains(device.id) ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 22))
                                .foregroundColor(selectedIds.contains(device.id) ? ImouTheme.imouOrange : ImouTheme.c41TextSecondary)

                            DeviceBrandIcon(brand: device.brand, size: 44)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(device.displayName)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(ImouTheme.c40TextPrimary)
                                Text("IP: \(device.ip) • SN: \(device.serialNo)")
                                    .font(.system(size: 13))
                                    .foregroundColor(ImouTheme.c41TextSecondary)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
                .listStyle(.plain)

                HStack(spacing: 12) {
                    Button {
                        if selectedIds.count == filteredDevices.count {
                            selectedIds.removeAll()
                        } else {
                            selectedIds = Set(filteredDevices.map { $0.id })
                        }
                    } label: {
                        Text(selectedIds.count == filteredDevices.count ? "Bỏ chọn" : "Chọn tất cả")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                            .padding(.horizontal, 16)
                            .frame(height: 46)
                            .background(RoundedRectangle(cornerRadius: 23).fill(ImouTheme.c54Background))
                    }

                    Button {
                        proceedWithSelected()
                    } label: {
                        Text("\(operation.title) (\(selectedDevices.count))")
                    }
                    .buttonStyle(ImouPrimaryButtonStyle(isEnabled: !selectedDevices.isEmpty))
                    .disabled(selectedDevices.isEmpty)
                }
                .padding(16)
                .background(Color.white)
            }

            if showPwdModal {
                InputPasswordModal(
                    title: "Xác thực thiết bị",
                    subtitle: "Nhập mật khẩu quản trị cho \(selectedDevices.count) thiết bị đã chọn",
                    isPresented: $showPwdModal
                ) { pwd in
                    verifiedPassword = pwd
                    if operation == .restart {
                        runBatchOperation(isReset: false)
                    } else if operation == .reset {
                        showResetConfirm = true
                    } else {
                        navigateNext = true
                    }
                }
            }

            NavigationLink(destination: nextDestination, isActive: $navigateNext) { EmptyView() }
            NavigationLink(
                destination: BatchExecutionResultView(
                    title: operation == .reset ? "Kết quả thực thi lệnh" : "Kết quả Thực thi Lệnh",
                    items: batchItems,
                    onDone: onCompleteRefresh
                ),
                isActive: $showBatchResult
            ) { EmptyView() }
        }
        .navigationTitle(operation.title)
        .navigationBarTitleDisplayMode(.inline)
        .alert("Thông báo", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
        .alert("Xác nhận đặt lại thiết bị", isPresented: $showResetConfirm) {
            Button("Hủy", role: .cancel) {}
            Button("Đặt lại", role: .destructive) {
                runBatchOperation(isReset: true)
            }
        } message: {
            Text("Thiết bị sẽ khôi phục cài đặt gốc. Bạn có chắc chắn muốn tiếp tục?")
        }
    }

    private func toggleSelection(_ device: LANDevice) {
        if selectedIds.contains(device.id) {
            selectedIds.remove(device.id)
        } else {
            selectedIds.insert(device.id)
        }
    }

    private func proceedWithSelected() {
        guard !selectedDevices.isEmpty else { return }
        if operation == .initialize {
            navigateNext = true
        } else {
            showPwdModal = true
        }
    }

    private func runBatchOperation(isReset: Bool) {
        batchItems = selectedDevices.map { BatchResultItem(id: $0.id, device: $0, state: .running) }
        showBatchResult = true

        Task {
            for idx in batchItems.indices {
                let dev = batchItems[idx].device
                do {
                    let rpc = try await DahuaRPC2Client.shared.login(ip: dev.ip, port: dev.httpPort, password: verifiedPassword)
                    if isReset {
                        try await DahuaRPC2Client.shared.resetSystem(rpc: rpc)
                        await MainActor.run {
                            batchItems[idx].state = .success("Đã gửi lệnh đặt lại thiết bị")
                        }
                    } else {
                        try await DahuaRPC2Client.shared.reboot(rpc: rpc)
                        await MainActor.run {
                            batchItems[idx].state = .success("Đã gửi lệnh khởi động lại")
                        }
                    }
                } catch {
                    await MainActor.run {
                        batchItems[idx].state = .failed(error.localizedDescription)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var nextDestination: some View {
        switch operation {
        case .initialize:
            DeviceInitView(devices: selectedDevices, onDone: onCompleteRefresh)
        case .modifyIP:
            DeviceModifyIPView(devices: selectedDevices, password: verifiedPassword, onDone: onCompleteRefresh)
        case .modifyPassword:
            DeviceChangePasswordView(devices: selectedDevices, oldPassword: verifiedPassword, onDone: onCompleteRefresh)
        case .syncTime:
            DeviceSyncTimeView(devices: selectedDevices, password: verifiedPassword, onDone: onCompleteRefresh)
        case .upgrade:
            DeviceUpgradeView(devices: selectedDevices, password: verifiedPassword, onDone: onCompleteRefresh)
        default:
            EmptyView()
        }
    }
}
