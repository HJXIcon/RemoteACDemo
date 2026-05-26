import Foundation

struct MockACController: ACControllerProtocol {
    let protocolType: ACProtocolType = .mock

    func send(state: ACState, to device: ACDevice) async throws -> ACCommandResult {
        AppLogger.shared.info(category: "Mock", message: "发送 Mock 控制命令", metadata: ["device": device.name])
        try await Task.sleep(nanoseconds: 250_000_000)

        let body = """
        power=\(state.power)
        mode=\(state.mode.rawValue)
        temp=\(state.targetTemperatureCelsius)
        fan=\(state.fanSpeed.rawValue)
        swing=\(state.swing.rawValue)
        """

        AppLogger.shared.info(category: "Mock", message: "Mock 控制命令成功", metadata: ["responsePreview": String(body.prefix(160))])
        return ACCommandResult(
            protocolType: protocolType,
            requestDescription: "mock://\(device.name)/control",
            method: "MOCK",
            statusCode: 200,
            responseBody: body,
            timestamp: Date()
        )
    }
}
