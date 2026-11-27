// ============================================================
// 抓喵 Grabcat —— 工作流画布
// 节点式工作流画布：
//   - 从左侧卡片栏拖放到画布生成节点（自研幽灵拖拽）
//   - 节点卡片动态创建（增量管理，增删不影响其他卡片位置）
//   - 从输出端口拖到输入端口建立连线（贝塞尔曲线）
//   - 网格视口对齐（无限）；空格+拖动平移；Ctrl/Cmd+滚轮缩放（锚点跟随鼠标）
//   - 世界层可平移缩放；节点=世界坐标不随视图变；连线 Canvas 与卡片同层，命中与绘制同源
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
    // 拖线状态（内部，世界坐标）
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

    // 重绘触发：选中/悬停/临时线变化 → 连线层重绘；平移/缩放 → 网格层重绘
    onPaintTickChanged: lineCanvas.requestPaint()
    onViewPanXChanged: { gridCanvas.requestPaint(); lineCanvas.requestPaint() }
    onViewPanYChanged: { gridCanvas.requestPaint(); lineCanvas.requestPaint() }
    onViewZoomChanged: { gridCanvas.requestPaint(); lineCanvas.requestPaint() }

    // ---- 信号 ----
    signal graphEdited()                 // 图结构/位置变更，通知持久化
    signal selectedNodeChanged(string nodeId)

    // 卡片规格（与 NodeCard 保持一致）
    readonly property int cardWidth: 150
    readonly property int cardHeight: 56

    // 选中变化 → 通知外层刷新参数面板
    onSelectedNodeIdChanged: root.selectedNodeChanged(root.selectedNodeId)
    onSelectedEdgeIdChanged: { root.paintTick++ }

    // 端口 MouseArea 的拖拽稳定锚点（保持抓取，不参与绘制）
    property Item dragAnchor: dragAnchorItem
    Item {
        id: dragAnchorItem
        width: 1
        height: 1
        opacity: 0
        z: -10
    }

    // 画布平移用的隐形锚点：位于 canvas 层（不随 worldLayer 移动），
    // 由 Qt 原生 drag 驱动绝对位移，避免鼠标坐标受平移反馈引起振荡
    Item {
        id: panAnchorItem
        width: 1
        height: 1
        opacity: 0
        z: -5
    }

    // 拖动卡片时连线重绘节流：拖动期间每 12ms 重绘一次（限频不推迟），松手停止
    Timer {
        id: dragRepaintTimer
        interval: 12
        repeat: true
        onTriggered: lineCanvas.requestPaint()
    }

    // ---- 画布背景 ----
    Rectangle {
        anchors.fill: parent
        color: "#f7f7f4"
    }

    // ---- 网格层（视口对齐，不随世界层移动）----
    Canvas {
        id: gridCanvas
        anchors.fill: parent

        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)

            const GRID = 25
            const span = GRID * root.viewZoom
            if (span < 6) { return }   // 缩得过小不画网格，避免糊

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
    // 鼠标坐标在本层为画布坐标；连线命中转世界坐标比较（线与卡同在世界层）
    MouseArea {
        id: lineMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.hoverEdgeId
                    ? Qt.PointingHandCursor
                    : (root.spacePressed
                        ? Qt.ClosedHandCursor
                        : (lineMouse.panActive ? Qt.ClosedHandCursor : Qt.ArrowCursor))

        // 空白拖拽平移（pan）：按下记录，拖动超额由原生 drag 驱动外部绝对锚点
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
            // 悬停命中连线高亮（画布坐标 → 世界坐标与线上端点比较）
            if (!panActive && !root.isDraggingCard) {
                const w = root.canvasToWorld(mouse.x, mouse.y)
                const hit = root.trySelectEdge(w.x, w.y)
                if (hit !== root.hoverEdgeId) {
                    root.hoverEdgeId = hit
                    root.paintTick++
                }
            }
            // 空格 + 原生拖动激活 → 平移（绝对锚位移，无反馈）
            if (lineMouse.drag.active && root.spacePressed) {
                if (!panActive) {
                    panActive = true
                    if (root.hoverEdgeId) {
                        root.hoverEdgeId = ""
                        root.paintTick++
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
                root.paintTick++
            }
        }
        onClicked: function(mouse) {
            if (panActive) { return }   // 拖拽平移不算点击
            const w = root.canvasToWorld(mouse.x, mouse.y)
            const hit = root.trySelectEdge(w.x, w.y)
            if (hit) {
                root.selectedEdgeId = hit
            } else {
                root.selectedEdgeId = ""
            }
        }
        // 缩放：Ctrl（Win/Linux）或 Cmd（macOS）+ 滚轮，锚点=鼠标画布坐标
        onWheel: function(event) {
            const ctrlOrCmd = (event.modifiers & Qt.ControlModifier) || (event.modifiers & Qt.MetaModifier)
            if (!ctrlOrCmd) { return }
            root.zoomAtCanvas(lineMouse.mouseX, lineMouse.mouseY, event.angleDelta.y > 0)
            event.accepted = true
        }
    }

    // ---- 世界层（可平移缩放）：卡片与连线 Canvas 都在此坐标系内，节点坐标即世界坐标 ----
    // 尺寸取足够大（3000 世界单位）以容纳较远节点；连线与卡同层，缩放时严格同步
    Item {
        id: worldLayer
        x: root.viewPanX
        y: root.viewPanY
        scale: root.viewZoom
        width: Math.max(root.width, 3000)
        height: Math.max(root.height, 3000)

        // ---- 连线层（Canvas，世界坐标，与卡片同层同步）----
        Canvas {
            id: lineCanvas
            anchors.fill: parent

            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)

                for (let i = 0; i < root.edges.length; i++) {
                    const e = root.edges[i]
                    const from = root.findNode(e.from)
                    const to = root.findNode(e.to)
                    if (from && to) {
                        root.drawEdge(ctx, root.portPos(from, "out"), root.portPos(to, "in"),
                                      false, e.id === root.selectedEdgeId, e.id === root.hoverEdgeId)
                    }
                }
                // 拖线中的虚线
                if (root.tempFromId) {
                    const fnode = root.findNode(root.tempFromId)
                    if (fnode) {
                        root.drawEdge(ctx, root.portPos(fnode, "out"), Qt.point(root.tempX, root.tempY), true, false)
                    }
                }
                // 吸附指示圆环
                if (root.tempTargetId) {
                    const tnode = root.findNode(root.tempTargetId)
                    if (tnode) {
                        const tp = root.portPos(tnode, "in")
                        ctx.beginPath()
                        ctx.arc(tp.x, tp.y, 10, 0, Math.PI * 2)
                        ctx.lineWidth = 2
                        ctx.strokeStyle = "#43a047"
                        ctx.stroke()
                    }
                }
            }
        }

        // ---- 节点承载层（动态创建 NodeCard，坐标为世界坐标） ----
        Item {
            id: nodeLayer
            anchors.fill: parent
        }
    }

    Component {
        id: nodeCardComp
        NodeCard { }
    }

    // ---- 连线描边（世界坐标，线段粗细随缩放与卡片保持一致）----
    function drawEdge(ctx, p1, p2, dashed, highlighted, hovered) {
        const ctrlX = Math.abs(p2.x - p1.x) * 0.5
        ctx.beginPath()
        ctx.moveTo(p1.x, p1.y)
        ctx.bezierCurveTo(p1.x + ctrlX, p1.y, p2.x - ctrlX, p2.y, p2.x, p2.y)
        ctx.lineWidth = hovered ? 5 : (highlighted ? 3 : 2)
        ctx.strokeStyle = hovered ? "rgba(66,133,244,0.55)" : (highlighted ? "#4285f4" : (dashed ? "#8aa7e0" : "#b0b0b0"))
        ctx.setLineDash(dashed ? [6, 4] : [])
        ctx.stroke()
        ctx.setLineDash([])
    }

    // ============================================
    // 节点卡片生命周期管理（增量：旧卡不重建）
    // ============================================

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
            lineCanvas.requestPaint()
        })
        // 移动过程中位置实时变化：启动周期重绘让连线实时跟随（不重启延后）
        card.nodePreviewMoved.connect(function() {
            root.isDraggingCard = true
            if (!dragRepaintTimer.running) { dragRepaintTimer.start() }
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
        lineCanvas.requestPaint()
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
    // 连线绘制与命中都用它，保证所见即所得。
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

    // ---- 连线拖拽（端口事件坐标与世界统一）----

    function startTempEdge(fromId, x, y) {
        if (!fromId) { return }
        root.tempFromId = fromId
        root.tempTargetId = ""
        root.tempX = x
        root.tempY = y
        lineCanvas.requestPaint()
    }

    // 拖线过程中：靠近输入端口时吸附线头到端口（磁吸效果），均为世界坐标
    function updateTemp(x, y) {
        let snapId = ""
        let snapPos = Qt.point(x, y)
        let bestDist = 99999
        const snapDist = 40 / root.viewZoom   // 屏幕 40px 恒定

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
        root.paintTick++   // 触发临时线层重绘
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
                root.edges.push({
                    id: "e" + Date.now() + "_" + Math.floor(Math.random() * 10000),
                    from: root.tempFromId,
                    to: target.id
                })
            }
        }
        root.tempFromId = ""
        root.tempTargetId = ""
        root.tempX = 0
        root.tempY = 0
        lineCanvas.requestPaint()
        root.graphEdited()
    }

    // 点击/悬停命中判定（世界坐标入参）。贝塞尔用分段采样求最近距离。
    // 命中半径按缩放换算，保证屏幕上的可点击范围恒定。
    function trySelectEdge(px, py) {
        const hitDist = 8 / root.viewZoom
        for (let i = 0; i < root.edges.length; i++) {
            const e = root.edges[i]
            const from = root.findNode(e.from)
            const to = root.findNode(e.to)
            if (!from || !to) { continue }
            const p1 = root.portPos(from, "out")
            const p2 = root.portPos(to, "in")
            const ctrlX = Math.abs(p2.x - p1.x) * 0.5
            const c1 = Qt.point(p1.x + ctrlX, p1.y)
            const c2 = Qt.point(p2.x - ctrlX, p2.y)
            const d = root.distToBezier(px, py, p1, c1, c2, p2)
            if (d < hitDist) {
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
                    root.edges.splice(i, 1)
                }
            }
            root.graphEdited()
            lineCanvas.requestPaint()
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
            if (root.edges[i].from === id || root.edges[i].to === id) {
                root.edges.splice(i, 1)
            }
        }
        root.selectedNodeId = ""
        root.selectedEdgeId = ""
        root.graphEdited()
        lineCanvas.requestPaint()
    }

    // ---- 清空整个画布 ----
    function clearGraph() {
        root.destroyAllCards()
        root.nodes.length = 0
        root.edges.length = 0
        root.selectedNodeId = ""
        root.selectedEdgeId = ""
        root.graphEdited()
        lineCanvas.requestPaint()
    }
}