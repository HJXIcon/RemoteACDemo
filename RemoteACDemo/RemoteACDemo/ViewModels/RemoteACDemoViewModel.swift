import Foundation
import Combine

@MainActor
final class RemoteACDemoViewModel: ObservableObject {
    @Published var devices: [ACDevice]
    @Published var selectedDeviceID: ACDevice.ID?
    @Published var currentState: ACState = .default
    @Published var logs: [ACCommandResult] = []
    @Published var errorMessage: String?
    @Published var isSending = false
    @Published var scannedDevices: [ScannedACDevice] = []
    @Published var isScanning = false
    @Published var scannedCount = 0
    @Published var scanTotal = 0
    @Published var scanSuccessCount = 0
    @Published var scanFailedCount = 0
    @Published var currentScanTarget = ""
    @Published var subnetPrefix = "192.168.1"

    private let router = ACCommandRouter()
    private let homeKitDiscovery = HomeKitDiscoveryService()
    private let localNetworkScanner = LocalNetworkScanner()
    private let logger = AppLogger.shared

    var selectedDevice: ACDevice? {
        get {
            devices.first { $0.id == selectedDeviceID }
        }
        set {
            selectedDeviceID = newValue?.id
        }
    }

    init() {
        let mock = ACDevice(
            name: "模拟空调",
            host: "mock.local",
            port: 80,
            brand: "Demo",
            protocolType: .mock,
            source: .sample,
            notes: "模拟器默认设备，不访问网络。"
        )

        let daikin = ACDevice(
            name: "Daikin 示例",
            host: "192.168.1.50",
            port: 80,
            brand: "Daikin",
            protocolType: .daikin,
            source: .sample,
            notes: "把 IP 改成真实 Daikin 网关后可测试。"
        )

        let generic = ACDevice(
            name: "Generic HTTP 示例",
            host: "192.168.1.60",
            port: 80,
            brand: "Generic",
            protocolType: .genericHTTP,
            endpointTemplate: "http://{host}:{port}/control?power={power}&mode={mode}&temperature={temperature}&fan={fan}&swing={swing}",
            source: .sample,
            notes: "适合 HTTP 红外盒子或自建网关。"
        )

        devices = [mock, daikin, generic]
        selectedDeviceID = mock.id
        logger.info(category: "ViewModel", message: "初始化示例设备", metadata: ["count": "\(devices.count)"])
    }

    func addDevice(_ device: ACDevice) {
        guard !devices.contains(where: { existing in
            existing.protocolType == device.protocolType &&
            existing.host == device.host &&
            existing.port == device.port
        }) else {
            logger.info(
                category: "Device",
                message: "设备已存在，切换选中项",
                metadata: deviceLogMetadata(device)
            )
            selectedDeviceID = devices.first(where: {
                $0.host == device.host && $0.port == device.port && $0.protocolType == device.protocolType
            })?.id
            return
        }

        devices.append(device)
        selectedDeviceID = device.id
        logger.info(category: "Device", message: "添加设备", metadata: deviceLogMetadata(device))
    }

    func addScannedDevice(_ scannedDevice: ScannedACDevice) {
        addDevice(scannedDevice.device)
    }

    func sendCurrentState() async {
        guard let device = selectedDevice else { return }

        isSending = true
        errorMessage = nil
        logger.info(category: "Command", message: "开始发送控制命令", metadata: deviceLogMetadata(device))
        defer { isSending = false }

        do {
            let result = try await router.send(state: currentState, to: device)
            logs.insert(result, at: 0)
            logger.info(
                category: "Command",
                message: "控制命令发送成功",
                metadata: [
                    "device": device.name,
                    "method": result.method,
                    "status": result.statusCode.map(String.init) ?? "none",
                    "responsePreview": String(result.responseBody.prefix(160))
                ]
            )
        } catch {
            errorMessage = error.localizedDescription
            logger.error(
                category: "Command",
                message: "控制命令发送失败",
                metadata: deviceLogMetadata(device).merging(["error": error.localizedDescription]) { _, new in new }
            )
        }
    }

    func refreshSelectedState() async {
        guard let device = selectedDevice else { return }

        isSending = true
        errorMessage = nil
        logger.info(category: "Command", message: "开始刷新设备状态", metadata: deviceLogMetadata(device))
        defer { isSending = false }

        do {
            if let state = try await router.fetchState(for: device) {
                currentState = state
                logger.info(category: "Command", message: "刷新设备状态成功", metadata: ["device": device.name])
            } else {
                logger.warning(category: "Command", message: "设备未返回可解析状态", metadata: deviceLogMetadata(device))
            }
        } catch {
            errorMessage = error.localizedDescription
            logger.error(
                category: "Command",
                message: "刷新设备状态失败",
                metadata: deviceLogMetadata(device).merging(["error": error.localizedDescription]) { _, new in new }
            )
        }
    }

    func discoverHomeKitDevices() async {
        logger.info(category: "HomeKit", message: "开始发现 HomeKit 设备")
        let discovered = await homeKitDiscovery.discoverDevices()
        for device in discovered where !devices.contains(where: { $0.name == device.name && $0.protocolType == .homeKit }) {
            devices.append(device)
            logger.info(category: "HomeKit", message: "发现 HomeKit 设备", metadata: deviceLogMetadata(device))
        }
        logger.info(category: "HomeKit", message: "HomeKit 发现结束", metadata: ["count": "\(discovered.count)"])
    }

    func scanBonjour() async {
        isScanning = true
        errorMessage = nil
        scannedCount = 0
        scanTotal = 0
        scanSuccessCount = 0
        scanFailedCount = 0
        currentScanTarget = "Bonjour"
        logger.info(category: "Scan", message: "开始 Bonjour 扫描")
        defer { isScanning = false }

        let results = await localNetworkScanner.browseBonjour()
        scanSuccessCount = results.count
        scannedCount = results.count
        scanTotal = results.count
        currentScanTarget = ""
        mergeScannedDevices(results)
        logger.info(category: "Scan", message: "Bonjour 扫描结束", metadata: ["success": "\(results.count)"])
    }

    func scanSubnet() async {
        let prefix = subnetPrefix.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prefix.isEmpty else {
            errorMessage = "请输入网段前缀，例如 192.168.1。"
            logger.warning(category: "Scan", message: "网段扫描被拒绝，前缀为空")
            return
        }

        isScanning = true
        errorMessage = nil
        scannedCount = 0
        scanTotal = 254 * 4
        scanSuccessCount = 0
        scanFailedCount = 0
        currentScanTarget = ""
        logger.info(category: "Scan", message: "开始网段扫描", metadata: ["prefix": prefix, "total": "\(scanTotal)"])
        defer {
            isScanning = false
            currentScanTarget = ""
            logger.info(
                category: "Scan",
                message: "网段扫描结束",
                metadata: [
                    "completed": "\(scannedCount)",
                    "success": "\(scanSuccessCount)",
                    "failed": "\(scanFailedCount)"
                ]
            )
        }

        await localNetworkScanner.scanSubnet(
            prefix: prefix,
            onProgress: { [weak self] progress in
                await MainActor.run {
                    self?.scannedCount = progress.completed
                    self?.scanTotal = progress.total
                    self?.scanSuccessCount = progress.success
                    self?.scanFailedCount = progress.failed
                    self?.currentScanTarget = progress.currentTarget
                }
            },
            onDeviceFound: { [weak self] device in
                await MainActor.run {
                    self?.mergeScannedDevices([device])
                    self?.logger.info(
                        category: "Scan",
                        message: "网段扫描命中设备",
                        metadata: [
                            "name": device.device.name,
                            "host": device.device.host,
                            "port": "\(device.device.port)",
                            "protocol": device.device.protocolType.displayName,
                            "endpoint": device.matchedEndpoint,
                            "status": device.statusCode.map(String.init) ?? "none",
                            "reason": device.identifyReason
                        ]
                    )
                }
            }
        )
    }

    private func mergeScannedDevices(_ newDevices: [ScannedACDevice]) {
        for device in newDevices where !scannedDevices.contains(where: { existing in
            existing.device.host == device.device.host &&
            existing.device.port == device.device.port &&
            existing.device.protocolType == device.device.protocolType
        }) {
            scannedDevices.append(device)
        }
    }

    private func deviceLogMetadata(_ device: ACDevice) -> [String: String] {
        [
            "name": device.name,
            "host": device.host,
            "port": "\(device.port)",
            "protocol": device.protocolType.displayName,
            "source": device.source.rawValue
        ]
    }
}
