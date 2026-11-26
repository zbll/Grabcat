# AGENTS.md — 抓喵 Grabcat 工程说明（供 AI 协作者）

项目：Qt 6.12 + CMake + Qt Quick (QML) + Qt WebEngine 的跨平台桌面爬虫工具。
位置：`/Users/zbl/DevData/Grabcat`（原名 C_Application）。

**给 AI 的约定**：此文件是工程记忆点；`README.md` 是面向用户的展示文档，改产品功能时同步更新 README，改实现/踩坑时更新本文件。

---

## 1. 构建与运行（已验证可用）

```bash
cd /Users/zbl/DevData/Grabcat
cmake --preset dev          # 等价：-DCMAKE_PREFIX_PATH=/Users/zbl/Qt/6.12.0/macos
cmake --build build
./build/Grabcat             # 注意：裸可执行文件，没有 .app bundle
```

- Qt 前缀：`/Users/zbl/Qt/6.12.0/macos`（路径固化在 `CMakePresets.json`）
- 修改 `CMakeLists.txt`（新增源文件/QML/组件）后需重新 `cmake --preset dev`
- 仅改 QML/源码 → 直接 `cmake --build build` 即可（增量）
- 不要按 `build/Grabcat.app/Contents/MacOS/Grabcat` 找产物（Qt 6.12 CMake 默认不生成 bundle）

必需 Qt 组件：`Quick`、`QuickControls2`、`WebEngineQuick`、`Sql`
（WebEngine 有传递依赖：`WebChannel`、`Positioning`，缺则 `Qt6_FOUND=FALSE` 报「Found Config but NOT FOUND」）

---

## 2. 架构分层

```
main.cpp
 ├─ ProjectManager  → QML 上下文对象 "projectManager"（项目 CRUD + workflow JSON 读写 + QSettings 目录记忆）
 └─ DatabaseManager → SQLite（AppDataLocation/grabcat.db，表 crawl_results / run_history）

QML：
 Main.qml            外壳，StackView 路由（HomePage ⇄ WorkbenchPage）
 HomePage.qml        项目列表 / 新建 / 删除（Popup 实现弹窗 + Toast）
 WorkbenchPage.qml   工作台：画布/网页双视图切换、撤销重做、幽灵拖拽、拾取逻辑
 NodePalette.qml     左侧卡片栏（拖拽源）
 NodeCanvas.qml      画布：卡片动态创建、连线 Canvas、选中、删除、清空
 NodeCard.qml        卡片（拖动、端口、选中样式）
 NodePropertyPanel.qml 选中节点参数编辑
 SelectorField.qml   选择器输入框 + 🎯拾取按钮（可复用）
```

### 数据流
- 画布图数据：`WorkbenchPage.graph = { nodes:[{id,type,x,y,params}], edges:[{id,from,to}] }`
- 共享引用：`NodeCanvas.nodes/edges`、`NodePropertyPanel.node` 都指向 graph 内部对象
- 任何变更 → `onGraphMutated()` → 压撤销栈 + `saveWorkflow()` 写盘

### 持久化
- 项目配置：`<项目目录>/grabcat.project.json`（name/path/createdAt + workflow 图结构），缩进 JSON 人类可读
- 项目索引：`~/Library/Application Support/Grabcat/projects.json`
- 运行数据：SQLite `~/.//grabcat.db`（crawl_results、run_history 表已建，业务未接入）

---

## 3. 踩过的坑（非常重要，勿重犯）

### 3.1 QML 通用
1. **`Dialog` 是抽象基类**，不能直接实例化 → 用 `Popup` + `contentItem` 实现弹窗。
2. **属性名会自动生成同名信号**：属性 `workflow` 会生成 `workflowChanged`，自定义同名 signal 会报 "Duplicate signal name"。→ 换名（本项目用 `workflowEdited`）。
3. **signal handler 参数注入已废弃**（Qt 6.12）：`onPressed: { mouse.x }` 会警告，必须写成 `onPressed: function(mouse) { ... }`。
4. **`Button`/`ToolButton` 没有 `color` 属性**（只有 Label/Text 有）。要改色用 `contentItem` 或换 Label。
5. **Repeater 用 JS 数组做 model 时，`push`/`splice` 不触发刷新**（数组引用没变）。→ 换新数组引用，或（更好）改用动态 `Component.createObject` 增量管理（本项目已改为后者）。
6. 布局中 `Layout.fillHeight` 的 Item 若内部纯 anchors 会塌成 0 高度，需显式设置。

### 3.2 拖拽（本项目核心难点）
7. **`MouseArea.drag.target` 是拖拽稳定的前提**：没有 `drag.target`，鼠标移出元素后 `onPositionChanged`/`onReleased` 不可靠。
8. **但 `drag.target` 拖动时，鼠标相对元素坐标恒定 → `onPositionChanged` 根本不触发**。要实时响应拖动，必须改用 `onXChanged`/`onYChanged`。
9. **坐标换算参考系要对**：鼠标坐标相对于哪个 Item，就用哪个 Item 调 `mapToItem/mapFromItem`。端口按钮（20×20）的 `mouse.x/y` 必须映射自端口按钮本身，映射自整张卡会产生固定偏移。
10. 卡片栏拖拽采用**自研幽灵卡**方案（`NodePalette` 上报全局坐标 → `WorkbenchPage` 绘制 ghost 跟随 → 松手 `nodeCanvas.addNode`），绕开 Qt Drag/DropArea 在多布局下的不稳定。
11. 卡片自身拖拽用 `drag.target: root`，但卡片**绝对定位不可用 Layout**（布局器会把卡片拉回原位）。

### 3.3 画布/连线
12. **Canvas 重绘触发**：`requestPaint()` 有时不够可靠，用 `property int paintTick` + `onPaintTickChanged: lineCanvas.requestPaint()`；`onPaintTickChanged` 必须挂在持有该属性的 Item 上（挂 Canvas 上会报 "Cannot assign to non-existent property"）。
13. **画线要读卡片实时位置**（`cardIndex[node.id].x/y`），不是 node 里的持久值，否则拖动时线不动。
14. **禁止把 QML Item 塞进 node 数据**（如 `node.card = card`）：`JSON.stringify(graph)` 会报 "Cannot convert circular structure to JSON"。→ 用运行时 `cardIndex` 映射。
15. 卡片 x/y 用 **`Component.onCompleted` 一次性赋值**，不要绑定 `x: node.x`：初始化期的 `onXChanged` 会反向写回 node，污染坐标（曾导致拖放落点错、连线起点错、撤销后全乱）。
16. 撤销栈存**改前深拷贝快照**（`JSON.parse(JSON.stringify(graph))`），上限 50 步；undo/redo 后同步写盘。

### 3.4 WebEngine
17. `main.cpp` 必须在加载 QML 前调 `QtWebEngineQuick::initialize()`。
18. QML 模块资源路径 = URI + 文件相对模块根路径：QML 放 `qml/Main.qml` 时加载路径是 `qrc:/Grabcat/qml/Main.qml`（多一层 `qml/`）。
19. `qt_add_qml_module` 默认输出目录与 target 同名，非 bundle 下会与可执行文件冲突（`ld: EISDIR`）→ 用 `OUTPUT_DIRECTORY qml` 错开。
20. 拾取：注入 JS 挂 `window.__qtPickerActive` / `window.__qtPickInfo`，QML 侧用 300ms `Timer` 轮询 `runJavaScript` 取结果（MVP 方案，后续可改 WebChannel）。

---

## 4. 代码规范（用户全局偏好，必须遵守）

- 变量小驼峰、见名知义；常量全大写+下划线；不用缩写与拼音
- QML 单文件组件命名：文件 `PascalCase.qml`（如 NodeCanvas.qml）；组件内属性 camelCase
- 多属性元素每行一个属性，原生属性在前、指令在后
- 块注释用 `/** */`（C++）或 `//`；复杂逻辑、多重分支、props 传值必须注释
- ES6 风格；`const` 优先，需变用 `let`
- 组件选项顺序：`components → props → data → watch → computed → created → mounted → methods`（Vue 项目适用；QML 项目遵循「属性 → 信号 → 子项 → 函数」的清晰次序）

### 4.1 提交信息前缀（必须遵守）

提交信息一律以 `[前缀]` 开头，合法前缀：

- `[IMP]` 提升改善正在开发或已经实现的功能
- `[FIX]` 修正 BUG
- `[REF]` 重构一个功能，对功能重写
- `[ADD]` 添加实现新功能
- `[REM]` 删除不需要的文件
- `[OTH]` 未包含其他上述操作类型

示例：`git commit -m "[FIX] 修复移动卡片后保存重进位置不还原"`

---

## 5. 当前状态与下一步

**已完成**：项目管理、内嵌浏览器+元素拾取、节点画布（拖放/连线/参数/实时保存/撤销重做）。

**待做（优先级从高到低）**：
1. **执行引擎**：按 `graph.nodes + graph.edges` 拓扑执行（起始网址 → 打开页面 → 等待元素 → 提取内容 → 循环翻页 → 保存数据），驱动 WebEngine 并写 `crawl_results`。
2. 结果面板：运行日志、提取结果表格、导出 CSV/JSON。
3. 运行历史：`run_history` 写入与展示。
4. 卡片增强：遍历链接（列表→详情）、条件分支。

**谨慎改动区**：`NodeCanvas` 的卡片生命周期、`NodeCard` 的位置同步逻辑、`WorkbenchPage` 的撤销栈——这三处互相耦合，改动后务必回归测试「拖放落点 / 连线跟随 / 撤销还原」。

---

## 6. 验证清单（每次改动后跑一遍）

1. 启动进项目首页，新建项目（选目录）成功、Toast 正常
2. 进项目 → 画布为空 → 拖一张卡，落点与鼠标一致
3. 连两张卡 → 拖动其中一张 → 连线实时跟随、不跳变
4. 改参数 → 退出程序 → 重开同一项目 → 卡片位置/参数/连线完整还原
5. `Cmd+Z` 撤销、`Cmd+Shift+Z` 重做 → 卡片不乱位
6. 切「网页」视图 → 输入网址可打开、拾取元素可回填选择器
