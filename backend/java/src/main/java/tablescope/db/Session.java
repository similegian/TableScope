package tablescope.db;

import java.time.Instant;

/**
 * A session of a client. All but the id may be null.
 *
 * @param internalNumber what the database uses for the counters of the session, if that is not its id
 */
public record Session(long id, Integer internalNumber, String username, Long pid, String clientType, String clientAddress,
        Instant startedAt) {
}
