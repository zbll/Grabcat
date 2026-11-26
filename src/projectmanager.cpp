#include "projectmanager.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSettings>
#include <QStandardPaths>

// ------------------------------------------------------------
// 项目管理器实现
// ------------------------------------------------------------

ProjectManager::ProjectManager(QObject *parent)
    : QAbstractListModel(parent)
{
}

// 模型行数 = 项目数
int ProjectManager::rowCount(const QModelIndex &parent) const
{
    if (parent.isValid()) {
        return 0;
    }
    return m_projects.size();
}

// 按角色返回字段
QVariant ProjectManager::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() < 0 || index.row() >= m_projects.size()) {
        return QVariant();
    }
    const GrabcatProject &proj = m_projects.at(index.row());
    switch (role) {
    case NameRole:
        return proj.name;
    case PathRole:
        return proj.path;
    case CreatedAtRole:
        return proj.createdAt;
    default:
        return QVariant();
    }
}

// 角色名 → QML 绑定属性名
QHash<int, QByteArray> ProjectManager::roleNames() const
{
    QHash<int, QByteArray> roles;
    roles[NameRole]      = "projectName";
    roles[PathRole]      = "projectPath";
    roles[CreatedAtRole] = "projectCreatedAt";
    return roles;
}

int ProjectManager::count() const
{
    return m_projects.size();
}

QString ProjectManager::projectNameAt(int index) const
{
    if (index < 0 || index >= m_projects.size()) {
        return {};
    }
    return m_projects.at(index).name;
}

QString ProjectManager::projectPathAt(int index) const
{
    if (index < 0 || index >= m_projects.size()) {
        return {};
    }
    return m_projects.at(index).path;
}

// 读取项目工作流为 JSON 数组字符串；配置缺失/读失败时返回 "[]"
QString ProjectManager::loadWorkflowJson(int index) const
{
    if (index < 0 || index >= m_projects.size()) {
        return QStringLiteral("[]");
    }
    const QString filePath = QDir(m_projects.at(index).path).filePath(QStringLiteral("grabcat.project.json"));
    QFile file(filePath);
    if (!file.open(QIODevice::ReadOnly)) {
        return QStringLiteral("[]");
    }
    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll());
    file.close();

    // workflow 字段可能是对象 {nodes,edges}，也可能是旧版数组，兼容二者读取
    const QJsonValue wfValue = doc.object().value(QStringLiteral("workflow"));
    QJsonDocument outDoc;
    if (wfValue.isObject()) {
        outDoc = QJsonDocument(wfValue.toObject());
    } else if (wfValue.isArray()) {
        outDoc = QJsonDocument(wfValue.toArray());
    } else {
        outDoc = QJsonDocument(QJsonArray());
    }
    return QString::fromUtf8(outDoc.toJson(QJsonDocument::Compact));
}

// 保存工作流数组到项目配置文件（保留原有 name/path/createdAt 字段）
bool ProjectManager::saveWorkflowJson(int index, const QString &workflowJson)
{
    if (index < 0 || index >= m_projects.size()) {
        return false;
    }
    const QString filePath = QDir(m_projects.at(index).path).filePath(QStringLiteral("grabcat.project.json"));

    // 读取现有项目配置
    QFile readFile(filePath);
    QJsonDocument doc = QJsonDocument(QJsonObject());
    if (readFile.open(QIODevice::ReadOnly)) {
        doc = QJsonDocument::fromJson(readFile.readAll());
        readFile.close();
    }
    QJsonObject obj = doc.object();

    // 解析传入的工作流 JSON（兼容对象 {nodes,edges} 与旧版数组）
    const QJsonDocument wfDoc = QJsonDocument::fromJson(workflowJson.toUtf8());
    if (wfDoc.isObject()) {
        obj.insert(QStringLiteral("workflow"), wfDoc.object());
    } else if (wfDoc.isArray()) {
        obj.insert(QStringLiteral("workflow"), wfDoc.array());
    } else {
        obj.insert(QStringLiteral("workflow"), QJsonArray());
    }

    // 写回（缩进便于人读）
    QFile writeFile(filePath);
    if (!writeFile.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        emit message(QStringLiteral("保存工作流失败：无法写入配置文件"));
        return false;
    }
    writeFile.write(QJsonDocument(obj).toJson(QJsonDocument::Indented));
    writeFile.close();
    return true;
}

// 记录最近一次使用的项目目录（新建项目时自动记忆）
void ProjectManager::setLastProjectDir(const QString &dir)
{
    QSettings settings;
    settings.setValue(QStringLiteral("lastProjectDir"), dir);
}

// 读取最近一次使用的项目目录（用于新建时预填，避免重复选择）
QString ProjectManager::lastProjectDir() const
{
    QSettings settings;
    return settings.value(QStringLiteral("lastProjectDir")).toString();
}

// 新增项目：校验 → 在目标目录写项目配置 → 加入列表 → 保存
bool ProjectManager::createProject(const QString &name, const QString &path)
{
    QString trimmedName = name.trimmed();
    QString trimmedPath = path.trimmed();

    // 名称与路径不能为空
    if (trimmedName.isEmpty()) {
        emit message(QStringLiteral("项目名称不能为空"));
        return false;
    }
    if (trimmedPath.isEmpty()) {
        emit message(QStringLiteral("请选择项目存放地址"));
        return false;
    }

    // 存放地址必须已是存在的目录（用户通过目录选择器选出）
    QFileInfo pathInfo(trimmedPath);
    if (!pathInfo.isDir()) {
        emit message(QStringLiteral("项目存放地址无效：%1").arg(trimmedPath));
        return false;
    }

    // 避免重名项目
    for (const GrabcatProject &p : m_projects) {
        if (p.name == trimmedName) {
            emit message(QStringLiteral("已存在同名项目：%1").arg(trimmedName));
            return false;
        }
    }

    // 在项目目录内写入自身配置文件 grabcat.project.json
    if (!writeProjectConfigIn(trimmedPath, trimmedName)) {
        emit message(QStringLiteral("在项目目录写入配置失败：%1").arg(trimmedPath));
        return false;
    }

    GrabcatProject proj;
    proj.name = trimmedName;
    proj.path = QDir(trimmedPath).absolutePath(); // 归一化为绝对路径
    proj.createdAt = QDateTime::currentDateTime().toString(Qt::ISODate);

    beginInsertRows(QModelIndex(), m_projects.size(), m_projects.size());
    m_projects.append(proj);
    endInsertRows();

    save();
    emit message(QStringLiteral("项目创建成功：%1").arg(trimmedName));
    return true;
}

// 删除项目：移除其配置 grabcat.project.json；目录中若有其他文件则保留目录
bool ProjectManager::removeProject(int index)
{
    if (index < 0 || index >= m_projects.size()) {
        return false;
    }
    // 记录待清理的项目路径（在从列表移除前取）
    const QString projectDir = m_projects.at(index).path;

    beginRemoveRows(QModelIndex(), index, index);
    m_projects.removeAt(index);
    endRemoveRows();

    // 移除项目配置
    QFile::remove(QDir(projectDir).filePath(QStringLiteral("grabcat.project.json")));
    // 若目录已空则一并移除；仍含其他文件时保留目录，避免误删用户文件
    QDir().rmdir(projectDir);

    save();
    emit message(QStringLiteral("项目已删除，配置已清理"));
    return true;
}

// ---- 持久化 ----

// 项目列表 JSON 文件：~/Library/Application Support/Grabcat/projects.json
QString ProjectManager::storageFilePath() const
{
    QString dir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    return dir + QStringLiteral("/projects.json");
}

// 读入项目列表（启动时调用）
void ProjectManager::load()
{
    QFile file(storageFilePath());
    if (!file.open(QIODevice::ReadOnly)) {
        return; // 首次运行无文件，视为空列表
    }
    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll());
    file.close();

    const QJsonArray array = doc.array();
    for (const QJsonValue &value : array) {
        const QJsonObject obj = value.toObject();
        GrabcatProject proj;
        proj.name      = obj.value(QStringLiteral("name")).toString();
        proj.path      = obj.value(QStringLiteral("path")).toString();
        proj.createdAt = obj.value(QStringLiteral("createdAt")).toString();
        m_projects.append(proj);
    }
    // 告知 QML 模型已填充
    beginResetModel();
    endResetModel();
}

// 写回项目列表（每次增删后调用）
void ProjectManager::save()
{
    const QString filePath = storageFilePath();

    // 确保应用数据目录存在
    QDir().mkpath(QFileInfo(filePath).absolutePath());

    QJsonArray array;
    for (const GrabcatProject &proj : m_projects) {
        QJsonObject obj;
        obj.insert(QStringLiteral("name"), proj.name);
        obj.insert(QStringLiteral("path"), proj.path);
        obj.insert(QStringLiteral("createdAt"), proj.createdAt);
        array.append(obj);
    }

    QFile file(filePath);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        emit message(QStringLiteral("保存项目列表失败"));
        return;
    }
    file.write(QJsonDocument(array).toJson(QJsonDocument::Indented));
    file.close();
}

// 在项目目录内写入 grabcat.project.json（项目的自描述配置）
bool ProjectManager::writeProjectConfigIn(const QString &dir, const QString &name) const
{
    QJsonObject obj;
    obj.insert(QStringLiteral("name"), name);
    obj.insert(QStringLiteral("path"), QDir(dir).absolutePath());
    obj.insert(QStringLiteral("createdAt"), QDateTime::currentDateTime().toString(Qt::ISODate));

    QFile file(QDir(dir).filePath(QStringLiteral("grabcat.project.json")));
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        return false;
    }
    file.write(QJsonDocument(obj).toJson(QJsonDocument::Indented));
    file.close();
    return true;
}