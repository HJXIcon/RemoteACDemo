import SwiftUI

struct ControlPanelView: View {
    let device: ACDevice

    @EnvironmentObject private var viewModel: RemoteACDemoViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                stateControls
                actionButtons
                LogPanelView(logs: viewModel.logs)
            }
            .padding()
            .frame(maxWidth: 760, alignment: .leading)
        }
        .navigationTitle(device.name)
        .alert("发送失败", isPresented: Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "air.conditioner.horizontal")
                    .font(.title)
                    .foregroundStyle(.blue)

                VStack(alignment: .leading) {
                    Text(device.protocolType.displayName)
                        .font(.headline)
                    Text("\(device.host):\(device.port)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if device.protocolType.isImplementedInDemo {
                    Label("可发送", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    Label("占位", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }

            if let notes = device.notes {
                Text(notes)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var stateControls: some View {
        VStack(alignment: .leading, spacing: 16) {
            Toggle(isOn: $viewModel.currentState.power) {
                Label("电源", systemImage: viewModel.currentState.power ? "power.circle.fill" : "power.circle")
            }
            .font(.title3)

            Picker("模式", selection: $viewModel.currentState.mode) {
                ForEach(ACMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading) {
                HStack {
                    Label("温度", systemImage: "thermometer.medium")
                    Spacer()
                    Text("\(viewModel.currentState.targetTemperatureCelsius)°C")
                        .font(.title2.bold())
                }

                Stepper(
                    "目标温度",
                    value: $viewModel.currentState.targetTemperatureCelsius,
                    in: 16...30
                )
                .labelsHidden()
            }

            Picker("风速", selection: $viewModel.currentState.fanSpeed) {
                ForEach(FanSpeed.allCases) { speed in
                    Text(speed.displayName).tag(speed)
                }
            }
            .pickerStyle(.segmented)

            Picker("扫风", selection: $viewModel.currentState.swing) {
                ForEach(SwingDirection.allCases) { swing in
                    Text(swing.displayName).tag(swing)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var actionButtons: some View {
        HStack {
            Button {
                Task { await viewModel.refreshSelectedState() }
            } label: {
                Label("读取状态", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .disabled(viewModel.isSending)

            Button {
                Task { await viewModel.sendCurrentState() }
            } label: {
                if viewModel.isSending {
                    ProgressView()
                } else {
                    Label("发送命令", systemImage: "paperplane.fill")
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(viewModel.isSending)
        }
    }
}
