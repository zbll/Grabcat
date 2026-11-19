#pragma once

#include <QAbstractListModel>
#include <QList>
#include <QString>

// ------------------------------------------------------------
// 单个爬虫项目实体（纯数据）
// 抓喵以「项目」为单位组织爬虫：一个项目 = 一套独立爬虫程序
// ------------------------------------------------------------
struct GrabcatProject {
    QString name;       // 项目名称
    QString path;       // 项目存放地址（绝对目录路径）
    QString createdAt;  // 创建时间(ISO8601)
};

/**
 * 项目管理器
 * - 负责项目的新增、删除
 * - 项目列表持久化为 JSON（应用数据目录 ~/Library/Application Support/Grabcat/projects.json）
 * - 每个项目在其存放目录内写入 grabcat.project.json（项目自身配置）
 * - 以 QAbstractListModel 形式暴露给 QML（ListView 直接绑定）
 */
class ProjectManager : public QAbstractListModel
{
    Q_OBJECT

public:
    enum ProjectRoles {
        NameRole = Qt::UserRole + 1,   // 项目名称
        PathRole,                      // 项目存放地址
        CreatedAtRole                  // 创建时间
    };
    Q_ENUM(ProjectRoles)

    explicit ProjectManager(QObject *parent = nullptr);

    // ---- QAbstractListModel 接口 ----
    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    // ---- 供 QML 调用的接口 ----
    Q_INVOKABLE bool createProject(const QString &name, const QString &path);
    Q_INVOKABLE bool removeProject(int index);
    Q_INVOKABLE int count() const;
    Q_INVOKABLE QString projectNameAt(int index) const;
    Q_INVOKABLE QString projectPathAt(int index) const;

    // ---- 最近使用目录（QSettings 记忆，供新建项目时预填使用）----
    Q_INVOKABLE void setLastProjectDir(const QString &dir);
    Q_INVOKABLE QString lastProjectDir() const;

    // ---- 项目工作流（步骤卡片）持久化 ----
    // 存于项目 grabcat.project.json 的 "workflow" 字段
    Q_INVOKABLE QString loadWorkflowJson(int index) const;            // 读取为 JSON 数组字符串
    Q_INVOKABLE bool saveWorkflowJson(int index, const QString &workflowJson); // 保存

    // ---- 持久化 ----
    void load();   // 从应用数据目录读取项目列表
    void save();   // 项目列表写回应用数据目录

signals:
    // 向界面反馈操作结果/错误（Toast 等）
    void message(const QString &text);

private:
    QString storageFilePath() const;                          // 项目列表 JSON 文件路径
    bool writeProjectConfigIn(const QString &dir, const QString &name) const; // 在项目目录内写配置

    QList<GrabcatProject> m_projects;                // 项目列表
};