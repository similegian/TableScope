package tablescope.db;

import java.sql.Connection;
import java.sql.SQLException;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.TreeMap;

/**
 * What the server has to know about one kind of database. It returns data and not SQL, because databases count differently.
 * The rules that all databases share are in {@link tablescope.api.Responses}.
 */
public interface DatabaseType {

    /** By the name that the user writes in the settings. */
    Map<String, DatabaseType> ALL = new TreeMap<>(Map.of("openedge", new OpenEdge(), "postgresql", new PostgreSql()));

    static Optional<DatabaseType> named(String name) {
        return Optional.ofNullable(ALL.get(name));
    }

    static String names() {
        return String.join(", ", ALL.keySet());
    }

    /** As in the API: the product, and the kind of database in the words of that product, or null if it has none. */
    String platform();

    String kind();

    /** The JDBC driver. The file is only for the message that it is missing. */
    String driverClass();

    String driverFile();

    /** Options of the driver that the server needs, besides the login. */
    Map<String, String> driverOptions();

    /** Makes sure that a new connection can only read. */
    void prepare(Connection connection) throws SQLException;

    /** When the counters last started at zero, or null if the database does not know. */
    Instant countingSince(Connection connection) throws SQLException;

    /** Every table, with the counters of all sessions together. */
    List<TableCounters> counters(Connection connection) throws SQLException;

    /** Every table, with the counters of one session. */
    List<TableCounters> counters(Connection connection, Session session) throws SQLException;

    /** The sessions of clients, without the processes of the database itself. Empty if the database has no counters per session. */
    List<Session> sessions(Connection connection) throws SQLException;

    /** One of these sessions. */
    Optional<Session> session(Connection connection, long id) throws SQLException;

    /**
     * Whether the server can tell the reads of each index. False if the type of database cannot, and an error if this one does
     * not let the server. The methods below are only called if it is true.
     */
    default boolean hasIndexActivity(Connection connection) throws SQLException {
        return false;
    }

    /** The indexes of every table, by the name of the table. */
    default Map<String, List<Index>> indexes(Connection connection) throws SQLException {
        return Map.of();
    }

    /** The reads of every index, by the name of the table, of all sessions together. */
    default Map<String, List<IndexCounters>> indexCounters(Connection connection) throws SQLException {
        return Map.of();
    }

    /** The reads of every index, by the name of the table, of one session. */
    default Map<String, List<IndexCounters>> indexCounters(Connection connection, Session session) throws SQLException {
        return Map.of();
    }
}
