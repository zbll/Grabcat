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

    // 鼠标悬停时的可点击提示（选中时同样是蓝色描边）
    property bool hovering: false

    radius: 8
    color: selected ? "#dce9fd" : "#ffffff"
    border.color: selected || root.hovering ? "#4285f4" : "#d5d5d5"
    border.width: selected || root.hovering ? 2 : 1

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
    // 手动拖动用状态：起始世界位置 + 起始鼠标场景坐标（绝对位移，缩放自动折算）
    property real dragStartX: 0
    property real dragStartY: 0
    property real dragSceneStartX: 0
    property real dragSceneStartY: 0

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
        id: cardMouse
        anchors.fill: parent
        hoverEnabled: true
        // 拖动目标改为画布的隐性锚点：只用于拖出卡片后保持事件稳定，
        // 卡片位置由 onPositionChanged 按缩放倍率换算（放大/缩小下仍精准跟手）
        drag.target: root.canvasRef ? root.canvasRef.dragAnchor : null
        drag.threshold: 4
        // 悬停显示可点击手指；拖动进行中切换为抓手
        cursorShape: cardMouse.drag.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor

        onEntered: if (!cardMouse.drag.active) root.hovering = true
        onExited: if (!cardMouse.drag.active) root.hovering = false

        onPressed: function(mouse) {
            // 若焦点在参数输入框，先把键盘焦点转回画布，
            // 避免文本编辑/输入法吞掉本次点击导致拖动不响应
            if (root.canvasRef) { root.canvasRef.forceActiveFocus() }
            // 记录按下时的起点（拖动全程以此为基准，保证跟手且无漂移）。
            // 用 mouse.x/y（相对本卡，必然可用），不用 sceneX（部分 qt 版本不存在）
            root.dragStartX = root.x
            root.dragStartY = root.y
            root.dragSceneStartX = mouse.x
            root.dragSceneStartY = mouse.y
            root.nodeClicked()
        }
        onPositionChanged: function(mouse) {
            // 拖动激活后：卡片世界位置 = 起点 + 鼠标相对卡片的位移。
            // 拖动中卡片位置每帧更新，mouse local 偏移监增量保持单调，拖动精准跟手。
            if (!root.userDragging || !root.canvasRef) { return }
            root.x = root.dragStartX + (mouse.x - root.dragSceneStartX)
            root.y = root.dragStartY + (mouse.y - root.dragSceneStartY)
        }
        onReleased: {/* 释放时由 drag.onActiveChanged 处理收尾 */}

        drag.onActiveChanged: {
            if (drag.active) {
                root.userDragging = true
            } else {
                root.userDragging = false
                // 拖动结束：恢复悬停判定（拖动中锁定过），并同步 node 位置
                root.hovering = cardMouse.containsMouse
                if (root.node) {
                    root.node.x = root.x
                    root.node.y = root.y
                }
                root.nodeMoved()
            }
        }

        // 悬停卡片时滚轮同样缩放（需 Ctrl/Cmd+滚轮，锚点为鼠标所在的世界坐标）
        onWheel: function(event) {
            const ctrlOrCmd = (event.modifiers & Qt.ControlModifier) || (event.modifiers & Qt.MetaModifier)
            if (!ctrlOrCmd || !root.canvasRef) { return }
            // 锚点取 MouseArea 的实时鼠标位置（不依赖 event.position，兼容不同 Qt 版本）
            root.canvasRef.zoomAtWorld(root.x + cardMouse.mouseX, root.y + cardMouse.mouseY, event.angleDelta.y > 0)
            event.accepted = true
        }
    }

    // 把端口按钮的鼠标局部坐标换算为世界坐标（连线/命中检测都在世界坐标系）。
    // 卡在画布内容坐标系内且无内部缩放，世界坐标 = 卡左上角 + 端口按钮局部坐标。
    function toCanvas(mouse) {
        if (!root.canvasRef) {
            return Qt.point(0, 0)
        }
        // 参考系必须是端口按钮本身（mouse.x/y 相对它），否则会有固定偏移
        return Qt.point(root.x + outPortArea.x + mouse.x, root.y + outPortArea.y + mouse.y)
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