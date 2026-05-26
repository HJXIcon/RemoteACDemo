import SwiftUI

struct LogPanelView: View {
    let logs: [ACCommandResult]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("日志", systemImage: "doc.text.magnifyingglass")
                .font(.headline)

            if logs.isEmpty {
                Text("还没有发送记录。")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(logs) { log in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(log.method)
                                .font(.caption.bold())
                            if let statusCode = log.statusCode {
                                Text("HTTP \(statusCode)")
                                    .font(.caption)
                            }
                            Text(log.timestamp, style: .time)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Text(log.requestDescription)
                            .font(.system(.footnote, design: .monospaced))
                            .textSelection(.enabled)

                        if let requestBody = log.requestBody, !requestBody.isEmpty {
                            Text(requestBody)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }

                        Text(log.responseBody)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    .padding()
                    .background(.thinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }
}
