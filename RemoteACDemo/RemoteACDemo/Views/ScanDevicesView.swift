import SwiftUI

struct ScanDevicesView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var viewModel: RemoteACDemoViewModel

    var body: some View {
        NavigationStack {
            List {
                Section("Bonjour") {
                    Button {
                        Task { await viewModel.scanBonjour() }
                    } label: {
                        Label("扫描 _http._tcp. / _hap._tcp.", systemImage: "network")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .disabled(viewModel.isScanning)
                }

                Section("网段 HTTP 探测") {
                    TextField("例如 192.168.1", text: $viewModel.subnetPrefix)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.numbersAndPunctuation)

                    Button {
                        Task { await viewModel.scanSubnet() }
                    } label: {
                        Label("扫描 \(viewModel.subnetPrefix).1 - .254", systemImage: "magnifyingglass")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .disabled(viewModel.isScanning)

                    if viewModel.scanTotal > 0 {
                        ProgressView(
                            value: Double(viewModel.scannedCount),
                            total: Double(viewModel.scanTotal)
                        ) {
                            Text("进度 \(viewModel.scannedCount)/\(viewModel.scanTotal)")
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("成功 \(viewModel.scanSuccessCount)，失败/超时 \(viewModel.scanFailedCount)")
                            if !viewModel.currentScanTarget.isEmpty {
                                Text("当前：\(viewModel.currentScanTarget)")
                            }
                        }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }
                }

                Section("发现结果") {
                    if viewModel.scannedDevices.isEmpty {
                        Text(viewModel.isScanning ? "正在扫描..." : "暂无结果。")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(viewModel.scannedDevices) { scannedDevice in
                            Button {
                                viewModel.addScannedDevice(scannedDevice)
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(scannedDevice.title)
                                            .font(.headline)
                                        Spacer()
                                        Text(scannedDevice.device.protocolType.displayName)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }

                                    Text(scannedDevice.subtitle)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)

                                    HStack {
                                        if let statusCode = scannedDevice.statusCode {
                                            Text("HTTP \(statusCode)")
                                        }
                                        Text(scannedDevice.identifyReason)
                                    }
                                    .font(.caption)
                                    .foregroundStyle(.blue)

                                    if !scannedDevice.responsePreview.isEmpty {
                                        Text(scannedDevice.responsePreview)
                                            .font(.system(.caption, design: .monospaced))
                                            .lineLimit(3)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle("扫描设备")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("继续扫描") {
                        Task { await viewModel.scanSubnet() }
                    }
                    .disabled(viewModel.isScanning)
                }

                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        dismiss()
                    }
                }
            }
            .overlay {
                if viewModel.isScanning {
                    ProgressView()
                        .controlSize(.large)
                        .padding()
                        .background(.thinMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }
}
