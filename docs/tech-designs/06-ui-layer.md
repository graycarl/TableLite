# 06 · UI 层设计

## 1. SwiftUI 与 AppKit 的边界

| 部分 | 技术 |
| --- | --- |
| 窗口、菜单、工具栏、连接列表、主界面布局、右侧字段栏、对象树、标签栏、过滤器面板 | SwiftUI |
| 数据网格 | **AppKit `NSTableView`**（见 `07-data-grid.md` §1） |
| SQL 编辑器 | **AppKit `NSTextView`** |
| 快速查看面板 | AppKit `NSPanel` + SwiftUI 内容 |

**原则**：能用 SwiftUI 就用 SwiftUI；只有需要精细控制或性能的地方才下沉到 AppKit。所有跨边界的状态传递都通过 ViewModel + Coordinator，**不用通知中心**。

## 2. 状态归属

**每个状态都有唯一的归属者**，这是本层最重要的约定。

- `AppEnvironment` 在 App 启动时创建并注入，持有偏好、连接仓库、历史仓库、Console Log、`SessionManager`。
- `SessionManager` 是唯一可变根状态，持有 `[ConnectionSession]`。
- 每个标签的 ViewModel 由标签自己持有，标签关闭时释放。
- **规则**：视图只读状态、只发意图；没有全局单例；只有 `@MainActor` 类型可以持有 UI 状态。

## 3. 标签模型

- 标签种类：表数据 / 表结构 / 对象定义 / 查询 / 历史 / Console Log。
- **去重规则**：表数据、表结构、对象定义按 schema + 名称精确匹配复用；查询总是新建；历史与 Console Log 各只允许一个。
- **例外**：外键跳转即使目标表已打开也新建标签（过滤条件不同）。
- **关闭保护**：有未保存改动时弹「提交 / 放弃并关闭 / 取消」；App 退出走同一条路径。

## 4. AppKit 桥接约定

`NSViewRepresentable` 两端职责：SwiftUI View 只声明参数与回调；Coordinator 实现数据源 / 委托并把手势转成回调；NSView 子类纯渲染与交互。

**性能硬约束**：不要用 `updateNSView` 触发全量 `reloadData`，数据变化走增量路径：

- 页码 / 排序 / 过滤变化 → 全量 `reloadData`；
- 单字段编辑 → 只重绘该行相关单元格；
- 整行状态变化（新增 / 删除 / 撤销）→ 只重载该行。

行身份用 `NSTableViewDiffableDataSource` 的 item identifier，保证刷新后选中状态与滚动位置可恢复。网格与字段栏之间的桥接最简单：网格只回写「焦点单元格 / 选区」，字段栏是它的 SwiftUI 投影（`14-row-inspector.md` §2）。

## 5. 焦点与键盘

- 快捷键优先走 SwiftUI 的 `.keyboardShortcut` 与菜单 `Commands`，保证能出现在菜单里、能被用户发现。
- 网格与编辑器内部的按键由 AppKit 视图自己处理。
- 同一快捷键需要在网格 / 编辑器 / 面板上表现不同时（如 `⌘F`、`⌘I`），用 `@FocusedValue` 传递焦点上下文（`⌘I` 在过滤器面板里是「加一条条件」，在网格里是「插入新行」，见 `specs/05-filtering.md` §1）。

## 6. 线程与更新

- 所有 `@Published` 的写入都在 `@MainActor`；actor 的结果 `await` 回主线程后再写入。
- 流式结果**必须攒批**（约 200 行）再写入，避免逐行刷新。

## 7. 标签切换与性能

- 标签内容用 `ZStack` + `opacity` / `isHidden` 保持存活，**不要**用 `if` 切换，否则切回来会重建网格、丢滚动位置与选中状态。
- 标签多时只保活最近活跃的若干个（策略待定，见 `13-open-questions.md` T3）。
- 切换时把网格的滚动位置与选中状态快照进 ViewModel。
- 切换连接会重建 SwiftUI 工作区，但表数据标签中有暂存时，标签继续持有原数据模型并在切回时复用。移除标签、删除连接或退出时才解除这类持有；连接参数保护检查的是同一份暂存标记。

## 8. 界面语言（决策记录）

**界面文案硬编码中文**，不引入 `Localizable.strings` / `NSLocalizedString`。

- 术语表以 `specs/12-feedback.md` §8 为准；SQL 关键字与类型名保持英文。
- `Info.plist` 的 `CFBundleLocalizations` 只声明 `zh-Hans`，不声明没有资源支撑的 `en`。
- 将来要做多语言时再补资源文件，那是纯增量改动；现在为它付出的抽象成本不值得（S24）。

## 9. 外观（决策记录）

**外观只有亮色 / 暗色 / 跟随系统三选一，默认跟随系统，全局生效（S40）。**

- 偏好键 `interface.appearance`，取值 `light` / `dark` / `system`；缺失或不可识别时取 `system`（`02-persistence.md` §9 的向前兼容读取）。
- **生效范围**：`WindowGroup` 根视图与 `Settings` 场景都要挂 `.preferredColorScheme(...)`（`nil` 即跟随系统）。只挂一处会让偏好设置窗口与主窗口外观不一致。
- **立即生效**：`Preferences.appearance` 是 `@Observable`，改完直接重算根视图；`system` 时系统外观变化由 AppKit 通知窗口重绘，不额外监听 `NSApplication.effectiveAppearance`。
- **AppKit 桥接**跟随父视图的 `effectiveAppearance`，不手工设 `NSAppearance`；但自定义绘制的颜色必须是动态语义色（系统色或 `NSColor` 语义色），**禁止写死亮色 RGB**，否则暗色下不可读。`SQLHighlightTheme`（`10-query-editor.md` §3）即按这条约束只用 AppKit 语义色。
- 把颜色解析成 `cgColor` 存进 `CALayer` 的地方（如网格的行状态底色 / 单元格高亮），必须在 `viewDidChangeEffectiveAppearance` 里重算——`cgColor` 是快照，不会跟着出现外观自动更新。
- 不做：语法配色自定义、主题包、按连接记忆外观；macOS 自己的自动切换算系统行为，不看作「主题日程」。

## 10. 设计系统（决策记录）

**全局视觉一致性靠一份共享约定，而不是每个视图各自拍脑袋。** 共享入口是 `Sources/TableLite/App/DesignTokens.swift`：

- **间距刻度**：只用 4 / 6 / 8 / 10 / 12 / 16 / 20 七档（`AppSpacing`）；圆角只用 4 / 6 / 8 三档（`AppRadius`）。新视图不允许出现刻度外的魔法数。
- **字号**：正文 13 / 次要 12 / 说明 11 / 标题 15；SQL 与数字用 SF Mono 12–13。默认不再用 `.body` / `.callout` 各自飘。
- **背景层级**：`AppNSColor` 显式给浅 / 深两份值，不再直接拿 `windowBackgroundColor` / `controlBackgroundColor` 当层级（浅色下它们几乎同白）。侧栏 `#F2F2F4` / `#18181A`；内容 `#FFFFFF` / `#1E1E21`；字段栏 `#F7F7F8` / `#202023`；横条 `#F2F2F4` / `#252529`；表头 `#F6F6F8` / `#26262A`；数据行隔行 `#F1F1F3` / `#28282B`；行分隔线 `#E6E6EA` / `#2D2D31`；列间竖线 `#E8E8EB` / `#2B2B2F`（比行分隔线再淡一档，免得整张网格碎成一片格子）。活动选中块用 `Color.primary.opacity(0.08)`。
- **语义色**：强调色只给主操作、焦点与选中；未提交用橙色；危险操作用红色；成功用绿色。其余文字/图标一律 `primary` / `secondary` / `tertiary`。
- **行高**：表格 26pt（字号 13 + 13），侧栏 27pt，工具栏控件 26–28pt。
- **区域分隔条（侧栏 / 字段栏的拖拽手柄）**：禁止「透明命中区 + 系统 `Divider()`」。透明区会透出窗口白底，在浅灰侧栏与白色内容之间形成 2.5pt 白色细边（深色下是反向的一条亮缝）。手柄的 6pt 命中区必须填满**贴近它的那一侧**的表面色（侧栏手柄用 `sidebar`、字段栏手柄用 `inspector`），1pt 分隔线用 `rowSeparator` 画在另一侧——灰面连续到线，不留缝，命中区宽度不变。
- **按钮只有三档**（新代码只允许从这三档里选）：
  1. 主操作（如「执行」「应用」「保存」）→ `.borderedProminent`；
  2. 窗口工具栏里的按钮 → 交给系统 toolbar 样式（见下）；
  3. 其余一切次级操作（横条里的「重置 / 筛选 / 列 / 导出」、筛选卡片里的「高级…」等）→ `SubtleButtonStyle`（文字按钮，悬停出淡底，禁用变淡），不再使用系统默认的灰底 pill。
- **窗口工具栏与系统标题栏合一**（`.toolbar` + `.windowToolbarStyle(.unified)`）：工作区不再自绘一条 `.bar` 工具栏。工具栏内容的表格仍以 `specs/02-workspace.md` §2 为准。
- **工作区对齐**：选库与对象搜索同宽，复用输入表面；主标签栏、字段栏标题、表数据与查询状态栏沿用紧凑的同一行高。工具条与内容、字段栏标题与字段列表之间用共享分隔线色，开启「增强对比度」时保留系统分隔线；字段类型保持可读，较长类型可悬停查全。编辑器正文与两种网格共用内容底色，行号栏用侧栏表面。
- **当前位置**：对象树高亮由活动标签派生，按库和对象名匹配，不另存选中项；布局不跟随悬停与暂存状态变化，标签的关闭键和未提交标记用固定槽位。
- **标签栏**：活动标签 = 圆角底色块（+ 标题前类型图标）；不再在标签顶边叠加连接色，连接颜色只保留在工具栏下方 2pt 带上。非活动标签无分隔线、悬停出淡底。
- **工具栏**：连接切换器 / 面包屑标题 / 快速打开 `⌘P` / 刷新 / 查询历史 / Console Log / 字段栏开关；变更操作组移出工具栏，改到表数据网格下方的上下文变更条（仅在有未提交改动时出现）。查询历史与 Console Log 是全局入口，不再放在左侧栏底部。
- **字段栏**：有选中行时出现，无选中行时收起；默认宽度 300pt。
- 连接列表与工作区侧栏共用搜索框样式。连接列表用后台表面衬托内容，沿用系统列表的选中与键盘反馈；搜索、列表与底部操作同宽对齐。行尾为常规悬停操作和异常恢复操作预留同一槽位，避免连接摘要随悬停重新截断。连接配色与连接状态分别表达，不拿状态色代替连接颜色。
- 连接表单沿用「直连 / SSH 隧道」与折叠的高级选项；横向对齐标签和输入，内容按需增长、超出时只滚动字段，测试及保存留在固定底部。校验始终约束保存；内联红字按已编辑字段揭示，显式测试才揭示全部错误（`specs/01-connections.md` §2）。
- 工作区的「新建连接」和「编辑当前连接」进入各自的表单，不让用户重复选择动作或目标；仍以同一连接列表为管理面板，收起表单后可继续管理其他连接。列表操作只针对当前搜索结果中可见的选中项；删除连接必须走确认分支（有待提交变更时使用专门的确认）。

做这些约定的原因是 UI 走查时发现按钮样式、圆角、间距、背景色在各视图里发散；统一后新代码只能在这几档里选。

## 11. 可访问性标识（决策记录，2026-11-04）

**静态控件必须带 `accessibilityIdentifier`；数据驱动元素不标。**

- 用途：调试与自检工具按 id 精确定位控件（`15-testing.md` §9.4）。人工验收仍看 `manual/`（S22）。
- 命名 `area.control[.variant]`：全小写短横线、英文，**不塞数据**。
  例：`toolbar.run-query`、`tabs.close`、`grid.statusbar.filter`、`sheet.import.next`、`dialog.destructive.confirm`。
  禁止 `sidebar.node.wide_test` 这类会随数据变化的 id。
- **静态控件**（工具栏、状态栏动作、标签栏、面板主次按钮、搜索框）用 identifier；
  **数据驱动元素**（对象树节点、标签页、表格单元格、字段栏字段）用「容器 identifier + 标题/索引」定位。
  理由：把数据写进 identifier 等于给每个数据项维护一份标识，数据一变就失效。
- 实现：SwiftUI 用 `.accessibilityIdentifier(...)`；`NSViewRepresentable` 的视图（网格、编辑器、表头等）用 `setAccessibilityIdentifier`。
- identifier 只服务工具与无障碍，不是界面文案：不写进 `specs/` 与 `manual/`，也不做本地化。
- **容器**要拿 identifier 时必须配 `.accessibilityElement(children: .contain)`：否则 SwiftUI 会把 id 传播到
  整棵子树（`--id` 一次命中多个），或者被子树里的元素顶掉。叶子控件不受影响。
- 「必须标」的范围是**调试自检覆盖的面**（`tl.sh selftest` 里的三个状态 + 常用入口），不是字面意义上的
  每一个控件；新增交互入口时按需补，并在 selftest 里加一条断言。
