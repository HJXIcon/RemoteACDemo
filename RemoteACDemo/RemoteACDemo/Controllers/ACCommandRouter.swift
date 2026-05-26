import Foundation

struct ACCommandRouter {
    func send(state: ACState, to device: ACDevice) async throws -> ACCommandResult {
        try await controller(for: device.protocolType).send(state: state, to: device)
    }

    func fetchState(for device: ACDevice) async throws -> ACState? {
        try await controller(for: device.protocolType).fetchState(for: device)
    }

    private func controller(for type: ACProtocolType) -> ACControllerProtocol {
        switch type {
        case .mock:
            return MockACController()
        case .daikin:
            return DaikinLANController()
        case .genericHTTP:
            return GenericHTTPController()
        case .homeKit, .gree, .midea, .broadlink, .genericIR, .acFreedom:
            return UnsupportedACController(protocolType: type)
        }
    }
}
