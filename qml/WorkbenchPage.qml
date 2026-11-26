// ============================================================
// 抓喵 Grabcat —— 项目工作台
// 双视图：默认「画布」节点式编排爬虫工作流；「网页」模式保留
// 浏览器导航与元素拾取（用于查看网页/选取选择器）
// 图数据：{ nodes:[{id,type,x,y,params}], edges:[{id,from,to}] }
// ============================================================
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtWebEngine

Item {
    id: root

    // ---- 由外壳传入 ----
    property string projectName: ""
    property int projectIndex: -1

    // ---- 是否正在运行 ----
    property bool running: false
    // 是否有未保存的修改（手动保存模式）
    property bool dirty: false

    // ---- 撤销/重做：状态栈 + 指针 ----
    property var history: []
    property int historyIndex: -1
    // 合并窗口：同一次交互内的多次变更合并为一个历史点
    property bool historyDirty: false

    signal goBack()

    // 进入工作台加载项目工作流
    Component.onCompleted: loadWorkflow()

    // ============================================
    // 布局
    // ============================================
    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---------- 全局顶栏 ----------
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 6
            spacing: 6

            // 返回项目列表：有未保存修改时先保存，避免丢失
            Button {
                text: "←"
                font.pixelSize: 15
                onClicked: {
                    if (root.dirty) { root.saveWorkflow() }
                    root.goBack()
                }
            }
            Label {
                text: root.projectName
                font.bold: true
                color: "#444444"
            }

            Item { Layout.fillWidth: true }

            // 视图切换：画布 / 网页
            Button {
                id: canvasTab
                text: qsTr("画布")
                checkable: true
                checked: true
                onClicked: contentStack.currentIndex = 0
            }
            Button {
                id: webTab
                text: qsTr("网页")
                checkable: true
                onClicked: contentStack.currentIndex = 1
            }
            ButtonGroup { buttons: [canvasTab, webTab] }

            // 撤销 / 重做（画布操作）
            Button {
                text: qsTr("↩ 撤销")
                enabled: root.historyIndex > 0
                onClicked: root.undo()
            }
            Button {
                text: qsTr("↪ 重做")
                enabled: root.historyIndex < root.history.length - 1
                onClicked: root.redo()
            }

            // 保存（手动）：有未保存修改时高亮提示
            Button {
                text: root.dirty ? qsTr("● 保存") : qsTr("保存")
                highlighted: root.dirty
                onClicked: root.saveWorkflow()
            }

            // 清空画布（仅画布视图显示）
            Button {
                text: qsTr("清空")
                visible: contentStack.currentIndex === 0
                onClicked: clearConfirmPopup.open()
            }

            // 运行
            Button {
                text: qsTr("▶ 运行")
                highlighted: true
                enabled: !root.running
                onClicked: root.runWorkflow()
            }
        }

        // ---------- 内容视图 ----------
        StackLayout {
            id: contentStack
            Layout.fillWidth: true
            Layout.fillHeight: true

            // ========== 视图一：画布工作流 ==========
            Item {
                RowLayout {
                    anchors.fill: parent
                    spacing: 0

                    // 左侧卡片栏（拖拽事件上抛，由根层绘制幽灵卡）
                    NodePalette {
                        id: nodePalette
                        onDragCardStart: function(nodeType, gx, gy) {
                            root.handlePaletteDragStart(nodeType, gx, gy)
                        }
                        onDragCardMove: function(gx, gy) {
                            root.handlePaletteDragMove(gx, gy)
                        }
                        onDragCardEnd: function(nodeType, gx, gy) {
                            root.handlePaletteDragEnd(gx, gy)
                        }
                    }

                    // 中间画布
                    NodeCanvas {
                        id: nodeCanvas
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        onGraphEdited: root.onGraphMutated()
                        onSelectedNodeChanged: function(nodeId) {
                            propsPanel.node = nodeCanvas.findNode(nodeId)
                        }
                    }

                    // 右侧参数面板
                    Rectangle {
                        Layout.preferredWidth: 300
                        Layout.fillHeight: true
                        color: "#fafafa"
                        border.color: "#e6e6e6"

                        NodePropertyPanel {
                            id: propsPanel
                            anchors.fill: parent
                            node: null
                            onPropertyEdited: root.onGraphMutated()
                            onDeleteRequested: nodeCanvas.deleteSelected()
                        }
                    }
                }
            }

            // ========== 视图二：网页浏览/拾取 ==========
            Item {
                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // ---- 导航行 ----
                    RowLayout {
                        spacing: 6
                        Layout.fillWidth: true
                        Layout.margins: 6

                        Button {
                            text: "↶"
                            enabled: webView.canGoBack
                            onClicked: webView.goBack()
                        }
                        Button {
                            text: "↷"
                            enabled: webView.canGoForward
                            onClicked: webView.goForward()
                        }
                        Button {
                            text: "↻"
                            onClicked: {
                                root.stopPicker()
                                webView.reload()
                            }
                        }
                        TextField {
                            id: urlInput
                            Layout.fillWidth: true
                            placeholderText: qsTr("输入网址或搜索关键词，回车进入")
                            onAccepted: root.loadOrSearch(text)
                        }
                    }

                    // ---- 选择器拾取行 ----
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.margins: 6
                        spacing: 6

                        Label { text: qsTr("选择器"); color: "#666666" }
                        SelectorField {
                            id: selectorField
                            Layout.fillWidth: true
                            placeholderText: qsTr("CSS 选择器（点右侧拾取按钮，在页面上点选元素自动生成）")
                            onPickRequested: root.togglePickFor(selectorField)
                        }
                    }

                    // ---- 进度条 ----
                    ProgressBar {
                        id: progressBar
                        Layout.fillWidth: true
                        Layout.preferredHeight: 3
                        from: 0
                        to: 100
                        value: webView.loadProgress
                        visible: webView.loading
                    }

                    // ---- 网页视图 ----
                    WebEngineView {
                        id: webView
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        url: "https://www.qt.io"

                        onUrlChanged: urlInput.text = url
                        onJavaScriptConsoleMessage: function(level, message, line, source) {
                            root.pickResultText = "[页面] " + message
                        }
                    }

                    // ---- 状态栏 ----
                    Label {
                        id: statusBar
                        Layout.fillWidth: true
                        Layout.margins: 8
                        text: root.pickerActive
                              ? qsTr("拾取模式：鼠标悬停高亮，点击选中元素，Esc 退出")
                              : (qsTr("已拾取：") + root.pickResultText)
                        elide: Text.ElideRight
                        color: root.pickerActive ? "#4285f4" : "#333333"
                    }
                }
            }
        }
    }

    // ---- 拖拽幽灵卡：跟随鼠标，松手落到画布生成节点 ----
    Rectangle {
        id: dragGhost
        visible: false
        z: 1000
        width: 150
        height: 56
        radius: 8
        color: "#e8f0fe"
        border.color: "#4285f4"
        border.width: 2
        opacity: 0.85

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 6

            Label { id: ghostIcon; font.pixelSize: 16 }
            Label {
                id: ghostLabel
                font.pixelSize: 13
                color: "#333333"
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }

        // 按类型设置幽灵卡图标与名称
        function updateIconLabel(nodeType) {
            const icons = { start: "🚀", open: "🌐", wait: "⏳", extract: "📦", paginate: "🔁", save: "💾" }
            const labels = { start: "起始网址", open: "打开页面", wait: "等待元素", extract: "提取内容", paginate: "循环翻页", save: "保存数据" }
            ghostIcon.text = icons[nodeType] || "❔"
            ghostLabel.text = labels[nodeType] || nodeType
        }

        // 全局坐标 → 画布本地坐标（以卡片中心对齐）
        function updatePos(gx, gy) {
            const local = root.mapFromGlobal(gx, gy)
            x = local.x - width / 2
            y = local.y - height / 2
        }
    }

    // ---- 清空画布确认弹窗 ----
    Popup {
        id: clearConfirmPopup
        modal: true
        anchors.centerIn: parent
        width: 380
        padding: 20

        contentItem: ColumnLayout {
            spacing: 12

            Label {
                text: qsTr("清空画布")
                font.pixelSize: 16
                font.bold: true
            }
            Label {
                text: qsTr("将删除当前画布上所有节点与连线，该操作会保存到项目配置。")
                wrapMode: Text.Wrap
            }
            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: 8

                Button {
                    text: qsTr("取消")
                    onClicked: clearConfirmPopup.close()
                }
                Button {
                    text: qsTr("清空")
                    highlighted: true
                    onClicked: {
                        nodeCanvas.clearGraph()
                        clearConfirmPopup.close()
                    }
                }
            }
        }
    }

    // ============================================
    // 拾取逻辑（保留自浏览器版）
    // ============================================
    property bool pickerActive: false
    property string pickResultText: qsTr("未拾取元素")
    property Item pickTarget: null

    readonly property string pickerScript: `(function() {
        if (window.__qtPickerInstalled) {
            window.__qtPickerActive = true;
            document.documentElement.style.cursor = 'crosshair';
            return;
        }
        window.__qtPickerActive = true;
        window.__qtPickInfo = '';
        var _cur = null;

        function buildCssSelector(el) {
            if (!(el instanceof Element)) { return ''; }
            var parts = [];
            while (el && el.nodeType === 1) {
                var part = el.tagName.toLowerCase();
                if (el.id) {
                    part += '#' + CSS.escape(el.id);
                    parts.unshift(part);
                    break;
                }
                var parent = el.parentElement;
                if (parent) {
                    var siblings = Array.prototype.filter.call(parent.children, function(c) {
                        return c.tagName === el.tagName;
                    });
                    if (siblings.length > 1) {
                        var idx = Array.prototype.indexOf.call(parent.children, el) + 1;
                        part += ':nth-child(' + idx + ')';
                    }
                }
                parts.unshift(part);
                el = el.parentElement;
            }
            return parts.join(' > ');
        }

        document.addEventListener('mouseover', function(e) {
            if (!window.__qtPickerActive) { return; }
            if (_cur) { _cur.style.outline = ''; _cur.style.outlineOffset = ''; }
            _cur = e.target;
            _cur.style.outline = '2px solid #4285f4';
            _cur.style.outlineOffset = '-2px';
        }, true);

        document.addEventListener('click', function(e) {
            if (!window.__qtPickerActive) { return; }
            e.preventDefault();
            e.stopPropagation();
            if (_cur) { _cur.style.outline = ''; _cur.style.outlineOffset = ''; _cur = null; }
            var el = e.target;
            var info = {
                tag: el.tagName.toLowerCase(),
                id: el.id || '',
                klass: (el.className && el.className.toString()) || '',
                text: (el.textContent || '').trim().slice(0, 60),
                selector: buildCssSelector(el)
            };
            window.__qtPickInfo = JSON.stringify(info);
            console.log('picked: ' + window.__qtPickInfo);
            window.__qtPickerActive = false;
            document.documentElement.style.cursor = '';
        }, true);

        document.addEventListener('keydown', function(e) {
            if (e.key === 'Escape' && window.__qtPickerActive) {
                window.__qtPickerActive = false;
                document.documentElement.style.cursor = '';
            }
        }, true);

        window.__qtPickerInstalled = true;
        document.documentElement.style.cursor = 'crosshair';
    })()`

    Timer {
        id: pickTimer
        interval: 300
        repeat: true
        onTriggered: {
            if (!root.pickerActive) { stop(); return }
            webView.runJavaScript("window.__qtPickInfo || ''", function(res) {
                if (typeof res === 'string' && res.length > 0) {
                    webView.runJavaScript("window.__qtPickInfo = ''")
                    root.handlePickResult(res)
                    root.stopPicker()
                }
            })
        }
    }

    function togglePickFor(targetField) {
        if (root.pickerActive) { root.stopPicker() } else { root.startPickFor(targetField) }
    }
    function startPickFor(targetField) {
        root.pickTarget = targetField
        root.pickerActive = true
        webView.runJavaScript(pickerScript)
        pickTimer.start()
    }
    function stopPicker() {
        webView.runJavaScript(
            `(function() {
                if (window.__qtPickerActive) { window.__qtPickerActive = false; }
                document.documentElement.style.cursor = '';
            })()`
        )
        pickTimer.stop()
        root.pickTarget = null
        root.pickerActive = false
    }
    function handlePickResult(jsonText) {
        let infoText = jsonText
        try {
            let info = JSON.parse(jsonText)
            let cls = info.klass ? " ." + info.klass.split(" ").filter(Boolean).join(".") : ""
            let idText = info.id ? " #" + info.id : ""
            let selText = info.selector ? "  [选择器] " + info.selector : ""
            infoText = info.tag + idText + cls + selText + (info.text ? "  「" + info.text + "」" : "")
            if (root.pickTarget && info.selector) {
                root.pickTarget.text = info.selector
            }
        } catch (e) { /* 原样展示 */ }
        root.pickResultText = infoText
    }
    function loadOrSearch(rawText) {
        let trimmed = rawText.trim()
        if (trimmed.length === 0) { return }
        let looksLikeUrl = trimmed.indexOf(' ') < 0 && trimmed.indexOf('.') >= 0
        if (looksLikeUrl) {
            if (trimmed.indexOf('://') < 0) { trimmed = 'https://' + trimmed }
            webView.url = trimmed
        } else {
            webView.url = 'https://www.bing.com/search?q=' + encodeURIComponent(trimmed)
        }
    }

    // ============================================
    // 工作流数据读写
    // ============================================
    // 按 id 查节点：直接问画布，保证与画布数据一致
    function findNodeById(nodeId) {
        return nodeCanvas.findNode(nodeId)
    }

    // 加载项目工作流（兼容旧版数组格式），并初始化历史基线
    function loadWorkflow() {
        if (root.projectIndex < 0) { return }
        const raw = projectManager.loadWorkflowJson(root.projectIndex)
        let nodes = []
        let edges = []

        if (raw && raw !== "[]" && raw.length > 0) {
            try {
                const parsed = JSON.parse(raw)
                if (Array.isArray(parsed)) {
                    // 旧版本：workflow 是节点数组 → 转图结构并布置网格
                    nodes = parsed.map((n, i) => {
                        const nn = JSON.parse(JSON.stringify(n))
                        nn.x = 60 + (i % 3) * 200
                        nn.y = 40 + Math.floor(i / 3) * 90
                        return nn
                    })
                } else {
                    nodes = parsed.nodes || []
                    edges = parsed.edges || []
                }
            } catch (e) { /* 解析失败按空处理 */ }
        }
        console.log("[LoadWorkflow] nodes:", nodes.length, "| edges:", edges.length)
        nodeCanvas.setGraphState(nodes, edges)
        root.resetHistory()
    }

    function saveWorkflow() {
        if (root.projectIndex < 0) { return }
        // 数据以 NodeCanvas 为准（nodes/edges 数组引用），整体写入项目配置
        const data = { nodes: nodeCanvas.nodes, edges: nodeCanvas.edges }
        const ok = projectManager.saveWorkflowJson(root.projectIndex, JSON.stringify(data))
        root.dirty = false
        console.log("[SaveWorkflow] nodes:", data.nodes.length, "| edges:", data.edges.length, "| saved:", ok)
    }

    // ============================================
    // 撤销 / 重做（状态栈 + 合并窗口）
    // ============================================

    // 当前图深拷贝快照（数据以 NodeCanvas 为准）
    function snapshotGraph() {
        return JSON.parse(JSON.stringify({ nodes: nodeCanvas.nodes, edges: nodeCanvas.edges }))
    }

    // 历史重置为当前状态（加载项目时调用）
    function resetHistory() {
        root.history = [ root.snapshotGraph() ]
        root.historyIndex = 0
        root.historyDirty = false
        root.dirty = false
        historyMergeTimer.stop()
    }

    // 任意图/参数变更后调用：仅标记未保存 + 启动历史合并窗口（不再实时写盘）
    function onGraphMutated() {
        root.dirty = true
        if (!root.historyDirty) {
            root.historyDirty = true
            historyMergeTimer.restart()
        }
    }

    // 合并窗口到点：把当前状态压成一条历史记录（同一次交互合并为一步）
    function commitHistory() {
        if (!root.historyDirty) { return }
        root.historyDirty = false
        const snap = root.snapshotGraph()
        const lastJson = root.history.length > 0
            ? JSON.stringify(root.history[root.history.length - 1])
            : ""
        // 内容没变化则不新增，避免空操作入栈
        if (JSON.stringify(snap) === lastJson) { return }
        // 丢弃重做分支，再追加新状态
        root.history = root.history.slice(0, root.historyIndex + 1)
        root.history.push(snap)
        root.historyIndex = root.history.length - 1
        // 限制栈深，防止内存膨胀
        if (root.history.length > 60) {
            root.history.shift()
            root.historyIndex = root.history.length - 1
        }
    }

    function undo() {
        // 先收口当前未提交的变更
        root.commitHistory()
        if (root.historyIndex <= 0) { return }
        root.historyIndex--
        root.applyGraph(root.history[root.historyIndex])
    }

    function redo() {
        root.commitHistory()
        if (root.historyIndex >= root.history.length - 1) { return }
        root.historyIndex++
        root.applyGraph(root.history[root.historyIndex])
    }

    // 应用历史快照：显式重建画布并标记未保存（撤销/重做不自动写盘）
    function applyGraph(state) {
        nodeCanvas.setGraphState(state ? state.nodes : [], state ? state.edges : [])
        root.dirty = true
    }

    // 合并窗口定时器：同一次交互内的多次变更合并为一个历史点
    Timer {
        id: historyMergeTimer
        interval: 250
        repeat: false
        onTriggered: root.commitHistory()
    }

    // 快捷键：Cmd/Ctrl+Z 撤销；Cmd/Ctrl+Shift+Z 重做；Cmd/Ctrl+S 保存
    Shortcut {
        sequence: StandardKey.Undo
        onActivated: root.undo()
    }
    Shortcut {
        sequence: StandardKey.Redo
        onActivated: root.redo()
    }
    Shortcut {
        sequence: StandardKey.Save
        onActivated: root.saveWorkflow()
    }

    // 删除键：仅在画布视图生效（Delete / Backspace 删除选中的卡片或连线）
    Shortcut {
        sequence: StandardKey.Delete
        enabled: contentStack.currentIndex === 0
        onActivated: nodeCanvas.deleteSelected()
    }
    Shortcut {
        sequence: "Backspace"
        enabled: contentStack.currentIndex === 0
        onActivated: nodeCanvas.deleteSelected()
    }

    // ---- 正在拖拽的卡片类型（画布幽灵卡用） ----
    property string pendingDragType: ""

    // ---- 幽灵卡拖拽三阶段：开始/移动/结束 ----
    function handlePaletteDragStart(nodeType, gx, gy) {
        root.pendingDragType = nodeType
        dragGhost.updateIconLabel(nodeType)
        dragGhost.visible = true
        dragGhost.updatePos(gx, gy)
    }
    function handlePaletteDragMove(gx, gy) {
        if (root.pendingDragType.length === 0) { return }
        dragGhost.visible = true
        dragGhost.updatePos(gx, gy)
    }
    function handlePaletteDragEnd(gx, gy) {
        const type = root.pendingDragType
        root.pendingDragType = ""
        dragGhost.visible = false
        if (type.length === 0) { return }
        const local = nodeCanvas.mapFromGlobal(gx, gy)
        console.log("[DragEnd]", type, "g:", gx, gy, "-> canvas:", Math.round(local.x), Math.round(local.y), "size:", nodeCanvas.width, nodeCanvas.height)
        // 落在画布范围内才创建节点
        if (local.x >= 0 && local.y >= 0 && local.x <= nodeCanvas.width && local.y <= nodeCanvas.height) {
            nodeCanvas.addNode(type, local.x, local.y)
        }
    }

    // ---- 运行工作流（执行引擎下一阶段实现，当前占位） ----
    function runWorkflow() {
        // TODO: 根据 graph.nodes+edges 拓扑执行爬虫
        console.log("[Workbench] 运行工作流：执行引擎待实现")
    }
}