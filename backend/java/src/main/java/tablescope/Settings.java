package tablescope;

import java.io.IOException;
import java.io.Reader;
import java.net.URI;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Properties;
import java.util.Set;
import java.util.TreeMap;
import java.util.function.UnaryOperator;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import tablescope.db.DatabaseType;

/** What the user has written in tablescope.properties. */
public record Settings(String host, int port, Set<String> allowedOrigins, Set<String> allowedHosts,
        List<DatabaseSettings> databases) {

    private static final Set<String> SERVER_KEYS = Set.of("host", "port", "allowed.origins", "allowed.hosts");
    private static final Set<String> DATABASE_KEYS = Set.of("label", "type", "url", "user", "password", "password.env");
    private static final Pattern DATABASE_KEY = Pattern.compile("database\\.([^.]*)\\.(.+)");
    private static final Pattern DATABASE_ID = Pattern.compile("[a-z0-9_-]+");
    private static final Pattern HOST_NAME = Pattern.compile("[a-z0-9._-]+");

    public static Settings read(Path file, Map<String, String> environment) {
        Properties properties = new Properties();
        try (Reader reader = Files.newBufferedReader(file)) {
            properties.load(reader);
        } catch (IOException | IllegalArgumentException e) {
            throw new SettingsException("Cannot read the settings file " + file.toAbsolutePath() + ": " + e);
        }
        return parse(properties, environment);
    }

    static Settings parse(Properties properties, Map<String, String> environment) {
        Map<String, Map<String, String>> databases = new TreeMap<>();
        for (String key : properties.stringPropertyNames()) {
            Matcher matcher = DATABASE_KEY.matcher(key);
            if (matcher.matches() && DATABASE_KEYS.contains(matcher.group(2))) {
                databases.computeIfAbsent(matcher.group(1), id -> new TreeMap<>())
                        .put(matcher.group(2), properties.getProperty(key));
            } else if (!SERVER_KEYS.contains(key)) {
                throw new SettingsException("Unknown setting: " + key);
            }
        }
        if (databases.isEmpty()) {
            throw new SettingsException("There is no database in the settings, such as database.sports2020.url");
        }

        List<DatabaseSettings> parsed = new ArrayList<>();
        databases.forEach((id, values) -> parsed.add(database(id, values, environment)));
        return new Settings(
                properties.getProperty("host", "localhost").strip(),
                port(properties.getProperty("port", "8080").strip()),
                origins(properties.getProperty("allowed.origins", "")),
                hosts(properties.getProperty("allowed.hosts", "")),
                List.copyOf(parsed));
    }

    private static DatabaseSettings database(String id, Map<String, String> values, Map<String, String> environment) {
        String prefix = "database." + id + ".";
        if (!DATABASE_ID.matcher(id).matches()) {
            throw new SettingsException("The name of a database may have only a-z, 0-9, - and _: " + prefix);
        }

        String typeName = required(prefix, "type", values);
        DatabaseType type = DatabaseType.named(typeName).orElseThrow(() -> new SettingsException(
                "Unknown type of database in " + prefix + "type: " + typeName + ". Known: " + DatabaseType.names()));

        String url = required(prefix, "url", values);
        if (url.toLowerCase(Locale.ROOT).contains("password")) {
            throw new SettingsException("Put the password in " + prefix + "password.env or " + prefix + "password, not in the URL");
        }
        return new DatabaseSettings(id, values.getOrDefault("label", id).strip(), type, url,
                required(prefix, "user", values), password(prefix, values, environment));
    }

    private static String password(String prefix, Map<String, String> values, Map<String, String> environment) {
        String password = values.get("password");
        String variable = values.get("password.env");
        if ((password == null) == (variable == null)) {
            throw new SettingsException("Set either " + prefix + "password or " + prefix + "password.env");
        }
        if (variable == null) {
            return password;
        }
        String value = environment.get(variable.strip());
        if (value == null) {
            throw new SettingsException("The environment variable in " + prefix + "password.env is not set: " + variable.strip());
        }
        return value;
    }

    private static String required(String prefix, String key, Map<String, String> values) {
        String value = values.getOrDefault(key, "").strip();
        if (value.isEmpty()) {
            throw new SettingsException("Missing setting: " + prefix + key);
        }
        return value;
    }

    private static int port(String text) {
        try {
            int port = Integer.parseInt(text);
            if (port >= 0 && port <= 65535) {
                return port;
            }
        } catch (NumberFormatException e) {
            // The same message as for a number that is too large
        }
        throw new SettingsException("The port has to be a number up to 65535: " + text);
    }

    private static Set<String> origins(String text) {
        return list(text, Settings::checkOrigin);
    }

    /** In small letters, because capitals make no difference in the name of a computer. */
    private static Set<String> hosts(String text) {
        return list(text.toLowerCase(Locale.ROOT), host -> {
            if (!HOST_NAME.matcher(host).matches()) {
                throw new SettingsException("allowed.hosts needs names such as server.example, without http:// or a port: " + host);
            }
            return host;
        });
    }

    private static Set<String> list(String text, UnaryOperator<String> check) {
        Set<String> values = new LinkedHashSet<>();
        for (String part : text.split(",")) {
            String value = part.strip();
            if (!value.isEmpty()) {
                values.add(check.apply(value));
            }
        }
        return Set.copyOf(values);
    }

    /** Browsers send exactly this form, so anything else would never match. That includes *, which would allow every website. */
    private static String checkOrigin(String origin) {
        try {
            URI uri = URI.create(origin);
            String port = uri.getPort() == -1 ? "" : ":" + uri.getPort();
            if (uri.getHost() != null && origin.equals(uri.getScheme() + "://" + uri.getHost() + port)) {
                return origin;
            }
        } catch (IllegalArgumentException e) {
            // The same message as for an address with a path
        }
        throw new SettingsException("allowed.origins needs addresses such as http://localhost:4200, without a path: " + origin);
    }
}
