// ============================================================
// 主窗口（Qt Quick 界面）
// 当前为验证渲染链路的占位界面，可在此基础上扩展业务
// ============================================================
import QtQuick
import QtQuick.Controls

ApplicationWindow {
    id: root

    // 窗口基础属性
    width: 480
    height: 360
    visible: true
    title: qsTr("MyQtApp")

    // 居中占位文本，验证 QML 渲染与字体链路
    Label {
        anchors.centerIn: parent
        text: qsTr("Qt6 骨架已就绪 ✦ 窗口可正常渲染")
        font.pixelSize: 18
    }
}