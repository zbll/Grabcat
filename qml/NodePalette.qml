// ============================================================
// 抓喵 Grabcat —— 左侧卡片栏（拖拽源）
// 用 MouseArea.drag.target 保证拖拽事件稳定；卡片采用手动
// 绝对定位（不用布局器，避免布局把卡片拉回原位）。
// 拖动过程：卡片跟随鼠标移动（Qt 自动），同时在 WorkbenchPage
// 显示幽灵卡；松手后卡片弹回原位并在画布生成节点（"复制"效果）。
// 坐标全部走 mapToGlobal，保证 WorkbenchPage 层坐标一致。
// ============================================================
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    Layout.preferredWidth: 92
    Layout.fillHeight: true

    // ---- 拖拽事件（坐标为屏幕全局坐标） ----
    signal dragCardStart(string nodeType, int gx, int gy)
    signal dragCardMove(int gx, int gy)
    signal dragCardEnd(string nodeType, int gx, int gy)

    // 类型注册表（与画布、节点卡片保持一致）
    property var nodeTypes: [
        { type: "start",    label: "起始网址", icon: "🚀" },
        { type: "open",     label: "打开页面", icon: "🌐" },
        { type: "wait",     label: "等待元素", icon: "⏳" },
        { type: "extract",  label: "提取内容", icon: "📦" },
        { type: "paginate", label: "循环翻页", icon: "🔁" },
        { type: "save",     label: "保存数据", icon: "💾" }
    ]

    // 背景
    Rectangle {
        anchors.fill: parent
        color: "#f1f1f1"
        border.color: "#e0e0e0"
    }

    // 标题
    Label {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 8
        text: qsTr("卡片")
        font.bold: true
        color: "#666666"
    }

    // 卡片（手动绝对定位：y = 标题区 + 每张卡间距）
    Repeater {
        model: root.nodeTypes

        delegate: Rectangle {
            id: card

            property string nodeType: modelData.type
            property real homeX: 6
            property real homeY: 34 + index * 70

            width: root.width - 12
            height: 64
            x: homeX
            y: homeY
            radius: 6
            color: "#ffffff"
            border.color: "#d8d8d8"
            z: card.dragging ? 10 : 1   // 拖动时置顶

            property bool dragging: false

            MouseArea {
                id: dragArea
                anchors.fill: parent
                drag.target: parent
                drag.threshold: 4

                onPressed: function(mouse) {
                    card.dragging = true
                    card.z = 10
                    const g = card.mapToGlobal(mouse.x, mouse.y)
                    root.dragCardStart(card.nodeType, g.x, g.y)
                }
                onPositionChanged: function(mouse) {
                    const g = card.mapToGlobal(mouse.x, mouse.y)
                    root.dragCardMove(g.x, g.y)
                }
                onReleased: function(mouse) {
                    const g = card.mapToGlobal(mouse.x, mouse.y)
                    endDrag(g.x, g.y)
                }
                onCanceled: function() {
                    // 事件被取消也结束拖拽（恢复到原位，不建卡）
                    endDrag(card.x + card.width / 2, card.y + card.height / 2)
                }

                // 拖拽结束：卡片弹回原位 + 上报位置
                function endDrag(gx, gy) {
                    card.dragging = false
                    card.z = 1
                    card.x = card.homeX
                    card.y = card.homeY
                    root.dragCardEnd(card.nodeType, gx, gy)
                }
            }

            Column {
                anchors.centerIn: parent
                spacing: 2

                Label {
                    text: modelData.icon
                    font.pixelSize: 18
                    anchors.horizontalCenter: parent.horizontalCenter
                }
                Label {
                    text: modelData.label
                    font.pixelSize: 11
                    color: "#555555"
                    anchors.horizontalCenter: parent.horizontalCenter
                }
            }
        }
    }
}