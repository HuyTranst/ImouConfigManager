import SwiftUI

struct DeviceChangePasswordView: View {
    let devices: [LANDevice]
    let oldPassword: String
    let onDone: () -> Void

    @State private var currentPwd: String = ""
    @State private var newPwd: String = ""
    @State private var confirmPwd: String = ""
    @State private var showPwd: Bool = false
    @State private var errorMsg: String?
    @State private var batchItems: [BatchResultItem] = []
    @State private var showResult: Bool = false

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Thay đổi mật khẩu")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(ImouTheme.c40TextPrimary)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Mật khẩu trước đó")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                        pwdField(placeholder: "Nhập mật khẩu hiện tại", text: $currentPwd)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Mật khẩu mới")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                        pwdField(placeholder: "Nhập mật khẩu mới (8–32 ký tự)", text: $newPwd)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Xác nhận mật khẩu")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                        pwdField(placeholder: "Nhập lại mật khẩu mới", text: $confirmPwd)
                    }

                    if let errorMsg {
                        Text(errorMsg)
                            .font(.system(size: 13))
                            .foregroundColor(ImouTheme.c30Error)
                    }

                    Button("Xác nhận") {
                        startChangePassword()
                    }
                    .buttonStyle(ImouPrimaryButtonStyle())
                    .padding(.top, 12)
                }
                .padding(24)
            }
            .background(Color.white.ignoresSafeArea())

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
            currentPwd = oldPassword
        }
    }

    private func pwdField(placeholder: String, text: Binding<String>) -> some View {
        HStack {
            Group {
                if showPwd {
                    TextField(placeholder, text: text)
                } else {
                    SecureField(placeholder, text: text)
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()

            Button { showPwd.toggle() } label: {
                Image(systemName: showPwd ? "eye.slash" : "eye")
                    .foregroundColor(ImouTheme.c41TextSecondary)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 50)
        .background(RoundedRectangle(cornerRadius: 10).fill(ImouTheme.c54Background))
    }

    private func startChangePassword() {
        guard !currentPwd.isEmpty else {
            errorMsg = "Vui lòng nhập mật khẩu trước đó."
            return
        }
        guard newPwd.count >= 8, newPwd.count <= 32 else {
            errorMsg = "Mật khẩu mới phải dài từ 8 đến 32 ký tự."
            return
        }
        guard newPwd == confirmPwd else {
            errorMsg = "Mật khẩu xác nhận không khớp."
            return
        }

        errorMsg = nil
        batchItems = devices.map { BatchResultItem(id: $0.id, device: $0, state: .running) }
        showResult = true

        Task {
            for idx in batchItems.indices {
                let dev = batchItems[idx].device
                do {
                    let rpc = try await DahuaRPC2Client.shared.login(ip: dev.ip, port: dev.httpPort, password: currentPwd)
                    try await DahuaRPC2Client.shared.modifyPassword(rpc: rpc, oldPassword: currentPwd, newPassword: newPwd)
                    await MainActor.run {
                        batchItems[idx].state = .success("Đổi mật khẩu thành công")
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
