# RemoteACDemo

这是一个基于 `docs/remoteac-implementation.md` 和 `docs/remoteac-ios-success-rate.md` 做出的 iOS SwiftUI Demo。目标不是复刻 RemoteAC 的完整商业 App，而是沉淀一个可二次开发的空调遥控项目底座。

## 当前实现

- `MockACController`：完整模拟发送流程，模拟器可直接验证 UI 和日志。
- `DaikinLANController`：实现 Daikin LAN HTTP 请求结构。
  - 读取：`/aircon/get_control_info`
  - 控制：`/aircon/set_control_info`
  - 字段：`pow`、`mode`、`stemp`、`shum`、`f_rate`、`f_dir`
- `GenericHTTPController`：支持 URL 模板。
  - 默认模板：`http://{host}:{port}/control?power={power}&mode={mode}&temperature={temperature}&fan={fan}&swing={swing}`
  - 可用占位符：`{host}`、`{port}`、`{power}`、`{mode}`、`{temperature}`、`{fan}`、`{swing}`
  - 支持 `GET` / `POST`。
  - 支持 JSON body 模板。
  - 支持每行 `Key: Value` 的自定义 headers。
- `LocalNetworkScanner`：实现 Bonjour + 手动网段 HTTP 探测。
  - Bonjour：`_http._tcp.`、`_hap._tcp.`
  - Bonjour 解析服务的 host 和 port，能解析时生成可直接加入的设备。
  - 网段：用户输入 `192.168.1` 这类前缀后扫描 `.1` 到 `.254`
  - 端口：`80`、`8080`、`8888`、`8899`
  - endpoint：`/aircon/get_control_info`、`/aircon/basic_info`、`/common/basic_info`、`/api/aircon/status`、`/api/info`、`/api/status`、`/device/status`、`/info`、`/status`
  - Daikin 自动识别：响应中包含 `pow/mode/stemp` 时识别为 `Daikin LAN`
  - Daikin 备用识别：响应中包含 `daikin` 时识别为 `Daikin LAN`
  - 其他 HTTP 200 响应识别为 `Generic HTTP`
- `HomeKitDiscoveryService`：保留发现入口。真机完整控制需要 Apple Developer HomeKit entitlement。
- `AppLogger`：开发诊断日志，冷启动清空，运行时同时输出到 Xcode 控制台和 `Documents/RemoteACDemo-current.log`。
- `Gree`、`Midea`、`Broadlink`、`Generic IR`、`AC Freedom`：只保留协议枚举和 stub，不发送真实控制命令。

## 项目结构

```text
RemoteACDemo/
  RemoteACDemo.xcodeproj
  RemoteACDemo/
    Models/
      ACModels.swift
    Controllers/
      ACControllerProtocol.swift
      ACCommandRouter.swift
      MockACController.swift
      DaikinLANController.swift
      GenericHTTPController.swift
      HomeKitDiscoveryService.swift
      LocalNetworkScanner.swift
      AppLogger.swift
      UnsupportedACController.swift
    ViewModels/
      RemoteACDemoViewModel.swift
    Views/
      ContentView.swift
      AddDeviceView.swift
      ScanDevicesView.swift
      ControlPanelView.swift
      LogPanelView.swift
      DeveloperLogView.swift
    Info.plist
```

## 真机测试

1. 用 Xcode 打开 `RemoteACDemo/RemoteACDemo.xcodeproj`。
2. 修改 Signing Team 和 Bundle Identifier。
3. 真机运行，允许本地网络权限。
4. 先用「模拟空调」验证 UI。
5. 点击「扫描」，先试 Bonjour，再输入网段前缀做 HTTP 探测。
6. 如果有 Daikin 网关，可通过扫描识别，或把「Daikin 示例」的 IP 改成真实 IP。
7. 如果有 HTTP 红外网关，新增 `Generic HTTP` 设备，填写 URL 模板、请求方法、headers 和 body。
8. 点击主界面「日志」，查看、刷新、复制或分享当前开发日志文件。

## 开发日志

主要文件：`RemoteACDemo/Controllers/AppLogger.swift`

每次冷启动会覆盖当前日志：

```text
Documents/RemoteACDemo-current.log
```

日志会同步输出到 Xcode 控制台，格式示例：

```text
2026-05-26T12:34:56.789+08:00 [INFO] [Scan] 开始网段扫描 prefix=192.168.1 total=1016
```

日志覆盖：

- App 冷启动和日志文件路径。
- 添加、选择设备。
- Mock、Daikin、Generic HTTP 的发送、状态码、响应 preview。
- Bonjour 和网段扫描的开始、结束、命中设备、失败统计。
- 用户可见错误和协议占位错误。

安全注意：

- 会记录局域网 IP、URL、HTTP status、response preview。
- Generic HTTP 只记录 header key，不记录 header value，避免泄露 `Authorization`。
- 不做历史轮转，不做远程上传。

## 扫描说明

主要文件：`RemoteACDemo/Controllers/LocalNetworkScanner.swift`

iOS 不能稳定、公开地直接读取当前 Wi-Fi 子网，所以 Demo 采用手动网段前缀：

```text
192.168.1
```

然后探测：

```text
192.168.1.1:80 ... 192.168.1.254:8899
```

扫描页会展示：

- 已扫描数量。
- 成功数量。
- 失败/超时数量。
- 当前正在探测的 IP 和端口。
- 命中的 endpoint、HTTP status、识别原因、响应 preview。

限制：

- 只能发现暴露 Bonjour 或 HTTP endpoint 的设备。
- 不能发现所有普通空调。
- 不能直接发现没有 HTTP API 的红外遥控器。
- `_hap._tcp.` 发现结果只作为 HomeKit 占位设备加入列表。
- Daikin 是当前自动识别成功率最高的目标。

## Daikin 二次开发入口

主要文件：`RemoteACDemo/Controllers/DaikinLANController.swift`

当前枚举映射是可运行基线，不保证覆盖全部机型：

- `mode`: `0 auto`、`2 dry`、`3 cold`、`4 heat`、`6 fan`
- `f_rate`: `A auto`、`3 low`、`5 medium`、`7 high`
- `f_dir`: `0 off`、`1 vertical`、`2 horizontal`、`3 both`

真实机型需要用官方 App 或抓包校准字段。

## Generic HTTP 二次开发入口

主要文件：`RemoteACDemo/Controllers/GenericHTTPController.swift`

适合这些情况：

- 自建 ESPHome / Home Assistant / Node-RED 网关。
- 支持 HTTP API 的红外盒子。
- 已经有学习码，只需要 App 发 HTTP 命令。

当前支持：

- `GET` URL 模板。
- `POST` JSON body 模板。
- 自定义请求头，例如 `Authorization: Bearer token`。
- `Content-Type` 默认可设置为 `application/json`。

暂未实现：

- `application/x-www-form-urlencoded` 的专用编辑器。
- 多命令 endpoint 编排。

## 未实现协议风险

- `Midea`：RemoteAC 文档确认更像 V2/V3 二进制 TCP，本地 token/key 难度高。
- `Gree`：需要补齐 AES 会话、`tcid`、`pack`、`ecbGeneric/gcmGeneric` 分支。
- `Broadlink`：需要本地鉴权、packet count、加密和学习码流程。
- `Generic IR`：iPhone 本身没有红外发射器，必须依赖外部硬件或网关。

## 验收建议

```sh
xcodebuild -project RemoteACDemo/RemoteACDemo.xcodeproj -scheme RemoteACDemo -destination 'generic/platform=iOS Simulator' build
```

如果本机没有完整 Xcode 或命令行工具，直接用 Xcode 打开项目验证。
