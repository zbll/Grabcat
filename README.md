# MyQtApp

基于 **Qt 6 + CMake + Qt Quick (QML)** 的跨平台桌面应用骨架。

## 目录结构

```
C_Application/
├── CMakeLists.txt        # 构建配置（Qt6 自动定位）
├── src/
│   └── main.cpp          # 应用入口，加载 QML 主界面
├── qml/
│   └── Main.qml          # 主窗口界面
└── .gitignore
```

## 前置条件

- Qt 6.x（官方安装器方案 A 安装），含 `Quick`、`QuickControls2` 模块
- CMake ≥ 3.16（建议 ≥ 3.21）；macOS 上也可直接用线上安装器自带的 CMake
- 编译器：macOS 用 Xcode/clang（你已就绪）

## 构建与运行

已提供 `CMakePresets.json`，Qt 路径固化在其中（macOS 指向 `~/Qt/6.12.0/macos`）。

### 方式一：VS Code（推荐日常开发，自动读取 preset）

1. 装 VS Code 扩展 **CMake Tools**
2. `File → Open Folder` 打开 `C_Application`
3. 扩展会提示选择 preset，选 **dev (macOS)**（或点底部状态栏的槽位选择），Qt 路径自动带入
4. 底部点 **Build** 编译，再点 **▶ Run** 运行

### 方式二：命令行

用 preset 可省去手写 `CMAKE_PREFIX_PATH`：

```bash
cmake --preset dev        # 等价于 cmake -S . -B build -DCMAKE_PREFIX_PATH=~/Qt/6.12.0/macos
cmake --build --preset dev
./build/MyQtApp
```

（若不用 preset，等价手动命令为 `cmake -S . -B build -DCMAKE_PREFIX_PATH=~/Qt/6.12.0/macos`）

> 也适用 **Qt Creator**：直接打开根目录的 `CMakeLists.txt`，它会自动识别已装 Kit，无需手配路径。

### Windows / Linux

在相应机器安装该平台 Qt SDK，用同样的 CMake 命令（路径指向各自平台 Qt 前缀）。代码用 Qt 抽象 API，可原样移植。

## 验证是否安装成功

正确运行时，会弹出一个 480×360 的窗口，中央显示占位文字；能弹窗即说明 **Qt + CMake + clang + 打包链路全部打通**。

## 更换应用名

在 `CMakeLists.txt` 的 `project(...)`、`qt_add_executable(...)`、`URI`，以及 `main.cpp` 的 `setApplicationName`、`qml/Main.qml` 的 `title` 中，把 `MyQtApp` 替换为你自己的名字即可。

## 下一步规划（待你确认业务）

当前为最小可运行骨架。确定应用业务后，可继续：

- UI 方向：保持 Qt Quick（QML）或改 Widgets
- 引入业务模块、数据库、网络、本地资源等