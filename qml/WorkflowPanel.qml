// ============================================================
// 抓喵 Grabcat —— 工作流卡片面板
// 以「卡片」（节点）形式编排爬虫工作流：
//   起始网址 → 打开页面 → 等待元素 → 提取内容 → 循环翻页 → 保存数据
// 支持：添加/删除/选中编辑；所有改动通过 workflowEdited 通知外层持久化
// 每次增删改都直接修改共享的 workflow 数组对象
// ============================================================
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    // 与外部共享的工作流（同一数组对象，节点 {id, type, params}）
    property var workflow: []
    // 当前选中节点下标
    property int selectedIndex: -1
    // 工作流发生结构性改动（需持久化）
    signal workflowEdited()

    // ---- 节点类型注册表 ----
    readonly property var nodeTypes: [
        { type: "start",    label: "起始网址", icon: "🚀" },
        { type: "open",     label: "打开页面", icon: "🌐" },
        { type: "wait",     label: "等待元素", icon: "⏳" },
        { type: "extract",  label: "提取内容", icon: "📦" },
        { type: "paginate", label: "循环翻页", icon: "🔁" },
        { type: "save",     label: "保存数据", icon: "💾" }
    ]

    // 根据类型返回元数据
    function typeMeta(nodeType) {
        for (let i = 0; i < root.nodeTypes.length; i++) {
            if (root.nodeTypes[i].type === nodeType) {
                return root.nodeTypes[i]
            }
        }
        return { type: nodeType, label: nodeType, icon: "❔" }
    }

    // 生成某类型节点的默认配置
    function defaultNodeFor(nodeType) {
        const node = {
            id: "n" + Date.now() + "_" + Math.floor(Math.random() * 10000),
            type: nodeType,
            params: {}
        }
        switch (nodeType) {
        case "start":
            node.params = { urls: "" }
            break
        case "open":
            node.params = {}
            break
        case "wait":
            node.params = { selector: "", timeoutMs: 8000 }
            break
        case "extract":
            node.params = { fields: [ { name: "", selector: "" } ] }
            break
        case "paginate":
            node.params = { nextSelector: "", maxPages: 3 }
            break
        case "save":
            node.params = {}
            break
        }
        return node
    }

    // 当前选中节点（无则为 null）
    function currentNode() {
        if (root.selectedIndex < 0 || root.selectedIndex >= root.workflow.length) {
            return null
        }
        return root.workflow[root.selectedIndex]
    }

    // 当前选中节点是否为指定类型（供编辑区 visible 绑定）
    function isNodeType(nodeType) {
        const n = root.currentNode()
        return n ? n.type === nodeType : false
    }

    // ---- 布局：上半列表 / 下半编辑区 ----
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        // ---------- 顶部：标题 + 添加卡 ----------
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Label {
                text: qsTr("工作流")
                font.bold: true
                color: "#444444"
            }
            Label {
                text: qsTr("(%1 张卡)").arg(root.workflow.length)
                color: "#999999"
                font.pixelSize: 12
            }
            Item { Layout.fillWidth: true }

            ComboBox {
                id: addTypeCombo
                width: 110
                model: ListModel {
                    ListElement { text: "起始网址" }
                    ListElement { text: "打开页面" }
                    ListElement { text: "等待元素" }
                    ListElement { text: "提取内容" }
                    ListElement { text: "循环翻页" }
                    ListElement { text: "保存数据" }
                }
            }
            Button {
                text: qsTr("＋ 添加")
                onClicked: {
                    const types = ["start", "open", "wait", "extract", "paginate", "save"]
                    const node = root.defaultNodeFor(types[addTypeCombo.currentIndex])
                    root.workflow.push(node)
                    root.selectedIndex = root.workflow.length - 1
                    root.workflowEdited()
                }
            }
        }

        // ---------- 卡片列表 ----------
        ListView {
            id: cardList
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 4
            clip: true

            model: root.workflow

            delegate: Rectangle {
                width: ListView.view.width
                height: 40
                radius: 6
                color: root.selectedIndex === index ? "#e8f0fe" : "#f5f5f5"
                border.color: root.selectedIndex === index ? "#4285f4" : "#e0e0e0"

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.selectedIndex = index
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 6
                    spacing: 6

                    Label {
                        text: (index + 1) + "."
                        color: "#aaaaaa"
                    }
                    Label {
                        text: root.typeMeta(modelData.type).icon + " " + root.typeMeta(modelData.type).label
                        font.pixelSize: 14
                        color: "#333333"
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                    // 上移
                    ToolButton {
                        text: "↑"
                        font.pixelSize: 12
                        enabled: index > 0
                        onClicked: {
                            const arr = root.workflow
                            arr.splice(index, 0, arr.splice(index - 1, 1)[0])
                            root.selectedIndex = index - 1
                            root.workflowEdited()
                        }
                    }
                    // 下移
                    ToolButton {
                        text: "↓"
                        font.pixelSize: 12
                        enabled: index < root.workflow.length - 1
                        onClicked: {
                            const arr = root.workflow
                            arr.splice(index, 0, arr.splice(index + 1, 1)[0])
                            root.selectedIndex = index + 1
                            root.workflowEdited()
                        }
                    }
                    // 删除
                    ToolButton {
                        text: "✕"
                        font.pixelSize: 12
                        onClicked: {
                            root.workflow.splice(index, 1)
                            if (root.selectedIndex === index) {
                                root.selectedIndex = -1
                            }
                            root.workflowEdited()
                        }
                    }
                }
            }
        }

        // ---------- 参数编辑区（选中卡片时显示） ----------
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: editorLayout.implicitHeight + 20
            visible: root.currentNode() !== null
            radius: 8
            color: "#fafafa"
            border.color: "#e6e6e6"

            ColumnLayout {
                id: editorLayout
                anchors.fill: parent
                anchors.margins: 10
                spacing: 8

                // ======== 起始网址 ========
                ColumnLayout {
                    visible: root.isNodeType("start")
                    spacing: 6

                    Label { text: qsTr("种子网址（每行一个）") }
                    TextArea {
                        id: startUrlsText
                        Layout.fillWidth: true
                        Layout.preferredHeight: 60
                        placeholderText: qsTr("例如：\nhttps://example.com/list")
                        Component.onCompleted: text = (root.currentNode() || { params: { urls: "" } }).params.urls
                        onTextChanged: {
                            const n = root.currentNode()
                            if (n) { n.params.urls = text; root.workflowEdited() }
                        }
                    }
                }

                // ======== 打开页面 ========
                ColumnLayout {
                    visible: root.isNodeType("open")
                    spacing: 6
                    Label {
                        text: qsTr("打开工作流上游提供的网址，无需配置参数。")
                        color: "#777777"
                        wrapMode: Text.Wrap
                    }
                }

                // ======== 等待元素 ========
                ColumnLayout {
                    visible: root.isNodeType("wait")
                    spacing: 6

                    Label { text: qsTr("等待元素出现（用于动态页面）") }
                    TextField {
                        id: waitSelectorText
                        Layout.fillWidth: true
                        placeholderText: qsTr("CSS 选择器，例如：.product-grid")
                        Component.onCompleted: text = (root.currentNode() || { params: { selector: "" } }).params.selector
                        onTextEdited: {
                            const n = root.currentNode()
                            if (n) { n.params.selector = text; root.workflowEdited() }
                        }
                    }
                    RowLayout {
                        spacing: 6
                        Label { text: qsTr("超时(ms)") }
                        SpinBox {
                            from: 1000
                            to: 60000
                            stepSize: 500
                            Component.onCompleted: value = (root.currentNode() || { params: { timeoutMs: 8000 } }).params.timeoutMs
                            onValueModified: {
                                const n = root.currentNode()
                                if (n) { n.params.timeoutMs = value; root.workflowEdited() }
                            }
                        }
                    }
                }

                // ======== 提取内容 ========
                ColumnLayout {
                    visible: root.isNodeType("extract")
                    spacing: 6

                    Label { text: qsTr("提取字段（字段名 + CSS 选择器）") }
                    Repeater {
                        id: fieldRepeater
                        model: (root.currentNode() || { params: { fields: [] } }).params.fields

                        delegate: RowLayout {
                            width: fieldRepeater.width
                            spacing: 4

                            TextField {
                                placeholderText: qsTr("字段名")
                                width: 90
                                Component.onCompleted: text = modelData.name
                                onTextEdited: {
                                    modelData.name = text
                                    root.workflowEdited()
                                }
                            }
                            TextField {
                                placeholderText: qsTr("CSS 选择器")
                                Layout.fillWidth: true
                                Component.onCompleted: text = modelData.selector
                                onTextEdited: {
                                    modelData.selector = text
                                    root.workflowEdited()
                                }
                            }
                            Button {
                                text: "✕"
                                onClicked: {
                                    const n = root.currentNode()
                                    if (n) {
                                        n.params.fields.splice(index, 1)
                                        root.workflowEdited()
                                    }
                                }
                            }
                        }
                    }
                    Button {
                        text: qsTr("＋ 添加字段")
                        onClicked: {
                            const n = root.currentNode()
                            if (n) {
                                n.params.fields.push({ name: "", selector: "" })
                                root.workflowEdited()
                            }
                        }
                    }
                }

                // ======== 循环翻页 ========
                ColumnLayout {
                    visible: root.isNodeType("paginate")
                    spacing: 6

                    Label { text: qsTr("下一页按钮选择器") }
                    TextField {
                        id: nextSelText
                        Layout.fillWidth: true
                        placeholderText: qsTr("例如：.next-page")
                        Component.onCompleted: text = (root.currentNode() || { params: { nextSelector: "" } }).params.nextSelector
                        onTextEdited: {
                            const n = root.currentNode()
                            if (n) { n.params.nextSelector = text; root.workflowEdited() }
                        }
                    }
                    RowLayout {
                        spacing: 6
                        Label { text: qsTr("最大页数") }
                        SpinBox {
                            from: 1
                            to: 100
                            Component.onCompleted: value = (root.currentNode() || { params: { maxPages: 3 } }).params.maxPages
                            onValueModified: {
                                const n = root.currentNode()
                                if (n) { n.params.maxPages = value; root.workflowEdited() }
                            }
                        }
                    }
                    Label {
                        text: qsTr("执行时：每页提取后若存在下一页，自动翻页并重复提取，直至达到最大页数。")
                        color: "#999999"
                        font.pixelSize: 11
                        wrapMode: Text.Wrap
                    }
                }

                // ======== 保存数据 ========
                ColumnLayout {
                    visible: root.isNodeType("save")
                    spacing: 6
                    Label {
                        text: qsTr("将收集到的结果写入项目结果库（SQLite）。")
                        color: "#777777"
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
    }
}