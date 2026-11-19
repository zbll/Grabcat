#include "databasemanager.h"

#include <QDir>
#include <QFileInfo>
#include <QSqlError>
#include <QSqlQuery>
#include <QStandardPaths>

// ------------------------------------------------------------
// 数据库管理器实现
// ------------------------------------------------------------

DatabaseManager::DatabaseManager(QObject *parent)
    : QObject(parent)
{
}

QSqlDatabase DatabaseManager::connection() const
{
    // 默认连接（addDatabase 时未指定连接名）
    return QSqlDatabase::database();
}

bool DatabaseManager::init()
{
    // 数据库文件：~/Library/Application Support/Grabcat/grabcat.db
    const QString appData = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    m_dbFilePath = appData + QStringLiteral("/grabcat.db");

    // 确保应用数据目录存在
    if (!QDir().mkpath(QFileInfo(m_dbFilePath).absolutePath())) {
        emit error(QStringLiteral("无法创建应用数据目录"));
        return false;
    }

    // 打开 SQLite 连接
    QSqlDatabase db = QSqlDatabase::addDatabase(QStringLiteral("QSQLITE"), QStringLiteral("grabcat"));
    db.setDatabaseName(m_dbFilePath);
    if (!db.open()) {
        emit error(QStringLiteral("打开数据库失败：%1").arg(db.lastError().text()));
        return false;
    }

    // 初始化表结构
    return createSchema(db);
}

bool DatabaseManager::createSchema(QSqlDatabase &db)
{
    // 爬取结果表：每一行是一次提取出的数据
    const QString createResults = QStringLiteral(R"(
        CREATE TABLE IF NOT EXISTS crawl_results (
            id           INTEGER PRIMARY KEY AUTOINCREMENT,
            project_name TEXT    NOT NULL,          -- 所属项目名称
            url          TEXT,                      -- 数据来源页面
            field_key    TEXT,                      -- 字段名（提取步骤名称）
            field_value  TEXT,                      -- 提取到的内容
            created_at   TEXT                       -- 抓取时间(ISO8601)
        )
    )");

    // 运行历史表：每次执行的起止、状态与备注
    const QString createHistory = QStringLiteral(R"(
        CREATE TABLE IF NOT EXISTS run_history (
            id           INTEGER PRIMARY KEY AUTOINCREMENT,
            project_name TEXT NOT NULL,             -- 所属项目名称
            started_at   TEXT,                      -- 开始时间
            ended_at     TEXT,                      -- 结束时间
            status       TEXT,                      -- 成功/失败/中断
            note         TEXT                       -- 备注（错误信息等）
        )
    )");

    QSqlQuery query(db);
    if (!query.exec(createResults)) {
        emit error(QStringLiteral("创建 crawl_results 表失败：%1").arg(query.lastError().text()));
        return false;
    }
    if (!query.exec(createHistory)) {
        emit error(QStringLiteral("创建 run_history 表失败：%1").arg(query.lastError().text()));
        return false;
    }
    return true;
}