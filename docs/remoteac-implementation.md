# RemoteAC 空调遥控实现分析文档

本文基于本机已安装的 `/Applications/RemoteAC.app` 做静态分析，目标是为新的 Swift 空调遥控器项目提供可落地的实现参考。

结论先行：RemoteAC 没有发现可直接复用的本地红外码库数据库，也没有发现品牌级红外波形表。它的核心更像是“HomeKit/Wi-Fi 设备发现 + 若干 Wi-Fi/LAN/云协议控制 + 通用 HTTP IR 适配器探测”。可落地二开路线应优先实现设备协议层，而不是试图从 app 中抽出完整红外码库。

## 1. App 基本信息

| 项 | 值 |
| --- | --- |
| 外层路径 | `/Applications/RemoteAC.app` |
| iOS app 路径 | `/Applications/RemoteAC.app/Wrapper/RemoteAC.app` |
| 主可执行文件 | `/Applications/RemoteAC.app/Wrapper/RemoteAC.app/RemoteAC` |
| Bundle ID | `com.jokopro.conditioner` |
| 名称 | `RemoteAC` |
| 版本 | `3.5.4` |
| Build | `104` |
| 平台 | `iPhoneOS`，可运行于 Apple Silicon Mac |
| 架构 | `Mach-O 64-bit executable arm64` |
| Team ID | `CHUWRR8SFA` |
| 主要权限 | HomeKit、Local Network、Bonjour `_hap._tcp.` |

证据：

- `Info.plist`：`CFBundleIdentifier = com.jokopro.conditioner`，`CFBundleShortVersionString = 3.5.4`，`CFBundleVersion = 104`。
- `codesign -d --entitlements -`：包含 `com.apple.developer.homekit = true`。
- `Info.plist`：`NSBonjourServices = ["_hap._tcp."]`。
- `Info.plist`：`NSLocalNetworkUsageDescription = Used to discover and control air conditioners on your Wi-Fi network.`。
- `otool -L RemoteAC`：依赖 `HomeKit.framework`、`Network.framework`、`CFNetwork.framework`、`libsqlite3.dylib`、`SwiftUI.framework` 等。

## 2. 资源与码库判断

未发现本地可枚举的空调红外码库文件：

- `find` 只发现 `swipe.json`、`off_action.json`、`present_opening.json`、`ios_3_8_0_fallback.json`、`Assets.car`、多语言 `.strings`、SDK bundle plist。
- `swipe.json`、`off_action.json`、`present_opening.json` 是 Lottie 动画。
- `ios_3_8_0_fallback.json` 是 Adapty paywall/远程配置 fallback，含订阅、广告、文案、适配器购买链接，不含 IR 码库。
- 未发现 `.sqlite`、`.db`、`.realm` 等本地设备码库数据库。

`Assets.car` 体积约 25 MB，主要应是图标/图片资源。主二进制约 30 MB，协议逻辑在 Mach-O 中。

## 3. 支持品牌与协议类型

二进制字符串中出现两组品牌/协议线索。

### 3.1 协议类型枚举

疑似 `ACProtocolType` 枚举值：

| 内部值 | 说明 | 确认度 |
| --- | --- | --- |
| `daikin` | Daikin 局域网协议 | 高 |
| `mitsubishi` | 仅枚举/探测词，未见专门协议类 | 中 |
| `samsung` | 仅枚举/探测词，未见专门协议类 | 中 |
| `panasonic` | 仅枚举/探测词，未见专门协议类 | 中 |
| `acFreedom` | AUX/AC Freedom 云协议 | 高 |
| `gree` | Gree 局域网协议 | 高 |
| `midea` | Midea 本地/云协议 | 高 |
| `broadlink` | Broadlink 本地协议 | 高 |
| `genericHTTP` | 通用 HTTP 控制协议 | 高 |
| `genericIR` | 通用 HTTP IR 适配器协议 | 高 |

证据：

- `strings RemoteAC`：连续出现 `ACProtocolType`、`APIDataFormat`、`ProtocolInfo`、`WiFiDevice`。
- `strings RemoteAC`：连续出现 `daikin`, `mitsubishi`, `samsung`, `panasonic`, `acFreedom`, `gree`, `midea`, `broadlink`, `genericHTTP`, `genericIR`。

### 3.2 设备识别品牌关键词

二进制还出现扫描/探测关键词：

| 关键词 | 说明 | 确认度 |
| --- | --- | --- |
| `daikin` | 协议枚举 + 设备识别 | 高 |
| `mitsubishi` | 设备识别/品牌文案 | 中 |
| `panasonic` | 设备识别/品牌文案 | 中 |
| `samsung` | 设备识别/品牌文案 | 中 |
| `gree` | 协议枚举 + 设备识别 | 高 |
| `midea` | 协议枚举 + 设备识别 | 高 |
| `haier` | 设备识别关键词 | 中 |
| `freedom` | AC Freedom 相关 | 高 |
| `toshiba` | 设备识别关键词 | 中 |
| `fujitsu` | 设备识别关键词 | 中 |
| `hitachi` | 设备识别关键词 | 中 |
| `carrier` | 设备识别关键词 | 中 |
| `york` | 设备识别关键词 | 中 |
| `trane` | 设备识别关键词 | 中 |

另有 FAQ/营销文案称支持 “over 10,000 AC models including LG, Samsung, Daikin, Midea, Panasonic, Gree, and more”，但没有找到本地码库支撑，不能当作可实现证据。

## 4. 设备发现模型

RemoteAC 同时使用三类发现方式：

1. HomeKit
2. Bonjour/mDNS
3. 局域网扫描/端口探测

证据：

- `otool -L`：依赖 `HomeKit.framework`。
- entitlements：`com.apple.developer.homekit = true`。
- `Info.plist`：`NSBonjourServices = ["_hap._tcp."]`。
- `strings RemoteAC`：`ScannerNetworkManager`、`HMHomeManagerDelegate`、`HMAccessoryBrowserDelegate`、`NSNetServiceBrowserDelegate`、`NSNetServiceDelegate`。
- `strings RemoteAC`：`homeKitAccessories`、`newAccessories`、`offlineAccessories`、`homeKitBrowser`、`homeManager`、`wifiDevices`、`bonjourServices`、`bonjourBrowsers`。
- `strings RemoteAC`：`_http._tcp.`、`_hap._tcp.`。

建议新 Swift 项目建模：

```swift
enum DiscoverySource: String, Codable {
    case homeKit
    case bonjour
    case lanProbe
    case manualIP
    case cloudAccount
}

struct ACDevice: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var host: String?
    var port: Int?
    var mac: String?
    var brand: ACBrand?
    var protocolType: ACProtocolType
    var controlEndpoint: String?
    var apiFormat: APIDataFormat
    var source: DiscoverySource
}
```

RemoteAC 中的 `MMDevice` ObjC 类有这些属性：

- `hostname`
- `ipAddress`
- `macAddress`
- `subnetMask`
- `brand`
- `isLocalDevice`
- `isRouter`

Swift 层的 `WiFiDevice`/`SavedWiFiDeviceCodable` 字段包括：

- `protocolType`
- `controlPort`
- `controlEndpoint`
- `apiFormat`
- `ipAddress`
- `hostname`
- `macAddress`
- `brand`
- `isRouter`
- `isLocalDevice`

## 5. 遥控数据模型

二进制中确认的通用控制模型：

```swift
enum ACMode: String, Codable {
    case auto
    case cold
    case heat
}

enum FanSpeed: String, Codable {
    case medium
    case high
}

enum SwingDirection: String, Codable {
    case vertical
    case horizontal
    case both
}

enum IRControlCommand: String, Codable {
    case mode
    case temperature
    case fanSpeed
    case swing
    case powerOn
    case powerOff
}
```

证据：

- `strings RemoteAC`：`FanSpeed`、`ACMode`、`IRControlCommand`、`SwingDirection`。
- `strings RemoteAC`：枚举值 `medium`、`high`、`auto`、`cold`、`heat`、`mode`、`temperature`、`fanSpeed`、`swing`、`powerOn`、`powerOff`、`vertical`、`horizontal`、`both`。
- UI 字符串/类名：`MainModeStackView`、`MainFanView`、`MainSwingView`、`MainTimerView`、`MainControlTemperatureView`。

注意：UI/paywall 文案中有 `dry`、`fan`、`timer`，但二进制控制枚举中最明确的是 `auto/cold/heat`、`medium/high`、`vertical/horizontal/both`。新项目可以扩展完整状态，但协议适配器必须按设备能力降级。

建议新项目用完整状态对象：

```swift
struct ACState: Codable, Equatable {
    var power: Bool
    var mode: ACMode
    var targetTemperatureCelsius: Double
    var fanSpeed: FanSpeed?
    var swing: Set<SwingDirection>
    var timerMinutes: Int?
}
```

## 6. 协议族分析

### 6.1 Daikin LAN

确认类：

- `_TtC8RemoteAC23DaikinLANControlService`
- `_TtC8RemoteACP33_A245F17F59457C65DE51419C427A39A616DaikinStateCache`

确认 endpoint：

- `/aircon/get_control_info`
- `/aircon/set_control_info`
- `/api/aircon/status`

确认字段：

- `pow`
- `mode`
- `stemp`
- `shum`
- `f_rate`
- `f_dir`

证据：

- `strings RemoteAC`：`DaikinLANControlService`、`DaikinStateCache`。
- `strings RemoteAC`：`DAIKIN_UDP/common/basic_info`、`daikin.discovery`。
- `strings RemoteAC`：`/aircon/get_control_info`、`/aircon/set_control_info`、`/api/aircon/status`。
- `strings RemoteAC`：`pow`, `mode`, `stemp`, `shum`, `f_rate`, `f_dir`。

落地实现：

- 发现：UDP/Bonjour/HTTP 探测，优先请求 `DAIKIN_UDP/common/basic_info` 或 HTTP 状态接口。
- 状态读取：GET `/aircon/get_control_info` 或 `/api/aircon/status`。
- 状态写入：GET/POST `/aircon/set_control_info`，参数采用 URL encoded。
- 字段映射：
  - `pow`：开关。
  - `mode`：模式。
  - `stemp`：目标温度，例如字符串中出现默认 `24.0`。
  - `shum`：湿度/除湿相关。
  - `f_rate`：风速。
  - `f_dir`：风向/扫风。

示例：

```swift
struct DaikinControlPayload {
    var pow: Int
    var mode: Int
    var stemp: String
    var shum: String
    var fRate: String
    var fDir: String
}

final class DaikinClient {
    let baseURL: URL

    init(baseURL: URL) {
        self.baseURL = baseURL
    }

    func set(_ payload: DaikinControlPayload) async throws {
        var components = URLComponents(
            url: baseURL.appendingPathComponent("/aircon/set_control_info"),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = [
            URLQueryItem(name: "pow", value: "\(payload.pow)"),
            URLQueryItem(name: "mode", value: "\(payload.mode)"),
            URLQueryItem(name: "stemp", value: payload.stemp),
            URLQueryItem(name: "shum", value: payload.shum),
            URLQueryItem(name: "f_rate", value: payload.fRate),
            URLQueryItem(name: "f_dir", value: payload.fDir)
        ]
        let (_, response) = try await URLSession.shared.data(from: components.url!)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw ACError.transportFailed
        }
    }
}
```

Daikin 的具体 `mode/f_rate/f_dir` 数值没有从 RemoteAC 静态字符串中完整还原，需用真实设备验证。

### 6.2 Midea LAN / Cloud

确认类：

- `MideaCrypto`
- `_TtC8RemoteAC18MideaLocalProtocol`
- `_TtC8RemoteAC17MideaCloudService`
- `_TtC8RemoteAC19MideaCommandHandler`
- `_TtC8RemoteACP33_B73207E60AE328270C13B703F38564C917MideaRuntimeState`
- `_TtC8RemoteAC19MideaV3TokenUseCase`

确认字段/常量：

- `appId`
- `clientType`
- `iotkey`
- `loginKey`
- `hmacKey`
- `accessToken`
- `discoveredMideaMACs`
- `mideaDeviceState`
- `manualMideaDeviceIds`
- `manualMideaV3Keys`
- `manualMideaV3Tokens`
- `255.255.255.255`
- `02:00:00:00:00:00`
- `com.remoteac.midea.runtime`

确认云接口：

- `/v1/user/login/id/get`
- `/v1/iot/secure/getToken`
- `https://mp-prod.appsmb.com/mas/v5/app/proxy?alias=`

确认提示：

- `This Royal Clima/Midea device requires a special binary TCP protocol (Midea V2/V3), not HTTP.`
- `HTTP control (including IR codes) is not supported.`
- `Implement binary protocol (requires development)`
- `Token not received`
- `Could not get device ID. Is the AC on the same network? Or enter Device ID (12 hex) in device settings.`

落地实现：

- Midea 不应走通用 HTTP IR endpoint。
- 需要实现 Midea V2/V3 二进制 TCP 协议。
- 需要设备 ID、token/key、MAC、局域网发现缓存。
- 新项目应把 Midea 作为单独模块，避免和 `genericHTTP/genericIR` 混在一起。

建议接口：

```swift
struct MideaCredentials: Codable {
    var deviceIdHex: String
    var mac: String
    var tokenHex: String
    var keyHex: String
}

final class MideaController: ACControlling {
    func send(state: ACState, to device: ACDevice) async throws {
        throw ACError.notImplemented(
            "需要实现 Midea V2/V3 binary TCP。RemoteAC 明确提示 HTTP control/IR codes 不支持。"
        )
    }
}
```

### 6.3 Gree LAN

确认类：

- `_TtC8RemoteAC21GreeLANControlService`
- `_TtC8RemoteACP33_459459B38672D2A13943B8567E99FF1620GreeLANControlRunner`
- `_TtC8RemoteAC24GreeDeviceCipherRegistry`
- `_TtC8RemoteAC16GreeSessionStore`
- `GreeCipherSuite`
- `GreeCryptoError`
- `GreeCodecError`
- `GreeOuterParsed`

确认字段/常量：

- `greeLAN.sessionByMAC.v1`
- `keyByMac`
- `suiteByMac`
- `ecbGeneric`
- `gcmGeneric`
- `tcid`
- `pack`
- `cryptFailed`
- `invalidBase64`
- `notJSONObject`

落地实现：

- Gree 需要会话缓存，以 MAC 为 key。
- 加密套件至少有两类：`ecbGeneric`、`gcmGeneric`。
- 包结构中至少有 `tcid`、`pack`。
- RemoteAC 没有直接暴露完整加解密实现源码，需按公开 Gree LAN 协议实现 AES/JSON UDP 控制，再用真实设备比对。

建议接口：

```swift
struct GreeSession: Codable {
    var mac: String
    var key: Data
    var suite: GreeCipherSuite
}

enum GreeCipherSuite: String, Codable {
    case ecbGeneric
    case gcmGeneric
}

final class GreeController: ACControlling {
    func send(state: ACState, to device: ACDevice) async throws {
        // 按 suite 选择 AES-ECB 或 AES-GCM，外层 JSON 包含 tcid/pack。
        // 具体 pack 格式需用真实设备抓包验证。
    }
}
```

### 6.4 Broadlink / AC Freedom

Broadlink 确认类：

- `_TtC8RemoteAC22BroadlinkLocalProtocol`

确认字段：

- `defaultKey`
- `defaultIV`
- `authorizedDevices`
- `packetCount`
- `00:00:00:00:00:00`
- `Response too short`
- `Decrypted payload too short`

AC Freedom / AUX Cloud 确认类：

- `_TtC8RemoteAC15AuxCloudService`
- `_TtC8RemoteAC20AuxCloudLoginUseCase`
- `AuxCloudDevice`
- `AuxCloudDeviceCodable`

确认接口/域名：

- `appsync/group/member/getfamilylist`
- `appsync/group/dev/query?action=select`
- `device/control/v2/sdkcontrol`
- `https://app-service-deu-f0e9ebbb.smarthomecs.de`
- `https://app-service-rus-b8bbc3be.smarthomecs.com`
- `https://app-service-chn-31a93883.ibroadlink.com`
- `https://app-service-usa-fd7cc04c.smarthomecs.com`

确认字段：

- `loginsession`
- `userid`
- `currentRegion`
- `endpointId`
- `productId`
- `devSession`
- `cookie`
- `devicetypeFlag`
- `state`
- `params`

落地实现：

- Broadlink 本地协议可作为智能红外盒支持路线。
- AC Freedom/AUX Cloud 是账号云控制路线，需用户登录和区域选择。
- 文档中出现硬编码 app/service 常量，但新项目不建议复用第三方 app 的服务身份，应用自己的合规 API 或让用户配置官方账号。

### 6.5 Generic HTTP / Generic IR

确认 endpoint 候选：

- `/ir/send`
- `/api/ir/send`
- `/control/ir`
- `/send_ir`
- `/remote/ir`
- `/api/remote/ir`
- `/cmd/ir`
- `/command/ir`
- `/control`
- `/api/control`
- `/ac/control`
- `/midea/control`
- `/set`
- `/cmd`
- `/command`
- `/api/set`
- `/api/cmd`
- `/tcl/control`
- `/api/v1/control`
- `/api/status`
- `/status`
- `/info`
- `/device/info`
- `/api/info`
- `/ac/status`
- `/api/ac/control`
- `/control/ac`

确认字段：

- `pwr`
- `Pow`
- `Mod`
- `TemUn`
- `SetTem`
- `WdSpd`
- `SwUpDn`
- `ac_vdir`
- `ac_hdir`
- `mode`
- `stemp`
- `shum`
- `f_rate`
- `f_dir`

落地实现：

- 对未知设备先探测 `/info`、`/status`、`/api/info`。
- 对 IR 适配器尝试常见 endpoint。
- payload 需要支持三种格式：`json`、`urlEncoded`、`plainText`。
- RemoteAC 的错误提示 `HTTP IR API not found` 表明它会探测 HTTP IR endpoint，但并不保证每个设备支持。

建议通用发送器：

```swift
enum APIDataFormat: String, Codable {
    case json
    case urlEncoded
    case plainText
}

struct ProtocolInfo: Codable, Hashable {
    var type: ACProtocolType
    var port: Int
    var endpoint: String
    var format: APIDataFormat
}

final class GenericHTTPController: ACControlling {
    func send(state: ACState, to device: ACDevice) async throws {
        guard let host = device.host,
              let endpoint = device.controlEndpoint,
              let url = URL(string: "http://\(host):\(device.port ?? 80)\(endpoint)") else {
            throw ACError.invalidDevice
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 3

        let payload: [String: Any] = [
            "power": state.power ? 1 : 0,
            "mode": state.mode.rawValue,
            "temperature": state.targetTemperatureCelsius,
            "fanSpeed": state.fanSpeed?.rawValue as Any,
            "swing": state.swing.map(\.rawValue)
        ]

        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (_, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode ?? 0 < 400 else {
            throw ACError.transportFailed
        }
    }
}
```

## 7. 红外码生成逻辑

未能从 RemoteAC 静态资源中确认以下内容：

- 载波频率。
- header mark/space。
- bit mark/space。
- repeat 格式。
- LSB/MSB bit 顺序。
- 品牌码库表。
- checksum 公式。
- 每个品牌的完整帧结构。

能确认的是：

- app 识别 `genericIR`。
- app 有 `IRSendHelper`。
- app 探测 HTTP IR endpoint。
- app 明确提示某些 Midea/Royal Clima 设备不支持 HTTP IR codes，需要 binary TCP。
- FAQ 文案提到手机红外发射器或官方 adapter，但二进制没有本地码库文件。

因此，新 Swift 项目如果目标是“离线红外遥控码生成”，需要另建码库来源，例如：

- 自建品牌协议实现。
- 用户学习码。
- 接入合法授权码库。
- 使用 Broadlink/通用 IR 盒的学习/发射 API。

不要把 RemoteAC 当作完整红外协议来源。

## 8. 推荐 Swift 项目架构

```text
RemoteCore/
  Models/
    ACDevice.swift
    ACState.swift
    ACProtocolType.swift
  Discovery/
    HomeKitDiscovery.swift
    BonjourDiscovery.swift
    LANProbeScanner.swift
    ManualIPScanner.swift
  Controllers/
    ACControlling.swift
    DaikinController.swift
    GreeController.swift
    MideaController.swift
    BroadlinkController.swift
    GenericHTTPController.swift
    GenericIRController.swift
  Protocols/
    DaikinCodec.swift
    GreeCodec.swift
    MideaV3Codec.swift
    BroadlinkCodec.swift
  Storage/
    DeviceStore.swift
    GreeSessionStore.swift
    MideaCredentialStore.swift
  Validation/
    DeviceProbe.swift
    CapabilityDetector.swift
```

核心协议：

```swift
protocol ACControlling {
    func send(state: ACState, to device: ACDevice) async throws
}

enum ACProtocolType: String, Codable {
    case daikin
    case mitsubishi
    case samsung
    case panasonic
    case acFreedom
    case gree
    case midea
    case broadlink
    case genericHTTP
    case genericIR
}

enum ACError: Error {
    case invalidDevice
    case unsupportedProtocol
    case transportFailed
    case authenticationRequired
    case notImplemented(String)
}

final class ACCommandRouter {
    private let controllers: [ACProtocolType: ACControlling]

    init(controllers: [ACProtocolType: ACControlling]) {
        self.controllers = controllers
    }

    func send(_ state: ACState, to device: ACDevice) async throws {
        guard let controller = controllers[device.protocolType] else {
            throw ACError.unsupportedProtocol
        }
        try await controller.send(state: state, to: device)
    }
}
```

## 9. 验证方案

### 9.1 静态验证

- 每次发布前重新跑 `strings`、`otool -L`、`codesign --entitlements`，确认协议类/字段没有变化。
- 检查 app 是否新增 `.db`/`.sqlite`/`.json` 码库。

### 9.2 设备验证

- HomeKit：用真实 HomeKit 空调或桥接设备，验证 `HMHomeManager` 可发现并读写温控特征。
- Daikin：抓包 RemoteAC 或官方 app，请求 `/aircon/get_control_info` 与 `/aircon/set_control_info`，比对 `pow/mode/stemp/f_rate/f_dir`。
- Gree：用局域网 UDP 抓包确认 `tcid/pack`、加密套件、session key。
- Midea：用真实 Midea/Royal Clima 设备验证 V2/V3 token/key 获取和二进制 TCP 命令。
- Broadlink：先实现设备鉴权和学习码，再做 IR 发射。
- Generic HTTP/IR：对每个候选 endpoint 做 OPTIONS/GET/POST 探测，保存成功 endpoint 到 `ProtocolInfo`。

### 9.3 行为验证

建议测试矩阵：

| 场景 | 预期 |
| --- | --- |
| 无设备 | 显示手动 IP、HomeKit 添加、适配器引导 |
| HomeKit 设备 | 可发现、可进入控制页 |
| Daikin HTTP | 可读状态、可设置温度 |
| Gree LAN | 可完成握手、session 缓存 |
| Midea V3 | 缺 token 时提示登录/手动输入 |
| Generic IR | endpoint 不存在时返回 `HTTP IR API not found` 类似错误 |

## 10. 风险与限制

- RemoteAC 未提供本地红外码库；不能保证“支持 10,000 型号”可离线复刻。
- Midea、Gree、Broadlink 涉及加密/鉴权，需谨慎处理用户凭证。
- AC Freedom/AUX Cloud 涉及第三方云服务，不建议复用 RemoteAC 的 app key 或身份。
- HomeKit 控制受 Apple 权限、家庭配置、设备能力限制。
- Generic HTTP/IR endpoint 高度依赖硬件厂商，必须做运行时探测和失败降级。
- 本分析没有绕过 DRM、账号、付费墙，也没有修改原 app。

## 11. 下一步落地清单

1. 先做 `ACState`、`ACDevice`、`ACProtocolType`、`ACCommandRouter`。
2. 先实现 HomeKit + Daikin + Generic HTTP，三者风险最低。
3. 再做 Gree LAN，重点是 session 与加密套件验证。
4. Midea 单独排期，按 V2/V3 二进制协议做，不走 HTTP IR。
5. Broadlink 作为红外适配器路线，支持学习码/发射码。
6. 所有设备能力用 `CapabilityDetector` 动态检测，不硬编码“品牌必支持所有按钮”。
