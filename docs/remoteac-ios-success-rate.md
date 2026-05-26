# RemoteAC iOS Swift 项目落地成功率评估

本文基于 `docs/remoteac-implementation.md` 评估。成功定义为：新的 iOS Swift 项目能在真实 iPhone 上发现或添加设备，并稳定控制至少一类真实空调或红外适配器。不把“复刻 RemoteAC 宣称支持 10,000+ 型号”当第一阶段成功标准。

## 1. 总体判断

总体成功率：`65%-75%`，前提是 MVP 聚焦“设备协议控制”，不做“离线万能红外码库”。

如果目标是第一版支持 HomeKit、Daikin LAN、Generic HTTP/IR 适配器，成功率可到 `75%-85%`。如果目标是复刻 RemoteAC 宣称的大量品牌/型号，成功率会降到 `20%-35%`。

依据：

- `docs/remoteac-implementation.md` 第 2 节确认未发现本地红外码库、数据库、品牌波形表。
- 第 3 节确认有 `daikin`、`gree`、`midea`、`broadlink`、`genericHTTP`、`genericIR` 等协议枚举。
- 第 4 节确认发现方式为 HomeKit、Bonjour/mDNS、局域网扫描/端口探测。
- 第 6 节确认多条协议路线存在可实现入口。
- 第 7 节确认无法还原离线红外载波、时序、校验和品牌帧结构。

## 2. 分路线成功率

| 路线 | 成功率 | 难度 | 结论 |
| --- | ---: | --- | --- |
| HomeKit 控制 | `80%-90%` | 中 | 最适合作为首个可演示能力 |
| Daikin LAN HTTP 控制 | `75%-85%` | 中 | 有明确 endpoint 和字段，需真机校准枚举值 |
| Generic HTTP/IR 适配器控制 | `60%-75%` | 中 | 能做探测式兼容，成功依赖具体适配器 |
| Gree LAN 控制 | `45%-60%` | 高 | 有协议类和加密线索，但需补齐加密/会话细节 |
| Broadlink 红外适配器 | `50%-65%` | 高 | 本地协议可做，但鉴权、学习码、设备差异要验证 |
| Midea V2/V3 本地/云控制 | `35%-50%` | 很高 | RemoteAC 明确提示不能走 HTTP，需要二进制 TCP 和 token/key |
| 离线品牌红外码库生成 | `10%-20%` | 很高 | 文档明确未发现本地码库，需外部码库或自建协议 |

## 3. 路线细评

### HomeKit 控制

前置条件：

- 用户有 HomeKit 空调、恒温器、桥接器或支持 HomeKit 的红外中控。
- App 申请 HomeKit 权限和家庭数据访问。

主要风险：

- HomeKit 设备能力不统一，有些只能读状态，不能完整控制模式/风速/扫风。
- App Store 审核需说明 HomeKit 和本地网络用途。

验证方式：

- 用 `HMHomeManager` 发现 `HMAccessory`。
- 读取/写入温控相关 `HMCharacteristic`。

成功率依据：

- 第 1 节确认 entitlements 含 `com.apple.developer.homekit = true`。
- 第 4 节确认 `HMHomeManagerDelegate`、`HMAccessoryBrowserDelegate`、`_hap._tcp.`。

### Daikin LAN HTTP 控制

前置条件：

- 真实 Daikin 空调或 Daikin 网关在同一局域网。
- iOS 本地网络权限开启。

主要风险：

- `mode/f_rate/f_dir` 枚举值未从静态分析完整还原。
- 不同 Daikin 机型接口可能差异。

验证方式：

- GET `/aircon/get_control_info`。
- 设置 `/aircon/set_control_info`。
- 对比官方 app 或机器响应。

成功率依据：

- 第 6.1 节确认类 `DaikinLANControlService`。
- 第 6.1 节确认 endpoint `/aircon/get_control_info`、`/aircon/set_control_info`、`/api/aircon/status`。
- 第 6.1 节确认字段 `pow/mode/stemp/shum/f_rate/f_dir`。

### Generic HTTP/IR 适配器控制

前置条件：

- 用户有支持 HTTP API 的红外适配器。
- 能探测到 IP、端口、endpoint、payload 格式。

主要风险：

- endpoint 候选多，但没有统一标准。
- 红外码本身可能仍需用户学习或外部码库。
- `genericIR` 不等于“内置万能码库”。

验证方式：

- 探测 `/info`、`/status`、`/api/info`。
- 尝试 `/ir/send`、`/api/ir/send`、`/control/ir` 等 endpoint。
- 对成功 endpoint 保存 `ProtocolInfo`。

成功率依据：

- 第 6.5 节列出大量候选 endpoint。
- 第 6.5 节确认 `json/urlEncoded/plainText` 三种格式。
- 第 7 节确认有 `IRSendHelper` 和 `genericIR`，但没有本地码库。

### Gree LAN 控制

前置条件：

- 真实 Gree 局域网设备。
- 能抓包或用公开协议补齐 AES/JSON 细节。

主要风险：

- `ecbGeneric/gcmGeneric` 两种套件说明存在协议分支。
- session key、MAC 缓存、`tcid/pack` 细节需要真机验证。

验证方式：

- 发现设备。
- 建立 session。
- 保存 `greeLAN.sessionByMAC.v1` 类似缓存。
- 发送控制包并验证机器状态变化。

成功率依据：

- 第 6.3 节确认 `GreeLANControlService`、`GreeDeviceCipherRegistry`、`GreeSessionStore`。
- 第 6.3 节确认 `ecbGeneric/gcmGeneric`、`tcid`、`pack`。

### Broadlink 红外适配器

前置条件：

- 用户有 Broadlink 设备。
- 设备可本地鉴权。
- 有学习码或可生成码。

主要风险：

- 本地协议有鉴权、packet count、加密。
- 不同型号差异大。
- 学习码体验比预置码库差。

验证方式：

- 本地发现设备。
- 完成鉴权。
- 学习实体遥控器开关码。
- 发射学习码并验证空调响应。

成功率依据：

- 第 6.4 节确认 `BroadlinkLocalProtocol`。
- 第 6.4 节确认 `defaultKey/defaultIV/authorizedDevices/packetCount`。

### Midea V2/V3 本地/云控制

前置条件：

- 真实 Midea/Royal Clima 设备。
- 能获取 device id、token/key、MAC。
- 需要 Midea V2/V3 二进制 TCP 协议实现。

主要风险：

- RemoteAC 明确提示不能走 HTTP。
- token/key 获取和云账号合规复杂。
- 复用第三方 app key 有法律和封禁风险。

验证方式：

- 手动输入 device id、token、key 做本地 TCP 测试。
- 再考虑云 token 流程。

成功率依据：

- 第 6.2 节确认 `MideaLocalProtocol`、`MideaCloudService`、`MideaCommandHandler`。
- 第 6.2 节确认提示：`special binary TCP protocol (Midea V2/V3), not HTTP`。
- 第 6.2 节确认需要 `manualMideaV3Keys`、`manualMideaV3Tokens`。

### 离线品牌红外码库生成

前置条件：

- 另有合法码库来源，或自建各品牌协议。
- 有红外发射硬件。

主要风险：

- RemoteAC 文档无法提供码库。
- 品牌/型号/帧结构/校验/时序全缺。
- iPhone 本身无红外发射器，必须依赖外设。

验证方式：

- 从单品牌单型号开始。
- 用逻辑分析仪或红外接收头验证时序。
- 与实体遥控器波形比对。

成功率依据：

- 第 2 节确认未发现 `.db/.sqlite/.realm` 等码库。
- 第 7 节确认载波、时序、bit 顺序、checksum、品牌帧结构均未确认。

## 4. MVP 推荐范围

第一版应该做：

1. `ACState`、`ACDevice`、`ACProtocolType`、`ACCommandRouter`。
2. HomeKit 发现和基础控制。
3. Daikin LAN HTTP 控制。
4. Generic HTTP 探测和控制。
5. Generic IR 适配器入口，但只支持用户提供/学习的码，不宣称万能码库。
6. 设备能力检测和失败降级。

第一版不应该做：

1. 不做“支持 10,000+ 型号”的承诺。
2. 不做 Midea 云账号全流程。
3. 不做 Gree 多加密套件全覆盖。
4. 不复用 RemoteAC 或第三方云服务 app key。
5. 不把 `mitsubishi/samsung/panasonic/haier` 等关键词当作已实现品牌协议。

## 5. 失败概率最高部分

最高风险：离线品牌红外码库生成，失败概率 `80%-90%`。

原因：

- 第 2 节没有发现本地码库。
- 第 7 节没有确认任何红外波形结构。
- iOS 设备自身没有红外发射器。

第二高风险：Midea V2/V3，失败概率 `50%-65%`。

原因：

- 需要二进制 TCP 协议。
- 需要 token/key。
- 云接口和账号合规不稳定。

第三高风险：Gree/Broadlink，失败概率 `35%-55%`。

原因：

- 加密、鉴权、会话、设备差异多。

## 6. App Store 上线风险

权限：

- `NSLocalNetworkUsageDescription` 必须说明扫描局域网空调/适配器。
- Bonjour service 需声明 `_hap._tcp.`、`_http._tcp.` 或实际使用项。
- HomeKit 权限说明必须准确。

隐私：

- 不上传局域网 IP、MAC、设备名，除非明确告知。
- token/key/password 必须进 Keychain。
- 云账号登录必须说明用途和服务方。

合规：

- HomeKit 使用需符合 Apple HomeKit 规则。
- 不应绕过设备厂商鉴权。
- 不应复用 RemoteAC 的硬编码云服务身份。
- 不应宣传未验证品牌兼容性。

## 7. 实施路线

### 2 周可验证 demo

目标成功率：`70%-80%`。

范围：

- 基础 SwiftUI 控制页。
- `ACState`/`ACDevice`/`ACCommandRouter`。
- 手动 IP 添加。
- Daikin HTTP GET/SET。
- Generic HTTP endpoint 探测。
- HomeKit 只做发现和读基础特征。

必备硬件：

- 一台 Daikin LAN 空调或可模拟 Daikin endpoint 的本地服务。
- 一台 iPhone 真机。

### 1-2 个月 MVP

目标成功率：`65%-75%`。

范围：

- HomeKit 完整基础控制。
- Daikin 稳定控制。
- Generic HTTP/IR 适配器探测和保存。
- Broadlink 学习码原型。
- 设备能力检测。
- Keychain 存储敏感信息。
- 本地网络、HomeKit、隐私文案完整。

必备硬件：

- HomeKit 空调/桥接器。
- Daikin 设备。
- 至少一个 HTTP IR 或 Broadlink 设备。

### 3-6 个月商业化版本

目标成功率：`55%-70%`，取决于硬件覆盖。

范围：

- Gree LAN。
- Broadlink 主流型号。
- Midea V2/V3 本地控制。
- AC Freedom/AUX Cloud 仅在合规前提下做。
- 遥控学习码管理。
- 设备兼容性数据库。
- 诊断日志、失败上报、用户引导。

必备硬件：

- Gree、Midea、Broadlink、Daikin、HomeKit 设备各至少 1-2 台。
- 红外接收/分析设备，用于学习码验证。

## 8. 最终结论

值得做，但要缩小范围。

最稳策略：先做“智能空调/Wi-Fi/适配器控制器”，不要做“万能红外码库 app”。第一版聚焦 HomeKit + Daikin + Generic HTTP/IR，能把成功率拉到 `75%-85%`。Gree、Broadlink、Midea 放到后续版本，以真实硬件驱动开发。

拉高成功率需要这些硬件：

- iPhone 真机。
- HomeKit 空调或 HomeKit 桥接器。
- Daikin LAN 空调。
- HTTP IR 适配器。
- Broadlink 红外盒。
- Gree Wi-Fi 空调。
- Midea/Royal Clima Wi-Fi 空调。
- 红外接收/逻辑分析硬件。

最终产品定位建议：做“可扩展空调控制框架 + 少数高质量协议适配器”，而不是承诺海量品牌离线红外支持。
