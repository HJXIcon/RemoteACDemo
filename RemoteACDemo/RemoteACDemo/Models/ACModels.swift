import Foundation

enum ACProtocolType: String, CaseIterable, Codable, Identifiable {
    case mock
    case daikin
    case genericHTTP
    case homeKit
    case gree
    case midea
    case broadlink
    case genericIR
    case acFreedom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .mock: return "Mock"
        case .daikin: return "Daikin LAN"
        case .genericHTTP: return "Generic HTTP"
        case .homeKit: return "HomeKit"
        case .gree: return "Gree"
        case .midea: return "Midea"
        case .broadlink: return "Broadlink"
        case .genericIR: return "Generic IR"
        case .acFreedom: return "AC Freedom"
        }
    }

    var isImplementedInDemo: Bool {
        switch self {
        case .mock, .daikin, .genericHTTP:
            return true
        case .homeKit, .gree, .midea, .broadlink, .genericIR, .acFreedom:
            return false
        }
    }
}

enum DiscoverySource: String, Codable {
    case sample
    case manualIP
    case homeKit
    case bonjour
    case lanProbe
    case cloudAccount
}

enum HTTPMethod: String, CaseIterable, Codable, Identifiable {
    case get = "GET"
    case post = "POST"

    var id: String { rawValue }
}

enum ACMode: String, CaseIterable, Codable, Identifiable {
    case auto
    case cold
    case heat
    case dry
    case fan

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return "自动"
        case .cold: return "制冷"
        case .heat: return "制热"
        case .dry: return "除湿"
        case .fan: return "送风"
        }
    }
}

enum FanSpeed: String, CaseIterable, Codable, Identifiable {
    case auto
    case low
    case medium
    case high

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return "自动"
        case .low: return "低"
        case .medium: return "中"
        case .high: return "高"
        }
    }
}

enum SwingDirection: String, CaseIterable, Codable, Identifiable {
    case off
    case vertical
    case horizontal
    case both

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .off: return "关闭"
        case .vertical: return "上下"
        case .horizontal: return "左右"
        case .both: return "上下左右"
        }
    }
}

struct ACState: Codable, Equatable {
    var power: Bool
    var mode: ACMode
    var targetTemperatureCelsius: Int
    var fanSpeed: FanSpeed
    var swing: SwingDirection
    var lastUpdatedAt: Date?

    static let `default` = ACState(
        power: false,
        mode: .cold,
        targetTemperatureCelsius: 26,
        fanSpeed: .auto,
        swing: .off,
        lastUpdatedAt: nil
    )
}

struct ACDevice: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var host: String
    var port: Int
    var macAddress: String?
    var brand: String?
    var protocolType: ACProtocolType
    var endpointTemplate: String?
    var httpMethod: HTTPMethod
    var bodyTemplate: String?
    var headerText: String?
    var source: DiscoverySource
    var notes: String?

    init(
        id: UUID = UUID(),
        name: String,
        host: String = "",
        port: Int = 80,
        macAddress: String? = nil,
        brand: String? = nil,
        protocolType: ACProtocolType,
        endpointTemplate: String? = nil,
        httpMethod: HTTPMethod = .get,
        bodyTemplate: String? = nil,
        headerText: String? = nil,
        source: DiscoverySource,
        notes: String? = nil
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.macAddress = macAddress
        self.brand = brand
        self.protocolType = protocolType
        self.endpointTemplate = endpointTemplate
        self.httpMethod = httpMethod
        self.bodyTemplate = bodyTemplate
        self.headerText = headerText
        self.source = source
        self.notes = notes
    }
}

struct ScannedACDevice: Identifiable, Hashable {
    let id = UUID()
    let device: ACDevice
    let matchedEndpoint: String
    let statusCode: Int?
    let identifyReason: String
    let responsePreview: String

    var title: String {
        device.name
    }

    var subtitle: String {
        if device.host.isEmpty {
            return "\(device.protocolType.displayName) · \(matchedEndpoint) · \(identifyReason)"
        }
        return "\(device.protocolType.displayName) · \(device.host):\(device.port) · \(matchedEndpoint)"
    }
}

struct ACCommandResult: Identifiable {
    let id = UUID()
    let protocolType: ACProtocolType
    let requestDescription: String
    let method: String
    let requestBody: String?
    let statusCode: Int?
    let responseBody: String
    let timestamp: Date

    init(
        protocolType: ACProtocolType,
        requestDescription: String,
        method: String = "GET",
        requestBody: String? = nil,
        statusCode: Int? = nil,
        responseBody: String,
        timestamp: Date
    ) {
        self.protocolType = protocolType
        self.requestDescription = requestDescription
        self.method = method
        self.requestBody = requestBody
        self.statusCode = statusCode
        self.responseBody = responseBody
        self.timestamp = timestamp
    }
}

enum RemoteACError: LocalizedError {
    case missingHost
    case invalidURL(String)
    case emptyHTTPResponse
    case unsupportedProtocol(ACProtocolType)
    case networkStatus(Int, String)
    case homeKitEntitlementRequired

    var errorDescription: String? {
        switch self {
        case .missingHost:
            return "设备 IP 或主机名为空。"
        case .invalidURL(let value):
            return "URL 无效：\(value)"
        case .emptyHTTPResponse:
            return "设备没有返回 HTTP 响应。"
        case .unsupportedProtocol(let type):
            return "\(type.displayName) 在当前 Demo 中只保留接口，尚未实现真实控制。"
        case .networkStatus(let code, let body):
            return "HTTP 状态码 \(code)：\(body)"
        case .homeKitEntitlementRequired:
            return "HomeKit 真机控制需要 Apple Developer HomeKit entitlement。"
        }
    }
}
