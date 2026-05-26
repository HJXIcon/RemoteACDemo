import Foundation

struct DaikinLANController: ACControllerProtocol {
    let protocolType: ACProtocolType = .daikin

    func fetchState(for device: ACDevice) async throws -> ACState? {
        AppLogger.shared.info(category: "Daikin", message: "读取 Daikin 状态", metadata: deviceMetadata(device))
        let body = try await fetchControlBody(for: device)
        AppLogger.shared.info(
            category: "Daikin",
            message: "读取 Daikin 状态成功",
            metadata: ["responsePreview": String(body.prefix(160))]
        )
        return parseDaikinState(body)
    }

    func send(state: ACState, to device: ACDevice) async throws -> ACCommandResult {
        let existingBody: String?
        do {
            existingBody = try await fetchControlBody(for: device)
            AppLogger.shared.info(category: "Daikin", message: "发送前读取状态成功", metadata: ["device": device.name])
        } catch {
            existingBody = nil
            AppLogger.shared.warning(
                category: "Daikin",
                message: "发送前读取状态失败，将使用 UI 当前状态直发",
                metadata: deviceMetadata(device).merging(["error": error.localizedDescription]) { _, new in new }
            )
        }

        let existingValues = existingBody.map(parseDaikinPairs) ?? [:]
        var values = existingValues
        values["pow"] = state.power ? "1" : "0"
        values["mode"] = daikinModeValue(state.mode)
        values["stemp"] = "\(state.targetTemperatureCelsius)"
        values["shum"] = values["shum"] ?? "0"
        values["f_rate"] = daikinFanValue(state.fanSpeed)
        values["f_dir"] = daikinSwingValue(state.swing)

        let requiredOrder = ["pow", "mode", "stemp", "shum", "f_rate", "f_dir"]
        let knownItems = requiredOrder.map { key in
            URLQueryItem(name: key, value: values[key])
        }

        let extraItems = values
            .filter { key, _ in !requiredOrder.contains(key) }
            .sorted { $0.key < $1.key }
            .map { URLQueryItem(name: $0.key, value: $0.value) }

        let url = try makeURL(device: device, path: "/aircon/set_control_info", queryItems: knownItems + extraItems)
        AppLogger.shared.info(category: "Daikin", message: "发送 Daikin 控制命令", metadata: ["url": url.absoluteString])
        let response = try await get(url: url)
        AppLogger.shared.info(
            category: "Daikin",
            message: "Daikin 控制命令成功",
            metadata: [
                "status": "\(response.statusCode)",
                "responsePreview": String(response.body.prefix(160))
            ]
        )

        return ACCommandResult(
            protocolType: protocolType,
            requestDescription: url.absoluteString,
            method: "GET",
            statusCode: response.statusCode,
            responseBody: response.body,
            timestamp: Date()
        )
    }

    private func fetchControlBody(for device: ACDevice) async throws -> String {
        let primaryURL = try makeURL(device: device, path: "/aircon/get_control_info", queryItems: [])
        do {
            AppLogger.shared.debug(category: "Daikin", message: "尝试主状态接口", metadata: ["url": primaryURL.absoluteString])
            return try await get(url: primaryURL).body
        } catch {
            let fallbackURL = try makeURL(device: device, path: "/api/aircon/status", queryItems: [])
            AppLogger.shared.warning(
                category: "Daikin",
                message: "主状态接口失败，尝试备用接口",
                metadata: [
                    "primaryURL": primaryURL.absoluteString,
                    "fallbackURL": fallbackURL.absoluteString,
                    "error": error.localizedDescription
                ]
            )
            return try await get(url: fallbackURL).body
        }
    }

    private func makeURL(device: ACDevice, path: String, queryItems: [URLQueryItem]) throws -> URL {
        guard !device.host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw RemoteACError.missingHost
        }

        var components = URLComponents()
        components.scheme = "http"
        components.host = device.host
        components.port = device.port
        components.path = path
        components.queryItems = queryItems.isEmpty ? nil : queryItems

        guard let url = components.url else {
            throw RemoteACError.invalidURL("\(device.host):\(device.port)\(path)")
        }
        return url
    }

    private func get(url: URL) async throws -> (body: String, statusCode: Int) {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 8

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw RemoteACError.emptyHTTPResponse
        }

        let body = String(data: data, encoding: .utf8) ?? ""
        guard (200..<300).contains(http.statusCode) else {
            throw RemoteACError.networkStatus(http.statusCode, body)
        }
        return (body, http.statusCode)
    }

    private func deviceMetadata(_ device: ACDevice) -> [String: String] {
        [
            "name": device.name,
            "host": device.host,
            "port": "\(device.port)"
        ]
    }

    private func parseDaikinState(_ body: String) -> ACState {
        let values = parseDaikinPairs(body)
        return ACState(
            power: values["pow"] == "1",
            mode: modeFromDaikin(values["mode"] ?? "3"),
            targetTemperatureCelsius: Int(Double(values["stemp"] ?? "26") ?? 26),
            fanSpeed: fanFromDaikin(values["f_rate"] ?? "A"),
            swing: swingFromDaikin(values["f_dir"] ?? "0"),
            lastUpdatedAt: Date()
        )
    }

    private func parseDaikinPairs(_ body: String) -> [String: String] {
        let pairs = body
            .split(separator: ",")
            .flatMap { $0.split(separator: "&") }
            .compactMap { item -> (String, String)? in
                let parts = item.split(separator: "=", maxSplits: 1)
                guard parts.count == 2 else { return nil }
                return (String(parts[0]), String(parts[1]))
            }

        return Dictionary(uniqueKeysWithValues: pairs)
    }

    private func daikinModeValue(_ mode: ACMode) -> String {
        switch mode {
        case .auto: return "0"
        case .dry: return "2"
        case .cold: return "3"
        case .heat: return "4"
        case .fan: return "6"
        }
    }

    private func modeFromDaikin(_ value: String) -> ACMode {
        switch value {
        case "0": return .auto
        case "2": return .dry
        case "4": return .heat
        case "6": return .fan
        default: return .cold
        }
    }

    private func daikinFanValue(_ fan: FanSpeed) -> String {
        switch fan {
        case .auto: return "A"
        case .low: return "3"
        case .medium: return "5"
        case .high: return "7"
        }
    }

    private func fanFromDaikin(_ value: String) -> FanSpeed {
        switch value.uppercased() {
        case "3": return .low
        case "5": return .medium
        case "7": return .high
        default: return .auto
        }
    }

    private func daikinSwingValue(_ swing: SwingDirection) -> String {
        switch swing {
        case .off: return "0"
        case .vertical: return "1"
        case .horizontal: return "2"
        case .both: return "3"
        }
    }

    private func swingFromDaikin(_ value: String) -> SwingDirection {
        switch value {
        case "1": return .vertical
        case "2": return .horizontal
        case "3": return .both
        default: return .off
        }
    }
}
