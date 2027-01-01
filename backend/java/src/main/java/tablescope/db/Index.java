package tablescope.db;

import java.util.List;

/** One index of a table, with the names of its fields in the order of the index. */
public record Index(String name, boolean primary, boolean unique, List<String> fields) {
}
