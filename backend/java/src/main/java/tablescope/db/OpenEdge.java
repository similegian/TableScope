package tablescope.db;

import static tablescope.db.Sql.query;

import java.sql.Connection;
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

    /** What index activity needs, besides _File. */
    static final List<String> INDEX_TABLES = List.of("_Index", "_Index-Field", "_Field", "_IndexStat", "_UserIndexStat");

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

    @Override
    public List<TableCounters> counters(Connection connection, Session session) throws SQLException {
        if (!hasCounters(session)) {
            return List.of();
        }
        Long blockSize = blockSize(connection, "_UserTableStat");
        if (blockSize == null) {
            return tables(connection).values().stream().map(TableCounters::notCounted).toList();
        }
        long user = session.internalNumber();
        return counters(connection, """
                SELECT "_UserTableStat-Num", "_UserTableStat-Read", "_UserTableStat-Create", "_UserTableStat-Update",
                       "_UserTableStat-Delete"
                FROM PUB."_UserTableStat"
                WHERE "_UserTableStat-Id" > ? AND "_UserTableStat-Id" <= ? AND "_UserTableStat-Conn" = ?""",
                user * blockSize, (user + 1) * blockSize, user);
    }

    /** 0 is the database itself. */
    private static boolean hasCounters(Session session) {
        return session.internalNumber() != null && session.internalNumber() > 0;
    }

    /**
     * How many records each session has in _UserTableStat or _UserIndexStat, or null if the database counts nothing for
     * sessions. These tables have an index only on their record number. Any other condition reads the records of all sessions
     * before this one. Each session has a block of records of the same size, in the order of _Connect-Usr from 0, so session 1
     * starts after one block.
     */
    private static Long blockSize(Connection connection, String table) throws SQLException {
        List<Long> first = query(connection,
                "SELECT TOP 1 \"" + table + "-Id\" FROM PUB.\"" + table + "\" WHERE \"" + table + "-Conn\" = 1",
                row -> row.getLong(1));
        return first.isEmpty() ? null : first.get(0) - 1;
    }

    /** An error if the user may not read one of the tables. */
    @Override
    public boolean hasIndexActivity(Connection connection) throws SQLException {
        for (String table : INDEX_TABLES) {
            query(connection, "SELECT TOP 1 1 FROM PUB.\"" + table + "\"", row -> 1);
        }
        return true;
    }

    /**
     * Also inactive indexes, and the one that a table without indexes has, as in the ABL backend. That one has a field without a
     * name, which is left out.
     */
    @Override
    public Map<String, List<Index>> indexes(Connection connection) throws SQLException {
        Map<Long, String> fieldNames = new HashMap<>();
        query(connection, "SELECT ROWID, \"_Field-Name\" FROM PUB.\"_Field\"",
                row -> fieldNames.put(row.getLong(1), row.getString(2)));
        Map<Long, List<String>> fields = new HashMap<>();
        query(connection, """
                SELECT "_Index-Recid", "_Field-Recid" FROM PUB."_Index-Field" ORDER BY "_Index-Recid", "_Index-Seq"
                """, row -> {
            String name = fieldNames.get(row.getLong(2));
            List<String> names = fields.computeIfAbsent(row.getLong(1), index -> new ArrayList<>());
            return name != null && !name.isEmpty() && names.add(name);
        });

        Map<String, List<Index>> indexes = new LinkedHashMap<>();
        indexRecords(connection).forEach((table, records) -> indexes.put(table, records.stream()
                .map(index -> new Index(index.name, index.primary, index.unique, fields.getOrDefault(index.recid, List.of())))
                .toList()));
        return indexes;
    }

    @Override
    public Map<String, List<IndexCounters>> indexCounters(Connection connection) throws SQLException {
        return indexCounters(connection, reads(connection,
                "SELECT \"_IndexStat-id\", \"_IndexStat-read\" FROM PUB.\"_IndexStat\""));
    }

    @Override
    public Map<String, List<IndexCounters>> indexCounters(Connection connection, Session session) throws SQLException {
        Long blockSize = hasCounters(session) ? blockSize(connection, "_UserIndexStat") : null;
        if (blockSize == null) {
            return indexCounters(connection, Map.of());
        }
        long user = session.internalNumber();
        return indexCounters(connection, reads(connection, """
                SELECT "_UserIndexStat-Num", "_UserIndexStat-read" FROM PUB."_UserIndexStat"
                WHERE "_UserIndexStat-Id" > ? AND "_UserIndexStat-Id" <= ? AND "_UserIndexStat-Conn" = ?""",
                user * blockSize, (user + 1) * blockSize, user));
    }

    /** The reads by the number of the index. */
    private static Map<Integer, Long> reads(Connection connection, String sql, Object... parameters) throws SQLException {
        Map<Integer, Long> reads = new HashMap<>();
        query(connection, sql, row -> reads.put(row.getInt(1), row.getLong(2)), parameters);
        return reads;
    }

    /** An index without a record is outside the range that the database counts (-indexrangesize). */
    private static Map<String, List<IndexCounters>> indexCounters(Connection connection, Map<Integer, Long> reads)
            throws SQLException {
        Map<String, List<IndexCounters>> counters = new LinkedHashMap<>();
        indexRecords(connection).forEach((table, records) -> counters.put(table, records.stream()
                .map(index -> new IndexCounters(index.name, reads.getOrDefault(index.number, 0L), reads.containsKey(index.number)))
                .toList()));
        return counters;
    }

    private record IndexRecord(long recid, String name, int number, boolean primary, boolean unique) {
    }

    /** The records of _Index of every table, by its name. */
    private static Map<String, List<IndexRecord>> indexRecords(Connection connection) throws SQLException {
        Map<Integer, String> names = tables(connection);
        Map<Long, List<IndexRecord>> ofFiles = new HashMap<>();
        Map<Long, Long> primaryIndexes = new HashMap<>();
        Map<Long, Integer> files = new LinkedHashMap<>();
        query(connection, """
                SELECT ROWID, "_File-Number", "_Prime-Index" FROM PUB."_File" WHERE "_File-Number" > 0 AND "_Tbl-Type" = 'T'
                """, row -> {
            primaryIndexes.put(row.getLong(1), row.getLong(3));
            return files.put(row.getLong(1), row.getInt(2));
        });
        query(connection, "SELECT ROWID, \"_File-Recid\", \"_Index-Name\", \"_idx-num\", \"_Unique\" FROM PUB.\"_Index\"", row -> {
            long recid = row.getLong(1);
            long file = row.getLong(2);
            return ofFiles.computeIfAbsent(file, key -> new ArrayList<>()).add(new IndexRecord(recid, row.getString(3),
                    row.getInt(4), Long.valueOf(recid).equals(primaryIndexes.get(file)), row.getBoolean(5)));
        });

        return byTableName(files, names, ofFiles);
    }

    /**
     * What each file has, by the name of its table. A table that was created after the names were read has none yet, and
     * is left out.
     */
    static <T> Map<String, List<T>> byTableName(Map<Long, Integer> files, Map<Integer, String> names, Map<Long, List<T>> ofFiles) {
        Map<String, List<T>> byName = new LinkedHashMap<>();
        files.forEach((file, number) -> {
            String name = names.get(number);
            if (name != null) {
                byName.put(name, ofFiles.getOrDefault(file, List.of()));
            }
        });
        return byName;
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
            names.put(table.number(), unique
                    ? TableCounters.quoted(table.name())
                    : TableCounters.quoted(table.owner()) + "." + TableCounters.quoted(table.name()));
        }
        return names;
    }

    static Instant parseTime(String text) {
        return text == null ? null : OffsetDateTime.parse(text.strip(), TIME).toInstant();
    }
}
