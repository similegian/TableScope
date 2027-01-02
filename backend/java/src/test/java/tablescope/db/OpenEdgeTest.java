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

    @Test
    void leavesOutATableThatHasNoNameYet() {
        assertEquals(Map.of("customer", List.of("CustNum"), "order", List.of()), OpenEdge.byTableName(
                Map.of(10L, 1, 20L, 2, 30L, 3), Map.of(1, "customer", 2, "order"),
                Map.of(10L, List.of("CustNum"), 30L, List.of("pk"))));
    }

    @Test
    void quotesNamesWithADot() {
        assertEquals(Map.of(1, "customer", 2, "SALES.CUSTOMER", 3, "\"SALES.CUSTOMER\"", 4, "\"A.B\".C", 5, "A.\"B.C\"", 6, "C", 7, "\"B.C\""),
                OpenEdge.uniqueNames(List.of(
                        new Table(1, "customer", "PUB"), new Table(2, "CUSTOMER", "SALES"), new Table(3, "SALES.CUSTOMER", "PUB"),
                        new Table(4, "C", "A.B"), new Table(5, "B.C", "A"), new Table(6, "C", "PUB"), new Table(7, "B.C", "PUB"))));
    }
}
