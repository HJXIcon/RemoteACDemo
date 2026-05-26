import Foundation

struct ScanProgress: Sendable {
    let completed: Int
    let total: Int
    let success: Int
    let failed: Int
    let currentTarget: String
}

struct LocalNetworkScanner {
    private let ports = [80, 8080, 8888, 8899]
    private let endpoints = [
        "/aircon/get_control_info",
        "/aircon/basic_info",
        "/common/basic_info",
        "/api/aircon/status",
        "/api/info",
        "/api/status",
        "/device/status",
        "/info",
        "/status"
    ]

    func browseBonjour(scanSeconds: TimeInterval = 4) async -> [ScannedACDevice] {
        AppLogger.shared.info(category: "Scan", message: "启动 Bonjour 解析", metadata: ["timeout": "\(scanSeconds)"])
        let results = await BonjourResolver(serviceTypes: ["_http._tcp.", "_hap._tcp."], timeout: scanSeconds).resolve()
        AppLogger.shared.info(category: "Scan", message: "Bonjour 解析结束", metadata: ["count": "\(results.count)"])
        return results
    }

    func scanSubnet(
        prefix: String,
        onProgress: @escaping @Sendable (ScanProgress) async -> Void,
        onDeviceFound: @escaping @Sendable (ScannedACDevice) async -> Void
    ) async {
        let cleanedPrefix = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isValidIPv4Prefix(cleanedPrefix) else {
            AppLogger.shared.warning(category: "Scan", message: "网段格式无效", metadata: ["prefix": cleanedPrefix])
            await onProgress(ScanProgress(completed: 0, total: 0, success: 0, failed: 0, currentTarget: "网段格式无效"))
            return
        }

        let targets = (1...254).flatMap { lastOctet in
            ports.map { port in
                ScanTarget(host: "\(cleanedPrefix).\(lastOctet)", port: port)
            }
        }

        let total = targets.count
        var completed = 0
        var success = 0
        var failed = 0
        AppLogger.shared.info(category: "Scan", message: "启动 HTTP 网段探测", metadata: ["prefix": cleanedPrefix, "targets": "\(total)"])

        await withTaskGroup(of: ProbeResult.self) { group in
            var iterator = targets.makeIterator()

            for _ in 0..<16 {
                guard let target = iterator.next() else { break }
                group.addTask {
                    await probe(target: target)
                }
            }

            while let result = await group.next() {
                completed += 1

                switch result {
                case .found(let device):
                    success += 1
                    await onDeviceFound(device)
                    await onProgress(ScanProgress(
                        completed: completed,
                        total: total,
                        success: success,
                        failed: failed,
                        currentTarget: "\(device.device.host):\(device.device.port)"
                    ))
                case .miss(let target):
                    failed += 1
                    await onProgress(ScanProgress(
                        completed: completed,
                        total: total,
                        success: success,
                        failed: failed,
                        currentTarget: "\(target.host):\(target.port)"
                    ))
                }

                if let nextTarget = iterator.next() {
                    group.addTask {
                        await probe(target: nextTarget)
                    }
                }
            }
        }

        AppLogger.shared.info(
            category: "Scan",
            message: "HTTP 网段探测结束",
            metadata: [
                "completed": "\(completed)",
                "success": "\(success)",
                "failed": "\(failed)"
            ]
        )
    }

    private func probe(target: ScanTarget) async -> ProbeResult {
        for endpoint in endpoints {
            guard let url = URL(string: "http://\(target.host):\(target.port)\(endpoint)") else {
                continue
            }

            do {
                let (body, statusCode) = try await get(url: url)
                guard (200..<300).contains(statusCode) else {
                    continue
                }

                let classification = classify(body: body, endpoint: endpoint)
                let brand = classification.protocolType == .daikin ? "Daikin" : "Generic"
                let name = classification.protocolType == .daikin
                    ? "Daikin \(target.host)"
                    : "HTTP 设备 \(target.host):\(target.port)"

                let device = ACDevice(
                    name: name,
                    host: target.host,
                    port: target.port,
                    brand: brand,
                    protocolType: classification.protocolType,
                    endpointTemplate: classification.protocolType == .genericHTTP ? "http://{host}:{port}/control?power={power}&mode={mode}&temperature={temperature}&fan={fan}&swing={swing}" : nil,
                    source: .lanProbe,
                    notes: "HTTP \(statusCode)，命中 \(endpoint)。\(classification.reason)"
                )

                AppLogger.shared.info(
                    category: "Scan",
                    message: "HTTP 探测命中",
                    metadata: [
                        "host": target.host,
                        "port": "\(target.port)",
                        "endpoint": endpoint,
                        "status": "\(statusCode)",
                        "protocol": classification.protocolType.displayName,
                        "reason": classification.reason,
                        "responsePreview": String(body.prefix(160))
                    ]
                )
                return .found(ScannedACDevice(
                    device: device,
                    matchedEndpoint: endpoint,
                    statusCode: statusCode,
                    identifyReason: classification.reason,
                    responsePreview: String(body.prefix(240))
                ))
            } catch {
                continue
            }
        }

        return .miss(target)
    }

    private func get(url: URL) async throws -> (String, Int) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 1.5
        configuration.timeoutIntervalForResource = 1.5

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 1.5

        let (data, response) = try await URLSession(configuration: configuration).data(for: request)
        let body = String(data: data, encoding: .utf8) ?? ""
        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
        return (body, statusCode)
    }

    private func classify(body: String, endpoint: String) -> (protocolType: ACProtocolType, reason: String) {
        let lowercased = body.lowercased()
        if lowercased.contains("pow="),
           lowercased.contains("mode="),
           lowercased.contains("stemp=") {
            return (.daikin, "响应含 pow/mode/stemp，识别为 Daikin LAN")
        }

        if lowercased.contains("daikin") {
            return (.daikin, "响应含 daikin，识别为 Daikin LAN")
        }

        return (.genericHTTP, "HTTP 2xx 响应，识别为 Generic HTTP")
    }

    private func isValidIPv4Prefix(_ prefix: String) -> Bool {
        let parts = prefix.split(separator: ".")
        guard parts.count == 3 else { return false }
        return parts.allSatisfy { part in
            guard let value = Int(part), value >= 0, value <= 255 else { return false }
            return String(value) == part
        }
    }
}

private struct ScanTarget: Sendable {
    let host: String
    let port: Int
}

private enum ProbeResult: Sendable {
    case found(ScannedACDevice)
    case miss(ScanTarget)
}

private final class BonjourResolver: NSObject, NetServiceBrowserDelegate, NetServiceDelegate {
    private let serviceTypes: [String]
    private let timeout: TimeInterval
    private var browsers: [NetServiceBrowser] = []
    private var services: [NetService] = []
    private var results: [ScannedACDevice] = []
    private var continuation: CheckedContinuation<[ScannedACDevice], Never>?
    private var didFinish = false

    init(serviceTypes: [String], timeout: TimeInterval) {
        self.serviceTypes = serviceTypes
        self.timeout = timeout
    }

    func resolve() async -> [ScannedACDevice] {
        await withCheckedContinuation { continuation in
            self.continuation = continuation

            for serviceType in serviceTypes {
                let browser = NetServiceBrowser()
                browser.delegate = self
                browsers.append(browser)
                browser.searchForServices(ofType: serviceType, inDomain: "local.")
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
                self.finish()
            }
        }
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        service.delegate = self
        services.append(service)
        service.resolve(withTimeout: 2)
    }

    func netServiceDidResolveAddress(_ sender: NetService) {
        if let scannedDevice = makeScannedDevice(from: sender) {
            results.append(scannedDevice)
            AppLogger.shared.info(
                category: "Scan",
                message: "Bonjour 解析到服务",
                metadata: [
                    "name": scannedDevice.device.name,
                    "host": scannedDevice.device.host,
                    "port": "\(scannedDevice.device.port)",
                    "protocol": scannedDevice.device.protocolType.displayName
                ]
            )
        }
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
        AppLogger.shared.error(category: "Scan", message: "Bonjour 搜索失败", metadata: ["error": "\(errorDict)"])
        finish()
    }

    private func finish() {
        guard !didFinish else { return }
        didFinish = true

        browsers.forEach { $0.stop() }
        services.forEach { $0.stop() }

        let unique = Dictionary(grouping: results) { result in
            "\(result.device.host):\(result.device.port):\(result.device.protocolType.rawValue):\(result.device.name)"
        }
        .compactMap { $0.value.first }
        .sorted { $0.title < $1.title }

        continuation?.resume(returning: unique)
        continuation = nil
    }

    private func makeScannedDevice(from service: NetService) -> ScannedACDevice? {
        let type = service.type
        let host = service.hostName ?? service.name
        let port = service.port > 0 ? service.port : 80
        let protocolType: ACProtocolType = type == "_hap._tcp." ? .homeKit : .genericHTTP
        let endpoint = "\(type) local."
        let reason = protocolType == .homeKit ? "Bonjour 解析到 HomeKit 服务" : "Bonjour 解析到 HTTP 服务"

        let device = ACDevice(
            name: service.name,
            host: host,
            port: port,
            brand: protocolType == .homeKit ? "HomeKit" : "Bonjour",
            protocolType: protocolType,
            endpointTemplate: protocolType == .genericHTTP ? "http://{host}:{port}/control?power={power}&mode={mode}&temperature={temperature}&fan={fan}&swing={swing}" : nil,
            source: .bonjour,
            notes: "\(reason)，host=\(host)，port=\(port)。"
        )

        return ScannedACDevice(
            device: device,
            matchedEndpoint: endpoint,
            statusCode: nil,
            identifyReason: reason,
            responsePreview: "Bonjour service: \(service.name), host: \(host), port: \(port)"
        )
    }
}
