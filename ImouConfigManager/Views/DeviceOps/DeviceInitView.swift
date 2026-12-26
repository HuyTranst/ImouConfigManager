import SwiftUI

struct DeviceInitView: View {
    let devices: [LANDevice]
    let onDone: () -> Void

    @State private var password: String = ""
    @State private var confirmPassword: String = ""
    @State private var showPwd: Bool = false
    @State private var errorMsg: String?
    @State private var batchItems: [BatchResultItem] = []
    @State private var showResult: Bool = false

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Khởi tạo")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(ImouTheme.c40TextPrimary)

                    HStack {
                        Text("Tên người dùng")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                        Spacer()
                        Text("admin")
                            .font(.system(size: 16))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                    }
                    .padding(.vertical, 8)

                    Divider()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Mật khẩu mới")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(ImouTheme.c40TextPrimary)

                        Text("Mật khẩu phải dài 8–32 ký tự và chứa ít nhất 2 loại ký tự (chữ cái, chữ số hoặc ký tự đặc biệt).")
                            .font(.system(size: 12))
                            .foregroundColor(ImouTheme.c41TextSecondary)

                        passwordInputField(placeholder: "Mật khẩu", text: $password)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Xác nhận mật khẩu")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(ImouTheme.c40TextPrimary)

                        passwordInputField(placeholder: "Xác nhận mật khẩu", text: $confirmPassword)
                    }

                    if let errorMsg {
                        Text(errorMsg)
                            .font(.system(size: 14))
                            .foregroundColor(ImouTheme.c30Error)
                    }

                    Spacer(minLength: 20)

                    Button("Bắt đầu Khởi tạo") {
                        startInit()
                    }
                    .buttonStyle(ImouPrimaryButtonStyle())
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
    }

    private func passwordInputField(placeholder: String, text: Binding<String>) -> some View {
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
            .font(.system(size: 15))

            Button {
                showPwd.toggle()
            } label: {
                Image(systemName: showPwd ? "eye.slash" : "eye")
                    .foregroundColor(ImouTheme.c41TextSecondary)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 50)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(ImouTheme.c54Background)
        )
    }

    private func startInit() {
        guard password.count >= 8, password.count <= 32 else {
            errorMsg = "Mật khẩu phải từ 8 đến 32 ký tự."
            return
        }
        guard password == confirmPassword else {
            errorMsg = "Mật khẩu xác nhận không khớp."
            return
        }
        errorMsg = nil
        SavedPasswordStore.lastPassword = password

        batchItems = devices.map { BatchResultItem(id: $0.id, device: $0, state: .running) }
        showResult = true

        Task {
            for idx in batchItems.indices {
                let dev = batchItems[idx].device
                let (ok, msg) = await DHDiscoverService.initDeviceAccount(device: dev, password: password)
                await MainActor.run {
                    if ok {
                        batchItems[idx].state = .success("Đã khởi tạo thành công")
                    } else {
                        batchItems[idx].state = .failed(msg ?? "Khởi tạo thiết bị thất bại.")
                    }
                }
            }
        }
    }
}
