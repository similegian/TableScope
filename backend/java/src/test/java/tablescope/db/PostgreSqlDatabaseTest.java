package tablescope.db;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.sql.Connection;
import java.sql.SQLException;
import java.sql.Statement;
import java.time.Instant;
import java.util.List;
import java.util.Set;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.junit.jupiter.api.TestInstance.Lifecycle;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import tablescope.api.Responses;

/** With a real database. GitHub has one, so this runs for every pull request. */
@EnabledIfEnvironmentVariable(named = "POSTGRESQL_BIN", matches = ".+", disabledReason = "Needs PostgreSQL")
@TestInstance(Lifecycle.PER_CLASS)
class PostgreSqlDatabaseTest {

    private final PostgreSql type = new PostgreSql();
    private PostgreSqlTestDatabase testDatabase;
    private Database database;
    private Connection owner;

    @BeforeAll
    void createDatabase() throws Exception {
        testDatabase = new PostgreSqlTestDatabase();
        try (Connection connection = testDatabase.connectAsOwner("postgres")) {
            execute(connection, "CREATE DATABASE " + PostgreSqlTestDatabase.NAME);
            // As in the README
            execute(connection, "CREATE USER tablescope PASSWORD '" + PostgreSqlTestDatabase.PASSWORD + "'");
        }
        try (Connection connection = testDatabase.connectAsOwner(PostgreSqlTestDatabase.NAME)) {
            execute(connection, "CREATE TABLE customer (id integer PRIMARY KEY, name text)");
            execute(connection, "CREATE SCHEMA sales");
            execute(connection, "CREATE TABLE sales.customer (id integer)");
            execute(connection, "CREATE TABLE sales.invoice (id integer)");
            execute(connection, "CREATE TABLE \"sales.customer\" (id integer)");
            execute(connection, "CREATE TABLE measurement (id integer) PARTITION BY RANGE (id)");
            execute(connection, "CREATE TABLE measurement_1 PARTITION OF measurement FOR VALUES FROM (0) TO (100)");
        }
        database = testDatabase.connect("tablescope");
    }

    @AfterAll
    void deleteDatabase() throws Exception {
        if (testDatabase != null) {
            testDatabase.delete();
        }
    }

    @BeforeEach
    void connectOwner() throws SQLException {
        owner = testDatabase.connectAsOwner(PostgreSqlTestDatabase.NAME);
    }

    @AfterEach
    void disconnectOwner() throws SQLException {
        owner.close();
    }

    private static void execute(Connection connection, String sql) throws SQLException {
        try (Statement statement = connection.createStatement()) {
            statement.execute(sql);
        }
    }

    /** Also makes PostgreSQL publish the counters at once, which can take 10 seconds otherwise. */
    private void work(String... statements) throws SQLException {
        for (String sql : statements) {
            execute(owner, sql);
        }
        execute(owner, "SELECT pg_stat_force_next_flush()");
    }

    private TableCounters counters(String table) throws Exception {
        return database.read(type::counters).stream().filter(other -> other.table().equals(table)).findFirst().orElseThrow();
    }

    private Instant since() throws Exception {
        return database.read(type::countingSince);
    }

    private static TableCounters growth(TableCounters before, TableCounters after) {
        return new TableCounters(after.table(), after.reads() - before.reads(), after.creates() - before.creates(),
                after.updates() - before.updates(), after.deletes() - before.deletes(), after.counted());
    }

    @Test
    void countsKnownActivity() throws Exception {
        TableCounters before = counters("customer");
        work("INSERT INTO customer SELECT n, 'x' FROM generate_series(1, 5) n");
        TableCounters created = counters("customer");
        assertEquals(new TableCounters("customer", 0, 5, 0, 0, true), growth(before, created));

        work("UPDATE customer SET name = 'y' WHERE id <= 2", "DELETE FROM customer WHERE id = 5");
        TableCounters changed = counters("customer");
        // The changes need reads too, but how many is up to PostgreSQL
        assertEquals(new TableCounters("customer", changed.reads() - created.reads(), 0, 2, 1, true), growth(created, changed));

        work("SET enable_indexscan = off", "SET enable_bitmapscan = off", "SELECT * FROM customer");
        TableCounters scanned = counters("customer");
        assertEquals(new TableCounters("customer", 4, 0, 0, 0, true), growth(changed, scanned));

        work("RESET enable_indexscan", "SET enable_seqscan = off", "SELECT * FROM customer WHERE id = 1");
        assertEquals(new TableCounters("customer", 1, 0, 0, 0, true), growth(scanned, counters("customer")));
    }

    @Test
    void answersAsInTheContract() throws Exception {
        Responses responses = new Responses(List.of(database));
        assertEquals("{\"databases\":[{\"db_id\":\"testdb\",\"label\":\"Test\",\"platform\":\"PostgreSQL\"}]}", responses.databases());
        String stats = responses.stats("testdb", true).orElseThrow();
        assertTrue(stats.contains("\"counting_since\":\"") && stats.contains("{\"table_name\":\"sales.customer\",\"reads\":"), stats);
        // Index activity is only for OpenEdge
        assertFalse(stats.contains("\"indexes\""), stats);
        assertEquals("{\"tables\":[]}", responses.indexes("testdb").orElseThrow());
        // No counters per session, so there is none to choose, and one that exists is like an unknown one
        assertEquals("{\"sessions\":[]}", responses.sessions("testdb").orElseThrow());
        long id = Sql.query(owner, "SELECT pg_backend_pid()", row -> row.getLong(1)).get(0);
        String ofSession = responses.sessionStats("testdb", id, true).orElseThrow();
        assertTrue(ofSession.contains("\"tables\":[]") && !ofSession.contains("session_started_at"), ofSession);
    }

    @Test
    void listsEveryTableOnce() throws Exception {
        work("CREATE TEMPORARY TABLE customer (id integer)");
        assertEquals(List.of("\"sales.customer\"", "customer", "measurement_1", "sales.customer", "sales.invoice"),
                database.read(type::counters).stream().map(TableCounters::table).sorted().toList());
    }

    @Test
    void countsPartitionedTablesAtTheirPartitions() throws Exception {
        TableCounters before = counters("measurement_1");
        work("INSERT INTO measurement VALUES (1)");
        assertEquals(1, counters("measurement_1").creates() - before.creates());
    }

    @Test
    void marksTablesAsNotCountedIfCountingIsOff() throws Exception {
        execute(owner, "ALTER DATABASE testdb SET track_counts = off");
        try {
            List<TableCounters> tables = testDatabase.connect("tablescope").read(type::counters);
            assertTrue(tables.contains(TableCounters.notCounted("customer")));
            assertFalse(tables.stream().anyMatch(TableCounters::counted));
        } finally {
            execute(owner, "ALTER DATABASE testdb RESET track_counts");
        }
    }

    /** PostgreSQL hides nothing of what the server reads, so the user in the README needs no rights. */
    @Test
    void aUserWithoutRightsSeesTheSameAsTheOwner() throws Exception {
        work("INSERT INTO sales.customer VALUES (1)");
        for (String table : List.of("customer", "sales.customer")) {
            assertThrows(SQLException.class, () -> database.read(
                    connection -> Sql.query(connection, "SELECT id FROM " + table, row -> row.getLong(1))));
        }

        assertTrue(counters("sales.customer").creates() > 0);
        assertEquals(Set.copyOf(type.counters(owner)), Set.copyOf(database.read(type::counters)));
        execute(owner, "SELECT pg_stat_reset()");
        assertEquals(type.countingSince(owner), since());
        for (String view : List.of("pg_stat_database WHERE datname = current_database()", "pg_stat_bgwriter", "pg_stat_archiver")) {
            String sql = "SELECT stats_reset::text FROM " + view;
            String time = Sql.query(owner, sql, row -> row.getString(1)).get(0);
            assertNotNull(time);
            assertEquals(time, database.read(connection -> Sql.query(connection, sql, row -> row.getString(1))).get(0));
        }
    }

    @Test
    void aPreparedConnectionRefusesChanges() throws Exception {
        type.prepare(owner);
        assertThrows(SQLException.class, () -> execute(owner, "INSERT INTO sales.invoice VALUES (1)"));
    }

    @Test
    void countsFromZeroAfterAReset() throws Exception {
        work("INSERT INTO sales.invoice VALUES (1)");
        assertTrue(counters("sales.invoice").creates() > 0);
        Instant before = since();
        execute(owner, "SELECT pg_stat_reset()");
        assertEquals(0, counters("sales.invoice").creates());
        Instant reset = since();
        assertTrue(reset.isAfter(before));
        assertEquals(reset, since());

        execute(owner, "SELECT pg_stat_reset_single_table_counters('sales.invoice'::regclass)");
        assertTrue(since().isAfter(reset));
    }

    @Test
    void otherStatisticsDoNotMatter() throws Exception {
        execute(owner, "SELECT pg_stat_reset()");
        Instant before = since();
        execute(owner, "SELECT pg_stat_reset_shared('bgwriter')");
        execute(owner, "SELECT pg_stat_reset_shared('archiver')");
        assertEquals(before, since());
    }

    @Test
    void keepsTheCountersOverARestart() throws Exception {
        work("INSERT INTO sales.customer VALUES (1)");
        long creates = counters("sales.customer").creates();
        assertTrue(creates > 0);
        Instant before = since();

        testDatabase.stop();
        assertFalse(database.isReadable());
        testDatabase.start();
        assertEquals(creates, counters("sales.customer").creates());
        assertEquals(before, since());
    }

    @Test
    void countsFromZeroAfterACrash() throws Exception {
        work("INSERT INTO sales.customer VALUES (1)");
        assertTrue(counters("sales.customer").creates() > 0);
        // So that the database has a time of its own, which the crash removes
        execute(owner, "SELECT pg_stat_reset()");
        work("INSERT INTO sales.customer VALUES (1)");

        testDatabase.crash();
        Instant restart = Instant.now().minusSeconds(1);
        testDatabase.start();
        assertEquals(0, counters("sales.customer").creates());
        assertTrue(since().isAfter(restart));
    }
}
