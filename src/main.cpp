// ============================================================
// 应用入口：创建 QGuiApplication 并加载 QML 主界面
// ============================================================
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QUrl>
#include <QStringLiteral>

int main(int argc, char *argv[])
{
    // Qt Quick 应用使用 QGuiApplication（不需要窗口系统下级 Widgets）
    QGuiApplication app(argc, argv);

    // 应用元信息：可用于持久化设置、macOS 菜单识别
    app.setApplicationName(QStringLiteral("MyQtApp"));
    app.setOrganizationName(QStringLiteral("MyOrg"));

    // QML 引擎：负责加载与解释 QML 界面
    QQmlApplicationEngine engine;

    // 若 QML 根对象创建失败（如指错路径/缺模块），立即退出而非崩溃挂起。
    // 这是 Qt6 官方推荐的安全处理方式。
    QObject::connect(
        &engine,
        &QQmlApplicationEngine::objectCreationFailed,
        &app,
        []() { QCoreApplication::exit(-1); },
        Qt::QueuedConnection);

    // 加载主窗口。路径由 CMake 中 qt_add_qml_module 的 URI(MyQtApp)
    // 与 QML 文件在模块内的相对路径(qml/Main.qml)共同决定
    engine.load(QUrl(QStringLiteral("qrc:/MyQtApp/qml/Main.qml")));

    return app.exec();
}