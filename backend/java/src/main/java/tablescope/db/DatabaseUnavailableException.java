package tablescope.db;

/** The server cannot connect to the database now. The reason is in the log. */
public final class DatabaseUnavailableException extends Exception {

    private static final long serialVersionUID = 1L;

    DatabaseUnavailableException(String id) {
        super("Cannot connect to " + id);
    }
}
