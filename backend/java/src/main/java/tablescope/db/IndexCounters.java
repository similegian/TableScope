package tablescope.db;

/** The reads from one index. If the database does not count it, they are 0. */
public record IndexCounters(String index, long reads, boolean counted) {
}
