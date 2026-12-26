import SwiftUI
import UniformTypeIdentifiers

struct DeviceUpgradeView: View {
    let devices: [LANDevice]
    let password: String
    let onDone: () -> Void

    @State private var selectedFileName: String?
    @State private var selectedFileData: Data?
    @State private var showFileImporter: Bool = false
    @State private var errorMsg: String?
    @State private var batchItems: [BatchResultItem] = []
    @State private var showResult: Bool = false

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("Nâng cấp thiết bị")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(ImouTheme.c40TextPrimary)

                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(ImouTheme.warningAmber)
                            Text("Kết nối mạng bị mất hoặc mất điện trong quá trình nâng cấp có thể gây ra sự cố cho thiết bị.")
                                .font(.system(size: 13))
                                .foregroundColor(ImouTheme.c40TextPrimary)
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 10).fill(ImouTheme.warningAmber.opacity(0.12)))

                        VStack(alignment: .leading, spacing: 10) {
                            Text("Tệp nâng cấp")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(ImouTheme.c40TextPrimary)

                            Button {
                                showFileImporter = true
                            } label: {
                                HStack {
                                    Image(systemName: "doc.badge.plus")
                                        .foregroundColor(ImouTheme.primaryBlue)
                                    Text(selectedFileName ?? "Tải lên tệp .bin")
                                        .foregroundColor(selectedFileName == nil ? ImouTheme.c41TextSecondary : ImouTheme.c40TextPrimary)
                                    Spacer()
                                    Text("Chọn tệp")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(ImouTheme.primaryBlue)
                                }
                                .padding(14)
                                .background(RoundedRectangle(cornerRadius: 10).fill(ImouTheme.c54Background))
                            }
                            .buttonStyle(.plain)
                        }

                        if let errorMsg {
                            Text(errorMsg)
                                .font(.system(size: 13))
                                .foregroundColor(ImouTheme.c30Error)
                        }
                    }
                    .padding(24)
                }
                .background(Color.white)

                Button("Cập nhật ngoại tuyến") {
                    startUpgrade()
                }
                .buttonStyle(ImouPrimaryButtonStyle(isEnabled: selectedFileData != nil))
                .disabled(selectedFileData == nil)
                .padding(16)
                .background(Color.white)
            }

            NavigationLink(
                destination: BatchExecutionResultView(
                    title: "Kết quả nâng cấp",
                    items: batchItems,
                    onDone: onDone
                ),
                isActive: $showResult
            ) { EmptyView() }
        }
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [UTType.data, UTType(filenameExtension: "bin") ?? .data],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    selectedFileName = url.lastPathComponent
                    selectedFileData = data
                    errorMsg = nil
                } else {
                    errorMsg = "Không thể đọc tệp nâng cấp đã chọn."
                }
            case .failure(let err):
                errorMsg = err.localizedDescription
            }
        }
    }

    private func startUpgrade() {
        guard let fileData = selectedFileData else {
            errorMsg = "Vui lòng chọn tệp .bin trước khi nâng cấp."
            return
        }

        batchItems = devices.map { BatchResultItem(id: $0.id, device: $0, state: .running) }
        showResult = true

        Task {
            for idx in batchItems.indices {
                let dev = batchItems[idx].device
                do {
                    let rpc = try await DahuaRPC2Client.shared.login(ip: dev.ip, port: dev.httpPort, password: password)
                    try await DahuaRPC2Client.shared.uploadFirmware(rpc: rpc, fileData: fileData)
                    await MainActor.run {
                        batchItems[idx].state = .success("Đã gửi gói nâng cấp, thiết bị đang cập nhật")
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
