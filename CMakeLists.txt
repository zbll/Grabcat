cmake_minimum_required(VERSION 3.16)

# ============================================================
# 项目名与应用名，改这里可全局更换你的应用名称
# ============================================================
project(MyQtApp VERSION 0.1.0 LANGUAGES CXX)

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
find_package(Qt6 REQUIRED COMPONENTS Quick QuickControls2)

# 主可执行目标
qt_add_executable(MyQtApp src/main.cpp)

# 注册 QML 模块：qml/ 下的界面会自动打进资源里
# OUTPUT_DIRECTORY 指定 QML 拷贝目录为 build/qml/，
# 避免与可执行产物 MyQtApp 在 build 下重名导致链接失败
qt_add_qml_module(MyQtApp
    URI MyQtApp
    VERSION 1.0
    OUTPUT_DIRECTORY qml
    QML_FILES
        qml/Main.qml
)

# 链接 Qt 模块
target_link_libraries(MyQtApp
    PRIVATE
        Qt6::Quick
        Qt6::QuickControls2
)

# macOS 下自动生成/打包 .app bundle
qt_finalize_executable(MyQtApp)