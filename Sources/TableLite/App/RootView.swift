import SwiftUI
import AppKit

/// 应用根视图：按「有没有活动会话」在连接列表与工作区之间分流
/// （`specs/02-workspace.md` §1、§10；`specs/01-connections.md` §7）。
///
/// - 无活动会话 → `ConnectionsView`（连接列表；零连接时显示「还没有连接」+ 新建按钮）；
/// - 有活动会话 → `WorkspaceView(session:)`；切换连接由 `SessionManager.activeSessionID`
///   驱动，**不关闭**其它会话。
///
/// 同时通过 `.focusedSceneValue(\.appActions, ...)` 向菜单栏暴露应用级动作。
struct RootView: View {

    @Environment(AppEnvironment.self) private var environment

    @State private var connectionForm: ConnectionsView.InitialForm?
    @State private var hasOpenedWorkspace = false
    @State private var isConnectingFromStartup = false

    var body: some View {
        let session = environment.sessionManager.activeSession
        let readyForWorkspace = isConnectingFromStartup ? false : session?.state.isConnected
        Group {
            if let session, hasOpenedWorkspace || readyForWorkspace == true {
                WorkspaceView(session: session) { connectionForm = $0 }
                    // 切换连接时重置工作区的本地界面状态（搜索框、标签惰性创建等）。
                    .id(session.id)
            } else {
                ConnectionsView(onConnectionActivityChanged: { isConnectingFromStartup = $0 })
            }
        }
        .focusedSceneValue(\.appActions, appActions)
        // 外观三选一（`specs/11-preferences.md` §6、`06-ui-layer.md` §9）：
        // SwiftUI 侧走 `preferredColorScheme`，同时把 `NSApp.appearance` 改掉，
        // 让 `NSAlert` / 快速查看面板等 AppKit 自建窗口一起切。
        .preferredColorScheme(environment.preferences.appearance.preferredColorScheme)
        .onChange(of: environment.preferences.appearance) { _, mode in
            NSApplication.shared.appearance = mode.nsAppearance
        }
        .background(
            WindowConfigurator(autosaveName: environment.windowFrameAutosaveName)
                .frame(width: 0, height: 0)
        )
        .sheet(item: $connectionForm) { request in
            ConnectionsView(initialForm: request, onConnectionOpened: { connectionForm = nil })
        }
        .onChange(of: readyForWorkspace, initial: true) { _, connected in
            // 首次连接成功前保留列表里的进度、错误详情和 SSH 凭据弹窗。
            if connected == true { hasOpenedWorkspace = true }
            if connected == nil {
                hasOpenedWorkspace = false
                connectionForm = nil
            }
        }
        // Console Log 的容量 / 落盘偏好改了立刻生效（`specs/11-preferences.md` §7）。
        .onChange(of: environment.preferences.consoleLogCapacity) { _, _ in
            environment.syncConsoleLogSettings()
        }
        .onChange(of: environment.preferences.consoleLogWriteToFile) { _, _ in
            environment.syncConsoleLogSettings()
        }
    }

    private var appActions: AppActions {
        var newConnection: (@MainActor () -> Void)?
        // 没有会话时，连接列表自己的 `+ 新建连接`（⌘N）负责打开表单。
        if hasOpenedWorkspace && environment.sessionManager.activeSession != nil {
            newConnection = { connectionForm = .create }
        }
        return AppActions(
            newConnection: newConnection,
            showHelp: { openManual() },
            openDataDirectory: {
                NSWorkspace.shared.open(environment.layout.rootDirectory)
            }
        )
    }

    /// 「帮助 → 使用说明」打开已发布的图形化说明书（`12-build-and-deps.md` §5.1）。
    private func openManual() {
        guard let url = URL(string: "https://graycarl.github.io/TableLite/") else { return }
        NSWorkspace.shared.open(url)
    }
}
