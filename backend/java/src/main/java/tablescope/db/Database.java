package tablescope.db;

import java.lang.System.Logger;
import java.lang.System.Logger.Level;
import java.sql.Connection;
import java.sql.SQLException;
import java.time.Duration;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.FutureTask;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.locks.ReentrantLock;

/**
 * A database from the settings, with the one connection that the server uses for it.
 *
 * <p>A read that hangs cannot be stopped: the OpenEdge driver ignores timeouts, and even closing the connection waits. So every
 * read has a thread of its own. After the time limit the server leaves that thread and its connection behind, and goes on with
 * a new connection.
 */
public final class Database {

    private static final Logger LOG = System.getLogger(Database.class.getName());

    private static final int CHECK_TIMEOUT_SECONDS = 5;

    /** For waiting until it is the request's turn, and again for the read. The apps give up after 10 seconds. */
    private static final Duration TIME_LIMIT = Duration.ofSeconds(5);

    /** Longer than one read, but short enough for the apps. Waiting for a turn and then for the read could take 10 seconds. */
    private static final Duration CHECK_LIMIT = Duration.ofSeconds(6);

    /** Each one still is a session of the database, and clients ask again and again. */
    static final int MAX_HANGING = 3;

    private final String id;
    private final String label;
    private final DatabaseType type;
    private final Connector connector;
    private final long timeLimitMillis;
    private final ReentrantLock turn = new ReentrantLock(true);
    private final AtomicInteger hanging = new AtomicInteger();
    private Reader reader = new Reader();
    private volatile boolean problemLogged;
    private volatile boolean indexProblemLogged;
    private CompletableFuture<State> check;

    /** Whether the database can be read, and if so, whether the server can tell the reads of its indexes. */
    public record State(boolean readable, boolean indexActivity) {

        private static final State UNREADABLE = new State(false, false);
    }

    public Database(String id, String label, DatabaseType type, Connector connector) {
        this(id, label, type, connector, TIME_LIMIT);
    }

    Database(String id, String label, DatabaseType type, Connector connector, Duration timeLimit) {
        this.id = id;
        this.label = label;
        this.type = type;
        this.connector = connector;
        this.timeLimitMillis = timeLimit.toMillis();
    }

    /** Reads something from the database. It may be called twice, if the first connection turns out to be broken. */
    @FunctionalInterface
    public interface Work<T> {
        T read(Connection connection) throws SQLException;
    }

    public String id() {
        return id;
    }

    public String label() {
        return label;
    }

    public DatabaseType type() {
        return type;
    }

    /** One request at a time. */
    public <T> T read(Work<T> work) throws SQLException, DatabaseUnavailableException {
        try {
            if (!turn.tryLock(timeLimitMillis, TimeUnit.MILLISECONDS)) {
                throw new DatabaseUnavailableException(id);
            }
            try {
                T result = readInTime(work);
                problemLogged = false;
                return result;
            } finally {
                turn.unlock();
            }
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new DatabaseUnavailableException(id);
        }
    }

    private <T> T readInTime(Work<T> work) throws SQLException, DatabaseUnavailableException, InterruptedException {
        if (hanging.get() >= MAX_HANGING) {
            throw new DatabaseUnavailableException(id);
        }
        Reader current = reader;
        FutureTask<T> task = new FutureTask<>(() -> current.read(work));
        Thread thread = new Thread(() -> {
            task.run();
            if (task.isCancelled()) {
                current.close();
                hanging.decrementAndGet();
            }
        }, "read " + id);
        thread.setDaemon(true);
        thread.start();

        try {
            return task.get(timeLimitMillis, TimeUnit.MILLISECONDS);
        } catch (ExecutionException e) {
            throw unwrap(e);
        } catch (TimeoutException e) {
            giveUp(task, "no answer within " + timeLimitMillis + " ms");
            throw new DatabaseUnavailableException(id);
        } catch (InterruptedException e) {
            // The thread still uses the connection, so the next request must not
            giveUp(task, "the request was interrupted");
            throw e;
        }
    }

    private void giveUp(FutureTask<?> task, String reason) {
        // Before cancel, because the thread may end right after it
        hanging.incrementAndGet();
        if (task.cancel(false)) {
            reader = new Reader();
            logProblem("Gave up a connection to", reason);
            // Always, because it is another problem than the first one, and may need the administrator
            if (hanging.get() >= MAX_HANGING) {
                LOG.log(Level.WARNING, MAX_HANGING + " connections to " + id + " hang, so the server opens no more until one of "
                        + "them ends. If that does not happen, restart the server");
            }
        } else {
            // It was ready just after that. The next request can use the connection
            hanging.decrementAndGet();
        }
    }

    private static DatabaseUnavailableException unwrap(ExecutionException e) throws SQLException {
        Throwable cause = e.getCause();
        if (cause instanceof DatabaseUnavailableException unavailable) {
            return unavailable;
        }
        if (cause instanceof SQLException failure) {
            throw failure;
        }
        if (cause instanceof RuntimeException failure) {
            throw failure;
        }
        throw new IllegalStateException(cause);
    }

    /**
     * The same as {@link DatabaseType#hasIndexActivity}, but false if the database does not let the server, for example because
     * its user has no right to read the tables.
     */
    public boolean hasIndexActivity(Connection connection) throws SQLException {
        try {
            boolean has = type.hasIndexActivity(connection);
            indexProblemLogged = false;
            return has;
        } catch (SQLException e) {
            // A broken connection says nothing about the rights
            if (!connection.isValid(CHECK_TIMEOUT_SECONDS)) {
                throw e;
            }
            if (!indexProblemLogged) {
                LOG.log(Level.WARNING, "No index activity for " + id + ": " + e.getMessage());
                indexProblemLogged = true;
            }
            return false;
        }
    }

    public State state() {
        try {
            return read(connection -> {
                type.countingSince(connection);
                return new State(true, hasIndexActivity(connection));
            });
        } catch (DatabaseUnavailableException e) {
            return State.UNREADABLE;
        } catch (SQLException e) {
            logProblem("Cannot read", e.getMessage());
            return State.UNREADABLE;
        }
    }

    public boolean isReadable() {
        return state().readable();
    }

    /**
     * The same as {@link #state}, but does not wait for it, so that several databases can be checked at once. Unreadable if it
     * takes too long. Requests share a check that is still running, so there is never more than one thread for it.
     */
    public synchronized CompletableFuture<State> check() {
        if (check == null || check.isDone()) {
            check = CompletableFuture.supplyAsync(this::state, task -> {
                Thread thread = new Thread(task, "check " + id);
                thread.setDaemon(true);
                thread.start();
            });
        }
        return check.copy().completeOnTimeout(State.UNREADABLE, CHECK_LIMIT.toMillis(), TimeUnit.MILLISECONDS);
    }

    /** Only the first time, because clients ask again and again. */
    private void logProblem(String what, String reason) {
        if (!problemLogged) {
            LOG.log(Level.WARNING, what + " " + id + ": " + reason);
            problemLogged = true;
        }
    }

    /** Owns a connection. Only one thread uses it at a time. */
    private final class Reader {

        private Connection connection;

        /**
         * After a restart of the database the old connection is broken, so then it tries once with a new one. Other errors would
         * only happen again, so the work is not repeated for them.
         */
        <T> T read(Work<T> work) throws SQLException, DatabaseUnavailableException {
            while (true) {
                boolean isNew = connection == null;
                if (isNew) {
                    open();
                }
                try {
                    return work.read(connection);
                } catch (SQLException e) {
                    if (isWorking()) {
                        throw e;
                    }
                    close();
                    if (isNew) {
                        throw e;
                    }
                }
            }
        }

        private void open() throws DatabaseUnavailableException {
            try {
                connection = connector.connect();
                type.prepare(connection);
            } catch (SQLException e) {
                close();
                logProblem("Cannot connect to", e.getMessage());
                throw new DatabaseUnavailableException(id);
            }
        }

        private boolean isWorking() {
            try {
                return connection.isValid(CHECK_TIMEOUT_SECONDS);
            } catch (SQLException e) {
                return false;
            }
        }

        void close() {
            if (connection != null) {
                try {
                    connection.close();
                } catch (SQLException e) {
                    // It was broken already
                }
                connection = null;
            }
        }
    }
}
