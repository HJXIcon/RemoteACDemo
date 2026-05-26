import Foundation

struct GenericHTTPController: ACControllerProtocol {
    let protocolType: ACProtocolType = .genericHTTP

    func send(state: ACState, to device: ACDevice) async throws -> ACCommandResult {
        let url = try makeURL(device: device, state: state)
        var request = URLRequest(url: url)
        request.httpMethod = device.httpMethod.rawValue
        request.timeoutInterval = 8

        let headers = parseHeaders(device.headerText)
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }

        var requestBody: String?
        if device.httpMethod == .post {
            let body = applyTemplate(device.bodyTemplate ?? "", device: device, state: state)
            if !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                requestBody = body
                request.httpBody = Data(body.utf8)
                if request.value(forHTTPHeaderField: "Content-Type") == nil {
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                }
            }
        }

        AppLogger.shared.info(
            category: "GenericHTTP",
            message: "发送 Generic HTTP 命令",
            metadata: [
                "method": device.httpMethod.rawValue,
                "url": url.absoluteString,
                "headerKeys": headers.keys.sorted().joined(separator: ","),
                "bodyPreview": requestBody.map { String($0.prefix(160)) } ?? ""
            ]
        )

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            AppLogger.shared.error(
                category: "GenericHTTP",
                message: "Generic HTTP 请求失败",
                metadata: [
                    "method": device.httpMethod.rawValue,
                    "url": url.absoluteString,
                    "error": error.localizedDescription
                ]
            )
            throw error
        }

        guard let http = response as? HTTPURLResponse else {
            AppLogger.shared.error(category: "GenericHTTP", message: "Generic HTTP 没有返回 HTTP 响应", metadata: ["url": url.absoluteString])
            throw RemoteACError.emptyHTTPResponse
        }

        let body = String(data: data, encoding: .utf8) ?? ""
        guard (200..<300).contains(http.statusCode) else {
            AppLogger.shared.error(
                category: "GenericHTTP",
                message: "Generic HTTP 返回非 2xx",
                metadata: [
                    "status": "\(http.statusCode)",
                    "responsePreview": String(body.prefix(160))
                ]
            )
            throw RemoteACError.networkStatus(http.statusCode, body)
        }
        AppLogger.shared.info(
            category: "GenericHTTP",
            message: "Generic HTTP 命令成功",
            metadata: [
                "status": "\(http.statusCode)",
                "responsePreview": String(body.prefix(160))
            ]
        )

        return ACCommandResult(
            protocolType: protocolType,
            requestDescription: url.absoluteString,
            method: device.httpMethod.rawValue,
            requestBody: requestBody,
            statusCode: http.statusCode,
            responseBody: body,
            timestamp: Date()
        )
    }

    private func makeURL(device: ACDevice, state: ACState) throws -> URL {
        guard !device.host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw RemoteACError.missingHost
        }

        let template = device.endpointTemplate?.isEmpty == false
            ? device.endpointTemplate!
            : "http://{host}:{port}/control?power={power}&mode={mode}&temperature={temperature}&fan={fan}&swing={swing}"

        let value = applyTemplate(template, device: device, state: state)

        guard let url = URL(string: value) else {
            throw RemoteACError.invalidURL(value)
        }
        return url
    }

    private func applyTemplate(_ template: String, device: ACDevice, state: ACState) -> String {
        template
            .replacingOccurrences(of: "{host}", with: device.host)
            .replacingOccurrences(of: "{port}", with: "\(device.port)")
            .replacingOccurrences(of: "{power}", with: state.power ? "on" : "off")
            .replacingOccurrences(of: "{mode}", with: state.mode.rawValue)
            .replacingOccurrences(of: "{temperature}", with: "\(state.targetTemperatureCelsius)")
            .replacingOccurrences(of: "{fan}", with: state.fanSpeed.rawValue)
            .replacingOccurrences(of: "{swing}", with: state.swing.rawValue)
    }

    private func parseHeaders(_ text: String?) -> [String: String] {
        guard let text else { return [:] }

        var headers: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let key = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
            let value = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
            if !key.isEmpty, !value.isEmpty {
                headers[key] = value
            }
        }
        return headers
    }
}
