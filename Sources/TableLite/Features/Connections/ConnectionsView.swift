import SwiftUI

/// 连接管理入口（`specs/01-connections.md`）。
///
/// 无参 init；依赖从 `@Environment(AppEnvironment.self)` 取，由 RootView 在
/// 「无活动会话 / 用户打开连接管理」时挂载。
///
/// 连接成功后不做窗口切换：`SessionManager.activeSession` 变化后由 RootView 决定显示什么。
struct ConnectionsView: View {

    @Environment(AppEnvironment.self) private var environment
    @State private var viewModel: ConnectionListViewModel?
    enum InitialForm: Identifiable {
        case create
        case edit(Connection)

        var id: String {
            switch self {
            case .create: "create"
            case .edit(let connection): connection.id.uuidString
            }
        }
    }

    var initialForm: InitialForm? = nil
    var onConnectionActivityChanged: @MainActor (Bool) -> Void = { _ in }
    var onConnectionOpened: @MainActor () -> Void = {}

    var body: some View {
        Group {
            if let viewModel {
                ConnectionListContent(viewModel: viewModel, presentsAsSheet: initialForm != nil)
            } else {
                Color.clear
            }
        }
        .frame(minWidth: 560, minHeight: 420)
        .background(AppColor.sidebar)
        .navigationTitle("连接")
        .task {
            guard viewModel == nil else { return }
            let model = ConnectionListViewModel(
                environment: environment,
                onConnectionActivityChanged: onConnectionActivityChanged,
                onConnectionOpened: onConnectionOpened
            )
            viewModel = model
            await model.load()
            switch initialForm {
            case .create: model.beginCreate()
            case .edit(let connection):
                guard let saved = model.connections.first(where: { $0.id == connection.id }) else { return }
                model.selectedConnectionID = saved.id
                await model.beginEdit(saved)
            case nil: break
            }
        }
    }
}

// MARK: - 列表内容

private struct ConnectionListContent: View {

    @Bindable var viewModel: ConnectionListViewModel
    var presentsAsSheet: Bool
    @Environment(\.dismiss) private var dismiss
    @FocusState private var searchFocused: Bool
    @State private var availableWidth: CGFloat = 560

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if presentsAsSheet {
                sheetHeader
            }
            VStack(spacing: AppSpacing.l) {
                banners
                content
            }
            .padding(AppSpacing.xxl)
            .frame(maxWidth: 740)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            bottomBar
        }
        .background {
            Group {
                Button("查找连接") { searchFocused = true }
                    .keyboardShortcut("f", modifiers: .command)
                Button("编辑选中的连接") {
                    guard let connection = selectedConnection else { return }
                    Task { await viewModel.beginEdit(connection) }
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(selectedConnection == nil)
            }
            .opacity(0)
            .accessibilityHidden(true)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { availableWidth = $0 }
        .interactiveDismissDisabled(viewModel.isOpeningConnection)
        .sheet(isPresented: $viewModel.isFormPresented) {
            ConnectionFormView(form: $viewModel.formState, viewModel: viewModel, availableWidth: availableWidth)
        }
        .sheet(item: $viewModel.failurePresentation) { presentation in
            ConnectionFailureDetailView(
                failure: presentation.failure,
                connectionName: presentation.connection?.name,
                onReconnect: {
                    guard let connection = presentation.connection else { return }
                    viewModel.failurePresentation = nil
                    Task { await viewModel.reconnect(connection) }
                },
                onClose: { viewModel.failurePresentation = nil }
            )
        }
        .sheet(item: $viewModel.passwordPrompt) { prompt in
            ConnectionPasswordPromptView(
                connection: prompt.connection,
                onSubmit: { password, remember in
                    Task { await viewModel.submitPasswordPrompt(password: password, remember: remember) }
                },
                onCancel: { viewModel.cancelPasswordPrompt() }
            )
        }
        .sheet(item: $viewModel.sshSecretPrompt) { prompt in
            SSHSecretPromptView(
                request: prompt.request,
                onSubmit: { value, remember in
                    viewModel.submitSSHSecretPrompt(value, remember: remember)
                },
                onCancel: { viewModel.cancelSSHSecretPrompt() }
            )
        }
        .alert(
            "确定要删除连接「\(viewModel.pendingDeletion?.name ?? "")」吗？",
            isPresented: Binding(
                get: { viewModel.pendingDeletion != nil },
                set: { if !$0 { viewModel.pendingDeletion = nil } }
            ),
            presenting: viewModel.pendingDeletion
        ) { connection in
            Button("取消", role: .cancel) { viewModel.pendingDeletion = nil }
            Button("删除", role: .destructive) {
                Task { await viewModel.delete(connection) }
            }
        } message: { _ in
            Text("同时会删除该连接保存的密码。\n此操作不可撤销。")
        }
        .confirmationDialog(
            "有未提交的修改",
            isPresented: Binding(
                get: { viewModel.pendingChangesDeletion != nil },
                set: { if !$0 { viewModel.pendingChangesDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("提交并删除", role: .destructive) {
                Task { await viewModel.confirmDeleteWithPendingChanges(.submit) }
            }
            Button("放弃修改并删除", role: .destructive) {
                Task { await viewModel.confirmDeleteWithPendingChanges(.discard) }
            }
            Button("取消", role: .cancel) {
                Task { await viewModel.confirmDeleteWithPendingChanges(.cancel) }
            }
        } message: {
            Text("这个连接有未提交的修改。删除连接会一并关闭它。")
        }
    }

    // MARK: 提示

    private var sheetHeader: some View {
        HStack(spacing: AppSpacing.s) {
            Text("连接")
                .font(AppFont.title)
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
            }
            .buttonStyle(.subtle)
            .help("关闭")
            .accessibilityLabel("关闭")
            .accessibilityIdentifier("connections.sheet.close")
            .disabled(viewModel.isOpeningConnection)
        }
        .padding(.horizontal, AppSpacing.xxl)
        .padding(.vertical, AppSpacing.m)
        .background(AppColor.bar)
        .overlay(alignment: .bottom) { AppColor.rowSeparator.frame(height: 1) }
    }

    @ViewBuilder
    private var banners: some View {
        ForEach(Array(viewModel.notices.enumerated()), id: \.offset) { item in
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text(item.element)
                    .font(.callout)
                Spacer()
                Button("知道了") { Task { await viewModel.dismissNotices() } }
                    .controlSize(.small)
            }
            .padding(AppSpacing.m)
            .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: AppRadius.l))
        }
        if let error = viewModel.errorMessage {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "xmark.octagon.fill")
                    .foregroundStyle(.red)
                Text(error)
                    .font(.callout)
                Spacer()
                Button("关闭") { viewModel.dismissError() }
                    .controlSize(.small)
            }
            .padding(AppSpacing.m)
            .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: AppRadius.l))
        }
    }

    // MARK: 主体

    @ViewBuilder
    private var content: some View {
        if !viewModel.connections.isEmpty {
            AppSearchField(
                prompt: "搜索连接…", identifier: "connections.search",
                text: $viewModel.searchText, isFocused: $searchFocused
            )
        }
        Group {
            if viewModel.isLoading && viewModel.connections.isEmpty {
                ProgressView()
                    .controlSize(.small)
            } else if viewModel.connections.isEmpty {
                emptyState
            } else if viewModel.filteredConnections.isEmpty {
                noMatchesState
            } else {
                connectionList
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.content, in: RoundedRectangle(cornerRadius: AppRadius.l))
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.l))
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.l)
                .strokeBorder(AppColor.rowSeparator)
                .allowsHitTesting(false)
        }
    }

    private var emptyState: some View {
        VStack(spacing: AppSpacing.l) {
            Image(systemName: "cylinder.split.1x2")
                .font(.system(size: 24))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("还没有连接")
                .font(AppFont.title)
            Button("新建连接") { viewModel.beginCreate() }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("connections.empty.new")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var noMatchesState: some View {
        VStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 22))
                .foregroundStyle(.tertiary)
            Text("没有匹配的连接")
                .font(AppFont.body)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var connectionList: some View {
        List(selection: $viewModel.selectedConnectionID) {
            ForEach(viewModel.filteredConnections) { connection in
                ConnectionRowView(
                    connection: connection,
                    status: viewModel.status(for: connection),
                    isSelected: connection.id == viewModel.selectedConnectionID,
                    isCurrent: connection.id == viewModel.activeConnectionID,
                    onReconnect: { Task { await viewModel.reconnect(connection) } },
                    onDetails: {
                        guard case .failed(let failure) = viewModel.status(for: connection) else { return }
                        viewModel.failurePresentation = ConnectionListViewModel.FailurePresentation(
                            failure: failure,
                            connection: connection
                        )
                    },
                    onEdit: { Task { await viewModel.beginEdit(connection) } },
                    onDuplicate: { Task { await viewModel.duplicate(connection) } },
                    onDelete: { viewModel.requestDelete(connection) }
                )
                .tag(connection.id)
                .listRowInsets(EdgeInsets(top: AppSpacing.xxs, leading: AppSpacing.s,
                                          bottom: AppSpacing.xxs, trailing: AppSpacing.s))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .simultaneousGesture(TapGesture(count: 2).onEnded { connect(connection) })
                .contextMenu {
                    Button("编辑…") { Task { await viewModel.beginEdit(connection) } }
                    Button("复制为新连接") { Task { await viewModel.duplicate(connection) } }
                    Divider()
                    Button("删除", role: .destructive) { viewModel.requestDelete(connection) }
                    Divider()
                    Button("在 Finder 中显示配置文件") { viewModel.revealConnectionsFile() }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.vertical, AppSpacing.xxs, for: .scrollContent)
    }

    private var bottomBar: some View {
        HStack(spacing: AppSpacing.s) {
            Button {
                viewModel.beginCreate()
            } label: {
                Label("新建连接", systemImage: "plus")
            }
            .buttonStyle(.subtle)
            .keyboardShortcut("n", modifiers: .command)
            .accessibilityIdentifier("connections.new")

            Spacer()

            if viewModel.hasReconnectableSessions {
                Button("恢复全部") { Task { await viewModel.reconnectAll() } }
                    .buttonStyle(.subtle)
                    .disabled(viewModel.isOpeningConnection)
            }

            Button("连接") {
                if let selectedConnection { connect(selectedConnection) }
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("connections.connect")
            .disabled(viewModel.isOpeningConnection || (selectedConnection.map(isConnecting) ?? true))
        }
        .padding(.horizontal, AppSpacing.xxl)
        .padding(.vertical, AppSpacing.l)
        .frame(maxWidth: 740)
        .frame(maxWidth: .infinity)
        .background(AppColor.bar)
        .overlay(alignment: .top) { AppColor.rowSeparator.frame(height: 1) }
    }

    private var selectedConnection: Connection? { viewModel.selectedConnection }

    private func isConnecting(_ connection: Connection) -> Bool {
        if case .connecting = viewModel.status(for: connection) { return true }
        return false
    }

    private func connect(_ connection: Connection) {
        guard !isConnecting(connection) else { return }
        Task { await viewModel.connect(connection) }
    }
}

// MARK: - 列表行

/// 连接列表里的状态指示（`specs/01-connections.md` §4）。
///
/// 未连接 → 灰点；连接中 → 转圈；已连接 → 绿点；异常 → 红点；
/// 被空闲回收 / 断开（或连接失败后已断开）→ 灰点，右侧另给「重新连接」。
private struct ConnectionStatusIndicator: View {
    let status: ConnectionListViewModel.RowStatus

    var body: some View {
        Group {
            switch status {
            case .connecting:
                ProgressView()
                    .controlSize(.small)
            case .connected:
                dot(.green)
            case .failed:
                dot(.red)
            case .notConnected, .needsReconnect:
                dot(.secondary)
            }
        }
        .frame(width: 16, height: 16)
        .accessibilityLabel(statusLabel)
    }

    private var statusLabel: String {
        switch status {
        case .notConnected: "未连接"
        case .connecting(let step): step.progressText
        case .connected: "已连接"
        case .needsReconnect: "需要重新连接"
        case .failed: "连接失败"
        }
    }

    private func dot(_ style: Color) -> some View {
        Circle()
            .fill(style)
            .frame(width: 8, height: 8)
    }
}

private struct ConnectionRowView: View {
    let connection: Connection
    let status: ConnectionListViewModel.RowStatus
    let isSelected: Bool
    let isCurrent: Bool
    let onReconnect: () -> Void
    let onDetails: () -> Void
    let onEdit: () -> Void
    let onDuplicate: () -> Void
    let onDelete: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: AppSpacing.m) {
            ConnectionStatusIndicator(status: status)
            if connection.color != .none {
                RoundedRectangle(cornerRadius: AppRadius.s)
                    .fill(connection.color.swatchColor)
                    .frame(width: 4, height: 24)
                    .accessibilityHidden(true)
            } else {
                Color.clear.frame(width: 4, height: 24)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: AppSpacing.xxs) {
                HStack(spacing: AppSpacing.xs) {
                    Text(connection.name)
                        .font(AppFont.body.weight(.semibold))
                        .lineLimit(1)
                    if isCurrent { badge("当前") }
                    if connection.ssh.enabled { badge("SSH") }
                    if connection.isReadOnly { badge("只读", icon: "lock.fill") }
                }
                Text(connection.summary)
                    .font(AppFont.secondary)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            trailingActions
                .frame(width: 144, alignment: .trailing)
        }
        .padding(.horizontal, AppSpacing.m)
        .frame(height: 52)
        .background(
            Color.primary.opacity(!isSelected && isHovering ? 0.04 : 0),
            in: RoundedRectangle(cornerRadius: AppRadius.m)
        )
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.1), value: isHovering)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(connection.name)
        .accessibilityValue(connection.summary)
    }

    @ViewBuilder
    private var trailingActions: some View {
        if isHovering, showsHoverActions {
            HStack(spacing: AppSpacing.xxs) {
                iconButton("pencil", id: "connections.row.edit", help: "编辑", action: onEdit)
                iconButton("plus.square.on.square", id: "connections.row.duplicate", help: "复制为新连接", action: onDuplicate)
                iconButton("trash", id: "connections.row.delete", help: "删除", action: onDelete)
            }
        } else {
            accessory
        }
    }

    private var showsHoverActions: Bool {
        switch status {
        case .notConnected, .connected: return true
        case .connecting, .failed, .needsReconnect: return false
        }
    }

    private func badge(_ text: String, icon: String? = nil) -> some View {
        HStack(spacing: AppSpacing.xxs) {
            if let icon { Image(systemName: icon) }
            Text(text)
        }
        .font(AppFont.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, AppSpacing.xs)
        .padding(.vertical, 1)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: AppRadius.s))
        .fixedSize()
    }

    private func iconButton(_ symbol: String, id: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11))
        }
        .buttonStyle(.subtle)
        .controlSize(.small)
        .help(help)
        .accessibilityLabel(help)
        .accessibilityIdentifier(id)
    }

    @ViewBuilder
    private var accessory: some View {
        switch status {
        case .connecting(let step):
            Text(step.progressText)
                .font(AppFont.caption)
                .foregroundStyle(.secondary)
        case .failed:
            HStack(spacing: AppSpacing.xxs) {
                Button("查看详情", action: onDetails)
                Button("重新连接", action: onReconnect)
            }
            .controlSize(.small)
            .buttonStyle(.subtle)
        case .needsReconnect:
            Button("重新连接", action: onReconnect)
                .controlSize(.small)
                .buttonStyle(.subtle)
        case .notConnected, .connected:
            EmptyView()
        }
    }
}

// MARK: - 首次连接时的密码输入

private struct ConnectionPasswordPromptView: View {

    let connection: Connection
    let onSubmit: (String, Bool) -> Void
    let onCancel: () -> Void

    @State private var password = ""
    @State private var remember = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("输入密码")
                .font(.headline)
            Text("连接「\(connection.name)」需要密码。")
                .font(.callout)
                .foregroundStyle(.secondary)
            SecureField("MySQL 密码", text: $password)
                .textFieldStyle(.roundedBorder)
                .onSubmit { onSubmit(password, remember) }
            Toggle("记住密码", isOn: $remember)
                .toggleStyle(.checkbox)
            HStack {
                Spacer()
                Button("取消") { onCancel() }
                    .keyboardShortcut(.cancelAction)
                Button("连接") { onSubmit(password, remember) }
                    .accessibilityIdentifier("sheet.password.connect")
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 380)
    }
}

// MARK: - SSH 密码 / 私钥口令输入

/// 需要 SSH 密码或私钥口令时的输入框（`specs/10-ssh-tunnel.md` §3.2 / §3.3）。
///
/// 由 `ConnectionSession` 的连接流程通过 `sshSecretRequester` 弹出；勾选「记住」时
/// 由 ViewModel 写入凭据文件。界面只展示「需要」，不回显任何已保存的凭据。
private struct SSHSecretPromptView: View {

    let request: SSHSecretRequest
    let onSubmit: (String, Bool) -> Void
    let onCancel: () -> Void

    @State private var secret = ""
    @State private var remember = true

    private var isPassphrase: Bool { request.kind == .passphrase }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isPassphrase ? "输入私钥口令" : "输入 SSH 密码")
                .font(.headline)
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
            SecureField(isPassphrase ? "私钥口令" : "SSH 密码", text: $secret)
                .textFieldStyle(.roundedBorder)
                .onSubmit { onSubmit(secret, remember) }
            Toggle(isPassphrase ? "记住口令" : "记住密码", isOn: $remember)
                .toggleStyle(.checkbox)
            HStack {
                Spacer()
                Button("取消") { onCancel() }
                    .keyboardShortcut(.cancelAction)
                Button("连接") { onSubmit(secret, remember) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    private var message: String {
        if isPassphrase {
            let key = request.privateKeyPath ?? ""
            return "私钥 \(key) 有口令。连接「\(request.connectionName)」需要它。"
        }
        return "连接「\(request.connectionName)」需要 SSH 密码。"
    }
}
