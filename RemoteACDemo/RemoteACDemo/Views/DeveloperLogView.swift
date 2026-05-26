import SwiftUI
import UIKit

struct DeveloperLogView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var logText = ""
    @State private var errorMessage: String?

    private let logger = AppLogger.shared

    var body: some View {
        NavigationStack {
            Group {
                if let errorMessage {
                    ContentUnavailableView("日志读取失败", systemImage: "exclamationmark.triangle", description: Text(errorMessage))
                } else if logText.isEmpty {
                    ContentUnavailableView("暂无开发日志", systemImage: "doc.text")
                } else {
                    ScrollView {
                        Text(logText)
                            .font(.system(.caption, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .padding()
                    }
                }
            }
            .navigationTitle("开发日志")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") {
                        dismiss()
                    }
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        loadLog()
                    } label: {
                        Label("刷新", systemImage: "arrow.clockwise")
                    }

                    Button {
                        UIPasteboard.general.string = logText
                    } label: {
                        Label("复制", systemImage: "doc.on.doc")
                    }
                    .disabled(logText.isEmpty)

                    ShareLink(item: logger.logFileURL) {
                        Label("分享", systemImage: "square.and.arrow.up")
                    }
                }
            }
            .onAppear {
                loadLog()
            }
        }
    }

    private func loadLog() {
        do {
            logText = try logger.readLogText()
            errorMessage = nil
        } catch {
            logText = ""
            errorMessage = error.localizedDescription
        }
    }
}
