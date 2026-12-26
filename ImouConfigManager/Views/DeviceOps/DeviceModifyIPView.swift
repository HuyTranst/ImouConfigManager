import SwiftUI

struct DeviceModifyIPView: View {
    let devices: [LANDevice]
    let password: String
    let onDone: () -> Void

    @State private var dhcpEnabled: Bool = false
    @State private var startIP: String = "192.168.1.100"
    @State private var subnetMask: String = "255.255.255.0"
    @State private var gateway: String = "192.168.1.1"
    @State private var errorMsg: String?
    @State private var batchItems: [BatchResultItem] = []
    @State private var showResult: Bool = false

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text("Sửa đổi IP")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                            .padding(.horizontal, 24)
                            .padding(.top, 16)

                        HStack {
                            Text("DHCP")
                                .font(.system(size: 16))
                                .foregroundColor(ImouTheme.c40TextPrimary)
                            Spacer()
                            Toggle("", isOn: $dhcpEnabled)
                                .labelsHidden()
                                .tint(ImouTheme.imouOrange)
                        }
                        .padding(.horizontal, 24)
                        .frame(minHeight: 68)
                        .background(Color.white)

                        if !dhcpEnabled {
                            VStack(alignment: .leading, spacing: 14) {
                                HStack {
                                    Text(devices.count > 1 ? "IP bắt đầu" : "Địa chỉ IP")
                                        .font(.system(size: 16))
                                        .foregroundColor(ImouTheme.c40TextPrimary)
                                    Spacer()
                                    IPSegmentInputView(ipAddress: $startIP)
                                }

                                if devices.count > 1 {
                                    Text("Đặt địa chỉ IP bắt đầu; các địa chỉ IP tiếp theo sẽ tự động tăng thêm 1.")
                                        .font(.system(size: 12))
                                        .foregroundColor(ImouTheme.c41TextSecondary)
                                }

                                Divider()

                                HStack {
                                    Text("Mặt nạ mạng")
                                        .font(.system(size: 16))
                                        .foregroundColor(ImouTheme.c40TextPrimary)
                                    Spacer()
                                    IPSegmentInputView(ipAddress: $subnetMask)
                                }

                                Divider()

                                HStack {
                                    Text("Cổng thông tin")
                                        .font(.system(size: 16))
                                        .foregroundColor(ImouTheme.c40TextPrimary)
                                    Spacer()
                                    IPSegmentInputView(ipAddress: $gateway)
                                }
                            }
                            .padding(.horizontal, 24)
                            .padding(.vertical, 16)
                            .background(Color.white)
                        }

                        if let errorMsg {
                            Text(errorMsg)
                                .font(.system(size: 13))
                                .foregroundColor(ImouTheme.c30Error)
                                .padding(.horizontal, 24)
                        }
                    }
                }
                .background(ImouTheme.c54Background)

                Button("Bắt đầu sửa đổi") {
                    startModify()
                }
                .buttonStyle(ImouPrimaryButtonStyle())
                .padding(16)
                .background(Color.white)
            }

            NavigationLink(
                destination: BatchExecutionResultView(
                    title: "Kết quả thực thi lệnh",
                    items: batchItems,
                    onDone: onDone
                ),
                isActive: $showResult
            ) { EmptyView() }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if let first = devices.first {
                dhcpEnabled = first.dhcpEnabled
                startIP = first.ip
                subnetMask = first.subnetMask.isEmpty ? "255.255.255.0" : first.subnetMask
                gateway = first.gateway.isEmpty ? "192.168.1.1" : first.gateway
            }
        }
    }

    private func startModify() {
        if !dhcpEnabled {
            guard NetworkInterfaceHelper.isValidIPv4(startIP) else {
                errorMsg = "Định dạng địa chỉ IP không đúng. Vui lòng kiểm tra và nhập lại."
                return
            }
            guard NetworkInterfaceHelper.isValidSubnetMask(subnetMask) else {
                errorMsg = "Định dạng mặt nạ mạng con không đúng, vui lòng kiểm tra và nhập lại."
                return
            }
            guard NetworkInterfaceHelper.isValidIPv4(gateway) else {
                errorMsg = "Định dạng địa chỉ cổng vào không đúng, vui lòng kiểm tra và nhập lại."
                return
            }
            guard NetworkInterfaceHelper.isValidGateway(gateway, ip: startIP, mask: subnetMask) else {
                errorMsg = "Địa chỉ IP, mặt nạ mạng con hoặc cổng mặc định không khớp."
                return
            }
        }

        errorMsg = nil
        batchItems = devices.map { BatchResultItem(id: $0.id, device: $0, state: .running) }
        showResult = true

        Task {
            for idx in batchItems.indices {
                let dev = batchItems[idx].device
                let targetIP = dhcpEnabled ? dev.ip : (NetworkInterfaceHelper.incrementIP(startIP, by: idx) ?? startIP)
                let (ok, msg) = await DHDiscoverService.modifyDeviceIP(
                    device: dev,
                    password: password,
                    newIP: targetIP,
                    subnetMask: subnetMask,
                    gateway: gateway,
                    dhcp: dhcpEnabled
                )
                await MainActor.run {
                    if ok {
                        batchItems[idx].state = .success(dhcpEnabled ? "Đã bật DHCP" : "IP mới: \(targetIP)")
                    } else {
                        batchItems[idx].state = .failed(msg ?? "Sửa đổi IP thất bại.")
                    }
                }
            }
        }
    }
}
