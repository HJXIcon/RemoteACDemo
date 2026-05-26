import Foundation

#if canImport(HomeKit)
import HomeKit

final class HomeKitDiscoveryService: NSObject, HMHomeManagerDelegate {
    private let manager = HMHomeManager()
    private var continuation: CheckedContinuation<[ACDevice], Never>?

    override init() {
        super.init()
        manager.delegate = self
    }

    func discoverDevices() async -> [ACDevice] {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            resumeIfReady()
        }
    }

    func homeManagerDidUpdateHomes(_ manager: HMHomeManager) {
        resumeIfReady()
    }

    private func resumeIfReady() {
        guard let continuation else { return }

        let devices = manager.homes.flatMap { home in
            home.accessories
                .filter { !$0.services.isEmpty }
                .map { accessory in
                    ACDevice(
                        name: accessory.name,
                        protocolType: .homeKit,
                        source: .homeKit,
                        notes: "HomeKit 设备来自 \(home.name)，当前 Demo 只做发现占位。"
                    )
                }
        }

        AppLogger.shared.info(category: "HomeKit", message: "HomeKit manager 已更新", metadata: ["homes": "\(manager.homes.count)", "devices": "\(devices.count)"])
        self.continuation = nil
        continuation.resume(returning: devices)
    }
}
#else
final class HomeKitDiscoveryService {
    func discoverDevices() async -> [ACDevice] {
        AppLogger.shared.warning(category: "HomeKit", message: "当前环境不可导入 HomeKit")
        []
    }
}
#endif
