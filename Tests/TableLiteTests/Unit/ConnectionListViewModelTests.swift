import XCTest
@testable import TableLite

/// `ConnectionListViewModel`：加载、过滤、增删改、连接编排、测试连接。
@MainActor
final class ConnectionListViewModelTests: XCTestCase {

    private var harness: SessionTestHarness!

    override func setUpWithError() throws {
        harness = SessionTestSupport.makeHarness()
    }

    override func tearDownWithError() throws {
        harness?.clean()
        harness = nil
    }

    private func makeViewModel() -> ConnectionListViewModel {
        ConnectionListViewModel(environment: harness.environment)
    }

    // MARK: 加载与过滤

    func testLoadReadsConnections() async throws {
        try await harness.connections.upsert(StoreTestSupport.connection(name: "本地开发"))
        let viewModel = makeViewModel()

        await viewModel.load()

        XCTAssertEqual(viewModel.connections.map(\.name), ["本地开发"])
        XCTAssertTrue(viewModel.notices.isEmpty)
    }

    func testLoadSurfacesSecretFieldNotice() async throws {
        let json = """
        {"schemaVersion":1,"connections":[{"id":"\(UUID().uuidString)","name":"本地","color":"none",\
        "isReadOnly":false,"mysql":{"host":"127.0.0.1","port":3306,"user":"root","database":"app_dev",\
        "charset":"utf8mb4","useSSL":true,"skipCertificateVerification":false,"connectTimeout":10,\
        "queryTimeout":300,"keepAlive":true,"keepAliveInterval":30,"password":"oops"},\
        "ssh":{"enabled":false,"host":"","port":22,"user":"","authMethod":"sshConfigOrAgent",\
        "useSSHConfigAlias":false},"createdAt":0,"updatedAt":0}]}
        """
        try Data(json.utf8).write(to: harness.layout.connectionsFile)

        let viewModel = makeViewModel()
        await viewModel.load()

        XCTAssertEqual(viewModel.connections.count, 1)
        XCTAssertEqual(viewModel.notices.count, 1)
        XCTAssertTrue(viewModel.notices[0].contains("密码字段"))
    }

    func testFilterMatchesNameAndSummary() async throws {
        try await harness.connections.upsert(StoreTestSupport.connection(name: "本地开发"))
        try await harness.connections.upsert(StoreTestSupport.connection(name: "预发布"))
        let viewModel = makeViewModel()
        await viewModel.load()

        viewModel.searchText = "本地"
        XCTAssertEqual(viewModel.filteredConnections.map(\.name), ["本地开发"])

        viewModel.searchText = "127.0.0.1"
        XCTAssertEqual(viewModel.filteredConnections.count, 2)

        viewModel.searchText = "找不到的关键字"
        XCTAssertTrue(viewModel.filteredConnections.isEmpty)
    }

    func testSearchClearsOnlySelectionItHides() async throws {
        let local = StoreTestSupport.connection(name: "本地开发")
        let staging = StoreTestSupport.connection(name: "预发布")
        try await harness.connections.upsert(local)
        try await harness.connections.upsert(staging)
        let viewModel = makeViewModel()
        await viewModel.load()
        viewModel.selectedConnectionID = local.id

        viewModel.searchText = "本地"
        XCTAssertEqual(viewModel.selectedConnection?.id, local.id)

        viewModel.searchText = "预发布"
        XCTAssertNil(viewModel.selectedConnection)
        XCTAssertNil(viewModel.selectedConnectionID)

        viewModel.searchText = ""
        XCTAssertNil(viewModel.selectedConnection)
    }

    // MARK: 状态

    func testStatusReflectsSessionState() async throws {
        let connection = StoreTestSupport.connection()
        try await harness.connections.upsert(connection)
        let viewModel = makeViewModel()
        await viewModel.load()

        XCTAssertEqual(viewModel.status(for: connection), .notConnected)
        XCTAssertFalse(viewModel.hasReconnectableSessions)

        _ = try await harness.manager.connect(connection, password: nil)
        XCTAssertEqual(viewModel.status(for: connection), .connected)
        XCTAssertFalse(viewModel.hasReconnectableSessions)

        await harness.manager.disconnect(id: connection.id)
        XCTAssertEqual(viewModel.status(for: connection), .needsReconnect)
        XCTAssertTrue(viewModel.hasReconnectableSessions)
    }

    // MARK: 增删改

    func testSaveCurrentFormPersistsConnectionAndPassword() async throws {
        let viewModel = makeViewModel()
        await viewModel.load()
        viewModel.beginCreate()
        viewModel.formState.name = "新连接"
        viewModel.formState.host = "127.0.0.1"
        viewModel.formState.user = "root"
        viewModel.formState.password = "secret"

        let outcome = await viewModel.saveCurrentForm()

        XCTAssertNotNil(outcome)
        XCTAssertFalse(viewModel.isFormPresented)
        XCTAssertEqual(viewModel.connections.count, 1)
        let saved = try XCTUnwrap(viewModel.connections.first)
        XCTAssertEqual(saved.name, "新连接")
        XCTAssertEqual(try harness.environment.credentials.password(for: saved.id, kind: .mysqlPassword), "secret")
        XCTAssertEqual(outcome?.sessionPassword, "secret")
    }

    func testEditingCurrentConnectionAppliesReadOnlyInPlaceWithPendingChanges() async throws {
        let connection = StoreTestSupport.connection()
        try await harness.connections.upsert(connection)
        let session = try await harness.manager.connect(connection, password: nil)
        let tab = session.openTableData(database: "app_dev", table: "users")
        let table = TableDataViewModel(
            session: session, tab: tab, preferences: harness.environment.preferences, clock: harness.environment.clock
        )
        tab.content = table
        table.pendingStore.apply(.beginInsertion(id: UUID()))
        table.syncPendingFlag()

        let viewModel = makeViewModel()
        await viewModel.beginEdit(connection)
        viewModel.formState.portText = "3307"
        await viewModel.saveAndApplyCurrentForm()

        XCTAssertTrue(viewModel.isFormPresented)
        XCTAssertNotNil(viewModel.formSaveError)
        XCTAssertEqual(session.connection.mysql.port, connection.mysql.port)
        let stored = try await harness.connections.connection(id: connection.id)
        XCTAssertEqual(stored?.mysql.port, connection.mysql.port)

        viewModel.formState.portText = String(connection.mysql.port)
        viewModel.formState.isReadOnly = true
        await viewModel.saveAndApplyCurrentForm()

        XCTAssertFalse(viewModel.isFormPresented)
        XCTAssertTrue(session.isReadOnly)
        XCTAssertTrue(table.hasPendingChanges)

        session.closeTab(tab)
        XCTAssertNil(tab.content)
    }

    func testEditCurrentConnectionUsesUpdatedPort() async throws {
        let connection = StoreTestSupport.connection()
        try await harness.connections.upsert(connection)
        let session = try await harness.manager.connect(connection, password: nil)
        let viewModel = makeViewModel()
        await viewModel.beginEdit(connection)
        viewModel.formState.portText = "3307"

        await viewModel.saveAndApplyCurrentForm()

        XCTAssertTrue(harness.manager.activeSession === session)
        XCTAssertTrue(session.state.isConnected)
        let parameters = await harness.mysql.currentParameters
        XCTAssertEqual(parameters?.port, 3307)
    }

    func testSaveCurrentFormRejectsInvalidConfiguration() async throws {
        let viewModel = makeViewModel()
        await viewModel.load()
        viewModel.beginCreate()
        viewModel.formState.name = ""
        viewModel.formState.host = ""
        viewModel.formState.user = ""

        let outcome = await viewModel.saveCurrentForm()

        XCTAssertNil(outcome)
        XCTAssertTrue(viewModel.connections.isEmpty)
    }

    func testSaveAndConnectCurrentFormOpensSession() async throws {
        let viewModel = makeViewModel()
        await viewModel.load()
        viewModel.beginCreate()
        viewModel.formState.name = "新连接"
        viewModel.formState.host = "127.0.0.1"
        viewModel.formState.user = "root"
        viewModel.formState.password = "secret"

        await viewModel.saveAndConnectCurrentForm()

        XCTAssertEqual(harness.manager.sessions.count, 1)
        XCTAssertTrue(harness.manager.sessions[0].state.isConnected)
    }

    func testDuplicateCopiesCredentialsToNewConnection() async throws {
        let original = StoreTestSupport.connection(name: "生产")
        try await harness.connections.upsert(original)
        try harness.environment.credentials.setPassword("secret", for: original.id, kind: .mysqlPassword)
        let viewModel = makeViewModel()
        await viewModel.load()

        await viewModel.duplicate(original)

        XCTAssertEqual(viewModel.connections.count, 2)
        let copy = try XCTUnwrap(viewModel.connections.first { $0.id != original.id })
        XCTAssertEqual(copy.name, "生产 副本")
        XCTAssertEqual(try harness.environment.credentials.password(for: copy.id, kind: .mysqlPassword), "secret")
    }

    func testDeleteRequestKeepsConnectionAndCredentialsUntilConfirmed() async throws {
        let connection = StoreTestSupport.connection()
        try await harness.connections.upsert(connection)
        try harness.environment.credentials.setPassword("secret", for: connection.id, kind: .mysqlPassword)
        let viewModel = makeViewModel()
        await viewModel.load()

        viewModel.requestDelete(connection)

        XCTAssertEqual(viewModel.pendingDeletion?.id, connection.id)
        XCTAssertNil(viewModel.pendingChangesDeletion)
        let saved = try await harness.connections.connection(id: connection.id)
        XCTAssertNotNil(saved)
        XCTAssertEqual(try harness.environment.credentials.password(for: connection.id, kind: .mysqlPassword), "secret")
    }

    func testDeleteRemovesConnectionAndCredentials() async throws {
        let connection = StoreTestSupport.connection()
        try await harness.connections.upsert(connection)
        try harness.environment.credentials.setPassword("secret", for: connection.id, kind: .mysqlPassword)
        let viewModel = makeViewModel()
        await viewModel.load()

        await viewModel.delete(connection)

        XCTAssertTrue(viewModel.connections.isEmpty)
        XCTAssertNil(try harness.environment.credentials.password(for: connection.id, kind: .mysqlPassword))
    }

    // MARK: 连接

    func testConnectUsesStoredPassword() async throws {
        let connection = StoreTestSupport.connection()
        try await harness.connections.upsert(connection)
        try harness.environment.credentials.setPassword("secret", for: connection.id, kind: .mysqlPassword)
        var didOpen = false
        let viewModel = ConnectionListViewModel(environment: harness.environment, onConnectionOpened: { didOpen = true })
        await viewModel.load()

        await viewModel.connect(connection)

        XCTAssertTrue(didOpen)
        XCTAssertNil(viewModel.passwordPrompt)
        XCTAssertNil(viewModel.failurePresentation)
        XCTAssertEqual(harness.manager.sessions.count, 1)
        XCTAssertTrue(harness.manager.sessions[0].state.isConnected)
        let parameters = await harness.mysql.currentParameters
        XCTAssertEqual(parameters?.password, "secret")
    }

    func testBatchRecoveryKeepsConnectionActivityAcrossAllSessions() async throws {
        let first = StoreTestSupport.connection(name: "A")
        let second = StoreTestSupport.connection(name: "B")
        let sessionA = try await harness.manager.connect(first, password: nil)
        let sessionB = try await harness.manager.connect(second, password: nil)
        await harness.manager.disconnect(id: first.id)
        await harness.manager.disconnect(id: second.id)

        var activity = [Bool]()
        let viewModel = ConnectionListViewModel(environment: harness.environment, onConnectionActivityChanged: { busy in
            activity.append(busy)
            XCTAssertEqual(sessionA.state.isConnected, !busy)
            XCTAssertEqual(sessionB.state.isConnected, !busy)
        })

        await viewModel.reconnectAll()

        XCTAssertEqual(activity, [true, false])
    }

    func testConnectWithoutStoredPasswordPrompts() async throws {
        let connection = StoreTestSupport.connection()
        try await harness.connections.upsert(connection)
        let viewModel = makeViewModel()
        await viewModel.load()

        await viewModel.connect(connection)

        XCTAssertNotNil(viewModel.passwordPrompt)
        XCTAssertTrue(harness.manager.sessions.isEmpty)
    }

    func testSubmitPasswordPromptConnectsAndRemembers() async throws {
        let connection = StoreTestSupport.connection()
        try await harness.connections.upsert(connection)
        let viewModel = makeViewModel()
        await viewModel.load()
        await viewModel.connect(connection)
        XCTAssertNotNil(viewModel.passwordPrompt)

        await viewModel.submitPasswordPrompt(password: "typed", remember: true)

        XCTAssertNil(viewModel.passwordPrompt)
        XCTAssertEqual(harness.manager.sessions.count, 1)
        XCTAssertEqual(try harness.environment.credentials.password(for: connection.id, kind: .mysqlPassword), "typed")
    }

    func testConnectionFailurePresentsDetails() async throws {
        let connection = StoreTestSupport.connection()
        try await harness.connections.upsert(connection)
        try harness.environment.credentials.setPassword("secret", for: connection.id, kind: .mysqlPassword)
        await harness.mysql.setConnectError(MySQLError(
            kind: .authentication, code: 1045, sqlState: "28000", message: "Access denied"
        ))
        var didOpen = false
        let viewModel = ConnectionListViewModel(environment: harness.environment, onConnectionOpened: { didOpen = true })
        await viewModel.load()

        await viewModel.connect(connection)

        XCTAssertFalse(didOpen)
        let presentation = try XCTUnwrap(viewModel.failurePresentation)
        XCTAssertEqual(presentation.failure.step, .mysql)
        XCTAssertEqual(presentation.connection?.id, connection.id)
    }

    // MARK: 测试连接

    func testRunCurrentFormTestReportsSuccessWithoutSSH() async throws {
        let viewModel = makeViewModel()
        await viewModel.load()
        viewModel.beginCreate()
        viewModel.formState.name = "新连接"
        viewModel.formState.host = "127.0.0.1"
        viewModel.formState.user = "root"

        await viewModel.runCurrentFormTest()

        XCTAssertFalse(viewModel.isTesting)
        // 结果先内联显示在表单底部；详情面板由用户点「详情」再打开。
        XCTAssertFalse(viewModel.isTestPresented)
        let report = try XCTUnwrap(viewModel.testReport)
        XCTAssertTrue(report.succeeded)
        XCTAssertEqual(report.steps.map(\.step), [.mysql, .serverInfo])

        viewModel.cancelTest()
        XCTAssertNotNil(viewModel.testReport)
        XCTAssertFalse(viewModel.isTestPresented)

        viewModel.invalidateTestResult()
        XCTAssertNil(viewModel.testReport)
        XCTAssertFalse(viewModel.isTesting)
        XCTAssertFalse(viewModel.isTestPresented)
    }

    func testRunCurrentFormTestReportsMySQLFailure() async throws {
        await harness.mysql.setConnectError(MySQLError(
            kind: .authentication, code: 1045, sqlState: "28000", message: "Access denied"
        ))
        let viewModel = makeViewModel()
        await viewModel.load()
        viewModel.beginCreate()
        viewModel.formState.name = "新连接"
        viewModel.formState.host = "127.0.0.1"
        viewModel.formState.user = "root"

        await viewModel.runCurrentFormTest()

        let report = try XCTUnwrap(viewModel.testReport)
        XCTAssertFalse(report.succeeded)
        XCTAssertEqual(report.failure?.step, .mysql)
        XCTAssertEqual(report.steps.first { $0.step == .mysql }?.failure?.mysqlError?.code, 1045)
        XCTAssertEqual(report.steps.first { $0.step == .serverInfo }?.outcome, .skipped)
    }

    func testTestConnectionDoesNotPersistAnything() async throws {
        let viewModel = makeViewModel()
        await viewModel.load()
        viewModel.beginCreate()
        viewModel.formState.name = "新连接"
        viewModel.formState.host = "127.0.0.1"
        viewModel.formState.user = "root"

        await viewModel.runCurrentFormTest()

        XCTAssertTrue(viewModel.connections.isEmpty)
        XCTAssertTrue(harness.manager.sessions.isEmpty)
    }

    func testRunCurrentFormTestPassesSSHPasswordToTunnel() async throws {
        let viewModel = makeViewModel()
        await viewModel.load()
        viewModel.beginCreate()
        viewModel.formState.name = "带隧道"
        viewModel.formState.host = "127.0.0.1"
        viewModel.formState.user = "root"
        viewModel.formState.sshEnabled = true
        viewModel.formState.sshHost = "bastion.example.com"
        viewModel.formState.sshUser = "deploy"
        viewModel.formState.sshAuthMethod = .password
        viewModel.formState.sshPassword = "ssh-secret"

        await viewModel.runCurrentFormTest()

        let report = try XCTUnwrap(viewModel.testReport)
        XCTAssertTrue(report.succeeded)
        XCTAssertEqual(harness.tunnel.lastConfiguration?.secret, .password("ssh-secret"))
        XCTAssertEqual(report.tunnelLocalPort, 53142)
    }

    // MARK: SSH 密码 / 口令（`specs/10-ssh-tunnel.md` §3.2 / §3.3）

    func testSaveCurrentFormStoresSSHPassword() async throws {
        let viewModel = makeViewModel()
        await viewModel.load()
        viewModel.beginCreate()
        viewModel.formState.name = "带隧道"
        viewModel.formState.host = "127.0.0.1"
        viewModel.formState.user = "root"
        viewModel.formState.sshEnabled = true
        viewModel.formState.sshHost = "bastion.example.com"
        viewModel.formState.sshUser = "deploy"
        viewModel.formState.sshAuthMethod = .password
        viewModel.formState.sshPassword = "ssh-secret"

        let outcome = await viewModel.saveCurrentForm()

        let saved = try XCTUnwrap(viewModel.connections.first)
        XCTAssertEqual(try harness.environment.credentials.password(for: saved.id, kind: .sshPassword), "ssh-secret")
        XCTAssertEqual(outcome?.sessionSSHPassword, "ssh-secret")
    }

    func testSubmitSSHSecretPromptRemembersPassphrase() async throws {
        let viewModel = makeViewModel()
        let connection = StoreTestSupport.connection(name: "带隧道")
        let request = SSHSecretRequest(
            kind: .passphrase,
            connectionID: connection.id,
            connectionName: connection.name,
            host: "bastion.example.com",
            port: 22,
            privateKeyPath: "~/.ssh/id_ed25519"
        )
        viewModel.sshSecretPrompt = ConnectionListViewModel.SSHSecretPrompt(request: request)

        viewModel.submitSSHSecretPrompt("passphrase", remember: true)

        XCTAssertNil(viewModel.sshSecretPrompt)
        XCTAssertEqual(
            try harness.environment.credentials.password(for: connection.id, kind: .sshPassphrase),
            "passphrase"
        )
    }

    func testCancelSSHSecretPromptKeepsNothing() async throws {
        let viewModel = makeViewModel()
        let connection = StoreTestSupport.connection(name: "带隧道")
        let request = SSHSecretRequest(
            kind: .password,
            connectionID: connection.id,
            connectionName: connection.name,
            host: "bastion.example.com",
            port: 22
        )
        viewModel.sshSecretPrompt = ConnectionListViewModel.SSHSecretPrompt(request: request)

        viewModel.cancelSSHSecretPrompt()

        XCTAssertNil(viewModel.sshSecretPrompt)
        XCTAssertNil(try harness.environment.credentials.password(for: connection.id, kind: .sshPassword))
    }
}
