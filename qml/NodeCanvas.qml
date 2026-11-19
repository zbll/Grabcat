// ============================================================
// 抓喵 Grabcat —— 工作流画布
// 节点式工作流画布：
//   - 从左侧卡片栏拖放到画布生成节点（自研幽灵拖拽）
//   - 节点卡片动态创建（增量管理，增删不影响其他卡片位置）
//   - 从输出端口拖到输入端口建立连线（贝塞尔曲线）
//   - 数据：nodes[{id,type,x,y,params}] + edges[{id,from,to}]
// ============================================================
import QtQuick
import QtQuick.Controls

Item {
    id: root

    // ---- 图数据（与外部共享同一数组对象） ----
    property var nodes: []       // 节点数组
    property var edges: []       // 连线数组
    // 当前选中节点 id
    property string selectedNodeId: ""
    // 拖线状态（内部）
    property string tempFromId: ""
    property real tempX: 0
    property real tempY: 0
    // 节点id → 卡片实例 的映射（仅运行时用，不参与序列化）
    property var cardIndex: ({})
    // 拖线刷新用的强制重绘计数器（数值变化触发 Canvas 重绘）
    property int paintTick: 0

    // 计数器变化时强制重绘画布
    onPaintTickChanged: lineCanvas.requestPaint()

    // ---- 信号 ----
    signal graphEdited()                 // 图结构/位置变更，通知持久化
    signal selectedNodeChanged(string nodeId)

    // 卡片规格（与 NodeCard 保持一致）
    readonly property int cardWidth: 150
    readonly property int cardHeight: 56

    // 选中变化 → 通知外层刷新参数面板
    onSelectedNodeIdChanged: root.selectedNodeChanged(root.selectedNodeId)

    // 外部整体更新 nodes（如加载项目）→ 完全重建卡片
    onNodesChanged: Qt.callLater(root.rebuildCards)

    // 拖线用的隐性锚点：作为端口 MouseArea 的 drag.target，
    // 保证鼠标拖出卡片后事件仍持续（Qt 拖拽期间 grab 稳定）
    property Item dragAnchor: dragAnchorItem

    Item {
        id: dragAnchorItem
        width: 1
        height: 1
        opacity: 0
        z: -10
    }

    // ---- 画布背景 ----
    Rectangle {
        anchors.fill: parent
        color: "#f7f7f4"
    }

    // 背景点击 = 取消选中
    MouseArea {
        anchors.fill: parent
        z: -1
        onPressed: root.selectedNodeId = ""
    }

    // ---- 连线层（Canvas 贝塞尔） ----
    Canvas {
        id: lineCanvas
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative

        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)

            for (let i = 0; i < root.edges.length; i++) {
                const e = root.edges[i]
                const from = root.findNode(e.from)
                const to = root.findNode(e.to)
                if (from && to) {
                    root.drawEdge(ctx, root.portPos(from, "out"), root.portPos(to, "in"), false)
                }
            }
            if (root.tempFromId) {
                const fnode = root.findNode(root.tempFromId)
                if (fnode) {
                    root.drawEdge(ctx, root.portPos(fnode, "out"), Qt.point(root.tempX, root.tempY), true)
                }
            }
        }
    }

    // 贝塞尔描边供 Canvas 调用
    function drawEdge(ctx, p1, p2, dashed) {
        const ctrlX = Math.abs(p2.x - p1.x) * 0.5
        ctx.beginPath()
        ctx.moveTo(p1.x, p1.y)
        ctx.bezierCurveTo(p1.x + ctrlX, p1.y, p2.x - ctrlX, p2.y, p2.x, p2.y)
        ctx.lineWidth = dashed ? 2 : 2
        ctx.strokeStyle = dashed ? "#8aa7e0" : "#b0b0b0"
        ctx.setLineDash(dashed ? [6, 4] : [])
        ctx.stroke()
        ctx.setLineDash([])
    }

    // ---- 节点承载层（动态创建 NodeCard） ----
    Item {
        id: nodeLayer
        anchors.fill: parent
    }

    Component {
        id: nodeCardComp
        NodeCard { }
    }

    // ============================================
    // 节点卡片生命周期管理（增量：旧卡不重建）
    // ============================================

    // 为节点创建一张卡片并接好事件
    function createCardFor(node) {
        if (!nodeLayer) { return null }
        const card = nodeCardComp.createObject(nodeLayer, { node: node, canvasRef: root })
        card.nodeClicked.connect(function() {
            root.selectedNodeId = node.id
        })
        card.nodeMoved.connect(function() {
            root.graphEdited()
            lineCanvas.requestPaint()
        })
        // 移动过程中位置实时变化：强制触发连线重绘（走 paintTick 数值绑定）
        card.nodePreviewMoved.connect(function() {
            root.paintTick++
        })
        card.portPressed.connect(function(nodeId, x, y) {
            root.startTempEdge(nodeId, x, y)
        })
        card.portPositionChanged.connect(function(nodeId, x, y) {
            root.updateTemp(x, y)
        })
        card.portReleased.connect(function(nodeId, x, y) {
            root.endTempEdge(nodeId, x, y)
        })
        // 记录到运行时索引（不写入 node，避免保存时序列化 QML Item 导致循环引用）
        root.cardIndex[node.id] = card
        return card
    }

    // 销毁所有卡片（重载时）
    function destroyAllCards() {
        const ids = Object.keys(root.cardIndex)
        for (let i = 0; i < ids.length; i++) {
            const card = root.cardIndex[ids[i]]
            if (card) { card.destroy() }
            delete root.cardIndex[ids[i]]
        }
    }

    // 按当前 nodes 数组全量重建卡片（仅加载/清空时调用）
    function rebuildCards() {
        root.destroyAllCards()
        for (let i = 0; i < root.nodes.length; i++) {
            root.createCardFor(root.nodes[i])
        }
    }

    // ---- 布局位置辅助 ----

    // 按 id 查节点
    function findNode(nodeId) {
        for (let i = 0; i < root.nodes.length; i++) {
            if (root.nodes[i].id === nodeId) {
                return root.nodes[i]
            }
        }
        return null
    }

    // 端口位置（画布坐标）：优先读卡片实例的实时 x/y（拖动中即为最新值）
    function portPos(node, side) {
        const card = root.cardIndex[node.id]
        const cx = card ? card.x : node.x
        const cy = card ? card.y : node.y
        if (side === "out") {
            return Qt.point(cx + root.cardWidth, cy + root.cardHeight / 2)
        }
        return Qt.point(cx, cy + root.cardHeight / 2)
    }

    // 某种类型的默认参数
    function defaultParamsFor(nodeType) {
        switch (nodeType) {
        case "start":    return { urls: "" }
        case "open":     return {}
        case "wait":     return { selector: "", timeoutMs: 8000 }
        case "extract":  return { fields: [ { name: "", selector: "" } ] }
        case "paginate": return { nextSelector: "", maxPages: 3 }
        case "save":     return {}
        }
        return {}
    }

    // 在画布 (x,y) 处新增节点（居中放置，增量创建卡片）
    function addNode(nodeType, x, y) {
        const newNode = {
            id: "n" + Date.now() + "_" + Math.floor(Math.random() * 10000),
            type: nodeType,
            x: Math.max(0, x - root.cardWidth / 2),
            y: Math.max(0, y - root.cardHeight / 2),
            params: root.defaultParamsFor(nodeType)
        }
        root.nodes.push(newNode)
        root.createCardFor(newNode)
        root.selectedNodeId = newNode.id
        root.graphEdited()
    }

    // ---- 连线拖拽 ----

    function startTempEdge(fromId, x, y) {
        if (!fromId) { return }
        root.tempFromId = fromId
        root.tempX = x
        root.tempY = y
        lineCanvas.requestPaint()
    }

    function updateTemp(x, y) {
        root.tempX = x
        root.tempY = y
        lineCanvas.requestPaint()
    }

    function endTempEdge(fromId, x, y) {
        let target = null
        for (let i = 0; i < root.nodes.length; i++) {
            const n = root.nodes[i]
            if (n.id === root.tempFromId) { continue }
            const inPos = root.portPos(n, "in")
            if (Math.hypot(x - inPos.x, y - inPos.y) < 40) {
                target = n
                break
            }
        }
        if (target) {
            const dup = root.edges.some(e => e.from === root.tempFromId && e.to === target.id)
            if (!dup) {
                root.edges.push({
                    id: "e" + Date.now() + "_" + Math.floor(Math.random() * 10000),
                    from: root.tempFromId,
                    to: target.id
                })
            }
        }
        root.tempFromId = ""
        root.graphEdited()
        lineCanvas.requestPaint()
    }

    // ---- 删除选中节点（连同其连线） ----
    function deleteSelected() {
        const id = root.selectedNodeId
        if (!id) { return }
        const idx = root.nodes.findIndex(n => n.id === id)
        if (idx >= 0) {
            const card = root.cardIndex[id]
            if (card) { card.destroy() }
            delete root.cardIndex[id]
            root.nodes.splice(idx, 1)
        }
        for (let i = root.edges.length - 1; i >= 0; i--) {
            if (root.edges[i].from === id || root.edges[i].to === id) {
                root.edges.splice(i, 1)
            }
        }
        root.selectedNodeId = ""
        root.graphEdited()
        lineCanvas.requestPaint()
    }

    // ---- 清空整个画布 ----
    function clearGraph() {
        root.destroyAllCards()
        root.nodes.length = 0
        root.edges.length = 0
        root.selectedNodeId = ""
        root.graphEdited()
        lineCanvas.requestPaint()
    }
}