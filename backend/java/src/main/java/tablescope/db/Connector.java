package tablescope.db;

import java.sql.Connection;
import java.sql.SQLException;

/** Opens a connection to one database. */
@FunctionalInterface
public interface Connector {

    Connection connect() throws SQLException;
}
