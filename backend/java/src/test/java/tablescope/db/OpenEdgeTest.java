package tablescope.db;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import tablescope.db.OpenEdge.Table;

/** Only what needs no database. */
class OpenEdgeTest {

    @Test
    void convertsTimesToUtc() {
        assertEquals(Instant.parse("2027-01-01T08:57:26.180Z"), OpenEdge.parseTime("2027-01-01 18:57:26.180+10:00"));
        assertEquals(Instant.parse("2027-01-02T00:27:26Z"), OpenEdge.parseTime("2027-01-01 18:57:26.000-05:30"));
        assertNull(OpenEdge.parseTime(null));
    }

    @Test
    void addsTheOwnerOnlyToTablesWithTheSameName() {
        assertEquals(Map.of(1, "Customer", 2, "SALES.CUSTOMER", 3, "INVOICE"), OpenEdge.uniqueNames(List.of(
                new Table(1, "Customer", "PUB"), new Table(2, "CUSTOMER", "SALES"), new Table(3, "INVOICE", "SALES"))));
    }
}
