package tablescope.db;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.sql.SQLException;
import java.util.ArrayList;
import java.util.List;
import java.util.logging.Handler;
import java.util.logging.LogRecord;
import java.util.logging.Logger;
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
    void repeatsTheWorkIfTheConnectionIsBroken() throws Exception {
        database.read(type::sessions);
        type.breakConnections();
        database.read(type::sessions);
        // The old one is closed, so that it is not left behind in the database
        assertEquals(List.of(false, true), type.open);
    }

    @Test
    void repeatsItOnlyOnce() throws Exception {
        database.read(type::sessions);
        int[] reads = {0};
        assertThrows(SQLException.class, () -> database.read(connection -> {
            reads[0]++;
            type.breakConnections();
            throw new SQLException("The connection is broken");
        }));
        assertEquals(2, reads[0]);
        assertEquals(List.of(false, false), type.open);
    }

    /** Such as a timeout, or a missing GRANT. */
    @Test
    void doesNotRepeatTheWorkAfterOtherErrors() {
        int[] reads = {0};
        for (int i = 1; i <= 2; i++) {
            assertThrows(SQLException.class, () -> database.read(connection -> {
                reads[0]++;
                throw new SQLException("Access denied");
            }));
            assertEquals(i, reads[0]);
        }
        assertEquals(List.of(true), type.open);
    }

    @Test
    void logsEachOutageOnce() throws Exception {
        List<String> messages = new ArrayList<>();
        Handler handler = new Handler() {
            @Override
            public void publish(LogRecord record) {
                messages.add(record.getMessage());
            }

            @Override
            public void flush() {
            }

            @Override
            public void close() {
            }
        };
        Logger logger = Logger.getLogger(Database.class.getName());
        logger.addHandler(handler);
        try {
            for (int outage = 1; outage <= 2; outage++) {
                type.down = true;
                type.breakConnections();
                for (int i = 0; i < 2; i++) {
                    assertThrows(DatabaseUnavailableException.class, () -> database.read(type::sessions));
                }
                assertEquals(outage, messages.size());
                type.down = false;
                database.read(type::sessions);
            }
        } finally {
            logger.removeHandler(handler);
        }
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
