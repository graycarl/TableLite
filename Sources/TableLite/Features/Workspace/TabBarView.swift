import SwiftUI

/// 标签条（`specs/02-workspace.md` §6）。
///
/// - 标签过多时横向滚动；
/// - 当前标签用圆角底色块突出，标题前带类型图标；
///   非活动标签无分隔线，悬停出淡底（`docs/tech-designs/06-ui-layer.md` §10）；
/// - 有未提交改动时标题右侧显示橙色圆点；
/// - `⌘W` / 关闭按钮关闭当前标签，有未提交改动时先确认；
/// - 查询标签可右键重命名。
struct TabBarView: View {

    let session: ConnectionSession
    var onNewQuery: () -> Void

    @Environment(PendingChangesCoordinator.self) private var pendingChanges

    @State private var renamingTab: Tab?
    @State private var renameText = ""

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(session.tabs) { tab in
                    TabItemView(
                        tab: tab,
                        isActive: tab.id == session.activeTabID,
                        onSelect: { session.selectTab(tab) },
                        onClose: { requestClose(tab) },
                        onRename: {
                            renamingTab = tab
                            renameText = tab.customTitle ?? tab.title
                        }
                    )
                }

                Button {
                    onNewQuery()
                } label: {
                    Image(systemName: "plus")
                        .font(.callout)
                }
                .buttonStyle(.subtle)
                .help("新建查询（⌘T）")
                .accessibilityIdentifier("tabs.new")
            }
            .padding(.horizontal, AppSpacing.xs)
        }
        .frame(height: AppMetrics.workspaceBarHeight)
        .accessibilityIdentifier("tabs.bar")
        .background(AppColor.bar)
        .overlay(alignment: .bottom) { AppSeparator() }
        .alert("重命名标签", isPresented: renamePresented) {
            TextField("标签名", text: $renameText)
            Button("确定") {
                if let renamingTab {
                    renamingTab.customTitle = renameText
                }
                renamingTab = nil
            }
            Button("取消", role: .cancel) { renamingTab = nil }
        }
    }

    private var renamePresented: Binding<Bool> {
        Binding(
            get: { renamingTab != nil },
            set: { if !$0 { renamingTab = nil } }
        )
    }

    /// 关闭前检查未提交改动（`specs/02-workspace.md` §6、`specs/04-data-editing.md` §12）；
    /// 查询标签则检查未保存文件改动（`specs/06-query-editor.md` §7）。
    private func requestClose(_ tab: Tab) {
        Task {
            if await pendingChanges.resolveCloseAnyTab(tab: tab) {
                session.closeTab(tab)
            }
        }
    }
}

/// 单个标签。
private struct TabItemView: View {

    let tab: Tab
    let isActive: Bool
    var onSelect: () -> Void
    var onClose: () -> Void
    var onRename: () -> Void

    @State private var isHovering = false
    @FocusState private var isTitleFocused: Bool
    @FocusState private var isCloseFocused: Bool

    var body: some View {
        HStack(spacing: 0) {
            titleButton
            closeSlot
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tabs.item")
        .background(RoundedRectangle(cornerRadius: AppRadius.m).fill(backgroundColor))
        .overlay {
            if isTitleFocused {
                RoundedRectangle(cornerRadius: AppRadius.m)
                    .strokeBorder(Color.accentColor, lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.1), value: isHovering)
        .contextMenu {
            if tab.kind.isQuery {
                Button("重命名…", action: onRename)
            }
            Button("关闭标签", action: onClose)
        }
    }

    private var titleButton: some View {
        Button(action: onSelect) {
            HStack(spacing: AppSpacing.xs) {
                Image(systemName: iconName)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(tab.title)
                    .font(AppFont.body.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(isActive ? .primary : .secondary)
                Color.clear.frame(width: 6, height: 6)
                    .overlay {
                        if tab.hasPendingChanges {
                            Circle().fill(.orange)
                                .help("有未提交的修改")
                        }
                    }
                    .accessibilityHidden(true)
            }
            .padding(.leading, AppSpacing.m)
            .padding(.trailing, AppSpacing.xxs)
            .frame(height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($isTitleFocused)
        .focusEffectDisabled()
        .accessibilityLabel(tab.title)
        .accessibilityValue(tab.hasPendingChanges ? "有未提交的修改" : "")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private var closeSlot: some View {
        // 槽位不随显隐变宽；隐藏时仍可点击该区域切换标签。
        ZStack {
            if isActive || isHovering || isTitleFocused || isCloseFocused {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focused($isCloseFocused)
                .help("关闭标签")
                .accessibilityLabel("关闭标签")
                .accessibilityIdentifier("tabs.close")
            } else {
                Rectangle().fill(.clear)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onSelect)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: 20, height: 24)
    }

    private var iconName: String {
        switch tab.kind {
        case .tableData: return "tablecells"
        case .tableStructure: return "square.grid.2x2"
        case .objectDefinition: return "eye"
        case .query: return "chevron.left.forwardslash.chevron.right"
        case .history: return "clock"
        case .consoleLog: return "terminal"
        }
    }

    private var backgroundColor: Color {
        if isActive { return Color.primary.opacity(0.08) }
        return Color.primary.opacity(isHovering ? 0.05 : 0)
    }
}
