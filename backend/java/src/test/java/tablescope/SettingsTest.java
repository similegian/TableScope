package tablescope;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.io.IOException;
import java.io.StringReader;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import java.util.Properties;
import java.util.Set;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

class SettingsTest {

    private static final String DATABASE = """
            database.sports2020.type=openedge
            database.sports2020.url=jdbc:datadirect:openedge://localhost:15000;databaseName=sports2020
            database.sports2020.user=tablescope
            """;
    private static final String VALID = DATABASE + "database.sports2020.password=secret\n";

    private static Settings parse(String text) throws IOException {
        Properties properties = new Properties();
        properties.load(new StringReader(text));
        return Settings.parse(properties, Map.of("SPORTS_PASSWORD", "from the environment"));
    }

    private static String error(String text) {
        return assertThrows(SettingsException.class, () -> parse(text)).getMessage();
    }

    /** Users start from this file, which is in the release. */
    @Test
    void readsTheExample() {
        Settings settings = Settings.read(Path.of("tablescope.example.properties"),
                Map.of("SPORTS2020_PASSWORD", "one", "SHOP_PASSWORD", "two"));
        assertEquals("localhost", settings.host());
        assertEquals(List.of("shop", "sports2020"), settings.databases().stream().map(DatabaseSettings::id).toList());
    }

    @Test
    void listensOnlyOnThisComputerByDefault() throws IOException {
        Settings settings = parse(VALID);
        assertEquals("localhost", settings.host());
        assertEquals(8080, settings.port());
        assertEquals(Set.of(), settings.allowedOrigins());
        assertEquals(Set.of(), settings.allowedHosts());
        assertEquals("sports2020", settings.databases().get(0).label());
    }

    @Test
    void readsEverySetting() throws IOException {
        Settings settings = parse(VALID + """
                host=0.0.0.0
                port=9000
                allowed.origins=http://localhost:4200, https://app.example
                allowed.hosts=Server.example, server
                database.sports2020.label=Sports 2020
                """);
        assertEquals("0.0.0.0", settings.host());
        assertEquals(9000, settings.port());
        assertEquals(Set.of("http://localhost:4200", "https://app.example"), settings.allowedOrigins());
        assertEquals(Set.of("server.example", "server"), settings.allowedHosts());
        DatabaseSettings database = settings.databases().get(0);
        assertEquals("sports2020", database.id());
        assertEquals("Sports 2020", database.label());
        assertEquals("OpenEdge", database.type().platform());
        assertEquals("tablescope", database.user());
        assertEquals("secret", database.password());
        assertFalse(settings.toString().contains("secret"));
    }

    @Test
    void passwordFromTheEnvironment() throws IOException {
        assertEquals("from the environment",
                parse(DATABASE + "database.sports2020.password.env=SPORTS_PASSWORD").databases().get(0).password());
        assertTrue(error(DATABASE + "database.sports2020.password.env=MISSING").contains("MISSING"));
        assertTrue(error(DATABASE).contains("password.env"));
        assertTrue(error(VALID + "database.sports2020.password.env=SPORTS_PASSWORD").contains("either"));
    }

    @Test
    void unknownTypeNamesTheKnownOnes() {
        String message = error(VALID.replace("=openedge", "=oracle"));
        assertTrue(message.contains("oracle") && message.contains("Known: openedge, postgresql"), message);
    }

    @ParameterizedTest
    @CsvSource(delimiter = '|', value = {
        "prot=1                                | Unknown setting: prot",
        "database.sports2020.usr=x             | Unknown setting: database.sports2020.usr",
        "database.Sports.type=openedge         | a-z",
        "database.other.type=openedge          | Missing setting: database.other.url",
        "port=70000                            | 65535",
        "port=abc                              | 65535",
        "allowed.origins=*                     | allowed.origins",
        "allowed.origins=http://localhost:4200/ | allowed.origins",
        "allowed.hosts=*                       | allowed.hosts",
        "allowed.hosts=server:8080             | allowed.hosts",
        "database.sports2020.url=jdbc:x;Password=y | not in the URL",
    })
    void saysWhatIsWrong(String line, String expected) {
        String message = error(VALID + line);
        assertTrue(message.contains(expected), message);
    }

    @Test
    void needsADatabase() {
        assertTrue(error("port=1").contains("no database"));
    }

    @Test
    void missingFileAndDriver(@TempDir Path folder) throws IOException {
        Path file = folder.resolve("tablescope.properties");
        assertTrue(assertThrows(SettingsException.class, () -> Main.start(file)).getMessage().contains(file.toString()));

        Files.writeString(file, VALID);
        String message = assertThrows(SettingsException.class, () -> Main.start(file)).getMessage();
        assertTrue(message.contains("openedge.jar") && message.contains(folder.resolve("drivers").toString()), message);
    }
}
