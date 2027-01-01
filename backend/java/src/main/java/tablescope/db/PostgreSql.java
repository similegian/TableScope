package tablescope.db;

import static tablescope.db.Sql.query;

import java.sql.Connection;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.Map;
import java.util.Optional;

/**
 * Reads the statistics views of PostgreSQL. Each query has to be a transaction of its own, as it is by default, because PostgreSQL
 * keeps showing the same counters until the end of a transaction.
 */
final class PostgreSql implements DatabaseType {

    /**
     * The process number of the server identifies a session. There is no process number of the client. What the client calls itself
     * is the best that is known about its kind.
     */
    private static final String SESSIONS = """
            SELECT pid, usename, application_name, host(client_addr), backend_start
            FROM pg_stat_activity WHERE datname = current_database() AND backend_type = 'client backend'""";

    @Override
    public String platform() {
        return "PostgreSQL";
    }

    /** PostgreSQL has only one kind. */
    @Override
    public String kind() {
        return null;
    }

    @Override
    public String driverClass() {
        return "org.postgresql.Driver";
    }

    @Override
    public String driverFile() {
        return "postgresql-<version>.jar from https://jdbc.postgresql.org";
    }

    /** With the timeout, in seconds, a read that {@link Database} has given up ends by itself. */
    @Override
    public Map<String, String> driverOptions() {
        return Map.of("ApplicationName", "TableScope", "socketTimeout", "5");
    }

    /** Without the role, PostgreSQL hides most of the other sessions, and the list would be wrong without an error. */
    @Override
    public void prepare(Connection connection) throws SQLException {
        try (Statement statement = connection.createStatement()) {
            statement.execute("SET default_transaction_read_only = on");
        }
        if (!query(connection, "SELECT pg_has_role('pg_read_all_stats', 'USAGE')", row -> row.getBoolean(1)).get(0)) {
            throw new SQLException("The user needs the role pg_read_all_stats");
        }
    }

    /**
     * Not the start of the server, because the counters survive a normal restart. They are lost in two ways:
     *
     * <ul>
     * <li>A reset, also of a single table, sets the time of the database.
     * <li>A crash sets all counters to zero, but removes the time of the database. Only the statistics of the whole server have the
     * time then. They can also be reset one by one, which says nothing about tables, so the oldest time counts.
     * </ul>
     */
    @Override
    public Instant countingSince(Connection connection) throws SQLException {
        return query(connection, """
                SELECT GREATEST(
                    (SELECT stats_reset FROM pg_stat_database WHERE datname = current_database()),
                    LEAST((SELECT stats_reset FROM pg_stat_bgwriter), (SELECT stats_reset FROM pg_stat_archiver)))
                """, row -> time(row, 1)).get(0);
    }

    /**
     * Without partitioned tables, which have no rows of their own: PostgreSQL counts the activity at their partitions. Also without
     * temporary tables, which belong to one session, and can have the same name in many.
     */
    @Override
    public List<TableCounters> counters(Connection connection) throws SQLException {
        return query(connection, """
                SELECT schemaname, t.relname, seq_tup_read + COALESCE(idx_tup_fetch, 0), n_tup_ins, n_tup_upd, n_tup_del,
                       current_setting('track_counts')::boolean
                FROM pg_stat_user_tables t JOIN pg_class c ON c.oid = t.relid
                WHERE c.relkind <> 'p' AND c.relpersistence <> 't'
                """, PostgreSql::table);
    }

    private static TableCounters table(ResultSet row) throws SQLException {
        String name = name(row.getString(1), row.getString(2));
        return row.getBoolean(7)
                ? new TableCounters(name, row.getLong(3), row.getLong(4), row.getLong(5), row.getLong(6), true)
                : TableCounters.notCounted(name);
    }

    /**
     * With the schema, except for public. It does not depend on the other tables, because pins and thresholds are saved under the
     * name, and a new table in one schema must not rename a table in another.
     */
    static String name(String schema, String table) {
        return schema.equals("public") ? quoted(table) : quoted(schema) + "." + quoted(table);
    }

    /** Only if needed to tell a dot in a name from the one after the schema. */
    private static String quoted(String name) {
        return name.contains(".") || name.contains("\"") ? '"' + name.replace("\"", "\"\"") + '"' : name;
    }

    /** PostgreSQL has no counters per session. */
    @Override
    public List<TableCounters> counters(Connection connection, Session session) {
        return List.of();
    }

    @Override
    public List<Session> sessions(Connection connection) throws SQLException {
        return query(connection, SESSIONS, PostgreSql::session);
    }

    @Override
    public Optional<Session> session(Connection connection, long id) throws SQLException {
        return query(connection, SESSIONS + " AND pid = ?", PostgreSql::session, id).stream().findFirst();
    }

    private static Session session(ResultSet row) throws SQLException {
        return new Session(row.getLong(1), null, row.getString(2), null, row.getString(3), row.getString(4), time(row, 5));
    }

    private static Instant time(ResultSet row, int column) throws SQLException {
        OffsetDateTime time = row.getObject(column, OffsetDateTime.class);
        return time == null ? null : time.toInstant();
    }
}
