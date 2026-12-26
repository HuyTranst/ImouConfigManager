import SwiftUI

struct DeviceSyncTimeView: View {
    let devices: [LANDevice]
    let password: String
    let onDone: () -> Void

    @State private var syncWithPhone: Bool = true
    @State private var customDate: Date = Date()
    @State private var batchItems: [BatchResultItem] = []
    @State private var showResult: Bool = false

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("Đồng bộ thời gian")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                            .padding(.horizontal, 24)
                            .padding(.top, 16)

                        VStack(spacing: 0) {
                            Button {
                                syncWithPhone = true
                            } label: {
                                HStack {
                                    Text("Đồng bộ với điện thoại thông minh này")
                                        .font(.system(size: 16))
                                        .foregroundColor(ImouTheme.c40TextPrimary)
                                    Spacer()
                                    Image(systemName: syncWithPhone ? "checkmark.circle.fill" : "circle")
                                        .foregroundColor(syncWithPhone ? ImouTheme.imouOrange : ImouTheme.c41TextSecondary)
                                }
                                .padding(20)
                            }
                            .buttonStyle(.plain)

                            Divider().padding(.horizontal, 20)

                            Button {
                                syncWithPhone = false
                            } label: {
                                HStack {
                                    Text("Tùy chỉnh")
                                        .font(.system(size: 16))
                                        .foregroundColor(ImouTheme.c40TextPrimary)
                                    Spacer()
                                    Image(systemName: !syncWithPhone ? "checkmark.circle.fill" : "circle")
                                        .foregroundColor(!syncWithPhone ? ImouTheme.imouOrange : ImouTheme.c41TextSecondary)
                                }
                                .padding(20)
                            }
                            .buttonStyle(.plain)

                            if !syncWithPhone {
                                DatePicker("Thời gian", selection: $customDate)
                                    .datePickerStyle(.graphical)
                                    .padding(.horizontal, 16)
                                    .padding(.bottom, 12)
                            }
                        }
                        .background(Color.white)

                        HStack(spacing: 8) {
                            Image(systemName: "clock.badge.checkmark.fill")
                                .foregroundColor(ImouTheme.primaryBlue)
                            Text("Tự động bật đồng bộ NTP (pool.ntp.org) và đặt múi giờ UTC+07:00.")
                                .font(.system(size: 13))
                                .foregroundColor(ImouTheme.c41TextSecondary)
                        }
                        .padding(.horizontal, 24)
                    }
                }
                .background(ImouTheme.c54Background)

                Button("Bắt đầu đồng bộ hóa") {
                    startSync()
                }
                .buttonStyle(ImouPrimaryButtonStyle())
                .padding(16)
                .background(Color.white)
            }

            NavigationLink(
                destination: BatchExecutionResultView(
                    title: "Kết quả Thực thi Lệnh",
                    items: batchItems,
                    onDone: onDone
                ),
                isActive: $showResult
            ) { EmptyView() }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startSync() {
        let targetDate = syncWithPhone ? Date() : customDate
        batchItems = devices.map { BatchResultItem(id: $0.id, device: $0, state: .running) }
        showResult = true

        Task {
            for idx in batchItems.indices {
                let dev = batchItems[idx].device
                do {
                    let rpc = try await DahuaRPC2Client.shared.login(ip: dev.ip, port: dev.httpPort, password: password)
                    try await DahuaRPC2Client.shared.syncTime(rpc: rpc, date: targetDate, enableNTPPlus7: true)
                    await MainActor.run {
                        batchItems[idx].state = .success("Đã đồng bộ giờ, bật NTP & múi giờ +7")
                    }
                } catch {
                    await MainActor.run {
                        batchItems[idx].state = .failed(error.localizedDescription)
                    }
                }
            }
        }
    }
}
