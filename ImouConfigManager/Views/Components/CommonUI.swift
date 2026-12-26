import SwiftUI

struct DeviceBrandIcon: View {
    let brand: DeviceBrand
    var size: CGFloat = 50

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(brand == .imou ? Color(hex: 0xFFF3E8) : Color(hex: 0xEAF0FF))
                .frame(width: size, height: size)

            Image(systemName: brand == .imou ? "video.fill" : "web.camera.fill")
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundColor(brand == .imou ? ImouTheme.imouOrange : ImouTheme.primaryBlue)
        }
    }
}

struct DeviceCardRow: View {
    let device: LANDevice

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                DeviceBrandIcon(brand: device.brand, size: 50)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(device.displayName)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                            .lineLimit(1)

                        Spacer()

                        Text(device.isInitialized ? "Đã khởi tạo" : "Chưa khởi tạo")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(device.isInitialized ? ImouTheme.c41TextSecondary : ImouTheme.imouOrange)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(device.isInitialized ? ImouTheme.c54Background : ImouTheme.imouOrange.opacity(0.12))
                            )
                    }

                    Text("SN: \(device.serialNo)")
                        .font(.system(size: 14))
                        .foregroundColor(ImouTheme.c41TextSecondary)
                        .lineLimit(1)
                }
            }

            if !device.isSameSubnet {
                Text("Điện thoại của bạn và thiết bị không được kết nối với cùng một mạng LAN.")
                    .font(.system(size: 12))
                    .foregroundColor(ImouTheme.c30Error)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(ImouTheme.c30ErrorBg)
                    )
                    .padding(.top, 10)
            }

            Rectangle()
                .fill(ImouTheme.c54Background)
                .frame(height: 1)
                .padding(.vertical, 12)

            HStack(spacing: 10) {
                Text("IP")
                    .font(.system(size: 14))
                    .foregroundColor(ImouTheme.c41TextSecondary)
                    .frame(width: 50, alignment: .leading)

                Text(device.ip)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(ImouTheme.c40TextPrimary)

                if device.ipConflict {
                    Text("Xung đột IP")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(ImouTheme.c30Error)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(ImouTheme.c30ErrorBg)
                        )
                }

                Spacer()
            }

            HStack(spacing: 10) {
                Text("MAC")
                    .font(.system(size: 14))
                    .foregroundColor(ImouTheme.c41TextSecondary)
                    .frame(width: 50, alignment: .leading)

                Text(device.mac.isEmpty ? "—" : device.mac)
                    .font(.system(size: 14))
                    .foregroundColor(ImouTheme.c40TextPrimary)

                Spacer()
            }
            .padding(.top, 8)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(ImouTheme.c43White)
        )
    }
}

struct IPSegmentInputView: View {
    @Binding var ipAddress: String
    @State private var octets: [String] = ["192", "168", "1", "100"]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<4, id: \.self) { index in
                TextField("0", text: $octets[index])
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(ImouTheme.c40TextPrimary)
                    .frame(width: 44, height: 38)
                    .onChange(of: octets[index]) { newValue in
                        let filtered = newValue.filter { $0.isNumber }
                        if let val = Int(filtered), val > 255 {
                            octets[index] = "255"
                        } else if filtered.count > 3 {
                            octets[index] = String(filtered.prefix(3))
                        } else {
                            octets[index] = filtered
                        }
                        ipAddress = octets.map { $0.isEmpty ? "0" : $0 }.joined(separator: ".")
                    }

                if index < 3 {
                    Text(".")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(ImouTheme.c41TextSecondary)
                }
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 46)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(ImouTheme.c54Background)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(ImouTheme.dividerColor, lineWidth: 1)
                )
        )
        .onAppear {
            syncFromBinding()
        }
        .onChange(of: ipAddress) { _ in
            syncFromBinding()
        }
    }

    private func syncFromBinding() {
        let parts = ipAddress.split(separator: ".").map(String.init)
        if parts.count == 4 && parts != octets {
            octets = parts
        }
    }
}

struct InputPasswordModal: View {
    let title: String
    let subtitle: String
    @Binding var isPresented: Bool
    var onConfirm: (String) -> Void

    @State private var password: String = ""
    @State private var useSavedPassword: Bool = !SavedPasswordStore.lastPassword.isEmpty
    @State private var showPassword: Bool = false
    @State private var errorMsg: String?

    var body: some View {
        ZStack {
            Color.black.opacity(0.42)
                .ignoresSafeArea()
                .onTapGesture { isPresented = false }

            VStack(alignment: .leading, spacing: 16) {
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(ImouTheme.c40TextPrimary)

                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.c41TextSecondary)
                }

                HStack {
                    Group {
                        if showPassword {
                            TextField("Mật khẩu", text: $password)
                        } else {
                            SecureField("Mật khẩu", text: $password)
                        }
                    }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 15))

                    Button {
                        showPassword.toggle()
                    } label: {
                        Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                            .foregroundColor(ImouTheme.c41TextSecondary)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 48)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(ImouTheme.c54Background)
                )

                if !SavedPasswordStore.lastPassword.isEmpty {
                    Button {
                        useSavedPassword.toggle()
                        if useSavedPassword {
                            password = SavedPasswordStore.lastPassword
                        } else {
                            password = ""
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: useSavedPassword ? "checkmark.square.fill" : "square")
                                .foregroundColor(useSavedPassword ? ImouTheme.imouOrange : ImouTheme.c41TextSecondary)
                            Text("Sử dụng mật khẩu đã lưu")
                                .font(.system(size: 14))
                                .foregroundColor(ImouTheme.c40TextPrimary)
                        }
                    }
                }

                if let errorMsg {
                    Text(errorMsg)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.c30Error)
                }

                HStack(spacing: 12) {
                    Button {
                        isPresented = false
                    } label: {
                        Text("Hủy")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(RoundedRectangle(cornerRadius: 22).fill(ImouTheme.c54Background))
                    }

                    Button {
                        if password.isEmpty {
                            errorMsg = "Vui lòng nhập mật khẩu thiết bị."
                            return
                        }
                        isPresented = false
                        onConfirm(password)
                    } label: {
                        Text("Xác nhận")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(RoundedRectangle(cornerRadius: 22).fill(ImouTheme.imouOrange))
                    }
                }
            }
            .padding(20)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
            .padding(.horizontal, 28)
        }
        .onAppear {
            if useSavedPassword {
                password = SavedPasswordStore.lastPassword
            }
        }
    }
}

struct BatchExecutionResultView: View {
    let title: String
    let items: [BatchResultItem]
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            List(items) { item in
                HStack(spacing: 12) {
                    DeviceBrandIcon(brand: item.device.brand, size: 42)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.device.displayName)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                        Text("\(item.device.ip) • \(item.device.serialNo)")
                            .font(.system(size: 12))
                            .foregroundColor(ImouTheme.c41TextSecondary)

                        if case .failed(let msg) = item.state {
                            Text(msg)
                                .font(.system(size: 12))
                                .foregroundColor(ImouTheme.c30Error)
                        } else if case .success(let note) = item.state, let note {
                            Text(note)
                                .font(.system(size: 12))
                                .foregroundColor(ImouTheme.successGreen)
                        }
                    }

                    Spacer()

                    switch item.state {
                    case .pending:
                        Image(systemName: "clock")
                            .foregroundColor(ImouTheme.c41TextSecondary)
                    case .running:
                        ProgressView()
                    case .success:
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(ImouTheme.successGreen)
                            .font(.system(size: 20))
                    case .failed:
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(ImouTheme.c30Error)
                            .font(.system(size: 20))
                    }
                }
                .padding(.vertical, 6)
            }
            .listStyle(.plain)

            Button("Hoàn tất", action: onDone)
                .buttonStyle(ImouPrimaryButtonStyle())
                .padding(16)
                .background(Color.white)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
