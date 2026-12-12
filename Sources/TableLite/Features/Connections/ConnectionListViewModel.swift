import AppKit
import Foundation
import Observation

/// 连接管理界面的状态与编排（`specs/01-connections.md` §1–§5）。
///
/// 只做两件事：把 `ConnectionStore` / `SessionManager` 的状态读出来给界面用，
/// 以及把界面的意图（新建 / 测试 / 连接 / 删除 / 重连）翻译成 Core 层的调用。
/// 所有状态在 `@MainActor` 上；不直接持有 `MySQLSession`。
///
/// `import AppKit` 只用于「在 Finder 中显示配置文件」的 `NSWorkspace`，
/// 这是 AppKit 之外没有等价能力的系统调用（见交付报告）。
@MainActor
@Observable
final class ConnectionListViewModel {

    // MARK: - 行状态

    /// 连接列表一行显示的状态。
    enum RowStatus: Equatable {
        /// 保存着但当前没有会话。
        case notConnected
        /// 正在连接，携带当前步骤。
        case connecting(ConnectStep)
        /// 已连接。
        case connected
        /// 有会话但没连上（被空闲回收 / 连接失败后已断开）：显示「重新连接」。
        case needsReconnect
        /// 连接失败或运行中失效。
        case failed(ConnectFailure)
    }

    // MARK: - 列表与加载

    private(set) var connections: [Connection] = []
    private(set) var notices: [String] = []
    private(set) var isLoading = false
    private(set) var isOpeningConnection = false
    var searchText = "" {
        didSet { clearInvisibleSelection() }
    }
    var errorMessage: String?
    var selectedConnectionID: UUID?

    // MARK: - 弹层

    /// 新建 / 编辑表单。
    var isFormPresented = false
    var formState = ConnectionFormState()
    private(set) var formSaveError: String?

    /// 删除确认（`specs/01-connections.md` §1「删除连接」）。
    var pendingDeletion: Connection?

    /// 删除连接但该会话有未提交改动时的三选一确认（`specs/04-data-editing.md` §12）。
    var pendingChangesDeletion: Connection?

    /// 首次连接但没有保存密码时的输入框（`specs/01-connections.md` §2「密码处理」）。
    var passwordPrompt: PasswordPrompt?

    /// SSH 密码 / 私钥口令的输入框（`specs/10-ssh-tunnel.md` §3.2 / §3.3）。
    var sshSecretPrompt: SSHSecretPrompt?

    /// 连接失败详情（列表里点「查看详情」或连接失败时弹出）。
    var failurePresentation: FailurePresentation?

    // MARK: - 测试连接

    var isTestPresented = false
    private(set) var isTesting = false
    private(set) var testReport: ConnectionTestReport?

    // MARK: - 依赖

    private let environment: AppEnvironment
    private let onConnectionOpened: @MainActor () -> Void
    private let onConnectionActivityChanged: @MainActor (Bool) -> Void
    @ObservationIgnored private var testTask: Task<Void, Never>?
    @ObservationIgnored private var sshSecretContinuation: CheckedContinuation<String?, Never>?

    init(
        environment: AppEnvironment,
        onConnectionActivityChanged: @escaping @MainActor (Bool) -> Void = { _ in },
        onConnectionOpened: @escaping @MainActor () -> Void = {}
    ) {
        self.environment = environment
        self.onConnectionOpened = onConnectionOpened
        self.onConnectionActivityChanged = onConnectionActivityChanged
        // SSH 密码 / 私钥口令的弹窗挂载点（`specs/10-ssh-tunnel.md` §3.2 / §3.3）。
        environment.sessionManager.sshSecretRequester = { [weak self] request in
            guard let self else { return nil }
            return await self.requestSSHSecret(request)
        }
    }

    private var manager: SessionManager { environment.sessionManager }

    /// 当前活动会话对应的连接 id；用于列表里的「当前」徽章。
    var activeConnectionID: UUID? { manager.activeSession?.connection.id }

    // MARK: - 派生状态

    /// 搜索框过滤后的连接（按名称与摘要模糊匹配，见 `specs/01-connections.md` §1）。
    var filteredConnections: [Connection] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return connections }
        return connections.filter {
            $0.name.localizedCaseInsensitiveContains(query)
                || $0.summary.localizedCaseInsensitiveContains(query)
        }
    }

    /// 搜索后，回车和 ⌘E 不能作用在看不见的连接上。
    var selectedConnection: Connection? {
        guard let selectedConnectionID else { return nil }
        return filteredConnections.first { $0.id == selectedConnectionID }
    }

    private func clearInvisibleSelection() {
        if selectedConnection == nil { selectedConnectionID = nil }
    }

    /// 是否存在需要重连的会话（断开 / 回收后，显示「恢复全部」）。
    var hasReconnectableSessions: Bool {
        manager.sessions.contains { !$0.state.isConnected }
    }

    func status(for connection: Connection) -> RowStatus {
        guard let session = manager.session(id: connection.id) else { return .notConnected }
        switch session.state {
        case .disconnected, .recycled:
            return .needsReconnect
        case .connecting(let step):
            return .connecting(step)
        case .connected:
            return .connected
        case .failed(let failure):
            return .failed(failure)
        }
    }

    // MARK: - 加载

    /// 读取连接列表与需要提示给用户的说明（例如连接文件里混入了密码字段）。
    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await environment.connections.load()
            connections = result.connections
            clearInvisibleSelection()
            notices = result.notices
        } catch {
            errorMessage = Self.describe(error, fallback: "读取连接列表失败。")
        }
    }

    /// 用户确认看到提示后清除；同时消费 Store 里保留的 notices，避免下次又冒出来。
    func dismissNotices() async {
        notices = []
        _ = await environment.connections.takeNotices()
    }

    func dismissError() {
        errorMessage = nil
    }

    // MARK: - 表单

    func beginCreate() {
        guard !isOpeningConnection else { return }
        formSaveError = nil
        resetTestState()
        formState = ConnectionFormState(
            queryTimeout: environment.preferences.defaultQueryTimeout,
            keepAlive: environment.preferences.defaultKeepAlive,
            keepAliveInterval: environment.preferences.keepAliveInterval
        )
        isFormPresented = true
    }

    func beginEdit(_ connection: Connection) async {
        guard !isOpeningConnection else { return }
        formSaveError = nil
        resetTestState()
        var state = ConnectionFormState(connection: connection)
        let stored = (try? environment.credentials.password(for: connection.id, kind: .mysqlPassword)) ?? nil
        state.hasStoredPassword = stored != nil
        state.password = stored ?? ""
        if state.sshAuthMethod == .password, !state.sshUseConfigAlias {
            let storedSSH = (try? environment.credentials.password(for: connection.id, kind: .sshPassword)) ?? nil
            state.hasStoredSSHPassword = storedSSH != nil
            state.sshPassword = storedSSH ?? ""
        }
        formState = state
        isFormPresented = true
    }

    func cancelForm() {
        isFormPresented = false
        resetTestState()
    }

    /// 保存表单。返回落库后的连接与「本次运行内要用的密码」（没输入时为 nil）。
    @discardableResult
    func saveCurrentForm() async -> FormSaveOutcome? {
        guard isFormPresented else { return nil }
        let update = formState.passwordUpdate
        let sshUpdate = formState.sshPasswordUpdate
        let connection = formState.makeConnection(now: environment.clock.now)

        // 界面已用同一套校验禁用保存；这里再挡一次，避免竞态写入非法数据。
        guard formState.issues(fileExists: { FileManager.default.fileExists(atPath: $0) }).isEmpty else { return nil }
        if let session = manager.session(id: connection.id),
           session.requiresReconnect(for: connection), session.tabs.contains(where: \.hasPendingChanges) {
            isTestPresented = false
            formSaveError = SessionManagerError.pendingChangesPreventConfigurationUpdate.errorDescription
            return nil
        }

        do {
            try await environment.connections.upsert(connection)
        } catch {
            isTestPresented = false
            formSaveError = Self.describe(error, fallback: "保存连接失败。")
            return nil
        }

        apply(update, connectionID: connection.id, kind: .mysqlPassword)
        // SSH 密码只存凭据文件（`specs/10-ssh-tunnel.md` §3.3）。
        apply(sshUpdate, connectionID: connection.id, kind: .sshPassword)

        isFormPresented = false
        resetTestState()
        await load()
        selectIfVisible(connection.id)
        return FormSaveOutcome(
            connection: connection,
            sessionPassword: sessionPassword(for: update),
            sessionSSHPassword: sessionPassword(for: sshUpdate)
        )
    }

    /// 当前会话要应用刚保存的配置，其他连接只保存，不切换工作区。
    func saveAndApplyCurrentForm() async {
        guard let outcome = await saveCurrentForm(), manager.activeSessionID == outcome.connection.id else { return }
        await performConnect(outcome.connection, password: outcome.sessionPassword, sshPassword: outcome.sessionSSHPassword)
    }

    /// 「测试连接」面板上的「保存并连接」。
    func saveAndConnectCurrentForm() async {
        guard let outcome = await saveCurrentForm() else { return }
        await connect(
            outcome.connection,
            password: outcome.sessionPassword,
            sshPassword: outcome.sessionSSHPassword
        )
    }

    // MARK: - 增删改

    /// 复制为新连接（`specs/01-connections.md` §1 右键菜单）。连同已保存的凭据一起复制。
    func duplicate(_ connection: Connection) async {
        guard !isOpeningConnection else { return }
        let copy = connection.duplicated(now: environment.clock.now)
        do {
            try await environment.connections.upsert(copy)
        } catch {
            errorMessage = Self.describe(error, fallback: "复制连接失败。")
            return
        }
        copyCredentials(from: connection.id, to: copy.id)
        await load()
        selectIfVisible(copy.id)
    }

    private func selectIfVisible(_ id: UUID) {
        selectedConnectionID = filteredConnections.contains { $0.id == id } ? id : nil
    }

    /// 有未提交改动时使用专门的确认；其他连接也必须确认后才删除。
    func requestDelete(_ connection: Connection) {
        guard !isOpeningConnection else { return }
        if let session = manager.session(id: connection.id),
           !PendingChangesCoordinator.pendingModels(in: session).isEmpty {
            pendingChangesDeletion = connection
        } else {
            pendingDeletion = connection
        }
    }

    /// 三选一确认的结果：提交 / 放弃后继续删除，取消则中止。
    func confirmDeleteWithPendingChanges(_ decision: PendingChangesCoordinator.Decision) async {
        guard let connection = pendingChangesDeletion else { return }
        pendingChangesDeletion = nil
        guard decision != .cancel else { return }
        if let session = manager.session(id: connection.id) {
            let models = PendingChangesCoordinator.pendingModels(in: session)
            switch decision {
            case .discard:
                for model in models { await model.discardChanges() }
            case .submit:
                for model in models where !(await model.submitChanges()) { return }
            case .cancel:
                return
            }
        }
        await delete(connection)
    }

    /// 删除连接（先经 `pendingDeletion` 弹确认），凭据由 `ConnectionStore.delete(id:)` 连带清理。
    func delete(_ connection: Connection) async {
        pendingDeletion = nil
        do {
            try await environment.connections.delete(id: connection.id)
        } catch {
            errorMessage = Self.describe(error, fallback: "删除连接失败。")
            return
        }
        await manager.removeSession(id: connection.id)
        if selectedConnectionID == connection.id { selectedConnectionID = nil }
        await load()
    }

    /// 「在 Finder 中显示配置文件」（`specs/01-connections.md` §1 右键菜单）。
    func revealConnectionsFile() {
        NSWorkspace.shared.activateFileViewerSelecting([environment.layout.connectionsFile])
    }

    // MARK: - 连接

    /// 连接一个连接配置。
    ///
    /// `password` 为 nil 时从凭据文件取；取不到则弹出密码输入框（不直接连）。
    func connect(_ connection: Connection, password: String? = nil, sshPassword: String? = nil) async {
        guard !isOpeningConnection else { return }
        var resolved = password
        if resolved == nil {
            resolved = (try? environment.credentials.password(for: connection.id, kind: .mysqlPassword)) ?? nil
        }
        guard let resolved else {
            passwordPrompt = PasswordPrompt(connection: connection)
            return
        }
        await performConnect(connection, password: resolved, sshPassword: sshPassword)
    }

    /// 密码输入框提交。
    func submitPasswordPrompt(password: String, remember: Bool) async {
        guard let prompt = passwordPrompt else { return }
        passwordPrompt = nil
        if remember, !password.isEmpty {
            try? environment.credentials.setPassword(password, for: prompt.connection.id, kind: .mysqlPassword)
        }
        await performConnect(prompt.connection, password: password)
    }

    func cancelPasswordPrompt() {
        passwordPrompt = nil
    }

    func reconnect(_ connection: Connection) async {
        await runConnectionAction {
            do {
                try await manager.reconnect(id: connection.id)
                if manager.activeSessionID == connection.id { onConnectionOpened() }
            } catch {
                presentConnectFailure(error, connection: connection)
            }
        }
    }

    /// 「恢复全部」：把所有未连接的会话逐个重连；失败不打断后续。
    func reconnectAll() async {
        await runConnectionAction { await manager.reconnectAll() }
    }

    private func runConnectionAction(_ action: () async -> Void) async {
        guard !isOpeningConnection else { return }
        isOpeningConnection = true
        onConnectionActivityChanged(true)
        defer {
            isOpeningConnection = false
            onConnectionActivityChanged(false)
        }
        await action()
    }

    /// SSH 密码 / 私钥口令弹窗：由 `SessionManager` 转发的会话请求驱动。
    ///
    /// 用 `CheckedContinuation` 把会话的连接流程挂起，等用户提交或取消（同
    /// `PendingChangesCoordinator` 的做法）。
    func requestSSHSecret(_ request: SSHSecretRequest) async -> String? {
        sshSecretPrompt = SSHSecretPrompt(request: request)
        return await withCheckedContinuation { continuation in
            sshSecretContinuation = continuation
        }
    }

    /// 弹窗提交：勾选「记住」时写入凭据文件（口令 / 密码绝不写进 `connections.json`）。
    func submitSSHSecretPrompt(_ value: String, remember: Bool) {
        guard let prompt = sshSecretPrompt else { return }
        sshSecretPrompt = nil
        if remember, !value.isEmpty {
            let kind: CredentialKind = prompt.request.kind == .passphrase ? .sshPassphrase : .sshPassword
            try? environment.credentials.setPassword(value, for: prompt.request.connectionID, kind: kind)
        }
        sshSecretContinuation?.resume(returning: value)
        sshSecretContinuation = nil
    }

    /// 弹窗取消：按「没有凭据」继续，让 ssh 报出确切错误。
    func cancelSSHSecretPrompt() {
        sshSecretPrompt = nil
        sshSecretContinuation?.resume(returning: nil)
        sshSecretContinuation = nil
    }

    private func performConnect(_ connection: Connection, password: String?, sshPassword: String? = nil) async {
        await runConnectionAction {
            let sshSecrets = sshPassword.map { SSHSecrets(password: $0) }
            do {
                try await manager.connect(connection, password: password, sshSecrets: sshSecrets)
                onConnectionOpened()
            } catch {
                presentConnectFailure(error, connection: connection)
            }
        }
    }

    private func presentConnectFailure(_ error: Error, connection: Connection) {
        if let failure = error as? ConnectFailure {
            failurePresentation = FailurePresentation(failure: failure, connection: connection)
        } else {
            errorMessage = Self.describe(error, fallback: "连接失败。")
        }
    }

    // MARK: - 测试连接

    /// 用表单当前配置发起一次探测；结果按步骤展示（`specs/01-connections.md` §3）。
    func testCurrentForm() {
        testTask?.cancel()
        testTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.runCurrentFormTest()
        }
    }

    /// 可直接 `await` 的版本；单测与需要顺序控制的调用方用它。
    func runCurrentFormTest() async {
        guard isFormPresented else { return }
        let connection = formState.makeConnection(now: environment.clock.now)
        let password = formState.connectionPassword
        let sshSecrets = formState.connectionSSHPassword.map { SSHSecrets(password: $0) }

        isTesting = true
        testReport = nil

        let report = await manager.testConnection(connection, password: password, sshSecrets: sshSecrets)
        guard !Task.isCancelled else {
            isTesting = false
            return
        }
        testReport = report
        isTesting = false
    }

    /// 测试过程可以取消（`specs/01-connections.md` §3）。Core 的探测没有中断点，
    /// 取消只丢弃结果；Core 仍会在结束后立即关掉测试用的连接。
    /// 测试已经结束时，这里只关闭详情面板，保留报告给表单底部状态。
    func cancelTest() {
        if isTesting {
            testTask?.cancel()
            testTask = nil
            isTesting = false
            testReport = nil
        }
        isTestPresented = false
    }

    /// 表单改动后，旧的测试结果不再代表当前配置；正在跑的测试也一并取消。
    func invalidateTestResult() {
        formSaveError = nil
        if isTesting {
            testTask?.cancel()
            testTask = nil
            isTesting = false
        }
        testReport = nil
        isTestPresented = false
    }

    private func resetTestState() {
        testTask?.cancel()
        testTask = nil
        isTestPresented = false
        isTesting = false
        testReport = nil
    }

    // MARK: - 私有

    /// `saveCurrentForm` 的结果：落库的连接 + 本次运行内要用的密码。
    struct FormSaveOutcome {
        let connection: Connection
        let sessionPassword: String?
        /// 表单刚输入的 SSH 密码（尚未保存 / 已保存的都会带上，供本次会话直接使用）。
        let sessionSSHPassword: String?
    }

    /// 密码输入框的展示模型。
    struct PasswordPrompt: Identifiable, Equatable {
        let connection: Connection
        var id: UUID { connection.id }
    }

    /// SSH 密码 / 私钥口令输入框的展示模型。
    struct SSHSecretPrompt: Identifiable, Equatable {
        let request: SSHSecretRequest
        var id: UUID { request.connectionID }
    }

    /// 失败详情弹层。
    struct FailurePresentation: Identifiable {
        let id = UUID()
        let failure: ConnectFailure
        let connection: Connection?
    }

    private func sessionPassword(for update: ConnectionFormState.PasswordUpdate) -> String? {
        switch update {
        case .clear:
            return nil
        case .set(let value), .sessionOnly(let value):
            return value
        }
    }

    private func apply(
        _ update: ConnectionFormState.PasswordUpdate,
        connectionID: UUID,
        kind: CredentialKind
    ) {
        do {
            switch update {
            case .set(let password):
                try environment.credentials.setPassword(password, for: connectionID, kind: kind)
            case .sessionOnly, .clear:
                try environment.credentials.deletePassword(for: connectionID, kind: kind)
            }
        } catch {
            errorMessage = Self.describe(error, fallback: "保存密码失败。")
        }
    }

    private func copyCredentials(from source: UUID, to destination: UUID) {
        for kind in CredentialKind.allCases {
            guard let secret = (try? environment.credentials.password(for: source, kind: kind)) ?? nil else {
                continue
            }
            try? environment.credentials.setPassword(secret, for: destination, kind: kind)
        }
    }

    private static func describe(_ error: Error, fallback: String) -> String {
        if let localized = error as? LocalizedError, let text = localized.errorDescription {
            return text
        }
        return "\(fallback)（\(error)）"
    }
}
