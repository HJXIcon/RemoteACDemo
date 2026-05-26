import Foundation

struct UnsupportedACController: ACControllerProtocol {
    let protocolType: ACProtocolType

    func send(state: ACState, to device: ACDevice) async throws -> ACCommandResult {
        AppLogger.shared.warning(
            category: "Command",
            message: "协议占位，未实现真实控制",
            metadata: [
                "name": device.name,
                "protocol": protocolType.displayName
            ]
        )
        throw RemoteACError.unsupportedProtocol(protocolType)
    }
}
