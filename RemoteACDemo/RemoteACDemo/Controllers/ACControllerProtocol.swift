import Foundation

protocol ACControllerProtocol {
    var protocolType: ACProtocolType { get }

    func send(state: ACState, to device: ACDevice) async throws -> ACCommandResult
    func fetchState(for device: ACDevice) async throws -> ACState?
}

extension ACControllerProtocol {
    func fetchState(for device: ACDevice) async throws -> ACState? {
        nil
    }
}
