// Akonadi's item API for scripts/calendar-helper.py where KDE's Python bindings
// are not packaged (Arch). Only the primitives the helper needs; the iCalendar
// itself is built and read in Python (scripts/lib/ical.py).
//
// One JSON object per line on stdin, one answer per line on stdout, in order,
// until stdin ends. Payloads travel as iCalendar text and are never logged.
//
//   {"op":"collections"}                          -> calendars: [{id, name, resource, writable}]
//   {"op":"items","collection":N}                 -> items: [{id, revision, collection, text}]
//   {"op":"item","id":N}                          -> item: {...} (with its calendar)
//   {"op":"create","collection":N,"text":"..."}   -> id
//   {"op":"modify","id":N,"revision":R,"text":"..."}
//   {"op":"delete","id":N}
//
// Every answer carries ok; a failure carries error. Built by
// scripts/akonadi-bridge.sh.

#include <Akonadi/Collection>
#include <Akonadi/CollectionFetchJob>
#include <Akonadi/Item>
#include <Akonadi/ItemCreateJob>
#include <Akonadi/ItemDeleteJob>
#include <Akonadi/ItemFetchJob>
#include <Akonadi/ItemFetchScope>
#include <Akonadi/ItemModifyJob>

#include <QCoreApplication>
#include <QDir>
#include <QEventLoop>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTimer>

#include <cstdio>
#include <iostream>
#include <string>

namespace {

const QString eventMime = QStringLiteral("application/x-vnd.akonadi.calendar.event");
// The helper waits a little longer than this, so a stuck job is answered from here.
constexpr int timeoutMs = 30000;

void answer(const QJsonObject &value)
{
    const QByteArray line = QJsonDocument(value).toJson(QJsonDocument::Compact) + '\n';
    std::fwrite(line.constData(), 1, size_t(line.size()), stdout);
    std::fflush(stdout);
}

QJsonObject failure(const QString &error)
{
    return {{QStringLiteral("ok"), false}, {QStringLiteral("error"), error}};
}

// The rule calendar-helper.py applies, again here: never write to the host's
// Akonadi from a nested session or a test's configuration directory.
bool realSession()
{
    if (qEnvironmentVariable("BUCHHWIN_NESTED") == QLatin1String("1"))
        return false;
    const QString config = qEnvironmentVariable("XDG_CONFIG_HOME");
    if (config.isEmpty())
        return true;
    const QString home = QDir::homePath() + QStringLiteral("/.config");
    return QFileInfo(config).canonicalFilePath() == QFileInfo(home).canonicalFilePath();
}

// Runs a job to its end. A job that does not answer ends the program: its
// session would hold every later job behind it.
bool run(KJob *job, QString *error)
{
    job->setAutoDelete(false);
    QEventLoop loop;
    bool done = false;
    QObject::connect(job, &KJob::result, &loop, [&] { done = true; loop.quit(); });
    QTimer::singleShot(timeoutMs, &loop, &QEventLoop::quit);
    loop.exec();
    if (!done) {
        answer(failure(QStringLiteral("Akonadi did not answer.")));
        std::fflush(stdout);
        std::_Exit(1);
    }
    if (job->error()) {
        *error = job->errorString();
        return false;
    }
    return true;
}

QJsonObject copyItem(const Akonadi::Item &item)
{
    return {{QStringLiteral("id"), double(item.id())},
            {QStringLiteral("revision"), item.revision()},
            {QStringLiteral("collection"), double(item.parentCollection().id())},
            {QStringLiteral("text"), QString::fromUtf8(item.payloadData())}};
}

// Ids are JSON numbers; 0 or a missing one is no id.
Akonadi::Item::Id idOf(const QJsonObject &request, const QString &key)
{
    return Akonadi::Item::Id(request.value(key).toDouble(0));
}

QJsonObject collections()
{
    auto *job = new Akonadi::CollectionFetchJob(Akonadi::Collection::root(), Akonadi::CollectionFetchJob::Recursive);
    QString error;
    const bool ok = run(job, &error);
    QJsonArray calendars;
    if (ok) {
        for (const Akonadi::Collection &collection : job->collections()) {
            if (!collection.contentMimeTypes().contains(eventMime))
                continue;
            calendars.append(QJsonObject{{QStringLiteral("id"), double(collection.id())},
                                         {QStringLiteral("name"), collection.name()},
                                         {QStringLiteral("resource"), collection.resource()},
                                         {QStringLiteral("writable"),
                                          bool(collection.rights() & Akonadi::Collection::CanCreateItem)}});
        }
    }
    delete job;
    if (!ok)
        return failure(error);
    return {{QStringLiteral("ok"), true}, {QStringLiteral("calendars"), calendars}};
}

QJsonObject items(const QJsonObject &request)
{
    const auto collection = idOf(request, QStringLiteral("collection"));
    if (collection <= 0)
        return failure(QStringLiteral("No calendar was named."));
    auto *job = new Akonadi::ItemFetchJob(Akonadi::Collection(collection));
    job->fetchScope().fetchFullPayload(true);
    QString error;
    const bool ok = run(job, &error);
    QJsonArray list;
    if (ok) {
        // Their own parent is an internal reference here (a negative id), not the calendar.
        for (const Akonadi::Item &item : job->items()) {
            QJsonObject copy = copyItem(item);
            copy.insert(QStringLiteral("collection"), double(collection));
            list.append(copy);
        }
    }
    delete job;
    if (!ok)
        return failure(error);
    return {{QStringLiteral("ok"), true}, {QStringLiteral("items"), list}};
}

QJsonObject item(const QJsonObject &request)
{
    const auto id = idOf(request, QStringLiteral("id"));
    if (id <= 0)
        return failure(QStringLiteral("No event was named."));
    auto *job = new Akonadi::ItemFetchJob(Akonadi::Item(id));
    job->fetchScope().fetchFullPayload(true);
    // Fetched by id, an item knows no calendar unless it is asked for - and an
    // exception has to be created in the same calendar as its series.
    job->fetchScope().setAncestorRetrieval(Akonadi::ItemFetchScope::Parent);
    QString error;
    const bool ok = run(job, &error);
    QJsonValue found = QJsonValue::Null;
    if (ok && !job->items().isEmpty())
        found = copyItem(job->items().constFirst());
    delete job;
    if (!ok)
        return failure(error);
    return {{QStringLiteral("ok"), true}, {QStringLiteral("item"), found}};
}

QJsonObject create(const QJsonObject &request)
{
    const auto collection = idOf(request, QStringLiteral("collection"));
    if (collection <= 0)
        return failure(QStringLiteral("No calendar was named."));
    Akonadi::Item item(eventMime);
    item.setPayloadFromData(request.value(QStringLiteral("text")).toString().toUtf8());
    auto *job = new Akonadi::ItemCreateJob(item, Akonadi::Collection(collection));
    QString error;
    const bool ok = run(job, &error);
    const double id = ok ? double(job->item().id()) : 0;
    delete job;
    if (!ok)
        return failure(error);
    return {{QStringLiteral("ok"), true}, {QStringLiteral("id"), id}};
}

QJsonObject modify(const QJsonObject &request)
{
    const auto id = idOf(request, QStringLiteral("id"));
    if (id <= 0)
        return failure(QStringLiteral("No event was named."));
    Akonadi::Item item(id);
    // The revision it was read at: a change from another client in between is a
    // conflict, not overwritten.
    item.setRevision(request.value(QStringLiteral("revision")).toInt());
    item.setMimeType(eventMime);
    item.setPayloadFromData(request.value(QStringLiteral("text")).toString().toUtf8());
    auto *job = new Akonadi::ItemModifyJob(item);
    QString error;
    const bool ok = run(job, &error);
    delete job;
    return ok ? QJsonObject{{QStringLiteral("ok"), true}} : failure(error);
}

QJsonObject remove(const QJsonObject &request)
{
    const auto id = idOf(request, QStringLiteral("id"));
    if (id <= 0)
        return failure(QStringLiteral("No event was named."));
    auto *job = new Akonadi::ItemDeleteJob(Akonadi::Item(id));
    QString error;
    const bool ok = run(job, &error);
    delete job;
    return ok ? QJsonObject{{QStringLiteral("ok"), true}} : failure(error);
}

QJsonObject handle(const std::string &line)
{
    QJsonParseError parsed;
    const QJsonDocument document = QJsonDocument::fromJson(QByteArray::fromStdString(line), &parsed);
    if (parsed.error != QJsonParseError::NoError || !document.isObject())
        return failure(QStringLiteral("The request could not be read."));
    const QJsonObject request = document.object();
    const QString op = request.value(QStringLiteral("op")).toString();
    if (op == QLatin1String("collections"))
        return collections();
    if (op == QLatin1String("items"))
        return items(request);
    if (op == QLatin1String("item"))
        return item(request);
    if (op == QLatin1String("create") || op == QLatin1String("modify") || op == QLatin1String("delete")) {
        if (!realSession())
            return failure(QStringLiteral("Calendar writes only run in the real session."));
        if (op == QLatin1String("create"))
            return create(request);
        if (op == QLatin1String("modify"))
            return modify(request);
        return remove(request);
    }
    return failure(QStringLiteral("Unknown request."));
}

} // namespace

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    QCoreApplication::setApplicationName(QStringLiteral("buchhwin-akonadi-bridge"));
    // Nothing is built or connected until the first request: Akonadi's session
    // starts with the first job.
    std::string line;
    while (std::getline(std::cin, line)) {
        if (line.find_first_not_of(" \t\r") == std::string::npos)
            continue;
        answer(handle(line));
    }
    return 0;
}
