// ============================================================
// 抓喵 Grabcat —— 项目首页（项目管理）
// 展示所有爬虫项目（名称/存放地址/创建时间），支持：
//   - 新建项目（填写名称 + 选择存放目录）
//   - 打开项目 → 进入工作台
//   - 删除项目（清理其配置 grabcat.project.json）
// 注：对话框用 Popup 实现（Qt Quick Controls 的 Dialog 是抽象基类）
// ============================================================
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt.labs.platform

Item {
    id: root

    // 请求打开项目（由外壳切换到工作台）
    signal openProject(int index)

    // 待删除的项目下标（供确认框使用）
    property int deleteTargetIndex: -1

    // 首屏：若曾选过目录，则预填到新建项目表单，免重复选择
    Component.onCompleted: {
        const lastDir = projectManager.lastProjectDir()
        if (lastDir) {
            pathField.text = lastDir
        }
    }

    // ---- 布局 ----
    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- 顶部栏 ----
        RowLayout {
            id: headerBar
            Layout.fillWidth: true
            Layout.margins: 16
            spacing: 8

            Label {
                text: qsTr("抓喵 Grabcat")
                font.pixelSize: 20
                font.bold: true
                color: "#333333"
            }
            Label {
                text: qsTr("项目管理 · 每个项目是一套爬虫")
                color: "#888888"
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
            Button {
                text: qsTr("＋ 新建项目")
                onClicked: newProjectPopup.open()
            }
        }

        // ---- 项目列表 ----
        ListView {
            id: projectList
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 16
            spacing: 8
            clip: true

            model: projectManager

            // 空态提示
            header: Item {
                width: ListView.view.width
                height: projectList.count === 0 ? 120 : 0
                visible: projectList.count === 0
                Label {
                    anchors.centerIn: parent
                    text: qsTr("还没有项目，点击右上角「新建项目」开始")
                    color: "#aaaaaa"
                }
            }

            // 项目卡片
            delegate: Rectangle {
                width: ListView.view.width
                height: 72
                radius: 8
                color: "#f7f7f7"
                border.color: "#e0e0e0"

                // 点击卡片打开项目
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.openProject(index)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 8
                    spacing: 12

                    // 名称 + 地址 + 时间
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Label {
                            text: projectName
                            font.pixelSize: 15
                            font.bold: true
                            color: "#333333"
                        }
                        Label {
                            text: projectPath
                            color: "#888888"
                            elide: Text.ElideMiddle
                            Layout.fillWidth: true
                        }
                        Label {
                            text: qsTr("创建时间：%1").arg(projectCreatedAt)
                            color: "#bbbbbb"
                            font.pixelSize: 11
                        }
                    }

                    // 删除按钮
                    ToolButton {
                        text: "🗑"
                        font.pixelSize: 14
                        onClicked: {
                            deleteTargetIndex = index
                            confirmDeletePopup.open()
                        }
                    }
                }
            }
        }
    }

    // ---- 新建项目对话框 ----
    Popup {
        id: newProjectPopup
        modal: true
        anchors.centerIn: parent
        width: 520
        padding: 20

        contentItem: ColumnLayout {
            spacing: 12

            Label {
                text: qsTr("新建爬虫项目")
                font.pixelSize: 16
                font.bold: true
            }

            // 项目名称
            TextField {
                id: nameField
                Layout.fillWidth: true
                placeholderText: qsTr("项目名称（例如：官网商品爬虫）")
                onAccepted: newProjectPopup.createProjectAction()
            }

            // 项目存放地址 + 目录选择
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                TextField {
                    id: pathField
                    Layout.fillWidth: true
                    placeholderText: qsTr("项目存放地址（选择目录）")
                }
                Button {
                    text: qsTr("选择目录")
                    onClicked: {
                        // 已有路径时，让目录选择器直接定位到该目录
                        if (pathField.text) {
                            folderDialog.currentFolder = pathField.text
                        }
                        folderDialog.open()
                    }
                }
            }

            Label {
                Layout.fillWidth: true
                text: qsTr("说明：创建后会在所选目录内生成 grabcat.project.json 项目配置")
                color: "#aaaaaa"
                font.pixelSize: 11
                wrapMode: Text.Wrap
            }

            // 操作按钮
            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: 8

                Button {
                    text: qsTr("取消")
                    onClicked: newProjectPopup.close()
                }
                Button {
                    text: qsTr("创建")
                    highlighted: true
                    onClicked: newProjectPopup.createProjectAction()
                }
            }
        }

        // 创建动作：交给 ProjectManager 校验并持久化
        function createProjectAction() {
            if (projectManager.createProject(nameField.text, pathField.text)) {
                // 记忆最近使用目录，下次新建自动预填
                projectManager.setLastProjectDir(pathField.text)
                nameField.text = ""
                pathField.text = ""
                newProjectPopup.close()
            }
            // 失败时由 projectManager.message 提示（见底部 Toast）
        }
    }

    // ---- 目录选择器 ----
    FolderDialog {
        id: folderDialog
        title: qsTr("选择项目存放目录")
        onAccepted: {
            if (folderDialog.currentFolder) {
                // 去掉 file:// 前缀，展示为本地路径
                pathField.text = folderDialog.currentFolder.toString().replace("file://", "")
            }
        }
    }

    // ---- 删除确认对话框 ----
    Popup {
        id: confirmDeletePopup
        modal: true
        anchors.centerIn: parent
        width: 440
        padding: 20

        contentItem: ColumnLayout {
            spacing: 12

            Label {
                text: qsTr("确认删除项目")
                font.pixelSize: 16
                font.bold: true
            }

            Label {
                text: qsTr("将项目「%1」删除？其 grabcat.project.json 配置将被移除；目录中如还有其他文件会保留。")
                    .arg(deleteTargetIndex >= 0 ? projectManager.projectNameAt(deleteTargetIndex) : "")
                wrapMode: Text.Wrap
            }

            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: 8

                Button {
                    text: qsTr("取消")
                    onClicked: confirmDeletePopup.close()
                }
                Button {
                    text: qsTr("删除")
                    highlighted: true
                    onClicked: {
                        projectManager.removeProject(deleteTargetIndex)
                        deleteTargetIndex = -1
                        confirmDeletePopup.close()
                    }
                }
            }
        }
    }

    // ---- 操作结果提示(Tooltip 式 Toast) ----
    Rectangle {
        id: toast
        visible: false
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        width: toastText.implicitWidth + 32
        height: 40
        radius: 8
        color: "#4a4a4a"

        Label {
            id: toastText
            anchors.centerIn: parent
            color: "white"
        }

        Timer {
            id: toastTimer
            interval: 3000
            onTriggered: toast.visible = false
        }
    }

    // 监听 ProjectManager 的 message 信号（创建失败/成功提示）
    Connections {
        target: projectManager
        function onMessage(text) {
            toastText.text = text
            toast.visible = true
            toastTimer.restart()
        }
    }
}