package tablescope.db;

import static org.junit.jupiter.api.Assertions.assertEquals;

import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

/** Only what needs no database. */
class PostgreSqlTest {

    @ParameterizedTest
    @CsvSource(quoteCharacter = '\'', value = {
        "public, customer,       customer",
        "public, Customer,       Customer",
        "sales,  customer,       sales.customer",
        "public, sales.customer, \"sales.customer\"",
        "a.b,    c,              \"a.b\".c",
        "a,      b.c,            a.\"b.c\"",
        "public, 5\" pipe,       \"5\"\" pipe\"",
    })
    void namesAreUnique(String schema, String table, String expected) {
        assertEquals(expected, PostgreSql.name(schema, table));
    }
}
