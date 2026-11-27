cmake_minimum_required(VERSION 3.16)

# ============================================================
# 项目名与应用名，改这里可全局更换你的应用名称
# ============================================================
project(Grabcat VERSION 0.1.0 LANGUAGES CXX)

# C++ 标准：Qt6 推荐 17
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# 自动处理 moc / rcc / uic
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
set(CMAKE_AUTOUIC ON)

# 导出编译命令，便于 clangd / 编辑器跳转（Qt Creator 也在用）
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

# 主界面默认走 Qt Quick (QML)

# ------------------------------------------------------------
# 自动定位 Qt6 安装。
# macOS 命令行构建需手动指向 Qt 前缀目录，见 README：
#   -DCMAKE_PREFIX_PATH=~/Qt/6.8.x/macos
# ------------------------------------------------------------
find_package(Qt6 REQUIRED COMPONENTS Quick QuickControls2 WebEngineQuick Sql)

# 显式声明 QML 模块策略，避免开发警告：
# OLD 表示继续以模块名(Grabcat)作为 QML 资源前缀，保持 qrc:/Grabcat/... 加载路径不变
qt_policy(SET QTP0001 OLD)
qt_policy(SET QTP0004 OLD)

# 主可执行目标
qt_add_executable(Grabcat
    src/main.cpp
    src/projectmanager.h
    src/projectmanager.cpp
    src/databasemanager.h
    src/databasemanager.cpp
)

# 注册 QML 模块：qml/ 下的界面会自动打进资源里
# OUTPUT_DIRECTORY 指定 QML 拷贝目录为 build/qml/，
# 避免与可执行产物 Grabcat 在 build 下重名导致链接失败
qt_add_qml_module(Grabcat
    URI Grabcat
    VERSION 1.0
    OUTPUT_DIRECTORY qml
    QML_FILES
        qml/Main.qml
        qml/HomePage.qml
        qml/WorkbenchPage.qml
        qml/NodePalette.qml
        qml/NodeCard.qml
        qml/EdgeLine.qml
        qml/NodeCanvas.qml
        qml/NodePropertyPanel.qml
        qml/SelectorField.qml
)

# 链接 Qt 模块
target_link_libraries(Grabcat
    PRIVATE
        Qt6::Quick
        Qt6::QuickControls2
        Qt6::WebEngineQuick
        Qt6::Sql
)

# 说明：qt_add_executable 在 Qt6 中会自动完成 target 收尾(finalize)，
# 无需再手动调用 qt_finalize_executable，否则会触发重复 finalize 警告
# （最终仍在 macOS 下生成可运行的 .app / 可执行文件）