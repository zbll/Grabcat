#pragma once

#include <QObject>
#include <QSqlDatabase>

/**
 * 数据库管理器（SQLite）
 * - 负责打开应用级数据库：~/Library/Application Support/Grabcat/grabcat.db
 * - 初始化/升级表结构
 * - 数据分工：爬取结果(crawl_results)、运行历史(run_history)等运行产生
 *   的数据在这里；项目配置仍走 JSON（可读、随项目走）
 *
 * 当前阶段只提供底座；后续步骤执行引擎将从这里读写结果与历史。
 */
class DatabaseManager : public QObject
{
    Q_OBJECT

public:
    explicit DatabaseManager(QObject *parent = nullptr);

    // 打开数据库并创建/升级表结构；失败时通过 message 反馈
    bool init();

    // 当前活动的数据库连接（供后续业务模块使用）
    QSqlDatabase connection() const;

signals:
    // 向界面反馈错误信息
    void error(const QString &text);

private:
    // 建表（幂等：使用 IF NOT EXISTS）
    bool createSchema(QSqlDatabase &db);

    QString m_dbFilePath;   // 数据库文件绝对路径
};