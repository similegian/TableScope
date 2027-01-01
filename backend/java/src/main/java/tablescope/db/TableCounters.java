package tablescope.db;

/** The activity of one table. If the database does not count it, the counters are 0. */
public record TableCounters(String table, long reads, long creates, long updates, long deletes, boolean counted) {

    public static TableCounters notCounted(String table) {
        return new TableCounters(table, 0, 0, 0, 0, false);
    }

    /** Only if needed to tell a dot in a name from the one after the owner or schema. */
    static String quoted(String name) {
        return name.contains(".") || name.contains("\"") ? '"' + name.replace("\"", "\"\"") + '"' : name;
    }
}
