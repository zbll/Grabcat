// ============================================================
// 抓喵 Grabcat —— 连线（矢量贝塞尔）
// 与卡片同在世界层：宽度/坐标是世界单位，随视图变换同步缩放/平移，
// 因此缩放时与卡片端口严格对齐（避免 "线卡分家"），也支撑超大世界。
// ============================================================
import QtQuick
import QtQuick.Shapes

Shape {
    id: root

    // 占位尺寸足够大即可（Shape 为矢量，不占纹理；内部按世界坐标绘制）
    width: 20000
    height: 20000

    // 两端的世界坐标（与卡片端口一致）
    property real p1x: 0
    property real p1y: 0
    property real p2x: 0
    property real p2y: 0
    // 样式状态
    property bool highlighted: false   // 选中
    property bool hovered: false       // 悬停
    property bool dashed: false        // 拖线中的虚线

    ShapePath {
        strokeWidth: root.hovered ? 5 : (root.highlighted ? 3 : 2)
        strokeColor: root.hovered ? "#7db2f5" : (root.highlighted ? "#4285f4" : "#b0b0b0")
        fillColor: "transparent"
        startX: root.p1x
        startY: root.p1y
        strokeStyle: root.dashed ? ShapePath.DashLine : ShapePath.SolidLine
        dashPattern: root.dashed ? [ 6, 4 ] : [ 1, 0 ]

        // 与原 Canvas 相同的三次贝塞尔控制点
        PathCubic {
            control1X: root.p1x + Math.abs(root.p2x - root.p1x) * 0.5
            control1Y: root.p1y
            control2X: root.p2x - Math.abs(root.p2x - root.p1x) * 0.5
            control2Y: root.p2y
            x: root.p2x
            y: root.p2y
        }
    }
}