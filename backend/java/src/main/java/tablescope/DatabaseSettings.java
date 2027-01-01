package tablescope;

import tablescope.db.DatabaseType;

public record DatabaseSettings(String id, String label, DatabaseType type, String url, String user, String password) {

    /** Without the password, so that it cannot end up in a log. */
    @Override
    public String toString() {
        return "database " + id;
    }
}
