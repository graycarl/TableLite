# 13 · 已知限制与待定事项

本文件记录三类内容：

1. **刻意简化** —— 明确决定不做，不是遗漏
2. **已知限制** —— 做了但有边界，需要在使用时注意
3. **待定** —— 尚未决定，实现到那一步时再定

---

## 1. 刻意简化（已决定不做）

| # | 项 | 说明 |
| --- | --- | --- |
| S1 | 事务内语句不做依赖拓扑排序 | 提交顺序固定为 INSERT → UPDATE → DELETE。外键约束导致失败时整体回滚，用户自行调整 |
| S2 | 过滤器不支持嵌套括号分组 | 所有条件只能是 AND 或 OR 中的一种 |
| S3 | 过滤器的高级模式不做语法校验 | 只做「防呆」级别检查 |
| S4 | 列过滤不影响 SQL | 隐藏的列仍会被查询，只是不显示。实现简单，代价是被隐藏的大字段也会被投影查询 |
| S5 | 网格内不做撤销 / 重做 | 用「放弃全部改动」整体回退，或按行撤销 |
| S6 | 不检测并发修改 | 提交时直接覆盖，最后写入者生效 |
| S7 | 编辑器不做自动补全 / 格式化 / 多光标 / 分屏 | 见 `specs/00-scope.md` §2.2 |
| S8 | 不做表结构编辑 | DDL 只能手写 |
| S9 | 不支持 Excel / JSON 文件导入、除 CSV 以外的导出格式（JSON、SQL INSERT）、SQL dump 导入、备份恢复 | |
| S10 | 不做连接分组与连接文件的导入导出 | |
| S11 | 不做命令行 deeplink | |
| S12 | 只有单窗口 | 不能开第二个窗口 |
| S13 | 界面只有中文 | 不做语法配色与快捷键自定义 |
| S14 | 不做网格内的二维粘贴 | 网格只读，粘贴多行文本铺开没有明确的落点；需要批量改数据时用 SQL 编辑器 |
| S15 | 右侧字段栏只给工具栏按钮，不设快捷键 | 避免与网格 / 编辑器的快捷键冲突；视图菜单里有同一项 |
| S16 | 查询结果标签不显示右侧字段栏 | 结果集只读，而且没有可靠的行定位键，字段栏在那里没有编辑价值 |
| S17 | 不做 MySQL 函数 / 存储过程的浏览与定义查看 | 对象树只有表、视图两组；例程定义要看就在编辑器里跑 `SHOW CREATE PROCEDURE` / `SHOW CREATE FUNCTION` |
| S18 | 不做临时调字号 | 编辑器工具栏没有 `A− / A+`，`⌘=` / `⌘-` 也不绑给字号。字号只在偏好设置里改（编辑器与网格各一项），避免误触改变布局 |
| S19 | 首启不设欢迎 / 引导屏 | 零连接时显示普通连接列表，正文是「还没有连接」+ 居中的「新建连接」按钮（底部也保留同一个入口）；不做欢迎页或引导屏。见 `specs/01-connections.md` §7 |
| S20 | 不做「数据 / 结构」同标签切换 | 结构视图永远独立占一个标签，入口只有对象树右键 `打开结构`；数据视图状态栏里不再有 `结构` 按钮，表结构状态栏也没有 `刷新`（刷新走 `⌘R` 或「可能过期」提示条）。同一个表可以同时开着 `users` 与 `users · 结构` 两个标签 |
| S21 | 右侧字段栏宽度全局共用，不按表区分 | 与列宽（按表记住）不同：字段栏宽度只全局记忆一份，切换表时不重算。见 `specs/03-data-browsing.md` §7、`specs/11-preferences.md` §3 |
| S22 | 不做 UI 自动化测试 | 验收清单就是 `manual/` 的 14 页，人工过一遍；UI 测试的维护成本远超收益。见 `15-testing.md` §2 |
| S23 | 不做存储版本迁移框架 | 只做向前兼容读取（未知字段忽略、缺失字段取默认值）；破坏性变更时备份后重建。见 `02-persistence.md` §9 |
| S24 | 不做本地化资源 | 界面文案硬编码中文，不引入 `Localizable.strings`。见 `06-ui-layer.md` §8 |
| S25 | 不支持 MariaDB | 只支持 MySQL 8.0+；测试矩阵单档（`mysql:8.4`）。见 `15-testing.md` §1、`specs/00-scope.md` §2.2 |
| S26 | 不做依赖注入框架 | 手写协议 + `AppEnvironment` 注入；只抽 `Clock` / `CredentialStore` / `FileSystemLocator`。见 `15-testing.md` §3 |
| S27 | 不做时区处理 | 日期时间值原样读、原样写，不解析不换算，也不读 `@@session.time_zone`。见 `03-mysql-layer.md` §4.3 |
| S28 | LIKE 转义的 `ESCAPE` 子句按 `sql_mode` 适配 | `09-filtering.md` §1.4 的固定 `ESCAPE '\\'` 在 `NO_BACKSLASH_ESCAPES` 下非法；实现为默认 `ESCAPE '\\'`、该模式下 `ESCAPE '\'`。见 `Core/SQL/FilterSQLBuilder.swift` |
| S29 | 预览 SQL 与正式下发共用同一条生成路径 | 字面量转义走「连接转义器」（`mysql_real_escape_string` 语义）注入，纯函数转义只作兜底，避免 Preview 与实际提交不一致。见 `03-mysql-layer.md` §4.2、`Core/SQL/SQLValueLiteral.swift` |
| S30 | 语句分类从严 | `VALUES` / `TABLE` 语句归为 query 但不放进只读白名单（`specs/09-readonly-mode.md` §4 未列即不放行） |
| S31 | 删除连接先清凭据，失败则不删 JSON | `02-persistence.md` §3 只要求「连带删除」未定顺序；选择不留无人认领的密码，代价是凭据文件异常时需重试删除。见 `Core/Store/ConnectionStore.swift` |
| S32 | SSH `BatchMode` 只用于 config/agent 认证 | `BatchMode=yes` 会禁用 `SSH_ASKPASS`，密码/私钥口令认证不能加。见 `Core/SSH/SSHCommand.swift` |
| S33 | 退出 App 不弹查询脚本保存确认 | 草稿已防抖落盘、标签还原时可恢复；仅「关闭标签」弹保存确认。避免退出流程串联多个 sheet 死循环 |
| S34 | CSV 导入空字段默认视为 `NULL` | 与导出默认「空串表示 NULL」形成往返；改默认只动 `ImportOptions.emptyFieldIsNull` 一处 |
| S35 | 导入「事务模式」与「遇错继续」互斥 | 勾事务即全部成功或全部回滚，忽略 continueOnError；`TRUNCATE` 是 DDL 隐式提交，在事务外先执行 |
| S36 | 启动不恢复会话 | 每次启动都进连接列表，不自动连接、不自动进工作区；`session.json` 降级为「按连接记住标签现场」，用户连上该连接时才还原。删除偏好「恢复上次打开的标签」（`session.json` 里残留的旧字段 / 旧偏好键忽略即可）。见 `specs/01-connections.md` §1/§7、`specs/11-preferences.md` §1、`05-session-management.md` §8 |
| S37 | App 图标不为小尺寸单独出美术稿 | 16 / 32 / 64 px 由同一套绘制参数按尺寸切换：减少行列、加粗网格线、去掉数据条。只保证轮廓与高亮行可辨，不做像素级手工调整。见 `12-build-and-deps.md` §7 |
| S39 | 窗口底部不做常驻状态栏 | 连接信息（当前库、服务器版本、字符集、只读标记、SSH 隧道端口）只在工具栏连接切换器的悬停详情里；查询 / 提交 / 导出进度留在各自视图；不可编辑原因改挂网格下方条内部、行数上方的提示条；表结构概况收进结构标签底部；瞬时消息走轻提示；未提交改动由标签橙点与网格下方上下文变更条体现（2026-11-06 由工具栏角标改为上下文条）。取代 2026-09-23 那条「仍留在状态栏」的写法。见 `specs/02-workspace.md` §7、`05-session-management.md` §10 |
| S40 | 外观只做亮色 / 暗色 / 跟随系统三选一 | 默认跟随系统，全局生效（不按连接记忆）；不做语法配色自定义、不做主题包。见 `06-ui-layer.md` §9、`specs/11-preferences.md` §1 |
| S53 | 2026-11 界面改版：工具栏减负、变更条上下文化、筛选 popover、字段栏按需出现、偏好 4 类 | 连接只在工具栏切换器出现一次；窗口标题改为「库 / 当前标签」，移除标签前进/后退与常驻大搜索，快速打开收成 `⌘P`；查询历史 / Console Log 两个全局入口从左栏底部移到工具栏右侧；新增行入口从网格底部常驻行移到状态栏左侧（带文字的 `＋ 插入行`，空表为 `＋ 插入第一行`，不可编辑隐藏）；`放弃 / 预览 / 提交` 从工具栏移到网格下方，仅在有改动时出现；行过滤器从常驻横条改为 `筛选` 弹层 + 生效 chips；字段栏未选中行时收起，默认宽度 300pt（`∅` 后来改为常显淡字形，见 `14-row-inspector.md` §9）；偏好设置由 7 类并为 4 类，CSV 默认值移到导出面板、Console Log 选项移到日志标签菜单；结构页字符集/排序规则/备注收进悬停提示，子页签改分段控件；浅色主题用显式表面色区分侧栏/内容/字段栏/横条/表头，数据行隔行底色 + 行底 1px 分隔线；网格空白区域不再画斑马纹、也不画横线，行高 26pt；运行中「执行」替换为「停止」，停止按钮延迟 300ms 才可点，避免双击执行误取消；连接列表去掉品牌标题、改成行内 hover 操作 + 「当前」徽章，连接表单首屏只留六项、SSH 用分段控件、测试结果先内联显示在底部（详情仍可打开分步面板）；导出面板的 CSV 选项写回全局偏好，「复制为 CSV」共用同一组默认值。见 `specs/02/03/05/06/07/08/11`、`06-ui-layer.md` §10、`07-data-grid.md` §4/§7、`09-filtering.md` §1.2、`14-row-inspector.md` §8。卡片不随现场恢复、按值快速筛选不弹卡片、chip × 只作用于已应用状态，均登记在 `09-filtering.md` §1.2。 |
| S41 | 产物只出 arm64 单架构 | `project.yml` 固定 `ARCHS = arm64`，不产 Intel / 通用二进制。Homebrew 的 `.a` 只有 arm64，Release 的 `ARCHS` 默认是 `arm64 x86_64`，x86_64 切片必然链接失败（Debug 靠 `ONLY_ACTIVE_ARCH = YES` 躲过；装了 Rosetta 的机器上 `xcodebuild` 会把两个架构都编一遍）。自用工具不需要 Intel 产物。见 `12-build-and-deps.md` §3.1 |
| S42 | 凭据明文写在 `0600` 文件里，不加密 | 本机唯一能可靠保管密钥的地方就是钥匙串，而钥匙串的 XARA partition 绑 cdhash、自签名证书救不了（见 L44）；密钥无处可放，所以安全级别同 `~/.my.cnf`：只靠文件权限 + FileVault。不引入加密，也不把凭据目录放进会被同步 / 备份到别处的位置。见 `02-persistence.md` §3 |
| S43 | 构建不每次重推 Homebrew 依赖与部署目标 | `make gen` 按输入指纹跳过 `check-deps.sh` / `gen-local-xcconfig.sh`（省 ~7s）。代价：`brew upgrade` 之后不会再自动重算 `Configs/Local.xcconfig` 里的路径与 `TABLELITE_DEPLOYMENT_TARGET`，需要手动跑一次 `make deps`（`make clean` 后也一样会重跑）。见 `12-build-and-deps.md` §4.2 |
| S56 | 列宽自动适配不记忆「自动值」，老版本留下的宽度一次性重新适配 | 只有用户亲手拖过的列宽算「用户的意思」（`TableLayout.userResizedColumns`），自动量出来的宽度每次打开按当时可见内容重新量。代价：老版本存的宽度没有这个标记，升级后会被重估一次（包括用户当年拖过的列）——那时存的本来就是旧算法「字符数 × 8」的产物，钉住它等于永久保留一个坏估算。见 `07-data-grid.md` §4.2、`specs/03-data-browsing.md` §5 |
| S57 | 网格的隔行底色与行列细线改由一块画布一次画，横向 overscan 从「一个视口宽」改为「可见列数的 1/4」 | 自绘在每行 `NSTableRowView` 里的版本，成本 = 可见行数 ×（底纹 + 横线 + 每条竖线一条路径）；列宽按内容量之后窄列变多（200 列表一屏 26 列），按视口 overscan 等于物化 78 列，`make bench` p50 16.7 → 31ms。改成一块画布 + 按列数扩展（26 ± 6，最少 2 列）后回到 16.7ms。代价：快速横向拖动时列窗口重载更频繁（每次只补可见行 × 少量列）。见 `07-data-grid.md` §4.1、§10.2 |
| S54 | 字段栏的 `∅` 不做「静止时完全隐藏」 | 试过「聚焦 / `NULL` 才现身」：槽位虽然一直占着（类型右缘数学上对齐），但右侧的**视觉停靠线**会在「类型末字」和「胶囊右缘」之间摇摆，看上去就是没对齐；也试过「每行一个浅灰小胶囊」，像一排按钮、更吵。折中是常显**淡灰字形**，只改轻重：普通淡灰 → 聚焦加深 + 浅底 → `NULL` 呈按下态。见 `14-row-inspector.md` §9 |
| S55 | 字段栏的内联多行框只铺三行，不做「按内容无限长高」 | 再长就让「展开」去大窗口：一个字段把整栏撑满之后，下面其它字段都要滚动才能看到，纵向浏览反而更差。内联框关掉滚动条（换行滚动靠触控板），`展开` 在聚焦 / 只读 / 内容超三行时出现。见 `14-row-inspector.md` §9、`specs/03-data-browsing.md` §7 |
| S44 | 超宽表只做「按水平可视区返回 `nil` + 局部重载」的列虚拟化，**不**自绘整行、**不**改写为 cell-based `NSTableView`、**不**做完整列窗口化（只挂可见列 + 两侧 spacer 列保宽度） | 自绘整行能彻底去掉每列一个视图，但要推翻 `07-data-grid.md` §1 的 view-based 决策，并重做选区、无障碍、每格右键菜单；完整列窗口化要自己维护「列集合 ↔ 总宽度」的映射，列宽拖拽与列显隐会变脆。以上两者收益被「返回 nil + 局部重载」大幅覆盖（实测 p50 190.8 → 16.7 ms）。见 `07-data-grid.md` §10.2 |
| S45 | 不改 Xcode 的全局 DerivedData 位置，也不在工程里覆盖 `SYMROOT` / `OBJROOT` | 该设置属本机偏好、不落仓库，换台机器就得重设；覆盖构建变量又会让「`.build` 是唯一产物位置」出现第二个例外。改为 `make clean` 连 `DerivedData/TableLite-*` 一起删、`make doctor` 报告残留、`make build` 检测到打一行提示。见 `12-build-and-deps.md` §4.3 |
| S46 | 不做常驻的应用内调试桥（HTTP / socket 读内部状态、发语义动作） | 启动原语 + AX 驱动已覆盖「到某个状态、点某个控件」；常驻桥要先定义一套命令协议，属于过早抽象。真遇到「运行中高频读内部状态」再加。见 `15-testing.md` §9 |
| S47 | 不做应用内离屏截图，也不做像素级基线 diff | 真实窗口截图（`screencapture -l`）含窗口装饰与材质，才是用户看到的样子；离屏渲染拿不到标题栏/工具栏，基线图与阈值又是一套维护成本。见 `15-testing.md` §9.6 |
| S48 | 不做热重载 / 注入工具 | 增量 `make build` 约 25s，可接受；`-interposable` 一类要改构建 flag 且不稳定。调试通路默认不触发构建，由人决定何时重编 |
| S49 | 不预置具名调试场景 | 原语 + AX 已覆盖盘点过的状态；预置场景会重复实现并长成第二套 UI 测试（与 S22 冲突）。只留注册点，需要时再加。见 `15-testing.md` §9.3 |
| S50 | `--dev-*` 调试通路只在 Debug 构建存在 | 全部包在 `#if DEBUG` 里，Release 不解析、不写隔离目录以外的任何东西。理由：调试通路不得进发布产物；与 `--bench-scroll` 共用的 `DevStateProbe` 是例外（不调用时无行为）。见 `15-testing.md` §9 |
| S51 | 调试实例不隔离 AppKit 全局偏好 | `NSNavLastRootDirectory`、`~/Library/Saved Application State/` 等由 AppKit 自己写，改造成本远超收益；窗口 frame 自动保存这一项已用 autosave 名后缀隔离，`tl.sh reset` 会清掉这个键。见 `15-testing.md` §9.1 |
| S52 | 不新增统一日志 sink | SQL 与服务器错误走 Console Log 落盘，存储层走 OSLog，原语轨迹走 stdout；由 `tl.sh logs` 合并三源。再加一条调试专用日志通道只会多一处维护。见 `15-testing.md` §9.6 |

## 2. 已知限制

| # | 限制 | 影响 | 缓解 |
| --- | --- | --- | --- |
| L1 | 结果集消费没有严格背压 | 超大结果集（百万行以上）时内存会增长 | 依赖限量查询（`LIMIT N`）与「结果较大，可随时停止」提示。若实际使用中成为问题，改为有界缓冲 + 阻塞式 `on_row` |
| L2 | 从查询结果导出时，`LIMIT` 剥离失败则只导出本次实际返回的行 | 可能少导出 | 导出面板明确写出实际行数 |
| L3 | 只读模式是语句级拦截，不是权限控制 | 绕过路径存在（例如存储过程内部写数据 → 已通过禁止 `CALL` 缓解） | 建议只读连接配一个只有 `SELECT` 权限的数据库账号 |
| L4 | 没有主键的表不可编辑（即使有全部列 NOT NULL 的唯一索引也只读） | 这类表只能靠 SQL 编辑器改 | 在界面上明确说明原因；这是刻意简化：唯一索引不参与行定位判定 |
| L5 | 大字段延迟加载依赖行定位能力 | 无主键表的大字段无法加载完整值 | 界面提示「无法定位行以加载完整内容」 |
| L6 | SSH 密码认证依赖 `SSH_ASKPASS` 机制 | 极少数环境可能失败 | 错误面板展示 SSH 原始输出，建议改用私钥 |
| L7 | 不检测并自动重连（隧道或连接断开后） | 需要用户手动点「重新连接」 | 这是刻意选择，避免在用户不知情时反复重试 |
| L8 | 系统 SSH 首次连接自动接受新主机指纹 | 首次连接不做人工确认 | 指纹**变化**时会明确失败，属于可接受的折中 |
| L9 | 主键列被编辑时用旧值做定位 | 违反唯一约束时提交失败并回滚 | 属于正常错误路径 |
| L10 | `information_schema` 的 `TABLE_ROWS` 对 InnoDB 只是估算 | 行数可能明显偏差 | 标注「约」，提供「统计」按钮 |
| ~~L11~~ | ~~深分页（`OFFSET` 很大）会变慢~~ | **已消解（2026-09-23）**：表数据视图取消分页，固定 `LIMIT N` 从头取前 N 行，不再存在深偏移 | — |
| L12 | 字段栏自动加载大字段的上限是 8 MB | 一行里的大字段合计超过该值时，不会自动取完整值 | 字段旁提供「加载完整内容…」按钮，点开才取 |
| ~~L13~~ | ~~`make dist` 的产物依赖目标机器的 Homebrew~~ | **已消解（2026-09-24）**：改为全静态链接，产物不留任何 `/opt/homebrew` 引用，换机解开就能跑（`12-build-and-deps.md` §3.1） | — |
| L14 | CI 不覆盖需要真库的路径 | 编译与单元测试有保障，冒烟与集成测试只在本地跑 | 合并前本地跑一次 `make smoke`。见 `15-testing.md` §5 |
| L15 | CSV 读入一次性全量解析 | 超大 CSV 导入时内存随行数增长 | P8 导入向导实现增量解析；导出侧已是流式（11 §3.1） |
| L16 | 纯文本复制（TSV 等）的 NULL 表示为文本 `NULL` | 与空串在粘贴后不可区分 | CSV 复制/导出走独立 `nullRepresentation`，不受影响 |
| L17 | 语句级错误的 `statement` 只带整批 SQL 前 200 字符 | 多语句执行时错误定位不到具体哪条 | C 回调只有 `result_index` 没有语句偏移；语句拆分在编辑器侧可做精确映射 |
| L18 | 连接转义器（`escape`）是同步的 | 正在执行大查询时调用转义会阻塞到查询结束 | Preview 生成避开查询执行窗口；查询串行执行本身是协议约束 |
| L19 | SSH 健康检查单次探测失败即判死 | 网络抖动可能误报隧道断开 | `04-ssh-tunnel.md` §6 未定失败阈值；误报后用户手动重连（L7 不自动重连） |
| ~~L20~~ | ~~偏好 `gridLazyLargeColumns` 未在 `specs/11` 列出~~ | **已解决（2026-09-22）**：用户拍板写入 `specs/11-preferences.md` §3「超长内容延迟加载」 | — |
| L21 | 左侧栏显隐与对象树分组折叠状态未持久化（**P11 已解决**：`WorkspaceStateStore` 新增 `sidebarVisible` / `collapsedObjectTreeGroups`） | 重启后恢复默认（侧栏显示、分组展开）；`specs/02` §5 要求记住，待 P11 补持久化 | 运行期内由 @State 记住；P11 加 PreferenceKey |
| L22 | 标签中键点击关闭未实现 | 可用 ⌘W / 关闭按钮 / 右键菜单替代 | SwiftUI 无中键事件，需 AppKit 事件监控，收益低 |
| L23 | 测试连接无实时分步进度、取消仅丢弃结果 | 等待时面板只转圈，拿到整份报告后渲染 ✓/✗；点取消后 Core 仍会把测试连接跑完再关 | 结果正确（不留痕），体验可接受；真取消需 Core 加中断点 |
| L24 | 网格行号列不冻结 | 横向滚动时行号随内容滚出视野 | `07-data-grid.md` §4 要求固定最左；冻结需双表滚动同步，风险高收益低 |
| L36 | 提交失败面板的「重试」只在事务状态已知（已回滚）时提供 | 事务超时 / `COMMIT` 失败时状态未知，重试可能重复写入 | 面板按 §5 显示「提交超时，事务状态未知，请在数据库中手动核对这几行的数据。」，此时只给「关闭并修正」 |
| L25 | 快速查看的 JSON 只 pretty-print、长文本无查找/行号 | 大 JSON 浏览不便 | 二进制 hex 与图片预览已做；按需再增强 |
| ~~L26~~ | ~~外键列的 ↗ 跳转未实现~~ | **已解决（2026-09-22）**：外键列非 NULL 单元格追加 `↗`，点击经 `ForeignKeyJumpResolver` 生成「引用列 = 原始值」条件并在新标签打开被引用表（跨库按元数据、复合外键按 AND）；截断值先二次加载，拿不到则提示并禁用。见 `specs/03` §1/§10、`docs/tech-designs/07-data-grid.md` §4/§9 | — |
| L27 | SQL INSERT 复制遇未加载的大字段会用截断值 | 复制出的 INSERT 语句数据不完整 | 复制结果附带警告提示（L27 已缓解）；写路径（复制行/编辑）先自动加载完整值 |
| ~~L28~~ | ~~日期时间编辑器是纯文本框，与 specs 不一致~~ | **已解决（2026-09-22）**：用户拍板改 `specs/04` §3 为「单行输入框，原样显示与编辑」，`manual/04` 图 4-2 已同步 | — |
| L29 | 字段栏长文本大窗口无行号与查找 | `14-row-inspector.md` §3 有该要求 | 查询编辑器组件（P7）落地后复用其文本视图再补 |
| L30 | 预览 SQL 无语法高亮、悬停不高亮网格行 | `specs/04` §9 要求高亮 | 等宽纯文本已保证内容一致（S29）；高亮待 P7 词法扫描接入 |
| L32 | 有未提交改动时改过滤器用非阻塞 toast | specs/05 §3「先提示」可作模态理解 | 与改排序行为一致；暂存区本身不受过滤影响 |
| L33 | 查询编辑器走缓冲执行，单条大查询结果不可中途停止/流式显示 | 「结果较大，可随时停止」对大结果集实际不可用 | 属 L1/T2 范畴；执行中可 KILL 取消，只是结果一次性到达 |
| L34 | CSV 导入把整个文件读进内存 | 超大 CSV 导入内存随行数增长 | 导出侧严格流式；导入流式化待后续（L15 同源） |
| L35 | 表结构的「建表语句」页无语法高亮（**P11 已解决**：复用 `SQLHighlightedText`） | 纯等宽文本 + 行号 + 复制 | `SQLHighlightedText` 组件现成（L30 已解决预览高亮），随时可接 |
| L37 | 导出面板的过滤行数估算用的是表数据视图的同一份估算（`information_schema.TABLES`，或用户点过「统计」后的过滤计数），不为此单独再跑一次 `COUNT(*)` | 过滤很强时可能高报行数 | 与网格下方条显示的估算保持一致；要精确可先在表数据视图点「统计」再导出 |
| L38 | 导入第一步的「换行符」下拉只影响提示文案，不改变解析行为 | 解析本身兼容 LF / CRLF / CR，选项仅作展示与确认 | 下拉自动反映检测到的换行符；纯逻辑（`CSVLineEndingDetector`）已有单测 |
| L39 | 导出的「日期格式 → 自定义」按 UTC 解析与格式化 | 日期时间无时区，原样文本与自定义格式都按同一时区换算，不改变日期分量 | 只作用于 DATE / DATETIME / TIMESTAMP / NEWDATE；无法解析时原样输出 |
| L40 | 取消流式读取后的自动重连按连接配置库重开 | 同步只在切库 / 连接 / 重连时发生；自动重连后服务器默认库会回到连接配置里的库，编辑器可能落在旧库上，直到下次切库 | 自动重连只在取消流式读取（导出等）后发生，低频；后续可在重连后补一次同步 |
| L41 | 外部认证插件仍依赖构建机上的 `mysql-client` 安装 | `libmysqlclient` 只内建 `caching_sha2_password` / `sha256_password`；`mysql_native_password` 等在 `lib/plugin/*.so` 里，是运行期 `dlopen` 的外部文件（且默认路径指向版本化 Cellar 路径）。用这类账号连老服务器时，静态链接的产物依旧需要那个 `.so` 及其 Homebrew 依赖 | 目标场景是 MySQL 8.0+（`15-testing.md` §1），默认认证就是 `caching_sha2_password`，影响面小；真要覆盖老服务器，得把插件一起内嵌（需自建 libmysqlclient） |
| L42 | 导出进行中只有导出面板显示进度 | 面板在导出期间一直开着（关闭即取消），所以不再另做全局进度提示 | 若要改成「面板可关、后台继续跑」的任务队列（T8），得重新决定进度放哪 |
| L43 | 只读连接下每张表的数据视图都会挂一条不可编辑提示条 | 比原来的全局状态栏多占约 26pt；而只读本身已经有锁图标、颜色带、标题栏三重信号 | 若觉得吵，可只对表级原因（无主键 / 视图）显示，全局原因（只读连接）保留在工具栏与标题栏。见 `specs/04-data-editing.md` §2 |
| L44 | 本机自签名证书是机器本地状态，不在仓库里 | 换机 / 删证书 / 重建证书后代码身份（DR）变了，按代码身份授权的系统机制（TCC 之类）会再问一次 | `make signing` 重建证书。**它不能让登录钥匙串的「始终允许」跨构建有效**（XARA partition 绑 cdhash），所以凭据已移出钥匙串。见 `12-build-and-deps.md` §3.4 |
| L45 | 旧的钥匙串条目不再使用，不自动迁移也不自动清理 | 从旧版本升上来的机器里 `com.graycarl.tablelite.*` 的条目会留在钥匙串里，App 不再读写它们；要重新存密码得在连接表单 / 凭据弹窗里再输一次 | 想清掉就去「钥匙串访问」删掉这三类条目；L44/S42 已说明为何不回去用它。见 `02-persistence.md` §3 |

## 3. 待定事项

| # | 事项 | 需要决定什么 | 何时决定 |
| --- | --- | --- | --- |
| ~~T1~~ | ~~rpath 处理方案~~ | **已定案**：2026-09-21 定为动态链接（不内嵌 dylib）；2026-09-24 重定为全静态链接，见 `12-build-and-deps.md` §3.1 | — |
| T2 | 结果集背压是否要严格实现 | 见 L1 | 实际使用中发现内存问题时 |
| T3 | 标签存活策略 | 是全部保活，还是只保活最近 5 个 | Phase 3 实现标签容器时 |
| T4 | 多语句执行的「遇错继续」默认值 | 默认「遇错停止」，是否保持 | Phase 7 之后按使用感受调整 |
| T5 | 是否加「连接分组」 | 连接变多后是否需要 | 连接数超过 15 个时再说 |
| T14 | 连接管理是否进一步删减入口 | 建议保留新建、编辑、连接、删除和测试作为主流程，考虑仅在右键菜单保留复制，移除 Finder 入口和批量恢复；SSH、SSL、只读等配置继续兼容既有连接 | 用户确认视觉稿和能力范围后再调整需求与手册 |
| T15 | 连接表单的改参前置提示是否改为三选一 | 改动可能触发重连的参数前，先要求用户回到原会话处理暂存，不在编辑表单叠加提交／放弃对话框；只读等就地更新不受影响 | 按实际使用频率评估是否值得增加弹窗流程 |
| T8 | 是否把「导出」也做成可后台继续执行的任务队列 | 多个导出并行 | Phase 8 |
| T9 | 二进制 / 图片单元格是否支持直接编辑（例如替换图片文件） | 需求不明确 | 使用后按需 |
| T10 | 是否引入第三方 Swift Package（当前为零依赖） | 引入必须先在本文档登记理由 | 任何时候 |
| T12 | `ProcessRunner` / `PortAllocator` 要不要抽成协议、接口长什么样 | 抽早了只会猜错接口；隧道那套可控测试环境（sshd）也还没定 | P10 做 SSH 隧道时，见 `15-testing.md` §3 |
| T13 | 是否改用 Apple Development 证书 + data protection keychain | 需要 Apple ID / team / provisioning profile；换来的是钥匙串零授权弹窗。实测：自签名证书的 partition 只能是 `cdhash:`，改一行代码就多一次授权；手写 `keychain-access-groups` entitlement + 自签名 / ad-hoc 会被 AMFI `Killed: 9`，所以这条路绕不开真签名 | 已不用钥匙串（凭据存本机文件，见 S42/L45），故搁置；若将来要重新用钥匙串、或要把构建搬到多台机器上，再开。见 `12-build-and-deps.md` §3.4 |

## 4. 变更记录

| 日期 | 变更 |
| --- | --- |
| — | 初始版本：从 TablePlus 功能盘点与三轮取舍讨论中提炼 |
| 2026-09-17 | 改为「网格只读 + 右侧字段栏编辑」：新增 `14-row-inspector.md`，新增 S14–S16 |
| 2026-09-17 | 对象树只保留表与视图，去掉函数 / 存储过程的浏览与定义查看，见 S17 |
| 2026-09-17 | 说明书用 GitHub Pages 发布（Actions 部署 `manual/`），见 `12-build-and-deps.md` §5.1 |
| 2026-09-17 | 去掉临时调字号（编辑器 `A− / A+` 与 `⌘=` / `⌘-`）；网格字号新增偏好设置项，见 S18 |
| 2026-09-18 | Console Log 落盘轮转定为「按天轮转、保留 7 天」（见 `specs/11-preferences.md` §7），删除待定项 T7 |
| 2026-09-18 | 首次启动定为「零连接时的普通连接列表 + 一句说明」，不设独立欢迎屏，见 S19（`specs/01-connections.md` §7 原写法与 `manual/01-connections.html` 不一致，已对齐） |
| 2026-09-18 | 去掉「数据 / 结构」同标签切换：结构视图只作为独立标签，见 S20（`specs/07-schema-view.md` §1/§5、`specs/02-workspace.md` §7、`manual/02`、`manual/07`） |
| 2026-09-19 | 右侧字段栏宽度改为全局记忆（不再按表），见 S21（`specs/02` §1、`specs/03` §7、`specs/11` §3、`manual/03`、`manual/04`、`manual/11`） |
| 2026-09-19 | 补齐「新增行」入口的定义：固定在网格底部的 `＋ 插入行` 行（原先只写了「状态栏的 `+ 行`」，但状态栏里没有这个按钮），见 `specs/03` §1、`specs/04` §2/§4、`manual/02`、`manual/03`、`manual/04` |
| 2026-11-07 | 新增行入口从网格底部的常驻行移到状态栏左侧：行数菜单之后是带文字的 `＋ 插入行`（空表 `＋ 插入第一行`，不可编辑隐藏），去掉独立一行与分隔线；见 S53、`specs/03` §1/§2、`specs/04` §2/§4、`07-data-grid.md` §5、`manual/02`、`manual/03`、`manual/04` |
| 2026-09-19 | 只读模式的工具栏提示不再枚举白名单，改为「只读模式：写操作已被禁用」，白名单只留在 `specs/09-readonly-mode.md` §4 与 `docs/tech-designs/10-query-editor.md` §10 |
| 2026-09-21 | T1 定案：实测依赖全部指向 `/opt/homebrew/opt/<formula>/lib/…` 稳定符号链接，不改写 rpath、不内嵌 dylib（`12-build-and-deps.md` §3.1/§3.2）；T11 定案：部署目标改为跟随构建机系统版本（当前 macOS 27），不声称支持更低 macOS |
| 2026-09-21 | **去掉 MariaDB 支持，只做 MySQL**（`specs/00-scope.md` §1/§2.1/§2.2、`specs/README.md`、`manual/` 全站、`README.md`、`AGENTS.md`）；服务器版本范围定为 MySQL 8.0+，测试矩阵单档，见 S25 |
| 2026-09-21 | 补齐测试与工程决策：新增 `15-testing.md`（测试分层、可测试性注入点、CI）、存储版本与迁移（`02-persistence.md` §9）、界面文案硬编码中文（`06-ui-layer.md` §8）、时区零处理（`03-mysql-layer.md` §4.3）、分发 `make dist`（`12-build-and-deps.md` §4.1）；新增 S22–S27、L13、L14、T12 |
| 2026-09-22 | Core/Model + Core/SQL 落地（W1-T1）：登记 S28（LIKE ESCAPE 按 sql_mode 适配，修正 `09` §1.4 矛盾）、S29（Preview 与下发共用连接转义器）、S30（语句分类从严）、L15（CSV 读全量解析）、L16（TSV NULL 文本表示）；行定位键 `RowKeyValue` 携带 `fieldType`/`isBinary` 以生成正确字面量 |
| 2026-09-22 | Core/MySQL + Core/Store + Core/SSH 落地（W1-T2/T3/T4）：冒烟 7/7 通过；登记 S31（删连接 Keychain 顺序）、S32（SSH BatchMode 策略）、L17–L20；`session.json` schema 由 Core/Store 首定（`SessionStateFile`），W2 的 SessionManager 对接时可调整；SSH 别名模式下 `Connection.validationIssues()` 仍强制要求 `ssh.user`，待 W2 连接表单放宽 |
| 2026-09-22 | Core/Meta + Core/Session 落地（W2-T5）：MetaRepository（information_schema + TTL 缓存 + DDL 失效）、SessionManager/ConnectionSession/Tab/AppEnvironment；`MySQLSessionProtocol`/`SSHTunnelProtocol` 抽协议供测试替身（S26 手写协议）；SSH 别名模式校验已放宽（`Connection.validationIssues()` 不再强制 `ssh.user`/私钥）；保活用固定 30s 周期（未按连接各自间隔）；退出前的未提交确认待编辑 wave 补 |
| 2026-09-22 | Features/Connections + Features/Workspace 落地（W2-T6/T7）：菜单快捷键走 `Commands + @FocusedValue`（`WorkspaceActions`/`AppActions`，后续 wave 在 WorkspaceView 里把 nil 换成真实现，nil 自动禁用）；对象树用 SwiftUI LazyVStack 不下沉 AppKit；登记 L21–L23；窗口最小尺寸取 860×560（specs 未定）；ConnectionColor 的 SwiftUI 颜色映射有两处（`swatchColor`/`swiftUIColor`）待收敛 |
| 2026-09-22 | DataGrid 数据网格落地（W3-T8，P4）：NSTableView 桥接 + `GridCell` 区分首屏值/截断值/完整值/编辑中值（截断值不写回的安全闸门）；`SessionTab.content` 去掉 `@ObservationIgnored`（否则字段栏不重绘）；列重排禁用（`07` §2 列顺序=结果集顺序）；字段栏不设快捷键（S15）；登记 L24–L27 |
| 2026-09-24 | **T1 重定案：改为全静态链接**（`mysql-client` / `openssl@3` / `zstd` / `zlib-ng-compat` 的 `.a` 直接链进 App），产物不留任何 `/opt/homebrew` 引用，L13 消解；新增 L41（外部认证插件仍需构建机上的 `mysql-client`）；`project.yml` 去掉 `LIBRARY_SEARCH_PATHS` / `LD_RUNPATH_SEARCH_PATHS`，显式加 `-lc++`；`make deps` 改查 `.a`，`make dist` 反过来断言无 Homebrew 引用；见 `12-build-and-deps.md` §2/§3.1/§3.2/§3.3/§4.1 |
| 2026-09-22 | 编辑与提交落地（W3-T9，P5，M1 达成）：字段栏编辑器 + 暂存 + 预览==提交（S29）+ 事务提交/回滚保留暂存 + 关标签/断开/删除连接/退出四处确认；**修复两个真库才暴露的 bug**：`MySQLValueMapping` 把数值/时间列（charset 63）误判为二进制导致主键定位失效、提交路径忽略语句级错误导致唯一键冲突被当成功；冒烟新增 `--edit-smoke` 编辑链路 e2e（5/5）；登记 L28–L30；`⌘I`/`⌘D`/`⌫` 仅在网格焦点时生效 |
| 2026-09-22 | 过滤器落地（W3-T10，P6）：行过滤器 14 操作符/Raw 模式互斥/列过滤浮层/右键快速筛选/250ms 防抖快速过滤/WorkspaceStateStore 持久化；冒烟新增 `--filter-smoke`（8/8）；⌘F 改为上下文分派（表数据标签=过滤横条，否则=对象树搜索）；`FilterState` 持久化草稿态保证 Esc 后保留；登记 L31–L32；外键 ↗ 跳转仍未实现（L26） |
| 2026-09-22 | **启动不再恢复会话**：每次启动都进连接列表，连上某个连接后才还原该连接的标签现场；删除偏好「恢复上次打开的标签」，见 S36（`specs/01-connections.md` §1/§7、`specs/11-preferences.md` §1、`specs/06-query-editor.md`、`manual/01`、`manual/06`、`manual/11`、`05-session-management.md` §8） |
| 2026-09-22 | SQL 编辑器 + 导入导出 + 表结构落地（W4-T11/T12/T13，P7/P8/P9）：冒烟新增 `--query-smoke`（6/6）；L29（字段栏大窗口换 SQLTextView 带行号查找）与 L30（预览高亮）已解决；登记 S33–S35、L33–L35；⌘S 加入 File 菜单（与网格提交按上下文启用）；结构视图列页顶部多了行数估算（超出 specs/07，待用户拍板）；`GridRow` 与 SwiftUI 撞名处统一写 `SwiftUI.GridRow`；当前工具链已移除 `func f(): T` 旧语法，必须写 `-> T` |
| 2026-09-22 | 收尾（W4-T15，P11，M3 达成）：偏好设置面板 7 组全部落地并即时生效；只读模式补「关闭前确认」并写回连接配置；SSH 指纹变化单独高亮、隧道断开时心跳先探隧道再报「SSH 隧道已断开」；**L21**（侧栏显隐 / 对象树折叠持久化）与 **L35**（建表语句语法高亮）已解决；`ConnectionColor` 的 `swatchColor` / `swiftUIColor` 两处映射收敛为一处；表数据状态栏接入 `导出…`（`.filteredTable`，带过滤条件）；首次加载用骨架占位、翻页叠加加载遮罩；App 图标落地；README 更新为当前状态。Core/Session 有改动：`ConnectionSession.ping()` 先探隧道、`ConnectFailure.underlyingMessage` 的 MySQL 分支补 SQLSTATE 格式、`SessionManager` 保活周期改用偏好「心跳间隔」 |
| 2026-09-22 | 用户拍板收尾分歧：`specs/11` §3 补「超长内容延迟加载」（L20 关闭）；`specs/04` §3 日期时间编辑器改为单行文本框、`manual/04` 图 4-2 同步（L28 关闭）；跨列快速过滤框定为不必要功能，建清理 todo（L31 届时关闭）；`manual/01` 图 1-1 摘要按 `specs/01` §1 对齐为「经 ssh-主机」；结构视图列页顶部的行数估算已移除（超出 `specs/07`） |
| 2026-09-22 | 移除跨列快速过滤框（W3-T10 自加）：删掉 FilterBar 输入框、`FilterState.quickFilter`、防抖与 `quickFilterClause`/`combine` 组合逻辑及对应测试，冒烟第 8 项改为只验证条件叠加 + 列显隐；`FilterState` 旧持久化 JSON 里的 `quickFilter` 字段按向前兼容忽略；**⌘F 回归 `specs/05` §1**：表数据标签前台 = 开关行过滤器面板，否则聚焦对象树搜索；右键「按此列筛选 / 按此值筛选 / 排除此值」保留（`QuickFilterAction`）。L31 关闭 |
| 2026-09-22 | 导入导出接线与控件（第 6 批）：补齐查询结果标签右键「导出结果…」与网格右键「导出选中行…」两个入口；导出面板源说明显示真实过滤条件 + 行数估算；「后台导出，完成后通知我」接完成轻提示（含「在 Finder 中显示」）；导出进度进状态栏；导出「日期格式」改为下拉（原样 / 自定义，ENTRY 时直接作用于日期列）；导入「换行符」改为下拉、分隔符检测失败提示手动选择；导入第二步补「类型」列与下拉项文案；「跳过 / 未匹配」说明对齐 manual；导入进度补百分比；导入完成文案含「失败 0 行」并走轻提示。登记 L37–L39 |
| 2026-09-22 | 外键 `↗` 跳转（第 7 批，L26 关闭）：外键列非 NULL 单元格追加 `↗`，点击在新标签打开被引用表并带入「引用列 = 原始值」过滤；目标推导抽成纯函数 `ForeignKeyJumpResolver`（覆盖 NULL / 字符串转义 / 跨库 / 复合外键 / 二进制 hex），过滤条件以 Raw 模式复用行定位字面量生成，且不写回「按表记住的过滤」；截断值先二次加载，拿不到则提示并禁用 |
| 2026-09-23 | **表数据视图取消分页**：固定 `LIMIT N` 显示前 N 行（默认 300，可选 100/300/1000/5000 或手填，上限 10000），去掉页码 / 翻页 / 跳页与深分页提示（L11 消解，也不再做 `LIMIT N+1` 探测）；「精确统计」保留，点击后更新为精确总行数；无主键提示文案改为「行顺序不保证」；偏好「每页行数」改名「默认显示行数」。见 `specs/03-data-browsing.md` §2、`docs/tech-designs/07-data-grid.md` §7 |
| 2026-09-23 | **编辑器默认落在侧栏当前库**：切库 / 连接 / 重连时向服务器发一次 `USE` 同步默认库，切库失败回滚选择并提示；编辑器里手写 `USE` 一律拦截（提示 `请通过侧栏切换数据库`）。见 S38、L40、`specs/02-workspace.md` §4、`specs/06-query-editor.md` §3、`specs/09-readonly-mode.md` §4、`05-session-management.md` §11、`10-query-editor.md` §5.5 |
| 2026-09-23 | **表数据状态栏瘦身**：行数摘要与 `筛选` / `列` / `导出` 从窗口状态栏移到网格下方条（`GridStatusBarView`，原 `RowLimitBarView`），合并重复的行数信息；行数文案改为 `300 / 约 12,480 行`、显示条数下拉改为 `300 ▾`、`精确统计` 改为 `统计`；慢加载的耗时与「取消」也一并移到下方条。未提交改动提示条、提交进度、不可编辑原因仍留在状态栏（最小改动；后半段已被 2026-09-24 的「去掉窗口底部状态栏」取代）。见 `specs/02-workspace.md` §7、`specs/03-data-browsing.md` §2、`specs/05-filtering.md` §1/§2、`specs/08-import-export.md`、`specs/12-feedback.md` §6、`docs/tech-designs/07-data-grid.md` §7 |
| 2026-09-24 | **去掉窗口底部状态栏**（S39）：连接信息（版本 / 字符集 / 只读 / SSH 隧道端口）改到工具栏连接切换器的悬停详情；查询 / 提交 / 导出进度留在各自视图；不可编辑原因改挂网格底部条上方的提示条；表结构概况收进结构标签底部；进入只读提示改走轻提示；未提交改动只由标签橙点与 `提交(N)` 角标体现。登记 L42（导出进度只在面板里）与 L43（只读连接下每张表都挂一条提示条）。见 `specs/02-workspace.md` §1/§2/§7、`specs/12-feedback.md` §1/§2/§3/§7、`specs/03-data-browsing.md` §11/§12、`specs/04-data-editing.md` §2/§10/§12、`specs/06-query-editor.md` §3、`specs/07-schema-view.md` §5、`specs/08-import-export.md` §1、`specs/09-readonly-mode.md` §3/§5、`specs/10-ssh-tunnel.md` §4、`manual/02`、`manual/index`、`05-session-management.md` §10 |
| 2026-09-24 | **支持外观主题三选一**（S40）：偏好设置 §6 「界面」新增「外观」（亮色 / 暗色 / 跟随系统，默认跟随系统，分段控件），切换立即生效、系统外观变化实时跟随；网格 / 编辑器 / 快速查看等 AppKit 桥接控件一律用动态语义色，不写死亮色值。S13 改写为「界面只有中文／不做语法配色与快捷键自定义」，删除 T6（配色自定义待定），`specs/00-scope.md` §2.2 不再列「浅色 / 深色主题自定义」。见 `specs/11-preferences.md` §6/§8、`specs/00-scope.md` §2.2、`manual/11-preferences.html` 图 11-4、`06-ui-layer.md` §9、`10-query-editor.md` §3 |
| 2026-09-25 | **开发机构建改用本机自签名证书**（`make signing`），修掉「每次重新构建都要重新授权 Keychain」：ad-hoc 签名的 DR 就是二进制 cdhash，改一行代码就变，Keychain 的「始终允许」随之失效（Debug 的 `TableLite.debug.dylib` 也躲不掉，主二进制壳会跟着变）。签名身份经 `Configs/Local.xcconfig` 注入（`project.yml` 用 `$(TABLELITE_CODESIGN_IDENTITY:default=-)`），没装证书的机器自动退回 ad-hoc。登记 L44、T13。见 `12-build-and-deps.md` §1/§3.4/§4/§4.1、`02-persistence.md` §3 |
| 2026-09-28 | **部署目标改为「依赖静态库的最小支持系统」**（T11 重定案，原规则「与构建机系统版本一致」作废）：构建机退回 macOS 26.6.2、依赖 bottle 变成 `minos` 26.0 后，写死的 27.0 让产物被 LaunchServices 拒开（实测 `open` 报 -10825，App 完全起不来）。改为 `make deps` 从 5 个 `.a` 的 `minos` 取最大值写进 `Configs/Local.xcconfig`（`TABLELITE_DEPLOYMENT_TARGET`，当前 26.0），`project.yml` 用 `$(TABLELITE_DEPLOYMENT_TARGET:default=26.0)` 引用（与 §3.4 签名同一手法），推导值高于本机系统时打印警告与 `brew reinstall` 处理办法；`make doctor` 增印部署目标；`project.yml` 固定 `ARCHS = arm64`（登记 S41；Release / `make dist` 原来靠「部署目标 = 27.0 排除了 Rosetta 的 x86_64 目的地」蒙对，降级后必须显式单架构）。见 `12-build-and-deps.md` §3.1/§3.3、`README.md` 系统要求 |
| 2026-09-29 | **凭据移出钥匙串**（原 §3.4 的定案未成立）：实测确认登录钥匙串的「始终允许」有两道门 —— ① ACL 受信任应用（自签名证书能固定）、② XARA partition（只认 `cdhash:` / `teamid:` / `apple:` / `apple-tool:` / `unsigned:` 字面量，自签名没有 TeamID，所以改一行代码 partition 就变）。`req:` 这类值 securityd 不认，`-A`（allow-any-app）、`SecItemAdd` 自带 `SecAccess`、改已有条目的 partition 列表都绕不过（最后一条要钥匙串密码）。改为 `~/Library/Application Support/TableLite/credentials.json`（0600、明文、不加密、旧条目不自动迁移）；登记 S42、L45，改写 S31/L44/T13；`make run` 改为先退出已运行实例（否则磁盘二进制与运行中的进程不一致，securityd 报 `-67034 errSecStaticCodeChanged` 并**静默拒绝**，连弹窗都不给）。见 `02-persistence.md` §3/§3.1、`12-build-and-deps.md` §1/§3.4、`specs/01-connections.md` §1/§2、`specs/10-ssh-tunnel.md` §3.2/§3.3、`manual/01`、`manual/10` |

| 2026-09-29 | **拆掉 `make test` 的两处固定开销**（实测端到端 39s → 10s）：① 8 个 `@MainActor` suite 的 `async setUp()/tearDown()` 改为同步 `setUpWithError()/tearDownWithError()` —— `@MainActor` 类上的 async 覆盖会让 XCTest 给每个用例多算 ~100ms（空用例也一样），`FakeMySQLSession` 因此支持在 `init` 里预置应答、`makeHarness()` 默认预置 `successfulResponses()`；② `make gen` 改为按输入指纹跳过依赖解析与 `xcodegen`（登记 S43），`make test` 默认开测试并行（`PARALLEL=0` 关闭）。见 `15-testing.md` §7、`12-build-and-deps.md` §4.2 |
| 2026-10-13 | **超宽表滚动回到 60 fps**（`wide_test` 200 列：p50 190.8 → 16.7 ms）：根因是 AppKit 的 view-based `NSTableView` 会为「可见行范围 ×**全部列**」物化 cell 视图（实测可见列 : 不可见列 ≈ 4% : 96%），于是每帧成本 ∝ 列数 × 可见行数。改为水平列虚拟化（`viewFor` 对窗口外列返回 `nil` + 视区变化时局部 `reloadData(forRowIndexes:columnIndexes:)`）；同时把 `rebuildPendingPresentation()` 的逐元素赋值改成批次赋值 + 无暂存快路径（原本 3000 行 × 200 列 = 20 万次 Observation 通知、主线程阻塞 2.1s）。登记 S44。见 `07-data-grid.md` §10.2 |
| 2026-10-13 | **结果概要去重 + 单结果压扁结果标签栏**（界面打磨条目 1 / 13）：执行统计（`已执行 N 条语句 · 耗时 X ms · 返回 N 行`）只留在查询编辑器状态栏，结果标签栏右上不再重复；结果集数量文案由「共 N 条」改为「N 个结果集」，且仅 N > 1 时显示（N = 查询结果集数量，不含 `完成` / `错误` 标签）；只有不超过一个结果标签（含尚未产生结果）时标签栏压成 20pt 细条，多结果恢复 32pt。见 `specs/06-query-editor.md` §1/§3/§4、`specs/02-workspace.md` §7、`manual/06-query-editor.html` 图 6-1/6-5、`10-query-editor.md` §6 |
| 2026-10-13 | **草稿自动保存提示静默化**（界面打磨条目 3）：状态栏不再常驻 `草稿已自动保存`（自动保存成功不提示任何东西）；只在改动可能丢失时提示 `未保存` —— 有磁盘文件的标签按文件落盘状态给灰色提示，无文件的标签只在偏好 `editor.autoSaveDraft` 关闭时给橙色警示；草稿写盘失败复用编辑器轻提示（沿用脚本保存失败的文案）。修掉「关闭自动保存仍显示已保存」的误报（`scheduleDraftSave` 的 `guard` 直接 return，什么都没存）。判定抽成纯函数 `WorkspaceStatusText.draftStatus`，**不额外记录「草稿已落盘」状态**：「成功即静默」由「无文件 + 自动保存开启 → 不显示」这条规则本身保证。腾出的状态栏右端**刻意不再常驻任何信息**（当前库 / 只读标记另有入口，见 2026-09-24）。见 `specs/06-query-editor.md` §2、`specs/11-preferences.md` §4、`manual/06-query-editor.html`、`manual/11-preferences.html`、`10-query-editor.md` §9 |
| 2026-10-13 | **去掉重复的「新建查询」入口**（界面打磨条目 5）：标题栏中间原有一个 `+ 新建查询`、标签栏末尾又有一个 `+`，同一个动作两个入口。拍板只留**标签栏末尾**那个（贴着标签、符合浏览器式心智），标题栏中间只留 `打开表…`；标签栏 `+` 的悬停提示补上 `新建查询（⌘T）`。`⌘T`（菜单「文件 → 新建查询」）与标签栏 `+` 都保留，无标签时标签栏仍常驻。见 `specs/02-workspace.md` §2/§6、`manual/02-workspace.html` 图 2-1/2-2、`manual/index.html` 图 0-1 |
| 2026-11-02 | **构建产物位置收敛到 `.build`**：`make clean` 现在连 Xcode GUI 遗留的 `~/Library/Developer/Xcode/DerivedData/TableLite-*` 一起删，`make doctor` 报告残留、`make build` 检测到打一行提示。动因：GUI / 手敲 `xcodebuild` 不带 `-derivedDataPath` 时产物落在 DerivedData，原来的 `make clean` 管不到；而那份产物与源码、签名身份都可能不同步（`AGENTS.md` 早已警告别运行它）。登记 S45。见 `12-build-and-deps.md` §4.3 |
| 2026-11-04 | **新增 agent 自测基建**（`15-testing.md` §9）：Debug-only 的隔离 profile（`--dev-data-dir` / `--dev-defaults-suite`）、启动原语（连库/开表/选格/造改动/外观/窗口尺寸 + ready 契约）、AX 驱动 `axctl`（剪枝 + 行列寻址 + 进程内 wait）、`scripts/dev/tl.sh` 统一入口与 selftest、截图按 PID 定位与三源日志合并。登记 S46–S52：不做常驻调试桥、不做离屏截图/像素基线、不做热重载、不预置具名场景、调试通路仅 Debug、不隔离 AppKit 全局偏好、不新增统一日志 sink。见 `06-ui-layer.md` §11（identifier 规范）、`02-persistence.md` §1（存储覆盖） |
| 2026-11-06 | **界面改版（A 方案）**：工具栏只保留连接切换器 / 面包屑标题 / 快速打开 / 刷新 / 字段栏开关；变更操作改为网格下方上下文条；行过滤器改 popover + chips；字段栏改为有选中行才出现并压缩字段行；偏好设置 7 类并 4 类；结构页子页签改分段控件、低频列收进提示；导出面板 CSV 选项折叠并记忆；默认窗口 1280×820、最小 1000×640；网格行高 26pt、空白区不画斑马纹。登记 S53。见 `specs/02/03/05/06/07/08/11`、`manual/01/02/03/04/05/06/07/08/11`、`06-ui-layer.md` §10、`07-data-grid.md` §4/§7、`09-filtering.md` §1.2、`14-row-inspector.md` §8 |

> 新增限制或简化时，必须同时在本文件登记并在对应需求文档里说明，避免「以为做了其实没做」。