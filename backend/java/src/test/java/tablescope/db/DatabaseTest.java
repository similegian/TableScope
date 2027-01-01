package tablescope.db;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotSame;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.sql.Connection;
import java.sql.SQLException;
import java.time.Duration;
import java.util.List;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.atomic.AtomicReference;
import java.util.function.BooleanSupplier;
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

    private static final Logger LOGGER = Logger.getLogger(Database.class.getName());

    /** Until the handler is removed. */
    private static Handler record(List<String> messages) {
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
        LOGGER.addHandler(handler);
        return handler;
    }

    @Test
    void logsEachOutageOnce() throws Exception {
        List<String> messages = new CopyOnWriteArrayList<>();
        Handler handler = record(messages);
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
            LOGGER.removeHandler(handler);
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

    private final CountDownLatch answer = new CountDownLatch(1);

    /** As the driver does it: nothing but an answer ends the wait. */
    private Integer hang() {
        while (true) {
            try {
                answer.await();
                return 1;
            } catch (InterruptedException e) {
                // Goes on waiting
            }
        }
    }

    private static void waitFor(BooleanSupplier condition) throws InterruptedException {
        for (int i = 0; i < 500 && !condition.getAsBoolean(); i++) {
            Thread.sleep(10);
        }
        assertTrue(condition.getAsBoolean());
    }

    @Test
    void goesOnWithANewConnectionIfAReadHangs() throws Exception {
        Database impatient = new Database("sports2020", "Sports", type, type::connect, Duration.ofMillis(300));
        assertThrows(DatabaseUnavailableException.class, () -> impatient.read(connection -> hang()));
        impatient.read(type::sessions);
        assertEquals(List.of(true, true), type.open);

        answer.countDown();
        waitFor(() -> type.open.equals(List.of(false, true)));
        impatient.read(type::sessions);
        assertEquals(List.of(false, true), type.open);
    }

    /** Otherwise clients that ask again and again would use up the sessions of the database. */
    @Test
    void opensNoMoreConnectionsIfTooManyHang() throws Exception {
        Database impatient = new Database("sports2020", "Sports", type, type::connect, Duration.ofMillis(300));
        List<String> messages = new CopyOnWriteArrayList<>();
        Handler handler = record(messages);
        try {
            for (int i = 0; i < Database.MAX_HANGING + 2; i++) {
                assertThrows(DatabaseUnavailableException.class, () -> impatient.read(connection -> hang()));
            }
        } finally {
            LOGGER.removeHandler(handler);
        }
        // The first one, and then once that the limit is reached
        assertEquals(2, messages.size());
        assertTrue(messages.get(1).contains("restart the server"), messages.get(1));
        assertEquals(Database.MAX_HANGING, type.open.size());
        assertFalse(impatient.isReadable());

        answer.countDown();
        waitFor(impatient::isReadable);
    }

    @Test
    void theNextRequestGetsItsTurnWhenAReadIsGivenUp() throws Exception {
        Database patient = new Database("sports2020", "Sports", type, type::connect, Duration.ofSeconds(1));
        CountDownLatch started = new CountDownLatch(1);
        Thread first = new Thread(() -> assertThrows(DatabaseUnavailableException.class, () -> patient.read(connection -> {
            started.countDown();
            return hang();
        })));
        first.start();
        started.await();
        // So that the time limit of the first ends well before that of the second
        Thread.sleep(500);
        patient.read(type::sessions);
        first.join();
        answer.countDown();
    }

    /** The thread goes on with its connection, so the next request needs another one. */
    @Test
    void anInterruptedRequestDoesNotShareItsConnection() throws Exception {
        CountDownLatch started = new CountDownLatch(1);
        AtomicReference<Connection> first = new AtomicReference<>();
        Thread request = new Thread(() -> {
            assertThrows(DatabaseUnavailableException.class, () -> database.read(connection -> {
                first.set(connection);
                started.countDown();
                return hang();
            }));
        });
        request.start();
        started.await();
        request.interrupt();
        request.join();
        assertNotSame(first.get(), database.read(connection -> connection));

        answer.countDown();
        waitFor(() -> type.open.equals(List.of(false, true)));
    }
}
