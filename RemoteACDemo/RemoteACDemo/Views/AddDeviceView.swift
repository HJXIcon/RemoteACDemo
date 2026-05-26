import SwiftUI

struct AddDeviceView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var name = "我的空调"
    @State private var host = "192.168.1.100"
    @State private var portText = "80"
    @State private var brand = ""
    @State private var protocolType: ACProtocolType = .genericHTTP
    @State private var httpMethod: HTTPMethod = .get
    @State private var endpointTemplate = "http://{host}:{port}/control?power={power}&mode={mode}&temperature={temperature}&fan={fan}&swing={swing}"
    @State private var bodyTemplate = """
    {
      "power": "{power}",
      "mode": "{mode}",
      "temperature": {temperature},
      "fan": "{fan}",
      "swing": "{swing}"
    }
    """
    @State private var headerText = "Content-Type: application/json"

    let onAdd: (ACDevice) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("基础信息") {
                    TextField("名称", text: $name)
                    TextField("品牌", text: $brand)
                    TextField("IP 或主机名", text: $host)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("端口", text: $portText)
                        .keyboardType(.numberPad)
                }

                Section("协议") {
                    Picker("协议类型", selection: $protocolType) {
                        ForEach(ACProtocolType.allCases) { type in
                            Text(type.displayName).tag(type)
                        }
                    }

                    if !protocolType.isImplementedInDemo {
                        Text("当前 Demo 只保留 \(protocolType.displayName) 的接口，不发送真实命令。")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }

                if protocolType == .genericHTTP {
                    Section("HTTP 请求") {
                        Picker("方法", selection: $httpMethod) {
                            ForEach(HTTPMethod.allCases) { method in
                                Text(method.rawValue).tag(method)
                            }
                        }
                        .pickerStyle(.segmented)

                        TextEditor(text: $endpointTemplate)
                            .font(.system(.footnote, design: .monospaced))
                            .frame(minHeight: 96)
                        Text("可用占位符：{host} {port} {power} {mode} {temperature} {fan} {swing}")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    Section("Headers") {
                        TextEditor(text: $headerText)
                            .font(.system(.footnote, design: .monospaced))
                            .frame(minHeight: 72)
                        Text("每行一个 Header，格式：Key: Value")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    if httpMethod == .post {
                        Section("JSON Body 模板") {
                            TextEditor(text: $bodyTemplate)
                                .font(.system(.footnote, design: .monospaced))
                                .frame(minHeight: 140)
                        }
                    }
                }
            }
            .navigationTitle("添加设备")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        addDevice()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func addDevice() {
        let device = ACDevice(
            name: name,
            host: host,
            port: Int(portText) ?? 80,
            brand: brand.isEmpty ? nil : brand,
            protocolType: protocolType,
            endpointTemplate: protocolType == .genericHTTP ? endpointTemplate : nil,
            httpMethod: protocolType == .genericHTTP ? httpMethod : .get,
            bodyTemplate: protocolType == .genericHTTP && httpMethod == .post ? bodyTemplate : nil,
            headerText: protocolType == .genericHTTP ? headerText : nil,
            source: .manualIP
        )

        onAdd(device)
        dismiss()
    }
}
