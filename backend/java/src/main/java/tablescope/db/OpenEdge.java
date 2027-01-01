package tablescope.db;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.format.DateTimeFormatter;
import java.time.format.DateTimeFormatterBuilder;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;

/** Reads the virtual system tables of OpenEdge with SQL. The same as data/TableStats.cls of backend/oeabl. */
final class OpenEdge implements DatabaseType {

    /** For example 2027-01-01 18:57:26.180+10:00 */
    private static final DateTimeFormatter TIME = new DateTimeFormatterBuilder()
            .append(DateTimeFormatter.ISO_LOCAL_DATE).appendLiteral(' ')
            .append(DateTimeFormatter.ISO_LOCAL_TIME).appendOffset("+HH:MM", "+00:00")
            .toFormatter();

    /**
     * SUBSTRING gives the whole name too. Without it, one name of more than 16 characters is an error for the whole list,
     * because that is the SQL width of the field.
     */
    private static final String SESSIONS = """
            SELECT "_Connect-Id", "_Connect-Usr", SUBSTRING("_Connect-Name", 1, 1000), "_Connect-Pid", "_Connect-ClientType",
                   "_Connect-IPAddress", "_Connect-Time-TZ"
            FROM PUB."_Connect" WHERE "_Connect-Type" IN ('SELF', 'REMC', 'BTCH')""";

    @Override
    public String platform() {
        return "OpenEdge";
    }

    @Override
    public String kind() {
        return "PROGRESS";
    }

    @Override
    public String driverClass() {
        return "com.ddtek.jdbc.openedge.OpenEdgeDriver";
    }

    @Override
    public String driverFile() {
        return "openedge.jar from the folder java of your OpenEdge installation";
    }

    /** By default the driver tries for 5 seconds before it says that a database is down. */
    @Override
    public Map<String, String> driverOptions() {
        return Map.of("connectionRetryCount", "0");
    }

    /** With this isolation level OpenEdge locks nothing, and refuses statements that change something. */
    @Override
    public void prepare(Connection connection) throws SQLException {
        connection.setTransactionIsolation(Connection.TRANSACTION_READ_UNCOMMITTED);
    }

    @Override
    public Instant countingSince(Connection connection) throws SQLException {
        List<String> times = query(connection, "SELECT \"_DbStatus-ZeroStatsDate-TZ\" FROM PUB.\"_DbStatus\"", row -> row.getString(1));
        return times.isEmpty() ? null : parseTime(times.get(0));
    }

    @Override
    public List<TableCounters> counters(Connection connection) throws SQLException {
        return counters(connection, """
                SELECT "_TableStat-Id", "_TableStat-Read", "_TableStat-Create", "_TableStat-Update", "_TableStat-Delete"
                FROM PUB."_TableStat"
                """);
    }

    /**
     * _UserTableStat has an index only on its record number. Any other condition reads the records of all sessions before this
     * one. Each session has a block of records of the same size, in the order of _Connect-Usr from 0, so session 1 starts after
     * one block.
     */
    @Override
    public List<TableCounters> counters(Connection connection, Session session) throws SQLException {
        // 0 is the database itself
        if (session.internalNumber() == null || session.internalNumber() <= 0) {
            return List.of();
        }
        List<Long> first = query(connection,
                "SELECT TOP 1 \"_UserTableStat-Id\" FROM PUB.\"_UserTableStat\" WHERE \"_UserTableStat-Conn\" = 1", row -> row.getLong(1));
        if (first.isEmpty()) {
            return tables(connection).values().stream().map(TableCounters::notCounted).toList();
        }
        long blockSize = first.get(0) - 1;
        long user = session.internalNumber();
        return counters(connection, """
                SELECT "_UserTableStat-Num", "_UserTableStat-Read", "_UserTableStat-Create", "_UserTableStat-Update",
                       "_UserTableStat-Delete"
                FROM PUB."_UserTableStat"
                WHERE "_UserTableStat-Id" > ? AND "_UserTableStat-Id" <= ? AND "_UserTableStat-Conn" = ?""",
                user * blockSize, (user + 1) * blockSize, user);
    }

    @Override
    public List<Session> sessions(Connection connection) throws SQLException {
        return query(connection, SESSIONS, OpenEdge::session);
    }

    @Override
    public Optional<Session> session(Connection connection, long id) throws SQLException {
        // The field is an integer, and a larger number would be an error
        if (id > Integer.MAX_VALUE) {
            return Optional.empty();
        }
        return query(connection, SESSIONS + " AND \"_Connect-Id\" = ?", OpenEdge::session, id).stream().findFirst();
    }

    private static Session session(ResultSet row) throws SQLException {
        int internalNumber = row.getInt(2);
        boolean known = !row.wasNull();
        long pid = row.getLong(4);
        return new Session(row.getLong(1), known ? internalNumber : null, text(row, 3), pid > 0 ? pid : null, text(row, 5),
                text(row, 6), parseTime(row.getString(7)));
    }

    /** Some values end with spaces, such as "ABL ". */
    private static String text(ResultSet row, int column) throws SQLException {
        String text = row.getString(column);
        return text == null ? null : text.stripTrailing();
    }

    /** Every table, also those without a record: they are outside the range that the database counts (-tablerangesize). */
    private static List<TableCounters> counters(Connection connection, String sql, Object... parameters) throws SQLException {
        Map<Integer, TableCounters> counters = new LinkedHashMap<>();
        tables(connection).forEach((number, name) -> counters.put(number, TableCounters.notCounted(name)));
        for (Counted record : query(connection, sql, Counted::new, parameters)) {
            counters.computeIfPresent(record.table, (number, table) -> table.counted() ? table : new TableCounters(
                    table.table(), record.reads, record.creates, record.updates, record.deletes, true));
        }
        return List.copyOf(counters.values());
    }

    /** One record of _TableStat or _UserTableStat. */
    private record Counted(int table, long reads, long creates, long updates, long deletes) {

        Counted(ResultSet row) throws SQLException {
            this(row.getInt(1), row.getLong(2), row.getLong(3), row.getLong(4), row.getLong(5));
        }
    }

    /** The names of the tables by their numbers. */
    private static Map<Integer, String> tables(Connection connection) throws SQLException {
        List<Table> tables = query(connection, """
                SELECT "_File-Number", "_File-Name", "_Owner" FROM PUB."_File" WHERE "_File-Number" > 0 AND "_Tbl-Type" = 'T'
                """, row -> new Table(row.getInt(1), row.getString(2), row.getString(3)));
        return uniqueNames(tables);
    }

    record Table(int number, String name, String owner) {
    }

    /**
     * Tables made with SQL can have the same name if their owners differ. The owner is added only then, to all but PUB. Capitals
     * make no difference in ABL, and SQL writes names in capitals, so customer and CUSTOMER are the same name.
     */
    static Map<Integer, String> uniqueNames(List<Table> tables) {
        Map<String, Integer> uses = new HashMap<>();
        tables.forEach(table -> uses.merge(table.name().toLowerCase(Locale.ROOT), 1, Integer::sum));
        Map<Integer, String> names = new LinkedHashMap<>();
        for (Table table : tables) {
            boolean unique = uses.get(table.name().toLowerCase(Locale.ROOT)) == 1 || "PUB".equalsIgnoreCase(table.owner());
            names.put(table.number(), unique ? table.name() : table.owner() + "." + table.name());
        }
        return names;
    }

    static Instant parseTime(String text) {
        return text == null ? null : OffsetDateTime.parse(text.strip(), TIME).toInstant();
    }

    @FunctionalInterface
    private interface RowReader<T> {
        T read(ResultSet row) throws SQLException;
    }

    /** Without a query timeout, because the driver accepts one but ignores it. {@link Database} has a time limit instead. */
    private static <T> List<T> query(Connection connection, String sql, RowReader<T> reader, Object... parameters)
            throws SQLException {
        try (PreparedStatement statement = connection.prepareStatement(sql)) {
            for (int i = 0; i < parameters.length; i++) {
                statement.setObject(i + 1, parameters[i]);
            }
            List<T> rows = new ArrayList<>();
            try (ResultSet result = statement.executeQuery()) {
                while (result.next()) {
                    rows.add(reader.read(result));
                }
            }
            return rows;
        }
    }
}
