import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = RemoteACDemoViewModel()
    @State private var isAddingDevice = false
    @State private var isScanningDevices = false
    @State private var isShowingDeveloperLog = false

    var body: some View {
        NavigationSplitView {
            List {
                ForEach(Array(viewModel.devices.enumerated()), id: \.element.id) { _, device in
                    Button {
                        viewModel.selectedDeviceID = device.id
                        AppLogger.shared.info(
                            category: "Device",
                            message: "选择设备",
                            metadata: [
                                "name": device.name,
                                "host": device.host,
                                "port": "\(device.port)",
                                "protocol": device.protocolType.displayName
                            ]
                        )
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(device.name)
                                    .font(.headline)
                                Text(device.protocolType.displayName)
                                    .font(.caption)
                                    .foregroundColor(device.protocolType.isImplementedInDemo ? .secondary : .orange)
                            }

                            Spacer()

                            if viewModel.selectedDeviceID == device.id {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.blue)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle("设备")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        isScanningDevices = true
                    } label: {
                        Label("扫描", systemImage: "dot.radiowaves.left.and.right")
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isAddingDevice = true
                    } label: {
                        Label("添加", systemImage: "plus")
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isShowingDeveloperLog = true
                    } label: {
                        Label("日志", systemImage: "doc.text.magnifyingglass")
                    }
                }
            }
        } detail: {
            if let device = viewModel.selectedDevice {
                ControlPanelView(device: device)
                    .environmentObject(viewModel)
            } else {
                ContentUnavailableView("请选择设备", systemImage: "air.conditioner.horizontal")
            }
        }
        .sheet(isPresented: $isAddingDevice) {
            AddDeviceView { device in
                viewModel.addDevice(device)
            }
        }
        .sheet(isPresented: $isScanningDevices) {
            ScanDevicesView()
                .environmentObject(viewModel)
        }
        .sheet(isPresented: $isShowingDeveloperLog) {
            DeveloperLogView()
        }
    }
}
