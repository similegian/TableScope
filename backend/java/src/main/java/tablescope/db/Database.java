package tablescope.db;

import java.lang.System.Logger;
import java.lang.System.Logger.Level;
import java.sql.Connection;
import java.sql.SQLException;

/** A database from the settings, with the one connection that the server has to it. */
public final class Database {

    private static final Logger LOG = System.getLogger(Database.class.getName());

    private final String id;
    private final String label;
    private final DatabaseType type;
    private final Connector connector;
    private Connection connection;
    private boolean problemLogged;

    public Database(String id, String label, DatabaseType type, Connector connector) {
        this.id = id;
        this.label = label;
        this.type = type;
        this.connector = connector;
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

    /** One request at a time. After a restart of the database the old connection fails, so then it tries once with a new one. */
    public synchronized <T> T read(Work<T> work) throws SQLException, DatabaseUnavailableException {
        while (true) {
            boolean isNew = connection == null;
            if (isNew) {
                connection = open();
            }
            try {
                return work.read(connection);
            } catch (SQLException e) {
                close(connection);
                connection = null;
                if (isNew) {
                    throw e;
                }
            }
        }
    }

    public synchronized boolean isReadable() {
        try {
            read(type::countingSince);
            problemLogged = false;
            return true;
        } catch (DatabaseUnavailableException e) {
            return false;
        } catch (SQLException e) {
            logProblem("Cannot read", e);
            return false;
        }
    }

    private Connection open() throws DatabaseUnavailableException {
        Connection opened = null;
        try {
            opened = connector.connect();
            type.prepare(opened);
            return opened;
        } catch (SQLException e) {
            close(opened);
            logProblem("Cannot connect to", e);
            throw new DatabaseUnavailableException(id);
        }
    }

    /** Only the first time, because clients ask again and again. */
    private void logProblem(String what, SQLException e) {
        if (!problemLogged) {
            LOG.log(Level.WARNING, what + " " + id + ": " + e.getMessage());
            problemLogged = true;
        }
    }

    private static void close(Connection connection) {
        if (connection != null) {
            try {
                connection.close();
            } catch (SQLException e) {
                // It was broken already
            }
        }
    }
}
