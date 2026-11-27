// ============================================================
// 抓喵 Grabcat —— 工作流画布
// 节点式工作流画布：
//   - 从左侧卡片栏拖放到画布生成节点（自研幽灵拖拽）
//   - 节点卡片动态创建（增量管理，增删不影响其他卡片位置）
//   - 从输出端口拖到输入端口建立连线（贝塞尔曲线）
//   - 空白拖拽平移、滚轮缩放（世界层容器动画，节点坐标=世界坐标不随视图变）
//   - 数据：nodes[{id,type,x,y,params}] + edges[{id,from,to}]
// ============================================================
import QtQuick
import QtQuick.Controls

Item {
    id: root
    clip: true   // 平移/缩放下内容不溢出画布

    // ---- 图数据（与外部共享同一数组对象） ----
    property var nodes: []       // 节点数组
    property var edges: []       // 连线数组
    // 当前选中节点 / 选中连线 id（互斥）
    property string selectedNodeId: ""
    property string selectedEdgeId: ""
    // 鼠标悬停命中的连线 id（用于画布高亮提示可点击区域）
    property string hoverEdgeId: ""
    // 拖线状态（内部）
    property string tempFromId: ""
    property string tempTargetId: ""   // 吸附的目标节点
    property real tempX: 0
    property real tempY: 0
    // 节点id → 卡片实例 的映射（仅运行时用，不参与序列化）
    property var cardIndex: ({})
    // 拖线刷新用的强制重绘计数器（数值变化触发 Canvas 重绘）
    property int paintTick: 0
    // 是否正在拖动卡片（拖动中抑制连线悬停检测，避免移动过程的误高亮/闪烁）
    property bool isDraggingCard: false
    // 空格平移模式：按住空格时拖拽画布平移（对齐常见画布软件的交互习惯）
    property bool spacePressed: false

    focus: true   // 接收按键事件（空格平移开关）
    Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Space) {
            root.spacePressed = true
            event.accepted = true
        }
    }
    Keys.onReleased: function(event) {
        if (event.key === Qt.Key_Space) {
            root.spacePressed = false
            event.accepted = true
        }
    }
    onActiveFocusChanged: if (!activeFocus) root.spacePressed = false

    // ---- 画布视图变换：平移量 + 缩放倍率（仅显示态，不持久化） ----
    property real viewPanX: 0
    property real viewPanY: 0
    property real viewZoom: 1
    readonly property real minZoom: 0.25
    readonly property real maxZoom: 3

    // 计数器变化时强制重绘画布（临时线层）
    onPaintTickChanged: tempCanvas.requestPaint()
    // 平移/缩放变化时，网格与临时线层重绘
    onViewPanXChanged: { gridCanvas.requestPaint(); tempCanvas.requestPaint() }
    onViewPanYChanged: { gridCanvas.requestPaint(); tempCanvas.requestPaint() }
    onViewZoomChanged: { gridCanvas.requestPaint(); tempCanvas.requestPaint() }

    // ---- 信号 ----
    signal graphEdited()                 // 图结构/位置变更，通知持久化
    signal selectedNodeChanged(string nodeId)

    // 卡片规格（与 NodeCard 保持一致）
    readonly property int cardWidth: 150
    readonly property int cardHeight: 56

    // 选中变化 → 通知外层刷新参数面板
    onSelectedNodeIdChanged: root.selectedNodeChanged(root.selectedNodeId)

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

    // 画布平移用的隐形锚点：位于 canvas 层（不随 worldLayer 移动），
    // 由 Qt 原生 drag 驱动，位移为场景绝对位移，避免鼠标坐标受平移自身的反馈引起振荡
    Item {
        id: panAnchorItem
        width: 1
        height: 1
        opacity: 0
        z: -5
    }

    // 拖动卡片时的连线位置/样式刷新节流：拖动期间每 12ms 同步一次矢量连线（限频不推迟），松手停止
    Timer {
        id: dragRepaintTimer
        interval: 12
        repeat: true
        onTriggered: root.updateAllEdges()
    }

    // ---- 画布背景 ----
    Rectangle {
        anchors.fill: parent
        color: "#f7f7f4"
    }

    // ---- 网格层（视口对齐，不随世界层移动）----
    // 按全局平移/缩放把世界网格画到整个视口：网格始终铺满画布、没有边界
    Canvas {
        id: gridCanvas
        anchors.fill: parent

        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)

            const GRID = 25
            const span = GRID * root.viewZoom
            // 缩得过小时不画网格，避免糊成一团
            if (span < 6) { return }

            const startKX = Math.floor(-root.viewPanX / span)
            const endKX = Math.ceil((width - root.viewPanX) / span)
            const startKY = Math.floor(-root.viewPanY / span)
            const endKY = Math.ceil((height - root.viewPanY) / span)

            ctx.strokeStyle = "rgba(0,0,0,0.06)"
            ctx.lineWidth = 1
            ctx.beginPath()
            for (let k = startKX; k <= endKX; k++) {
                const x = k * span + root.viewPanX
                ctx.moveTo(x + 0.5, 0)
                ctx.lineTo(x + 0.5, height)
            }
            for (let k = startKY; k <= endKY; k++) {
                const y = k * span + root.viewPanY
                ctx.moveTo(0, y + 0.5)
                ctx.lineTo(width, y + 0.5)
            }
            ctx.stroke()
        }
    }

    // ---- 画布交互层（视口）：悬停/点击连线、空格平移、滚轮缩放 ----
    // 鼠标坐标在本层为画布坐标；连线命中/吸附统一转世界坐标比较（线与卡同在世界层）。
    MouseArea {
        id: lineMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.hoverEdgeId
                    ? Qt.PointingHandCursor
                    : (root.spacePressed
                        ? Qt.ClosedHandCursor
                        : (lineMouse.panActive ? Qt.ClosedHandCursor : Qt.ArrowCursor))

        // 空白拖拽平移（pan）：按下记录，拖动超额由原生 drag 驱动外部绝对锚点（无反馈振荡）
        property bool panActive: false
        property real panAnchorStartX: 0
        property real panAnchorStartY: 0
        property real panStartX: 0
        property real panStartY: 0

        drag.target: panAnchorItem
        drag.threshold: 4
        drag.onActiveChanged: function() {
            if (!drag.active) { panActive = false }
        }

        onPressed: function(mouse) {
            // 点击画布空白：让文本输入框失焦，避免编辑态拦截后续拖拽
            root.forceActiveFocus()
            root.selectedNodeId = ""
            panAnchorStartX = panAnchorItem.x
            panAnchorStartY = panAnchorItem.y
            panStartX = root.viewPanX
            panStartY = root.viewPanY
            panActive = false
        }
        onPositionChanged: function(mouse) {
            // 悬停命中连线高亮（画布坐标与矢量线视觉位置一致）
            if (!panActive && !root.isDraggingCard) {
                const hit = root.trySelectEdge(mouse.x, mouse.y)
                if (hit !== root.hoverEdgeId) {
                    root.hoverEdgeId = hit
                    root.updateAllEdges()
                }
            }
            // 空格 + 原生拖动激活 → 平移。位移取自场景层锚点（绝对，无反馈）
            if (lineMouse.drag.active && root.spacePressed) {
                if (!panActive) {
                    panActive = true
                    if (root.hoverEdgeId) {
                        root.hoverEdgeId = ""
                        root.updateAllEdges()
                    }
                }
                root.viewPanX = panStartX + (panAnchorItem.x - panAnchorStartX)
                root.viewPanY = panStartY + (panAnchorItem.y - panAnchorStartY)
            }
        }
        onReleased: function() { panActive = false }
        onCanceled: function() { panActive = false }
        onExited: function() {
            if (root.isDraggingCard) { return }   // 拖动卡片期间不清除悬停，避免闪烁
            if (root.hoverEdgeId) {
                root.hoverEdgeId = ""
                root.updateAllEdges()
            }
        }
        onClicked: function(mouse) {
            if (panActive) { return }   // 拖拽平移不算点击
            const hit = root.trySelectEdge(mouse.x, mouse.y)
            if (hit) {
                root.selectedEdgeId = hit
            } else {
                root.selectedEdgeId = ""
            }
            root.updateAllEdges()
        }
        // 缩放：需按住 Ctrl（Windows/Linux）或 Cmd（macOS）再滚轮，普通滚轮不缩放
        onWheel: function(event) {
            const ctrlOrCmd = (event.modifiers & Qt.ControlModifier) || (event.modifiers & Qt.MetaModifier)
            if (!ctrlOrCmd) { return }
            // 锚点=鼠标画布坐标（本层无变换，local 即画布坐标，实测中心保持）
            root.zoomAtCanvas(lineMouse.mouseX, lineMouse.mouseY, event.angleDelta.y > 0)
            event.accepted = true
        }
    }

    // ---- 世界层（可平移缩放）：卡片与矢量连线都在此坐标系内，节点坐标即世界坐标 ----
    // 矢量连线（Shape）与卡片共享同一视图变换，缩放时严格对齐端口；世界范围无纹理限制
    Item {
        id: worldLayer
        x: root.viewPanX
        y: root.viewPanY
        scale: root.viewZoom
        width: root.width
        height: root.height

        // ---- 节点承载层（动态创建 NodeCard，坐标为世界坐标） ----
        Item {
            id: nodeLayer
            anchors.fill: parent
        }
    }

    // ---- 临时线层（拖线虚线 + 吸附圆环），视口对齐，随平移/缩放换算 ----
    Canvas {
        id: tempCanvas
        anchors.fill: parent
        z: 10   // 盖在卡片之上，便于显示吸附圆环

        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)

            // 拖线中的虚线（世界坐标转画布）
            if (root.tempFromId) {
                const fnode = root.findNode(root.tempFromId)
                if (fnode) {
                    const p1w = root.portPos(fnode, "out")
                    const p1 = root.worldToCanvas(p1w.x, p1w.y)
                    const p2 = root.worldToCanvas(root.tempX, root.tempY)
                    root.drawTempEdge(ctx, p1, p2)
                }
            }
            // 吸附指示圆环
            if (root.tempTargetId) {
                const tnode = root.findNode(root.tempTargetId)
                if (tnode) {
                    const tpw = root.portPos(tnode, "in")
                    const tp = root.worldToCanvas(tpw.x, tpw.y)
                    ctx.beginPath()
                    ctx.arc(tp.x, tp.y, 10, 0, Math.PI * 2)
                    ctx.lineWidth = 2
                    ctx.strokeStyle = "#43a047"
                    ctx.stroke()
                }
            }
        }
    }

    Component {
        id: nodeCardComp
        NodeCard { }
    }

    Component {
        id: edgeComp
        EdgeLine { }
    }

    // ---- 临时拖线描边（仅拖线虚线用；网格/正式连线由矢量 EdgeLine 承担）----
    function drawTempEdge(ctx, p1, p2) {
        const ctrlX = Math.abs(p2.x - p1.x) * 0.5
        ctx.beginPath()
        ctx.moveTo(p1.x, p1.y)
        ctx.bezierCurveTo(p1.x + ctrlX, p1.y, p2.x - ctrlX, p2.y, p2.x, p2.y)
        ctx.lineWidth = 2
        ctx.strokeStyle = "#8aa7e0"
        ctx.setLineDash([6, 4])
        ctx.stroke()
        ctx.setLineDash([])
    }

    // ============================================
    // 节点卡片生命周期管理（增量：旧卡不重建）
    // ============================================

    // 为节点创建一张卡片并接好事件
    function createCardFor(node) {
        if (!nodeLayer) { return null }
        // 注意:Component.createObject 的初始属性会把 JS 节点对象拷贝成内部副本，
        // 导致卡片持有的 node 与 nodes[] 里的原对象不是同一引用，拖动/参数写道副本上保存不进画布数据。
        // 因此创建时不传 node，创建后显式赋回真实引用并一次性定位（不受 userDragging 干扰）。
        const card = nodeCardComp.createObject(nodeLayer, { canvasRef: root })
        card.node = node
        card.x = node.x
        card.y = node.y
        card.nodeClicked.connect(function() {
            // 选中卡片即取消连线选中；必须触发重绘，否则上一根高亮连线残留
            root.selectedEdgeId = ""
            root.selectedNodeId = node.id
            root.paintTick++
        })
        card.nodeMoved.connect(function() {
            root.isDraggingCard = false
            root.graphEdited()
            dragRepaintTimer.stop()
            root.updateAllEdges()   // 松手补一次最终位置/样式同步
        })
        // 移动过程中位置实时变化：启动周期同步（不重启延后），并立即刷新一次
        card.nodePreviewMoved.connect(function() {
            root.isDraggingCard = true
            if (!dragRepaintTimer.running) { dragRepaintTimer.start() }
            root.updateAllEdges()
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

    // 按当前 nodes 数组全量重建卡片（仅加载/撤销/清空时调用）
    function rebuildCards() {
        root.destroyAllCards()
        for (let i = 0; i < root.nodes.length; i++) {
            root.createCardFor(root.nodes[i])
        }
    }

    // 由外层设置整图数据并重建（加载 / 撤销 / 重做时显式调用，不依赖绑定）。
    // 深拷贝入参：画布始终持有独立副本，避免后续编辑污染传入的历史快照/加载源。
    function setGraphState(nodesArr, edgesArr) {
        root.nodes = nodesArr ? JSON.parse(JSON.stringify(nodesArr)) : []
        root.edges = edgesArr ? JSON.parse(JSON.stringify(edgesArr)) : []
        root.selectedNodeId = ""
        root.selectedEdgeId = ""
        root.rebuildCards()
        root.rebuildEdgeShapes()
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

    // 端口位置（世界坐标）：优先读卡片实例的实时 x/y（拖动中即为最新值）。
    // 矢量连线与卡片同在世界层，坐标一致，缩放时严格对齐。
    function portPos(node, side) {
        const card = root.cardIndex[node.id]
        const cx = card ? card.x : node.x
        const cy = card ? card.y : node.y
        if (side === "out") {
            return Qt.point(cx + root.cardWidth, cy + root.cardHeight / 2)
        }
        return Qt.point(cx, cy + root.cardHeight / 2)
    }

    // ---- 矢量连线管理 ----
    // 每条边对应一个 EdgeLine（Shape），放在世界层；拖动/增删/样式变化时同步
    property var edgeShapes: ({})

    function createEdgeShape(edge) {
        const s = edgeComp.createObject(nodeLayer, {})
        root.edgeShapes[edge.id] = s
        root.updateEdgeShape(edge, s)
        return s
    }

    function updateEdgeShape(edge, s) {
        const from = root.findNode(edge.from)
        const to = root.findNode(edge.to)
        if (!from || !to) { return }
        const p1 = root.portPos(from, "out")
        const p2 = root.portPos(to, "in")
        s.p1x = p1.x
        s.p1y = p1.y
        s.p2x = p2.x
        s.p2y = p2.y
        s.highlighted = (edge.id === root.selectedEdgeId)
        s.hovered = (edge.id === root.hoverEdgeId)
    }

    function updateAllEdges() {
        for (let i = 0; i < root.edges.length; i++) {
            const s = root.edgeShapes[root.edges[i].id]
            if (s) { root.updateEdgeShape(root.edges[i], s) }
        }
    }

    function rebuildEdgeShapes() {
        const ids = Object.keys(root.edgeShapes)
        for (let i = 0; i < ids.length; i++) {
            const s = root.edgeShapes[ids[i]]
            if (s) { s.destroy() }
        }
        root.edgeShapes = ({})
        for (let i = 0; i < root.edges.length; i++) {
            root.createEdgeShape(root.edges[i])
        }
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

    // 在画布 (x,y) 处新增节点（参数为画布像素坐标，内部换算成世界坐标；居中放置）
    function addNode(nodeType, x, y) {
        const w = root.canvasToWorld(x, y)
        const newNode = {
            id: "n" + Date.now() + "_" + Math.floor(Math.random() * 10000),
            type: nodeType,
            x: Math.max(0, w.x - root.cardWidth / 2),
            y: Math.max(0, w.y - root.cardHeight / 2),
            params: root.defaultParamsFor(nodeType)
        }
        root.nodes.push(newNode)
        root.createCardFor(newNode)
        root.selectedNodeId = newNode.id
        root.graphEdited()
    }

    // ---- 视图变换 ----

    // 画布像素坐标 与 世界坐标 互转（显式公式，不依赖 mapFromItem 的实现细节）
    function canvasToWorld(cx, cy) {
        return Qt.point((cx - root.viewPanX) / root.viewZoom, (cy - root.viewPanY) / root.viewZoom)
    }
    function worldToCanvas(wx, wy) {
        return Qt.point(wx * root.viewZoom + root.viewPanX, wy * root.viewZoom + root.viewPanY)
    }

    // 以画布像素坐标 (cx,cy) 为锚点缩放（保持该点对应的世界内容在屏幕上不动）
    function zoomAtCanvas(cx, cy, zoomIn) {
        const factor = zoomIn ? 1.2 : (1 / 1.2)
        const oldZ = root.viewZoom
        let newZ = oldZ * factor
        newZ = Math.min(root.maxZoom, Math.max(root.minZoom, newZ))
        if (newZ === oldZ) { return }
        // 世界点 W 在缩放前后保持屏幕位置不变:cx = W*旧Z + 旧pan
        const wx = (cx - root.viewPanX) / oldZ
        const wy = (cy - root.viewPanY) / oldZ
        root.viewPanX = cx - wx * newZ
        root.viewPanY = cy - wy * newZ
        root.viewZoom = newZ
        root.paintTick++
    }

    // 以世界坐标 (wx,wy) 为锚点缩放
    function zoomAtWorld(wx, wy, zoomIn) {
        const c = root.worldToCanvas(wx, wy)
        root.zoomAtCanvas(c.x, c.y, zoomIn)
    }

    // ---- 连线拖拽 ----

    function startTempEdge(fromId, x, y) {
        if (!fromId) { return }
        root.tempFromId = fromId
        root.tempTargetId = ""
        root.tempX = x
        root.tempY = y
        tempCanvas.requestPaint()
    }

    // 拖线过程中：靠近输入端口时吸附线头到端口（磁吸效果）。
    // 均为世界坐标；吸附半径按缩放换算，保证屏幕上的可吸附范围恒定。
    function updateTemp(x, y) {
        let snapId = ""
        let snapPos = Qt.point(x, y)
        let bestDist = 99999
        const snapDist = 40 / root.viewZoom

        for (let i = 0; i < root.nodes.length; i++) {
            const n = root.nodes[i]
            if (n.id === root.tempFromId) { continue }
            const inPos = root.portPos(n, "in")
            const d = Math.hypot(x - inPos.x, y - inPos.y)
            if (d < snapDist && d < bestDist) {
                bestDist = d
                snapId = n.id
                snapPos = inPos
            }
        }
        root.tempTargetId = snapId
        root.tempX = snapPos.x
        root.tempY = snapPos.y
        root.paintTick++   // 触发临时线层重绘（含吸附圆环）
    }

    function endTempEdge(fromId, x, y) {
        // 优先使用吸附目标；无吸附回退为近距检测
        const snapDist = 40 / root.viewZoom
        let target = root.tempTargetId ? root.findNode(root.tempTargetId) : null
        if (!target) {
            for (let i = 0; i < root.nodes.length; i++) {
                const n = root.nodes[i]
                if (n.id === root.tempFromId) { continue }
                const inPos = root.portPos(n, "in")
                if (Math.hypot(x - inPos.x, y - inPos.y) < snapDist) {
                    target = n
                    break
                }
            }
        }
        if (target) {
            const dup = root.edges.some(e => e.from === root.tempFromId && e.to === target.id)
            if (!dup) {
                const newEdge = {
                    id: "e" + Date.now() + "_" + Math.floor(Math.random() * 10000),
                    from: root.tempFromId,
                    to: target.id
                }
                root.edges.push(newEdge)
                root.createEdgeShape(newEdge)
            }
        }
        root.tempFromId = ""
        root.tempTargetId = ""
        root.tempX = 0
        root.tempY = 0
        tempCanvas.requestPaint()
        root.graphEdited()
    }

    // 点击/悬停命中判定：返回命中的连线 id，未命中返回空。
    // 入参为画布坐标（鼠标），内部将端口世界坐标换算到画布再比较，
    // 与矢量线的视觉位置严格一致；命中阈值即屏幕像素，缩放后可点击范围恒定。
    function trySelectEdge(px, py) {
        const hitDist = 8
        for (let i = 0; i < root.edges.length; i++) {
            const e = root.edges[i]
            const from = root.findNode(e.from)
            const to = root.findNode(e.to)
            if (!from || !to) { continue }
            const p1w = root.portPos(from, "out")
            const p2w = root.portPos(to, "in")
            const p1 = root.worldToCanvas(p1w.x, p1w.y)
            const p2 = root.worldToCanvas(p2w.x, p2w.y)
            const ctrlX = Math.abs(p2.x - p1.x) * 0.5
            const c1 = Qt.point(p1.x + ctrlX, p1.y)
            const c2 = Qt.point(p2.x - ctrlX, p2.y)
            if (root.distToBezier(px, py, p1, c1, c2, p2) < hitDist) {
                return e.id
            }
        }
        return ""
    }

    // 点到三次贝塞尔曲线最近距离（分段直线逼近；96 段保证缩放后命中稳定）
    function distToBezier(px, py, p0, c0, c1, p1) {
        let best = 99999
        let prev = p0
        const steps = 96
        for (let i = 1; i <= steps; i++) {
            const t = i / steps
            const mt = 1 - t
            const x = mt * mt * mt * p0.x + 3 * mt * mt * t * c0.x + 3 * mt * t * t * c1.x + t * t * t * p1.x
            const y = mt * mt * mt * p0.y + 3 * mt * mt * t * c0.y + 3 * mt * t * t * c1.y + t * t * t * p1.y
            const d = root.distToSegment(px, py, prev.x, prev.y, x, y)
            if (d < best) { best = d }
            prev = Qt.point(x, y)
        }
        return best
    }

    // 点到线段距离
    function distToSegment(px, py, x1, y1, x2, y2) {
        const dx = x2 - x1
        const dy = y2 - y1
        const len2 = dx * dx + dy * dy
        if (len2 === 0) { return Math.hypot(px - x1, py - y1) }
        let t = ((px - x1) * dx + (py - y1) * dy) / len2
        t = Math.max(0, Math.min(1, t))
        const cx = x1 + t * dx
        const cy = y1 + t * dy
        return Math.hypot(px - cx, py - cy)
    }

    // ---- 删除选中项（连线优先；否则删选中卡片） ----
    function deleteSelected() {
        // 删除选中连线
        if (root.selectedEdgeId) {
            const eid = root.selectedEdgeId
            root.selectedEdgeId = ""
            for (let i = root.edges.length - 1; i >= 0; i--) {
                if (root.edges[i].id === eid) {
                    const s = root.edgeShapes[eid]
                    if (s) { s.destroy() }
                    delete root.edgeShapes[eid]
                    root.edges.splice(i, 1)
                }
            }
            root.graphEdited()
            return
        }
        // 删除选中节点（连同其连线）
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
            const e = root.edges[i]
            if (e.from === id || e.to === id) {
                const s = root.edgeShapes[e.id]
                if (s) { s.destroy() }
                delete root.edgeShapes[e.id]
                root.edges.splice(i, 1)
            }
        }
        root.selectedNodeId = ""
        root.selectedEdgeId = ""
        root.graphEdited()
    }

    // ---- 清空整个画布 ----
    function clearGraph() {
        root.destroyAllCards()
        root.nodes.length = 0
        root.edges.length = 0
        root.selectedNodeId = ""
        root.selectedEdgeId = ""
        root.rebuildEdgeShapes()
        root.graphEdited()
    }
}