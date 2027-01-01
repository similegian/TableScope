package tablescope;

import java.lang.reflect.Proxy;
import java.sql.Connection;
import java.sql.SQLException;
import java.time.Instant;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.CopyOnWriteArrayList;
import tablescope.db.DatabaseType;
import tablescope.db.Session;
import tablescope.db.TableCounters;

/** A database in memory. The tests change what it returns, also in the middle of a request. */
public final class FakeType implements DatabaseType {

    public static final Instant START = Instant.parse("2024-03-01T06:00:00.250Z");

    public final List<Session> sessions = new ArrayList<>();
    public List<TableCounters> tables = List.of();
    public Map<Long, List<TableCounters>> tablesOfSessions = Map.of();
    public Instant since = START;
    /** If there are any, they come before {@link #since}. */
    public final Deque<Instant> nextSince = new ArrayDeque<>();
    public Runnable whileReading = () -> { };
    public SQLException failure;
    /** Connections, in the order that they were opened. True for those still open. Threads that were given up change it too. */
    public final List<Boolean> open = new CopyOnWriteArrayList<>();
    public boolean down;

    public Connection connect() throws SQLException {
        if (down) {
            throw new SQLException("The database is down");
        }
        int number = open.size();
        open.add(true);
        return (Connection) Proxy.newProxyInstance(getClass().getClassLoader(), new Class<?>[] {Connection.class},
                (proxy, method, arguments) -> {
                    if (method.getName().equals("close")) {
                        open.set(number, false);
                    }
                    return method.getName().equals("isValid") ? number >= broken : null;
                });
    }

    /** The connections before this one are broken. */
    private int broken;

    /** What a restart of the database does to the connections. */
    public void breakConnections() {
        broken = open.size();
    }

    private void check(Connection connection) throws SQLException {
        if (!connection.isValid(0)) {
            throw new SQLException("The connection is broken");
        }
        if (failure != null) {
            throw failure;
        }
    }

    @Override
    public String platform() {
        return "Fake";
    }

    @Override
    public String kind() {
        return "FAKE";
    }

    @Override
    public String driverClass() {
        return "missing.Driver";
    }

    @Override
    public String driverFile() {
        return "fake.jar";
    }

    @Override
    public Map<String, String> driverOptions() {
        return Map.of();
    }

    @Override
    public void prepare(Connection connection) {
    }

    @Override
    public Instant countingSince(Connection connection) throws SQLException {
        check(connection);
        return nextSince.isEmpty() ? since : nextSince.pop();
    }

    @Override
    public List<TableCounters> counters(Connection connection) {
        whileReading.run();
        return tables;
    }

    @Override
    public List<TableCounters> counters(Connection connection, Session session) {
        whileReading.run();
        return tablesOfSessions.getOrDefault(session.id(), List.of());
    }

    @Override
    public List<Session> sessions(Connection connection) throws SQLException {
        check(connection);
        return sessions;
    }

    @Override
    public Optional<Session> session(Connection connection, long id) {
        return sessions.stream().filter(session -> session.id() == id).findFirst();
    }
}
