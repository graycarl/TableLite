import SwiftUI
import UniformTypeIdentifiers

/// 连接配置表单（新建 / 编辑共用，`specs/01-connections.md` §2）。
/// SSH 设定和基本字段在同一屏，高级选项默认折叠。只有字段区滚动。
struct ConnectionFormView: View {

    @Binding var form: ConnectionFormState
    @Bindable var viewModel: ConnectionListViewModel
    let availableWidth: CGFloat

    @State private var isPrivateKeyPickerPresented = false
    @State private var editedFields: Set<Field> = []
    @State private var didAttemptTest = false
    @State private var showAdvanced = false
    @State private var fieldContentHeight: CGFloat?

    private typealias Field = ConnectionFormIssue.Field
    private let labelWidth: CGFloat = 76
    private let portWidth: CGFloat = 80
    private let maxFieldHeight: CGFloat = 560
    private var fieldIndent: CGFloat { labelWidth + AppSpacing.m }

    var body: some View {
        let issues = validationIssues
        let visibleErrors = Dictionary(
            issues.lazy.filter { didAttemptTest || editedFields.contains($0.field) }.map { ($0.field, $0.message) },
            uniquingKeysWith: { first, _ in first }
        )

        VStack(spacing: 0) {
            header
            sectionRule
            fields(errors: visibleErrors)
            sectionRule
            if let error = viewModel.formSaveError {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(AppFont.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, AppSpacing.xxl)
                    .padding(.vertical, AppSpacing.s)
                    .fixedSize(horizontal: false, vertical: true)
            }
            footer(canSave: issues.isEmpty)
        }
        .font(AppFont.body)
        .frame(width: min(660, availableWidth))
        .background(AppColor.content)
        .presentationSizing(.fitted)
        .onChange(of: form) { _, _ in viewModel.invalidateTestResult() }
        .sheet(isPresented: $viewModel.isTestPresented) {
            ConnectionTestView(
                sshEnabled: form.sshEnabled,
                report: viewModel.testReport,
                isTesting: viewModel.isTesting,
                onCancel: { viewModel.cancelTest() },
                onSaveAndConnect: { Task { await viewModel.saveAndConnectCurrentForm() } }
            )
        }
        .fileImporter(
            isPresented: $isPrivateKeyPickerPresented,
            allowedContentTypes: [.item],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                form.sshPrivateKeyPath = url.path
                editedFields.insert(.privateKeyPath)
            }
        }
    }

    private var header: some View {
        HStack(spacing: AppSpacing.s) {
            Text(form.isEditing ? "编辑连接" : "新建连接")
                .font(AppFont.title)
            Spacer()
            Button {
                viewModel.cancelForm()
            } label: {
                Image(systemName: "xmark")
                    .font(AppFont.caption.weight(.semibold))
            }
            .buttonStyle(.subtle)
            .controlSize(.small)
            .accessibilityLabel("关闭")
            .help("关闭")
            .accessibilityIdentifier("sheet.connection.close")
        }
        .padding(.horizontal, AppSpacing.xxl)
        .padding(.vertical, AppSpacing.m)
        .fixedSize(horizontal: false, vertical: true)
        .background(AppColor.sidebar)
    }

    private func fields(errors: [Field: String]) -> some View {
        let height = min(fieldContentHeight ?? maxFieldHeight, maxFieldHeight)
        return ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.l) {
                connectionMode
                basicFields(errors: errors)

                if form.sshEnabled {
                    sectionRule
                    sshFields(errors: errors)
                }

                sectionRule
                advancedFields(errors: errors)
            }
            .padding(.horizontal, AppSpacing.xxl)
            .padding(.vertical, AppSpacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fieldContentHeight = $0 }
        }
        // 用内容的自然高度做首选值；空间不足时只压缩滚动区。
        .frame(idealHeight: height, maxHeight: height)
    }

    // MARK: - 校验

    private var validationIssues: [ConnectionFormIssue] {
        form.issues(fileExists: { FileManager.default.fileExists(atPath: $0) })
    }

    private func editedText(_ keyPath: WritableKeyPath<ConnectionFormState, String>, field: Field) -> Binding<String> {
        Binding(
            get: { form[keyPath: keyPath] },
            set: { value in
                guard value != form[keyPath: keyPath] else { return }
                form[keyPath: keyPath] = value
                editedFields.insert(field)
            }
        )
    }

    private func isAdvanced(_ field: Field) -> Bool {
        switch field {
        case .connectTimeout, .queryTimeout, .keepAliveInterval: true
        default: false
        }
    }

    // MARK: - 基本字段

    private var connectionMode: some View {
        Picker("连接方式", selection: $form.sshEnabled) {
            Text("直连").tag(false)
            Text("SSH 隧道").tag(true)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .padding(.leading, fieldIndent)
        .accessibilityIdentifier("sheet.connection.mode")
    }

    private func basicFields(errors: [Field: String]) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.s) {
            fieldRow("名称", error: errors[.name]) {
                TextField("本地开发", text: editedText(\.name, field: .name))
                    .accessibilityIdentifier("sheet.connection.name")
            }

            HStack(spacing: AppSpacing.m) {
                fieldLabel("颜色")
                colorSwatches
                Spacer()
                Toggle("只读", isOn: $form.isReadOnly)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .help("禁止一切写操作")
                    .accessibilityIdentifier("sheet.connection.readonly")
            }

            endpointRow(
                "主机", hostError: errors[.host], portError: errors[.mysqlPort],
                host: TextField("127.0.0.1", text: editedText(\.host, field: .host))
                    .accessibilityIdentifier("sheet.connection.host"),
                port: TextField("3306", text: editedText(\.portText, field: .mysqlPort))
                    .accessibilityIdentifier("sheet.connection.port")
            )

            fieldRow("用户", error: errors[.user]) {
                TextField("root", text: editedText(\.user, field: .user))
                    .accessibilityIdentifier("sheet.connection.user")
            }

            fieldRow("密码") {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.m) {
                    SecureField("（可留空）", text: $form.password)
                        .accessibilityIdentifier("sheet.connection.password")
                    Toggle("保存密码", isOn: $form.savePassword)
                        .toggleStyle(.checkbox)
                }
                if form.hasStoredPassword {
                    HStack(spacing: AppSpacing.s) {
                        Button("清除已保存密码") {
                            form.clearStoredPasswordRequested = true
                            form.password = ""
                        }
                        .buttonStyle(.subtle)
                        .controlSize(.small)
                        if form.clearStoredPasswordRequested {
                            Text("保存时清除")
                                .font(AppFont.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                }
            }

            fieldRow("数据库") {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.m) {
                    TextField("", text: $form.database)
                        .accessibilityIdentifier("sheet.connection.database")
                    hint("（可留空）")
                }
            }
        }
    }

    private var colorSwatches: some View {
        HStack(spacing: AppSpacing.xxs) {
            ForEach(ConnectionColor.allCases, id: \.self) { color in
                let selected = form.color == color
                Button {
                    form.color = color
                } label: {
                    Circle()
                        .fill(color.swatchColor)
                        .frame(width: AppSpacing.xl, height: AppSpacing.xl)
                        .overlay {
                            Circle().strokeBorder(selected ? Color.accentColor : AppColor.rowSeparator)
                        }
                        .overlay {
                            if color == .none {
                                Image(systemName: "slash")
                                    .font(AppFont.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(AppSpacing.xxs)
                        .background(
                            selected ? Color.accentColor.opacity(0.12) : Color.clear,
                            in: RoundedRectangle(cornerRadius: AppRadius.s)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(color.displayName)
                .accessibilityLabel(color.displayName)
                .accessibilityIdentifier("sheet.connection.color.\(color.rawValue)")
            }
        }
    }

    // MARK: - 高级选项

    private var charsetOptions: [String] {
        let options = ConnectionFormState.commonCharsets
        return options.contains(form.charset) ? options : [form.charset] + options
    }

    private func advancedFields(errors: [Field: String]) -> some View {
        DisclosureGroup(isExpanded: $showAdvanced) {
            VStack(alignment: .leading, spacing: AppSpacing.s) {
                fieldRow("字符集") {
                    Picker("", selection: $form.charset) {
                        ForEach(charsetOptions, id: \.self) { charset in
                            Text(charset).tag(charset)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 140)
                }

                fieldRow("Socket") {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.m) {
                        TextField("", text: $form.unixSocket)
                        hint("（可留空；填了优先于主机端口）")
                    }
                }

                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.l) {
                    Toggle("使用 SSL", isOn: $form.useSSL)
                        .toggleStyle(.checkbox)
                    Toggle("跳过证书校验", isOn: $form.skipCertificateVerification)
                        .toggleStyle(.checkbox)
                        .disabled(!form.useSSL)
                    hint("服务器用自签证书时才勾")
                }
                .padding(.leading, fieldIndent)

                fieldRow("连接超时", error: errors[.connectTimeout]) {
                    secondsField("10", text: editedText(\.connectTimeoutText, field: .connectTimeout))
                }

                fieldRow("查询超时", error: errors[.queryTimeout]) {
                    secondsField("300", text: editedText(\.queryTimeoutText, field: .queryTimeout))
                }

                VStack(alignment: .leading, spacing: AppSpacing.xxs) {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                        Toggle("保持连接活跃（每", isOn: $form.keepAlive)
                            .toggleStyle(.checkbox)
                        TextField("30", text: editedText(\.keepAliveIntervalText, field: .keepAliveInterval))
                            .frame(width: portWidth)
                            .disabled(!form.keepAlive)
                        Text("秒发送心跳）")
                    }
                    errorLine(errors[.keepAliveInterval])
                }
                .padding(.leading, fieldIndent)
            }
        } label: {
            HStack(spacing: AppSpacing.s) {
                Text("高级选项")
                if !showAdvanced {
                    if errors.keys.contains(where: isAdvanced) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(AppFont.caption)
                            .foregroundStyle(.red)
                    }
                    hint("字符集 · Socket · SSL · 超时 · 心跳")
                }
            }
        }
        .disclosureGroupStyle(AdvancedDisclosureStyle())
    }

    private func secondsField(_ prompt: String, text: Binding<String>) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
            TextField(prompt, text: text)
                .frame(width: portWidth)
            hint("秒")
        }
    }

    // MARK: - SSH

    private var sshFieldsDisabled: Bool {
        !form.sshEnabled || form.sshUseConfigAlias
    }

    private func sshFields(errors: [Field: String]) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.s) {
            Text("SSH 隧道")
                .font(AppFont.body.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            endpointRow(
                "SSH 主机", hostError: errors[.sshHost], portError: errors[.sshPort],
                host: TextField("bastion.example.com", text: editedText(\.sshHost, field: .sshHost))
                    .disabled(!form.sshEnabled),
                port: TextField("22", text: editedText(\.sshPortText, field: .sshPort))
                    .disabled(sshFieldsDisabled)
            )

            fieldRow("SSH 用户", error: errors[.sshUser]) {
                TextField("deploy", text: editedText(\.sshUser, field: .sshUser))
                    .disabled(sshFieldsDisabled)
            }

            fieldRow("认证方式") {
                Picker("", selection: $form.sshAuthMethod) {
                    ForEach(SSHAuthMethod.allCases, id: \.self) { method in
                        HStack(spacing: AppSpacing.xs) {
                            Text(method.displayName)
                            if let note = method.formNote { hint(note) }
                        }
                        .tag(method)
                    }
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                .disabled(sshFieldsDisabled)
            }

            if form.sshAuthMethod == .privateKey, !form.sshUseConfigAlias {
                fieldRow("私钥", error: errors[.privateKeyPath]) {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.m) {
                        TextField("~/.ssh/id_ed25519", text: editedText(\.sshPrivateKeyPath, field: .privateKeyPath))
                            .font(AppFont.body.monospaced())
                            .disabled(!form.sshEnabled)
                        Button("选择…") { isPrivateKeyPickerPresented = true }
                            .buttonStyle(.subtle)
                            .disabled(!form.sshEnabled)
                    }
                }
            }

            if form.sshAuthMethod == .password, !form.sshUseConfigAlias {
                fieldRow("密码") {
                    SecureField("（SSH 账号密码）", text: $form.sshPassword)
                        .disabled(!form.sshEnabled)
                }
            }

            VStack(alignment: .leading, spacing: AppSpacing.xxs) {
                Toggle("使用 ssh config 别名", isOn: $form.sshUseConfigAlias)
                    .toggleStyle(.checkbox)
                    .disabled(!form.sshEnabled)
                if form.sshUseConfigAlias {
                    hint("别名模式下主机、端口、用户与密钥由 ~/.ssh/config 决定，界面里不再单独填写。")
                }
            }
            .padding(.leading, fieldIndent)

            fieldRow("跳板机") {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.m) {
                    TextField("user@proxy:22", text: $form.sshJumpHost)
                        .disabled(!form.sshEnabled)
                    hint("（可留空）")
                }
            }
        }
    }

    // MARK: - 底部按钮

    private func footer(canSave: Bool) -> some View {
        HStack(spacing: AppSpacing.s) {
            Button {
                didAttemptTest = true
                if validationIssues.contains(where: { isAdvanced($0.field) }) {
                    showAdvanced = true
                }
                viewModel.testCurrentForm()
            } label: {
                Label("测试连接", systemImage: "bolt.horizontal")
            }
            .buttonStyle(.subtle)
            .accessibilityIdentifier("sheet.connection.test")
            .disabled(viewModel.isTesting)

            if viewModel.isTesting {
                ProgressView()
                    .controlSize(.small)
                hint("正在测试…")
                Button("取消测试") { viewModel.cancelTest() }
                    .buttonStyle(.subtle)
                    .controlSize(.small)
                    .accessibilityIdentifier("sheet.connection.test-cancel")
            } else if let report = viewModel.testReport {
                if report.succeeded {
                    Label("连接成功", systemImage: "checkmark.circle.fill")
                        .font(AppFont.caption)
                        .foregroundStyle(.green)
                } else {
                    Label("连接失败", systemImage: "xmark.circle.fill")
                        .font(AppFont.caption)
                        .foregroundStyle(.red)
                }
                Button("详情") { viewModel.isTestPresented = true }
                    .buttonStyle(.subtle)
                    .controlSize(.small)
                    .accessibilityIdentifier("sheet.connection.test-details")
            }

            Spacer()

            Button("取消") { viewModel.cancelForm() }
                .buttonStyle(.subtle)
                .accessibilityIdentifier("sheet.connection.cancel")
                .keyboardShortcut(.cancelAction)
            Button("保存") {
                Task { await viewModel.saveAndApplyCurrentForm() }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("sheet.connection.save")
            .keyboardShortcut(.defaultAction)
            .disabled(!canSave)
        }
        .padding(.horizontal, AppSpacing.xxl)
        .padding(.vertical, AppSpacing.m)
        .fixedSize(horizontal: false, vertical: true)
        .background(AppColor.bar)
    }

    // MARK: - 对齐与说明

    private var sectionRule: some View {
        Rectangle()
            .fill(AppColor.rowSeparator)
            .frame(height: 1)
            .accessibilityHidden(true)
    }

    private func fieldRow<Content: View>(
        _ title: String, error: String? = nil, @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.m) {
            fieldLabel(title)
            VStack(alignment: .leading, spacing: AppSpacing.xxs) {
                content()
                errorLine(error)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func endpointRow<Host: View, Port: View>(
        _ title: String, hostError: String?, portError: String?, host: Host, port: Port
    ) -> some View {
        fieldRow(title) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.m) {
                host.frame(maxWidth: .infinity)
                Text("端口")
                    .font(AppFont.secondary)
                    .foregroundStyle(.secondary)
                port.frame(width: portWidth)
            }
            if hostError != nil || portError != nil {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.m) {
                    errorLine(hostError)
                    Spacer(minLength: 0)
                    errorLine(portError)
                }
            }
        }
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title)
            .foregroundStyle(.secondary)
            .frame(width: labelWidth, alignment: .leading)
    }

    private func hint(_ message: String) -> some View {
        Text(message)
            .font(AppFont.caption)
            .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private func errorLine(_ message: String?) -> some View {
        if let message {
            Text(message)
                .font(AppFont.caption)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// 展开的字段沿用同一标签列，不继承系统展开箭头带来的缩进。
private struct AdvancedDisclosureStyle: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.s) {
            Button {
                configuration.isExpanded.toggle()
            } label: {
                HStack(spacing: AppSpacing.xs) {
                    Image(systemName: configuration.isExpanded ? "chevron.down" : "chevron.right")
                        .font(AppFont.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: AppSpacing.l)
                        .accessibilityHidden(true)
                    configuration.label
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.subtle)
            .controlSize(.small)
            .accessibilityValue(configuration.isExpanded ? "已展开" : "已折叠")
            .accessibilityIdentifier("sheet.connection.advanced")

            if configuration.isExpanded {
                configuration.content
            }
        }
    }
}
