package tablescope.api;

import java.sql.Connection;
import java.sql.SQLException;
import java.time.Instant;
import java.time.format.DateTimeFormatter;
import java.time.format.DateTimeFormatterBuilder;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.concurrent.CompletableFuture;
import tablescope.db.Database;
import tablescope.db.DatabaseType;
import tablescope.db.DatabaseUnavailableException;
import tablescope.db.Index;
import tablescope.db.IndexCounters;
import tablescope.db.Session;
import tablescope.db.TableCounters;

/**
 * Builds the JSON of docs/api-contract.md, and holds the rules that are the same for every type of database. Knows nothing about
 * HTTP or SQL.
 */
public final class Responses {

    private static final String API_VERSION = "1";

    /** Always with milliseconds, because clients compare the texts. */
    private static final DateTimeFormatter TIME = new DateTimeFormatterBuilder().appendInstant(3).toFormatter();

    private final Map<String, Database> databases = new LinkedHashMap<>();

    public Responses(List<Database> databases) {
        databases.forEach(database -> this.databases.put(database.id(), database));
    }

    public String health() {
        return Json.write(object("status", "ok", "version", API_VERSION, "timestamp", now()));
    }

    /** Checks all at once, so that one that hangs does not hide the others. */
    public String databases() {
        Map<Database, CompletableFuture<Database.State>> checks = new LinkedHashMap<>();
        databases.values().forEach(database -> checks.put(database, database.check()));
        List<Object> list = new ArrayList<>();
        List<Object> unavailable = new ArrayList<>();
        for (Database database : checks.keySet()) {
            Database.State state = checks.get(database).join();
            if (state.readable()) {
                Map<String, Object> fields = object("db_id", database.id(), "label", database.label(),
                        "platform", database.type().platform());
                addIfKnown(fields, "type", database.type().kind());
                if (state.indexActivity()) {
                    fields.put("index_activity", true);
                }
                list.add(fields);
            } else {
                unavailable.add(database.id());
            }
        }
        Map<String, Object> body = object("databases", list);
        if (!unavailable.isEmpty()) {
            body.put("unavailable_db_ids", unavailable);
        }
        return Json.write(body);
    }

    /** Empty if there is no such database, or if it cannot be read now. The same goes for the methods below. */
    public Optional<String> sessions(String databaseId) throws SQLException {
        return read(databaseId, (database, connection) -> {
            DatabaseType type = database.type();
            List<Object> list = new ArrayList<>();
            for (Session session : type.sessions(connection)) {
                Map<String, Object> fields = object("session_id", session.id(), "username", session.username());
                addIfKnown(fields, "pid", session.pid());
                addIfKnown(fields, "client_type", session.clientType());
                addIfKnown(fields, "client_address", session.clientAddress());
                addIfKnown(fields, "started_at", format(session.startedAt()));
                list.add(fields);
            }
            return object("sessions", list);
        });
    }

    /** The names, flags and fields of the indexes. */
    public Optional<String> indexes(String databaseId) throws SQLException {
        return read(databaseId, (database, connection) -> {
            List<Object> tables = new ArrayList<>();
            if (database.hasIndexActivity(connection)) {
                database.type().indexes(connection).forEach((table, indexes) -> tables.add(
                        object("table_name", table, "indexes", indexes.stream().map(Responses::index).toList())));
            }
            return object("tables", tables);
        });
    }

    public Optional<String> stats(String databaseId, boolean withIndexes) throws SQLException {
        return read(databaseId, (database, connection) -> {
            DatabaseType type = database.type();
            IndexReader indexes = withIndexes && database.hasIndexActivity(connection) ? () -> type.indexCounters(connection) : null;
            return stats(type, connection, () -> type.counters(connection), indexes);
        });
    }

    public Optional<String> sessionStats(String databaseId, long sessionId, boolean withIndexes) throws SQLException {
        return read(databaseId, (database, connection) -> {
            DatabaseType type = database.type();
            Session session = type.session(connection, sessionId).orElse(null);
            IndexReader indexes = session != null && withIndexes && database.hasIndexActivity(connection)
                    ? () -> type.indexCounters(connection, session) : null;
            Map<String, Object> body = stats(type, connection,
                    () -> session == null ? List.of() : type.counters(connection, session), indexes);
            // If the session ended meanwhile, the counters may be those of the next one with its number
            if (session != null && !isSame(session, type.session(connection, sessionId).orElse(null))) {
                body.put("tables", List.of());
            } else if (session != null) {
                addIfKnown(body, "session_started_at", format(session.startedAt()));
            }
            return body;
        });
    }

    private static boolean isSame(Session before, Session after) {
        return after != null && Objects.equals(before.startedAt(), after.startedAt())
                && Objects.equals(before.internalNumber(), after.internalNumber());
    }

    @FunctionalInterface
    private interface CounterReader {
        List<TableCounters> read() throws SQLException;
    }

    @FunctionalInterface
    private interface IndexReader {
        Map<String, List<IndexCounters>> read() throws SQLException;
    }

    /**
     * If the counters are reset meanwhile, some are from before that, so it reads them again. If that happens twice, an error is
     * better than wrong counters, because clients keep what they have.
     */
    private static Map<String, Object> stats(DatabaseType type, Connection connection, CounterReader reader,
            IndexReader indexReader) throws SQLException {
        for (int attempt = 1; attempt <= 2; attempt++) {
            Instant since = type.countingSince(connection);
            List<TableCounters> counters = reader.read();
            Map<String, List<IndexCounters>> indexes = indexReader == null ? null : indexReader.read();
            if (Objects.equals(since, type.countingSince(connection))) {
                Map<String, Object> body = object("timestamp", now());
                addIfKnown(body, "counting_since", format(since));
                body.put("tables", counters.stream().map(table -> table(table, indexes)).toList());
                return body;
            }
        }
        throw new IllegalStateException("The statistics were reset during both reads");
    }

    private static Map<String, Object> table(TableCounters table, Map<String, List<IndexCounters>> indexes) {
        Map<String, Object> fields = object("table_name", table.table(), "reads", table.reads(), "creates", table.creates(),
                "updates", table.updates(), "deletes", table.deletes());
        if (!table.counted()) {
            fields.put("counted", false);
        }
        if (indexes != null) {
            fields.put("indexes", indexes.getOrDefault(table.table(), List.of()).stream().map(Responses::indexCounters).toList());
        }
        return fields;
    }

    private static Map<String, Object> indexCounters(IndexCounters index) {
        Map<String, Object> fields = object("index_name", index.index(), "reads", index.reads());
        if (!index.counted()) {
            fields.put("counted", false);
        }
        return fields;
    }

    private static Map<String, Object> index(Index index) {
        Map<String, Object> fields = object("index_name", index.name());
        if (index.primary()) {
            fields.put("primary", true);
        }
        if (index.unique()) {
            fields.put("unique", true);
        }
        if (!index.fields().isEmpty()) {
            fields.put("fields", index.fields());
        }
        return fields;
    }

    @FunctionalInterface
    private interface BodyReader {
        Map<String, Object> read(Database database, Connection connection) throws SQLException;
    }

    private Optional<String> read(String databaseId, BodyReader reader) throws SQLException {
        Database database = databases.get(databaseId);
        if (database == null) {
            return Optional.empty();
        }
        try {
            return Optional.of(Json.write(database.read(connection -> reader.read(database, connection))));
        } catch (DatabaseUnavailableException e) {
            return Optional.empty();
        }
    }

    private static String now() {
        return format(Instant.now());
    }

    private static String format(Instant time) {
        return time == null ? null : TIME.format(time);
    }

    private static void addIfKnown(Map<String, Object> fields, String name, Object value) {
        if (value != null && !value.equals("")) {
            fields.put(name, value);
        }
    }

    /** Keeps the order of the fields, and allows null. */
    private static Map<String, Object> object(Object... namesAndValues) {
        Map<String, Object> fields = new LinkedHashMap<>();
        for (int i = 0; i < namesAndValues.length; i += 2) {
            fields.put((String) namesAndValues[i], namesAndValues[i + 1]);
        }
        return fields;
    }
}
