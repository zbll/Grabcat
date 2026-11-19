// ============================================================
// 可复用组件：CSS 选择器输入框 + 拾取按钮
// 点击右侧「拾取」，在页面上点选元素后，自动把生成的选择器回填到输入框
// 使用方通过 pickRequested 信号接入拾取逻辑
// ============================================================
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

RowLayout {
    id: root

    spacing: 4

    // 输入框内容（供外层读取/绑定）
    property alias text: selectorInput.text
    property alias placeholderText: selectorInput.placeholderText
    // 请求拾取：由外层绑定到具体拾取流程
    signal pickRequested()

    TextField {
        id: selectorInput
        Layout.fillWidth: true
        placeholderText: root.placeholderText
    }

    // 拾取按钮
    ToolButton {
        text: "🎯"
        font.pixelSize: 16
        onClicked: root.pickRequested()
    }
}