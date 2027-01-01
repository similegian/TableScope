package tablescope;

import java.io.IOException;
import java.nio.file.Path;
import java.sql.DriverManager;
import java.util.ArrayList;
import java.util.List;
import tablescope.api.Responses;
import tablescope.db.Database;
import tablescope.db.Drivers;
import tablescope.http.ApiServer;
import tablescope.http.AppFiles;

/** Starts the server. The only argument is the settings file, by default tablescope.properties in the current folder. */
public final class Main {

    private static final int LOGIN_TIMEOUT_SECONDS = 5;

    private Main() {
    }

    public static void main(String[] args) {
        try {
            ApiServer server = start(Path.of(args.length > 0 ? args[0] : "tablescope.properties"));
            System.out.println("TableScope is running at " + server.url());
        } catch (SettingsException e) {
            System.err.println(e.getMessage());
            System.exit(1);
        }
    }

    static ApiServer start(Path file) {
        Settings settings = Settings.read(file, System.getenv());
        // Next to the settings, so that it does not matter where the server is started from
        Drivers drivers = new Drivers(file.toAbsolutePath().resolveSibling("drivers"));
        DriverManager.setLoginTimeout(LOGIN_TIMEOUT_SECONDS);

        List<Database> databases = new ArrayList<>();
        for (DatabaseSettings database : settings.databases()) {
            databases.add(new Database(database.id(), database.label(), database.type(), drivers.connector(database)));
        }
        AppFiles appFiles = new AppFiles(file.toAbsolutePath().resolveSibling("app"));
        if (!appFiles.exist()) {
            System.out.println("Only the API is available, because there is no web app in " + appFiles.folder());
        }
        try {
            return new ApiServer(settings.host(), settings.port(), settings.allowedOrigins(), settings.allowedHosts(),
                    new Responses(databases), appFiles);
        } catch (IOException e) {
            throw new SettingsException("Cannot listen on " + settings.host() + ", port " + settings.port() + ": " + e.getMessage());
        }
    }
}
