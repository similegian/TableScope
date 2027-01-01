package tablescope.db;

import java.io.IOException;
import java.net.URL;
import java.net.URLClassLoader;
import java.nio.file.DirectoryStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.sql.Connection;
import java.sql.Driver;
import java.sql.SQLException;
import java.util.ArrayList;
import java.util.List;
import java.util.Properties;
import tablescope.DatabaseSettings;
import tablescope.SettingsException;

/** The JDBC drivers that the user has put in a folder. None is included, because of their licences. */
public final class Drivers {

    private final Path folder;
    private final ClassLoader loader;

    public Drivers(Path folder) {
        this.folder = folder;
        List<URL> files = new ArrayList<>();
        if (Files.isDirectory(folder)) {
            try (DirectoryStream<Path> jars = Files.newDirectoryStream(folder, "*.jar")) {
                for (Path jar : jars) {
                    files.add(jar.toUri().toURL());
                }
            } catch (IOException e) {
                throw new SettingsException("Cannot read the folder " + folder + ": " + e);
            }
        }
        this.loader = new URLClassLoader(files.toArray(URL[]::new));
    }

    /** Fails if the driver is missing or does not know the URL. That the database is down is not an error yet. */
    public Connector connector(DatabaseSettings settings) {
        Driver driver = load(settings.type());
        try {
            if (!driver.acceptsURL(settings.url())) {
                throw new SettingsException("The JDBC driver does not accept the URL of " + settings);
            }
        } catch (SQLException e) {
            throw new SettingsException("The JDBC driver does not accept the URL of " + settings);
        }
        return () -> connect(driver, settings);
    }

    /** Not with DriverManager, which ignores drivers from another class loader. */
    private static Connection connect(Driver driver, DatabaseSettings settings) throws SQLException {
        Properties login = new Properties();
        login.putAll(settings.type().driverOptions());
        login.setProperty("user", settings.user());
        login.setProperty("password", settings.password());
        try {
            return driver.connect(settings.url(), login);
        } catch (SQLException e) {
            // Only the message, in case the driver repeats the login in it
            String message = String.valueOf(e.getMessage());
            throw new SQLException(settings.password().isEmpty() ? message : message.replace(settings.password(), "***"));
        }
    }

    private Driver load(DatabaseType type) {
        try {
            return (Driver) Class.forName(type.driverClass(), true, loader).getDeclaredConstructor().newInstance();
        } catch (ClassNotFoundException e) {
            throw new SettingsException("The JDBC driver for " + type.platform() + " is missing. Copy " + type.driverFile()
                    + " to the folder " + folder);
        } catch (ReflectiveOperationException | LinkageError e) {
            throw new SettingsException("The JDBC driver for " + type.platform() + " in " + folder + " does not work: " + e);
        }
    }
}
