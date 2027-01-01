package tablescope.db;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.sql.SQLException;
import java.util.List;
import org.junit.jupiter.api.Test;
import tablescope.FakeType;

class DatabaseTest {

    private final FakeType type = new FakeType();
    private final Database database = new Database("sports2020", "Sports", type, type::connect);

    @Test
    void usesOneConnection() throws Exception {
        database.read(type::sessions);
        database.read(type::sessions);
        assertEquals(List.of(true), type.open);
    }

    @Test
    void connectsAgainOnlyOnce() throws Exception {
        database.read(type::sessions);
        type.failure = new SQLException("Always");
        assertThrows(SQLException.class, () -> database.read(type::sessions));
        // Both are closed, so that none is left behind in the database
        assertEquals(List.of(false, false), type.open);
    }

    @Test
    void isReadableAgainWhenTheDatabaseIsBack() {
        type.down = true;
        assertFalse(database.isReadable());
        assertThrows(DatabaseUnavailableException.class, () -> database.read(type::sessions));
        type.down = false;
        assertTrue(database.isReadable());
    }
}
