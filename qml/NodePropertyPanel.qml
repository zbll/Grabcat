// ============================================================
// 抓喵 Grabcat —— 节点参数面板
// 显示当前选中节点的参数编辑表单（按节点类型切换）
// 编辑即时写回 node.params 并发 propertyEdited 通知持久化
// ============================================================
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    // 当前编辑的节点对象（null 表示未选中）
    property var node: null
    // 参数发生变化（需保存）
    signal propertyEdited()
    // 请求删除当前节点
    signal deleteRequested()

    // 类型名/图标映射
    function typeLabel(t) {
        const labels = { start: "起始网址", open: "打开页面", wait: "等待元素", extract: "提取内容", paginate: "循环翻页", save: "保存数据" }
        return labels[t] || t
    }
    function isType(t) {
        return root.node && root.node.type === t
    }

    // 是否正在同步表单（程序赋值时抑制编辑写回，避免切换选中触发保存/卡顿）
    property bool syncing: false

    // 节点切换时刷新表单
    onNodeChanged: {
        root.syncing = true
        if (root.node) {
            startText.text = root.node.params.urls || ""
            waitSel.text = root.node.params.selector || ""
            waitTimeout.value = root.node.params.timeoutMs || 8000
            nextSel.text = root.node.params.nextSelector || ""
            maxPages.value = root.node.params.maxPages || 3
        } else {
            startText.text = ""
            waitSel.text = ""
            nextSel.text = ""
        }
        root.syncing = false
    }

    Rectangle {
        anchors.fill: parent
        color: "#fafafa"
        border.color: "#e6e6e6"

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 8

            // 标题
            Label {
                text: root.node ? root.typeLabel(root.node.type) : "未选中卡片"
                font.pixelSize: 14
                font.bold: true
                color: "#444444"
            }

            // ======== 起始网址 ========
            ColumnLayout {
                visible: root.isType("start")
                spacing: 6

                Label { text: qsTr("种子网址（每行一个）") }
                TextArea {
                    id: startText
                    Layout.fillWidth: true
                    Layout.preferredHeight: 90
                    placeholderText: qsTr("例如：\nhttps://example.com/list")
                    // 仅用户编辑时写回（程序赋值不触发 onTextEdited）
                    onTextEdited: {
                        if (!root.syncing && root.node) {
                            root.node.params.urls = text
                            root.propertyEdited()
                        }
                    }
                }
            }

            // ======== 打开页面 ========
            ColumnLayout {
                visible: root.isType("open")
                spacing: 6
                Label {
                    text: qsTr("打开工作流上游提供的网址，无需配置。")
                    color: "#777777"
                    wrapMode: Text.Wrap
                }
            }

            // ======== 等待元素 ========
            ColumnLayout {
                visible: root.isType("wait")
                spacing: 6

                Label { text: qsTr("等待元素出现") }
                TextField {
                    id: waitSel
                    Layout.fillWidth: true
                    placeholderText: qsTr("CSS 选择器，例如：.product-grid")
                    onTextEdited: {
                        if (root.node) { root.node.params.selector = text; root.propertyEdited() }
                    }
                }
                RowLayout {
                    spacing: 6
                    Label { text: qsTr("超时(ms)") }
                    SpinBox {
                        id: waitTimeout
                        from: 1000
                        to: 60000
                        stepSize: 500
                        onValueModified: {
                            if (root.node) { root.node.params.timeoutMs = value; root.propertyEdited() }
                        }
                    }
                }
            }

            // ======== 提取内容 ========
            ColumnLayout {
                visible: root.isType("extract")
                spacing: 6

                Label { text: qsTr("提取字段（字段名 + CSS 选择器）") }
                Repeater {
                    id: fieldRepeater
                    model: root.node ? root.node.params.fields : []

                    delegate: RowLayout {
                        width: fieldRepeater.width
                        spacing: 4

                        TextField {
                            placeholderText: qsTr("字段名")
                            width: 84
                            Component.onCompleted: text = modelData.name
                            onTextEdited: {
                                modelData.name = text
                                root.propertyEdited()
                            }
                        }
                        TextField {
                            placeholderText: qsTr("CSS 选择器")
                            Layout.fillWidth: true
                            Component.onCompleted: text = modelData.selector
                            onTextEdited: {
                                modelData.selector = text
                                root.propertyEdited()
                            }
                        }
                        Button {
                            text: "✕"
                            onClicked: {
                                if (root.node) {
                                    root.node.params.fields.splice(index, 1)
                                    root.propertyEdited()
                                }
                            }
                        }
                    }
                }
                Button {
                    text: qsTr("＋ 添加字段")
                    onClicked: {
                        if (root.node) {
                            root.node.params.fields.push({ name: "", selector: "" })
                            root.propertyEdited()
                        }
                    }
                }
            }

            // ======== 循环翻页 ========
            ColumnLayout {
                visible: root.isType("paginate")
                spacing: 6

                Label { text: qsTr("下一页按钮选择器") }
                TextField {
                    id: nextSel
                    Layout.fillWidth: true
                    placeholderText: qsTr("例如：.next-page")
                    onTextEdited: {
                        if (root.node) { root.node.params.nextSelector = text; root.propertyEdited() }
                    }
                }
                RowLayout {
                    spacing: 6
                    Label { text: qsTr("最大页数") }
                    SpinBox {
                        id: maxPages
                        from: 1
                        to: 100
                        onValueModified: {
                            if (root.node) { root.node.params.maxPages = value; root.propertyEdited() }
                        }
                    }
                }
                Label {
                    text: qsTr("执行时每页提取后，若存在下一页则自动翻页并重复提取。")
                    color: "#999999"
                    font.pixelSize: 11
                    wrapMode: Text.Wrap
                }
            }

            // ======== 保存数据 ========
            ColumnLayout {
                visible: root.isType("save")
                spacing: 6
                Label {
                    text: qsTr("将收集到的结果写入项目结果库（SQLite）。")
                    color: "#777777"
                    wrapMode: Text.Wrap
                }
            }

            // 占满剩余空间
            Item { Layout.fillHeight: true }

            // 删除当前节点
            Button {
                Layout.fillWidth: true
                text: qsTr("删除卡片")
                visible: root.node !== null
                onClicked: root.deleteRequested()
            }
        }
    }
}