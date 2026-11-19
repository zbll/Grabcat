// ============================================================
// 抓喵 Grabcat —— 画布节点卡片
// 一张卡片承载一个工作流节点：可拖动、可选中，
// 左右两侧提供输入/输出端口用于连线
// ============================================================
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root

    // 节点数据对象 {id, type, x, y, params}
    property var node: null
    // 画布参照（用于把端口坐标映射到画布坐标系）
    property Item canvasRef: null
    // 是否选中：由画布当前选中节点 id 与本节点比较自动得出
    property bool selected: canvasRef ? (canvasRef.selectedNodeId === (node ? node.id : "")) : false

    width: 150
    height: 56

    // 位置由 node 驱动：创建时一次性设置（不用绑定，避免拖动/重建时的数据污染）
    x: 0
    y: 0

    Component.onCompleted: {
        if (node) {
            x = node.x
            y = node.y
        }
    }

    radius: 8
    color: selected ? "#dce9fd" : "#ffffff"
    border.color: selected ? "#4285f4" : "#d5d5d5"
    border.width: selected ? 2 : 1

    // ---- 事件 ----
    signal nodeClicked()
    signal nodeMoved()          // 拖动松手：更新图并保存
    signal nodePreviewMoved()   // 拖动过程中实时位置变化（仅刷新连线）
    // 端口拖拽连线（坐标为画布坐标系）
    signal portPressed(string nodeId, real x, real y)
    signal portPositionChanged(string nodeId, real x, real y)
    signal portReleased(string nodeId, real x, real y)

    // 是否正在被用户拖动（仅拖动中才把位置写回 node，避免重建污染数据）
    property bool userDragging: false

    // 位置变化：拖动中实时同步 node 并请求画布重绘连线
    onXChanged: { if (root.userDragging) { root.syncPosition() } }
    onYChanged: { if (root.userDragging) { root.syncPosition() } }

    function syncPosition() {
        if (!root.node) { return }
        root.node.x = root.x
        root.node.y = root.y
        root.nodePreviewMoved()
    }

    // ---- 节点类型元信息 ----
    function iconOf(t) {
        const icons = { start: "🚀", open: "🌐", wait: "⏳", extract: "📦", paginate: "🔁", save: "💾" }
        return icons[t] || "❔"
    }
    function labelOf(t) {
        const labels = { start: "起始网址", open: "打开页面", wait: "等待元素", extract: "提取内容", paginate: "循环翻页", save: "保存数据" }
        return labels[t] || t
    }

    // ---- 图标 + 名称 ----
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 6

        Label { text: root.iconOf(root.node ? root.node.type : ""); font.pixelSize: 16 }
        Label {
            text: root.labelOf(root.node ? root.node.type : "")
            font.pixelSize: 13
            color: "#333333"
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }

    // ---- 输入端口（左侧） ----
    Rectangle {
        id: inPort
        x: -5
        y: root.height / 2 - 5
        width: 10
        height: 10
        radius: 5
        color: "#7cb342"
        border.color: "#5d8f2e"
    }

    // ---- 输出端口（右侧） ----
    Rectangle {
        id: outPort
        x: root.width - 5
        y: root.height / 2 - 5
        width: 10
        height: 10
        radius: 5
        color: "#4285f4"
        border.color: "#2b5fd9"
    }

    // ---- 卡片主体：拖动 + 选中 ----
    MouseArea {
        anchors.fill: parent
        drag.target: root

        onPressed: root.nodeClicked()
        onReleased: {/* 释放时由 drag.onActiveChanged 处理落位 */}

        // 注意：drag.target 拖动时，鼠标相对卡片坐标不变，positionChanged 不触发，
        // 因此连线跟随改由 onXChanged/onYChanged 驱动（见上方）

        drag.onActiveChanged: {
            if (drag.active) {
                root.userDragging = true
            } else {
                root.userDragging = false
                // 拖动结束：确保 node 位置已同步，并触发一次正式保存/撤销点
                if (root.node) {
                    root.node.x = root.x
                    root.node.y = root.y
                }
                root.nodeMoved()
            }
        }
    }

    // 把端口按钮的鼠标局部坐标映射为画布坐标
    function toCanvas(mouse) {
        if (!root.canvasRef) {
            return Qt.point(0, 0)
        }
        // 参考系必须是端口按钮本身（mouse.x/y 相对它），否则会有固定偏移
        const mapped = root.canvasRef.mapFromItem(outPortArea, mouse.x, mouse.y)
        return Qt.point(mapped.x, mapped.y)
    }

    // ---- 输出端口按压区：用于拖出连线 ----
    MouseArea {
        id: outPortArea
        anchors.centerIn: outPort
        width: 20
        height: 20

        // 以画布中的透明锚点为拖拽目标，确保鼠标拖出卡片后事件仍持续
        drag.target: root.canvasRef ? root.canvasRef.dragAnchor : null
        drag.threshold: 2

        onPressed: function(mouse) {
            const pt = root.toCanvas(mouse)
            root.portPressed(root.node ? root.node.id : "", pt.x, pt.y)
        }
        onPositionChanged: function(mouse) {
            const pt = root.toCanvas(mouse)
            root.portPositionChanged(root.node ? root.node.id : "", pt.x, pt.y)
        }
        onReleased: function(mouse) {
            const pt = root.toCanvas(mouse)
            root.portReleased(root.node ? root.node.id : "", pt.x, pt.y)
        }
    }
}