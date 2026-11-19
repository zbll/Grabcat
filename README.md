# 抓喵 Grabcat

一款 **可视化配置的网页爬虫桌面工具**。用节点画布把爬虫流程画出来，点选网页元素自动生成选择器，配置完成即可抓取数据。

基于 **Qt 6 + CMake + Qt Quick (QML) + Qt WebEngine**，跨平台（macOS / Windows / Linux）。

---

## 功能一览

### 项目管理
- 每个**项目**就是一套独立的爬虫程序
- 项目字段：名称、存放地址（本地目录）、创建时间
- 新建时自动记忆上次选择的目录，下次免重复选择
- 项目列表持久化，重启不丢
- 删除项目时清理其在磁盘上的 `grabcat.project.json`

### 节点式工作流画布
- 左侧卡片栏拖拽放置节点，卡片自由摆位
- 端口拖拽连线（贝塞尔曲线），实时跟随
- 每张卡片对应一种爬虫动作，参数在右侧面板编辑
- 所有改动**实时保存**到项目的 `grabcat.project.json`
- 支持**撤销 / 重做**（`Cmd+Z` / `Cmd+Shift+Z`，保留最近 50 步）
- 重开项目自动还原画布：节点位置、参数、连线全部恢复

### 内嵌浏览器与元素拾取
- 内置 Chromium（Qt WebEngine）网页视图，支持地址栏、前进/后退/刷新
- 地址栏智能识别：输入网址直接打开，输入关键词自动走搜索
- **拾取工具**：点击网页元素，自动高亮并生成稳定的 CSS 选择器，一键回填到输入框
- 选择器生成规则：优先 `#id`，否则 `标签:nth-child(n)` 路径

### 数据存储
- 项目配置：人类可读的 JSON，随项目目录走
- 运行数据：内置 **SQLite** 数据库，预置爬取结果、运行历史两张表

---

## 卡片类型（首版）

| 卡片 | 作用 | 主要参数 |
|---|---|---|
| 🚀 起始网址 | 工作流入口，提供种子 URL | 网址列表（每行一个） |
| 🌐 打开页面 | 加载上游传入的网址 | — |
| ⏳ 等待元素 | 等待目标元素出现（应对动态页） | CSS 选择器、超时时间 |
| 📦 提取内容 | 从页面抽取字段，支持列表 | 字段名 + CSS 选择器（可多个） |
| 🔁 循环翻页 | 有下一页则翻页并重复提取 | 下一页选择器、最大页数 |
| 💾 保存数据 | 结果写入本地（SQLite / 导出） | — |

---

## 构建与运行

### 前置条件
- Qt 6.x（官方安装器安装），需含 `Quick`、`QuickControls2`、`WebEngine`、`WebChannel`、`Positioning`、`Sql` 组件
- CMake ≥ 3.21
- 编译器：macOS 用 Xcode/clang

### 方式一：VS Code（推荐日常开发）
1. 安装扩展 **CMake Tools**
2. `File → Open Folder` 打开项目根目录
3. 扩展会提示选择 preset，选 **dev**（Qt 路径已固化在 `CMakePresets.json`）
4. 底部点 **Build** 编译，再点 **▶ Run** 运行

### 方式二：命令行
```bash
cmake --preset dev
cmake --build --preset dev
./build/Grabcat
```

### 方式三：Qt Creator
直接打开根目录的 `CMakeLists.txt`，自动识别已装 Kit，点击运行即可。

> 若 `find_package(Qt6)` 报找不到某个组件，请在 Qt MaintenanceTool 中补装对应模块（WebEngine 依赖 WebChannel / Positioning）。

---

## 项目结构

```
Grabcat/
├── CMakeLists.txt          构建配置
├── CMakePresets.json       构建预设（含 Qt 路径）
├── src/
│   ├── main.cpp            应用入口，注册项目管理器与数据库
│   ├── projectmanager.h/.cpp  项目 CRUD + 工作流 JSON 读写
│   └── databasemanager.h/.cpp SQLite 初始化与建表
├── qml/
│   ├── Main.qml            应用外壳（StackView 路由）
│   ├── HomePage.qml        项目首页（列表 / 新建 / 删除）
│   ├── WorkbenchPage.qml   工作台（画布 / 网页双视图、撤销重做）
│   ├── NodePalette.qml     左侧卡片栏（拖拽源）
│   ├── NodeCanvas.qml      节点画布（放置 / 连线 / 选中）
│   ├── NodeCard.qml        画布节点卡片
│   ├── NodePropertyPanel.qml 选中节点的参数编辑面板
│   └── SelectorField.qml   选择器输入框 + 拾取按钮
├── backup/                 历史版本界面参考（备查，不参与构建）
└── .gitignore
```

---

## 配置文件说明

### 项目配置：`<项目目录>/grabcat.project.json`
```json
{
  "name": "示例项目",
  "path": "/Users/xxx/Projects/demo",
  "createdAt": "2026-11-19T14:20:00",
  "workflow": {
    "nodes": [
      { "id": "n1", "type": "start", "x": 60, "y": 40, "params": { "urls": "https://example.com" } }
    ],
    "edges": [
      { "id": "e1", "from": "n1", "to": "n2" }
    ]
  }
}
```

### 应用数据
- 项目列表：`~/Library/Application Support/Grabcat/projects.json`
- 运行数据库：`~/Library/Application Support/Grabcat/grabcat.db`

---

## 路线图

- [x] 项目管理（创建 / 列表 / 删除 / 目录记忆）
- [x] 内置浏览器与元素拾取（生成 CSS 选择器）
- [x] 节点式画布（拖放 / 连线 / 参数编辑 / 实时保存 / 撤销重做）
- [ ] 工作流执行引擎（按图拓扑执行：打开 → 等待 → 提取 → 翻页 → 保存）
- [ ] 结果查看与导出（CSV / JSON）
- [ ] 运行历史与日志面板
- [ ] 任务模板与批量运行
