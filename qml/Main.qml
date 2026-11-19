// ============================================================
// 抓喵 Grabcat —— 应用外壳
// 采用 StackView 管理两个页面：
//   - HomePage     项目列表（项目管理，每个项目是一套爬虫）
//   - WorkbenchPage 项目工作台（浏览器 + 元素拾取 + 后续步骤编排）
// 项目数据统一由 C++ ProjectManager(projectManager) 提供
// ============================================================
import QtQuick
import QtQuick.Controls

ApplicationWindow {
    id: root

    width: 1100
    height: 700
    visible: true
    title: qsTr("抓喵 Grabcat")

    // 当前浏览的项目（打开项目时设置）
    property string currentProjectName: ""
    property int currentProjectIndex: -1

    // ---- 页面路由器 ----
    StackView {
        id: stack
        anchors.fill: parent
        initialItem: homePage
    }

    // ---- 项目首页组件 ----
    Component {
        id: homePage
        HomePage {
            // 用户点开某个项目：记录当前项目并切换到工作台
            onOpenProject: function(index) {
                root.currentProjectIndex = index
                root.currentProjectName = projectManager.projectNameAt(index)
                stack.replace(workbenchPage)
            }
        }
    }

    // ---- 工作台组件 ----
    Component {
        id: workbenchPage
        WorkbenchPage {
            projectName: root.currentProjectName
            projectIndex: root.currentProjectIndex
            onGoBack: stack.replace(homePage)
        }
    }
}