package tablescope.db;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.sql.Connection;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.stream.Collectors;
import java.util.stream.IntStream;
import java.util.stream.LongStream;
import java.util.stream.Stream;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.MethodOrderer.OrderAnnotation;
import org.junit.jupiter.api.Order;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.junit.jupiter.api.TestInstance.Lifecycle;
import org.junit.jupiter.api.TestMethodOrder;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;

/** With a real database, so only on a computer with OpenEdge. */
@EnabledIfEnvironmentVariable(named = "DLC", matches = ".+", disabledReason = "Needs OpenEdge")
@TestInstance(Lifecycle.PER_CLASS)
@TestMethodOrder(OrderAnnotation.class)
class OpenEdgeDatabaseTest {

    private static final int SQL_SESSIONS = 20;
    /** More than the SQL width of _Connect-Name, which is 16. */
    private static final String LONG_NAME = "someone.with.a.long.name.in.the.accounts.department";

    private OpenEdgeTestDatabase testDatabase;
    private Database database;
    private final OpenEdge type = new OpenEdge();
    /** Made before the database has users, because the owner has no password. */
    private final List<Connection> owners = new ArrayList<>();
    private Connection readOnly;

    /** Table 1 is customer. 300 tables are counted, and 200 for each session. */
    @BeforeAll
    void createDatabase() throws Exception {
        testDatabase = new OpenEdgeTestDatabase(Stream.concat(Stream.of("customer"),
                IntStream.rangeClosed(2, 400).mapToObj(number -> "table" + number)).toList());
        for (int i = 0; i < SQL_SESSIONS; i++) {
            owners.add(testDatabase.connectAsOwner());
        }
        readOnly = testDatabase.connectAsOwner();
        execute(owners.get(0), "CREATE TABLE sales.customer (name VARCHAR(20))");
        execute(owners.get(0), "CREATE TABLE pub.\"SALES.CUSTOMER\" (name VARCHAR(20))");
        // The owner cannot make users any more after the first one
        OpenEdgeTestDatabase.createUser(owners.get(0));
        OpenEdgeTestDatabase.createUserWithoutIndexes(owners.get(0), "without_indexes");
        database = testDatabase.connect();
    }

    @AfterAll
    void deleteDatabase() throws Exception {
        if (testDatabase != null) {
            testDatabase.delete();
        }
    }

    private static void execute(Connection connection, String sql) throws SQLException {
        try (Statement statement = connection.createStatement()) {
            statement.execute(sql);
        }
        connection.commit();
    }

    private TableCounters all(String table) throws Exception {
        return find(database.read(type::counters), table);
    }

    private Session session(long id) throws Exception {
        return database.read(connection -> type.session(connection, id)).orElseThrow();
    }

    private TableCounters ofSession(long id, String table) throws Exception {
        Session session = session(id);
        return find(database.read(connection -> type.counters(connection, session)), table);
    }

    private static TableCounters find(List<TableCounters> tables, String name) {
        return tables.stream().filter(table -> table.table().equals(name)).findFirst().orElseThrow();
    }

    private static TableCounters growth(TableCounters before, TableCounters after) {
        return new TableCounters(after.table(), after.reads() - before.reads(), after.creates() - before.creates(),
                after.updates() - before.updates(), after.deletes() - before.deletes(), after.counted());
    }

    @Test
    void countsKnownActivity() throws Exception {
        var client = testDatabase.new Client();
        TableCounters all = all("customer");
        TableCounters own = ofSession(client.sessionId, "customer");
        client.change();
        TableCounters allChanged = all("customer");
        TableCounters ownChanged = ofSession(client.sessionId, "customer");
        client.read();

        // The changes need reads too, but how many is up to OpenEdge
        long reads = allChanged.reads() - all.reads();
        TableCounters changes = new TableCounters("customer", reads, 5, 2, 1, true);
        assertEquals(changes, growth(all, allChanged));
        assertEquals(changes, growth(own, ownChanged));
        TableCounters onlyReads = new TableCounters("customer", 12, 0, 0, 0, true);
        assertEquals(onlyReads, growth(allChanged, all("customer")));
        assertEquals(onlyReads, growth(ownChanged, ofSession(client.sessionId, "customer")));
        client.end();
    }

    @Test
    void marksOnlyTablesOutsideTheRangeAsNotCounted() throws Exception {
        long id = database.read(type::sessions).get(0).id();
        assertTrue(all("table300").counted());
        assertFalse(all("table301").counted());
        // Sessions have a smaller range of their own
        assertTrue(ofSession(id, "table200").counted());
        assertFalse(ofSession(id, "table201").counted());
    }

    @Test
    void tablesWithTheSameNameGetTheirOwner() throws Exception {
        List<String> names = database.read(type::counters).stream().map(TableCounters::table).toList();
        assertEquals(List.of("\"SALES.CUSTOMER\"", "SALES.CUSTOMER", "customer"),
                names.stream().filter(name -> name.toLowerCase(Locale.ROOT).contains("customer")).sorted().toList());
        assertEquals(402, names.size());
    }

    private List<Index> indexes(String table) throws Exception {
        return database.read(type::indexes).get(table);
    }

    private static Map<String, Long> reads(List<IndexCounters> indexes) {
        return indexes.stream().collect(Collectors.toMap(IndexCounters::index, IndexCounters::reads));
    }

    @Test
    void listsTheIndexesWithTheirFields() throws Exception {
        assertTrue(database.state().indexActivity());
        assertEquals(List.of(new Index("ByName", true, false, List.of("name")),
                new Index("ByNum", false, false, List.of("num", "name"))),
                indexes("customer").stream().sorted(Comparator.comparing(Index::name)).toList());
        assertEquals(List.of(new Index("OneName", true, true, List.of("name"))), indexes("table3"));
        assertEquals(List.of(new Index("default", true, false, List.of())), indexes("table2"));
        assertEquals(402, database.read(type::indexes).size());
    }

    @Test
    void hasNoIndexActivityWithoutTheRights() throws Exception {
        Database limited = testDatabase.connectAs("without_indexes");
        assertEquals(new Database.State(true, false), limited.state());
        assertFalse(limited.read(type::counters).isEmpty());
    }

    @Test
    void countsTheReadsOfTheIndexes() throws Exception {
        var client = testDatabase.new Client();
        Session session = session(client.sessionId);
        client.change();
        var all = reads(database.read(type::indexCounters).get("customer"));
        var own = reads(database.read(connection -> type.indexCounters(connection, session)).get("customer"));
        client.read();
        var allAfter = reads(database.read(type::indexCounters).get("customer"));
        var ownAfter = reads(database.read(connection -> type.indexCounters(connection, session)).get("customer"));

        // FOR EACH without a condition uses the primary index
        assertTrue(allAfter.get("ByName") - all.get("ByName") >= 12, all + " " + allAfter);
        assertEquals(allAfter.get("ByName") - all.get("ByName"), ownAfter.get("ByName") - own.get("ByName"));
        assertEquals(all.get("ByNum"), allAfter.get("ByNum"));
        assertEquals(own.get("ByNum"), ownAfter.get("ByNum"));
        client.end();
        // Other tests count the reads of the whole table
        execute(owners.get(0), "DELETE FROM PUB.\"customer\"");
    }

    private static boolean counted(Map<String, List<IndexCounters>> indexes, String table) {
        return indexes.get(table).get(0).counted();
    }

    @Test
    void marksOnlyIndexesOutsideTheRangeAsNotCounted() throws Exception {
        Session session = database.read(type::sessions).get(0);
        var all = database.read(type::indexCounters);
        assertTrue(counted(all, "table250"));
        assertFalse(counted(all, "table350"));
        var own = database.read(connection -> type.indexCounters(connection, session));
        assertTrue(counted(own, "table150"));
        assertFalse(counted(own, "table250"));
    }

    @Test
    void listsClientsUntilTheyEnd() throws Exception {
        Instant before = Instant.now().minusSeconds(1);
        var client = testDatabase.new Client();
        List<Session> sessions = database.read(type::sessions);
        Session session = sessions.stream().filter(other -> other.id() == client.sessionId).findFirst().orElseThrow();
        assertEquals(client.pid(), session.pid());
        assertEquals("ABL", session.clientType());
        assertTrue(session.startedAt().isAfter(before) && session.startedAt().isBefore(Instant.now().plusSeconds(1)));
        assertEquals(session, session(client.sessionId));

        // The server itself is a client too, but the processes of the database are not
        assertEquals(1, sessions.stream().filter(other -> other.username().equals(OpenEdgeTestDatabase.USER)).count());
        assertEquals(List.of(), sessions.stream().filter(other -> other.clientType() == null || other.clientType().isEmpty()).toList());

        client.end();
        assertEquals(Optional.empty(), database.read(connection -> type.session(connection, client.sessionId)));
    }

    @Test
    void aLongUserNameIsNotAnError() throws Exception {
        testDatabase.createUserInAbl(LONG_NAME);
        var client = testDatabase.new Client("-U", LONG_NAME, "-P", OpenEdgeTestDatabase.PASSWORD);
        assertEquals(LONG_NAME, session(client.sessionId).username());
        assertTrue(database.read(type::sessions).stream().anyMatch(session -> LONG_NAME.equals(session.username())));
        client.end();
    }

    /** The counters are found by record number. This compares them with a search that does not need the calculation. */
    @Test
    void readsTheCountersOfTheRightSession() throws Exception {
        for (int i = 0; i < SQL_SESSIONS; i++) {
            for (int record = 0; record <= i; record++) {
                execute(owners.get(i), "INSERT INTO PUB.\"table2\" (\"name\") VALUES ('x')");
            }
        }
        List<Long> creates = new ArrayList<>();
        for (Session session : database.read(type::sessions)) {
            long count = ofSession(session.id(), "table2").creates();
            assertEquals(createsBySearch(session.internalNumber()), count);
            if (count > 0) {
                creates.add(count);
            }
        }
        assertEquals(LongStream.rangeClosed(1, SQL_SESSIONS).boxed().toList(), creates.stream().sorted().toList());
    }

    private long createsBySearch(int internalNumber) throws Exception {
        return database.read(connection -> {
            try (Statement statement = connection.createStatement(); ResultSet result = statement.executeQuery(
                    "SELECT \"_UserTableStat-Create\" FROM PUB.\"_UserTableStat\" WHERE \"_UserTableStat-Num\" = 2"
                            + " AND \"_UserTableStat-Conn\" = " + internalNumber)) {
                assertTrue(result.next());
                return result.getLong(1);
            }
        });
    }

    @Test
    void aPreparedConnectionRefusesChanges() throws Exception {
        type.prepare(readOnly);
        assertThrows(SQLException.class, () -> execute(readOnly, "INSERT INTO PUB.\"table3\" (\"name\") VALUES ('x')"));
        assertEquals(0, all("table3").creates());
    }

    @Test
    void countsFromZeroAfterAReset() throws Exception {
        execute(owners.get(0), "INSERT INTO PUB.\"table4\" (\"name\") VALUES ('x')");
        assertEquals(1, all("table4").creates());
        Instant before = database.read(type::countingSince);
        testDatabase.resetStatistics();
        assertEquals(0, all("table4").creates());
        assertTrue(database.read(type::countingSince).isAfter(before));
    }

    /** The last one, because it ends all sessions. */
    @Test
    @Order(Integer.MAX_VALUE)
    void readsAgainAfterARestart() throws Exception {
        execute(owners.get(0), "INSERT INTO PUB.\"table5\" (\"name\") VALUES ('x')");
        assertEquals(1, all("table5").creates());
        testDatabase.resetStatistics();

        testDatabase.stop();
        assertFalse(database.isReadable());
        assertThrows(DatabaseUnavailableException.class, () -> database.read(type::counters));

        Instant restart = Instant.now().minusSeconds(1);
        testDatabase.start();
        assertTrue(database.isReadable());
        assertEquals(0, all("table5").creates());
        // Also if the statistics were reset before the restart
        assertTrue(database.read(type::countingSince).isAfter(restart));
    }
}
