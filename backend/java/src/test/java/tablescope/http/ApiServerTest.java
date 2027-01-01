package tablescope.http;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.io.IOException;
import java.net.Socket;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpRequest.BodyPublishers;
import java.net.http.HttpResponse;
import java.net.http.HttpResponse.BodyHandlers;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.sql.SQLException;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.CountDownLatch;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.ValueSource;
import tablescope.FakeType;
import tablescope.api.Responses;
import tablescope.db.Database;
import tablescope.db.Index;
import tablescope.db.IndexCounters;
import tablescope.db.Session;
import tablescope.db.TableCounters;

/** The rules of docs/api-contract.md, over HTTP. */
class ApiServerTest {

    private static final String APP = "http://localhost:4200";
    private static final Instant CONNECTED = Instant.parse("2024-03-01T14:22:00.417Z");
    private static final String CUSTOMER =
            "{\"table_name\":\"customer\",\"reads\":12450,\"creates\":320,\"updates\":89,\"deletes\":12}";
    private static final String TIME = "\"\\d{4}-\\d\\d-\\d\\dT\\d\\d:\\d\\d:\\d\\d\\.\\d{3}Z\"";

    private final FakeType sports = new FakeType();
    private final FakeType other = new FakeType();
    private final HttpClient client = HttpClient.newHttpClient();
    @TempDir
    private Path folder;
    private Path app;
    private ApiServer server;

    @BeforeEach
    void start() throws IOException {
        app = folder.resolve("app");
        sports.tables = List.of(new TableCounters("customer", 12450, 320, 89, 12, true), TableCounters.notCounted("archive"));
        sports.sessions.add(new Session(8, 7, "appuser", 12301L, "REMOTE", "192.168.1.20", CONNECTED));
        sports.tablesOfSessions = Map.of(8L, List.of(new TableCounters("customer", 5, 1, 2, 3, true)));
        server = new ApiServer("localhost", 0, Set.of(APP), Set.of("server.example"), new Responses(List.of(
                new Database("sports2020", "Sports \"2020\"", sports, sports::connect),
                new Database("other", "Other", other, other::connect))), new AppFiles(app));
    }

    @AfterEach
    void stop() {
        server.close();
    }

    private HttpResponse<String> send(String method, String path, String... headers) throws Exception {
        HttpRequest.Builder request = HttpRequest.newBuilder(URI.create(server.url() + path)).method(method, BodyPublishers.noBody());
        if (headers.length > 0) {
            request.headers(headers);
        }
        return client.send(request.build(), BodyHandlers.ofString());
    }

    private String get(String path) throws Exception {
        HttpResponse<String> response = send("GET", path);
        assertEquals(200, response.statusCode(), response.body());
        assertEquals("application/json", response.headers().firstValue("Content-Type").orElse(""));
        return response.body();
    }

    private void assertError(int status, String message, String path) throws Exception {
        HttpResponse<String> response = send("GET", path);
        assertEquals(status, response.statusCode(), path);
        assertEquals("{\"error\":\"" + message + "\"}", response.body());
    }

    /** All but the time of the answer, which is different each time. */
    private static String withoutTimestamp(String body) {
        assertTrue(body.matches(".*\"timestamp\":" + TIME + ".*"), body);
        return body.replaceFirst("\"timestamp\":" + TIME + ",?", "");
    }

    @Test
    void healthNeedsNoDatabase() throws Exception {
        sports.down = true;
        other.down = true;
        assertEquals("{\"status\":\"ok\",\"version\":\"1\",}", withoutTimestamp(get("/api/health")));
    }

    @Test
    void tellsDatabasesThatCannotBeReadFromTheOthers() throws Exception {
        other.down = true;
        assertEquals("{\"databases\":[{\"db_id\":\"sports2020\",\"label\":\"Sports \\\"2020\\\"\",\"platform\":\"Fake\","
                + "\"type\":\"FAKE\"}],\"unavailable_db_ids\":[\"other\"]}", get("/api/databases"));
        sports.down = true;
        sports.breakConnections();
        assertEquals("{\"databases\":[],\"unavailable_db_ids\":[\"sports2020\",\"other\"]}", get("/api/databases"));
        sports.down = false;
        other.down = false;
        assertFalse(get("/api/databases").contains("unavailable_db_ids"));
    }

    @Test
    void addressesOfADatabaseThatIsDownAreNotFound() throws Exception {
        sports.down = true;
        assertError(404, "Database not found", "/api/databases/sports2020/stats");
        assertError(404, "Database not found", "/api/databases/sports2020/stats?session_id=8");
        assertError(404, "Database not found", "/api/databases/sports2020/sessions");
    }

    @Test
    void readsAgainAfterARestart() throws Exception {
        get("/api/databases/sports2020/stats");
        sports.breakConnections();
        get("/api/databases/sports2020/stats");
        assertEquals(List.of(false, true), sports.open);
    }

    @Test
    void statsOfAllSessions() throws Exception {
        assertEquals("{\"counting_since\":\"2024-03-01T06:00:00.250Z\",\"tables\":[" + CUSTOMER
                + ",{\"table_name\":\"archive\",\"reads\":0,\"creates\":0,\"updates\":0,\"deletes\":0,\"counted\":false}]}",
                withoutTimestamp(get("/api/databases/sports2020/stats")));
    }

    @Test
    void countingSinceIsLeftOutIfUnknown() throws Exception {
        sports.since = null;
        assertFalse(get("/api/databases/sports2020/stats").contains("counting_since"));
    }

    @Test
    void timesAlwaysHaveTheSameForm() throws Exception {
        sports.since = Instant.parse("2024-03-01T06:00:00Z");
        assertTrue(get("/api/databases/sports2020/stats").contains("\"counting_since\":\"2024-03-01T06:00:00.000Z\""));
    }

    @Test
    void readsAgainIfTheCountersAreResetMeanwhile() throws Exception {
        Instant reset = FakeType.START.plusSeconds(60);
        sports.nextSince.addAll(List.of(FakeType.START, reset));
        sports.since = reset;
        int[] reads = {0};
        sports.whileReading = () -> reads[0]++;
        assertTrue(get("/api/databases/sports2020/stats").contains("\"counting_since\":\"2024-03-01T06:01:00.250Z\""));
        assertEquals(2, reads[0]);
    }

    @ParameterizedTest
    @ValueSource(strings = {"", "?session_id=8"})
    void isAnErrorIfTheCountersAreResetDuringBothReads(String query) throws Exception {
        sports.nextSince.addAll(List.of(FakeType.START, FakeType.START.plusSeconds(1), FakeType.START.plusSeconds(1),
                FakeType.START.plusSeconds(2)));
        assertError(500, "Internal server error", "/api/databases/sports2020/stats" + query);
    }

    @Test
    void statsOfOneSession() throws Exception {
        assertEquals("{\"counting_since\":\"2024-03-01T06:00:00.250Z\",\"tables\":[{\"table_name\":\"customer\",\"reads\":5,"
                + "\"creates\":1,\"updates\":2,\"deletes\":3}],\"session_started_at\":\"2024-03-01T14:22:00.417Z\"}",
                withoutTimestamp(get("/api/databases/sports2020/stats?session_id=8")));
    }

    @ParameterizedTest
    @ValueSource(strings = {"9", "2147483648", "9223372036854775807", "99999999999999999999"})
    void noSuchSessionIsNotAnError(String id) throws Exception {
        assertEquals("{\"counting_since\":\"2024-03-01T06:00:00.250Z\",\"tables\":[]}",
                withoutTimestamp(get("/api/databases/sports2020/stats?session_id=" + id)));
    }

    @Test
    void noTablesIfTheSessionEndsMeanwhile() throws Exception {
        sports.whileReading = sports.sessions::clear;
        assertEquals("{\"counting_since\":\"2024-03-01T06:00:00.250Z\",\"tables\":[]}",
                withoutTimestamp(get("/api/databases/sports2020/stats?session_id=8")));
    }

    @Test
    void noTablesIfAnotherSessionGetsTheNumberMeanwhile() throws Exception {
        sports.whileReading = () -> sports.sessions.set(0, new Session(8, 7, "next", null, null, null, CONNECTED.plusMillis(1)));
        assertEquals("{\"counting_since\":\"2024-03-01T06:00:00.250Z\",\"tables\":[]}",
                withoutTimestamp(get("/api/databases/sports2020/stats?session_id=8")));
    }

    private void addIndexes() {
        sports.indexes = Map.of("customer", List.of(new Index("CustNum", true, true, List.of("CustNum")),
                new Index("Name", false, false, List.of("Name", "City")), new Index("default", false, false, List.of())));
        sports.indexCounters = Map.of("customer",
                List.of(new IndexCounters("CustNum", 12000, true), new IndexCounters("Name", 0, false)));
        sports.indexCountersOfSessions = Map.of(8L, Map.of("customer", List.of(new IndexCounters("CustNum", 4, true))));
    }

    @Test
    void tellsWhichDatabasesHaveIndexActivity() throws Exception {
        addIndexes();
        assertEquals("{\"databases\":[{\"db_id\":\"sports2020\",\"label\":\"Sports \\\"2020\\\"\",\"platform\":\"Fake\","
                + "\"type\":\"FAKE\",\"index_activity\":true},{\"db_id\":\"other\",\"label\":\"Other\",\"platform\":\"Fake\","
                + "\"type\":\"FAKE\"}]}", get("/api/databases"));
    }

    @Test
    void listsTheIndexes() throws Exception {
        addIndexes();
        assertEquals("{\"tables\":[{\"table_name\":\"customer\",\"indexes\":["
                + "{\"index_name\":\"CustNum\",\"primary\":true,\"unique\":true,\"fields\":[\"CustNum\"]},"
                + "{\"index_name\":\"Name\",\"fields\":[\"Name\",\"City\"]},{\"index_name\":\"default\"}]}]}",
                get("/api/databases/sports2020/indexes"));
    }

    @Test
    void addsTheReadsOfTheIndexes() throws Exception {
        addIndexes();
        String body = get("/api/databases/sports2020/stats?indexes=true");
        assertTrue(body.contains("\"deletes\":12,\"indexes\":[{\"index_name\":\"CustNum\",\"reads\":12000},"
                + "{\"index_name\":\"Name\",\"reads\":0,\"counted\":false}]}"), body);
        assertTrue(body.contains("\"counted\":false,\"indexes\":[]}"), body);
        body = get("/api/databases/sports2020/stats?session_id=8&indexes=true");
        assertTrue(body.contains("\"deletes\":3,\"indexes\":[{\"index_name\":\"CustNum\",\"reads\":4}]}"), body);
        assertFalse(get("/api/databases/sports2020/stats").contains("indexes"));
        assertFalse(get("/api/databases/sports2020/stats?indexes=false").contains("indexes"));
        assertTrue(get("/api/databases/sports2020/stats?indexes=TRUE").contains("indexes"));
    }

    @ParameterizedTest
    @ValueSource(booleans = {false, true})
    void noIndexesWithoutIndexActivity(boolean refused) throws Exception {
        if (refused) {
            addIndexes();
            sports.indexesRefused = true;
        }
        assertFalse(get("/api/databases").contains("index_activity"));
        assertEquals("{\"tables\":[]}", get("/api/databases/sports2020/indexes"));
        assertFalse(get("/api/databases/sports2020/stats?indexes=true").contains("\"indexes\""));
        assertFalse(get("/api/databases/sports2020/stats?session_id=8&indexes=true").contains("\"indexes\""));
    }

    @ParameterizedTest
    @ValueSource(strings = {"session_id=", "session_id", "session_id=0", "session_id=-1", "session_id=+1", "session_id=1.5",
        "session_id=abc", "session_id=1%20", "x=1&session_id=x"})
    void refusesAnythingButAPositiveInteger(String query) throws Exception {
        assertError(400, "Invalid session_id", "/api/databases/sports2020/stats?" + query);
    }

    @Test
    void sessionsLeaveOutWhatIsUnknown() throws Exception {
        sports.sessions.add(new Session(9, null, null, null, "", null, null));
        assertEquals("{\"sessions\":[{\"session_id\":8,\"username\":\"appuser\",\"pid\":12301,\"client_type\":\"REMOTE\","
                + "\"client_address\":\"192.168.1.20\",\"started_at\":\"2024-03-01T14:22:00.417Z\"},"
                + "{\"session_id\":9,\"username\":null}]}", get("/api/databases/sports2020/sessions"));
    }

    @ParameterizedTest
    @ValueSource(strings = {"/", "/api", "/api/", "/api/health/", "/api/databases/", "/api/databases/sports2020",
        "/api/databases/sports2020/stats/", "/api/databases/sports2020/other", "/x/api/health"})
    void unknownAddresses(String path) throws Exception {
        assertError(404, "Not found", path);
    }

    private void write(String file, String content) throws IOException {
        Path path = app.resolve(file);
        Files.createDirectories(path.getParent());
        Files.writeString(path, content);
    }

    @ParameterizedTest
    @CsvSource({
        "/,                     index.html,         text/html; charset=utf-8",
        "/?x=1,                 index.html,         text/html; charset=utf-8",
        "/index.html,           index.html,         text/html; charset=utf-8",
        "/main-A1B2C3D4.js,     main-A1B2C3D4.js,   text/javascript; charset=utf-8",
        "/styles-A1B2C3D4.css,  styles-A1B2C3D4.css, text/css; charset=utf-8",
        "/assets/config.json,   assets/config.json, application/json",
        "/assets/logo.svg,      assets/logo.svg,    image/svg+xml",
        "/LICENSE,              LICENSE,            application/octet-stream",
    })
    void servesTheWebApp(String path, String file, String contentType) throws Exception {
        write(file, "Content é");
        HttpResponse<String> response = send("GET", path);
        assertEquals(200, response.statusCode());
        assertEquals("Content é", response.body());
        assertEquals(contentType, response.headers().firstValue("Content-Type").orElse(""));
        assertEquals("no-cache", response.headers().firstValue("Cache-Control").orElse(""));
        assertEquals("nosniff", response.headers().firstValue("X-Content-Type-Options").orElse(""));
    }

    @ParameterizedTest
    @ValueSource(strings = {"/../secret.txt", "/%2e%2e/secret.txt", "/..%2fsecret.txt", "/..%5csecret.txt", "/assets/../../secret.txt",
        "/.hidden", "/assets/.hidden", "/assets", "/assets/", "/index.html/", "/index.html%00", "/index.html::$DATA",
        "/missing.js"})
    void servesNothingElse(String path) throws Exception {
        write("index.html", "app");
        write(".hidden", "secret");
        write("assets/.hidden", "secret");
        Files.writeString(folder.resolve("secret.txt"), "secret");
        assertError(404, "Not found", path);
    }

    /** The JDK takes the first name for a host and answers by itself: with 404 or 400, depending on its version. */
    @Test
    void servesNothingForTwoSlashes() throws Exception {
        write("file.txt", "Content");
        HttpResponse<String> response = send("GET", "//file.txt");
        assertTrue(Set.of(400, 404).contains(response.statusCode()), response.toString());
        assertFalse(response.body().contains("Content"), response.body());
    }

    @Test
    void theAppNeverHidesTheApi() throws Exception {
        write("api/health", "app");
        write("api/other", "app");
        assertTrue(get("/api/health").contains("\"status\":\"ok\""));
        assertError(404, "Not found", "/api/other");
    }

    @Test
    void unknownDatabase() throws Exception {
        assertError(404, "Database not found", "/api/databases/nope/stats");
        assertError(404, "Database not found", "/api/databases/nope/sessions");
        assertError(404, "Database not found", "/api/databases/nope/indexes");
    }

    @ParameterizedTest
    @ValueSource(strings = {"POST", "PUT", "DELETE", "OPTIONS"})
    void refusesOtherMethods(String method) throws Exception {
        HttpResponse<String> response = send(method, "/api/health");
        assertEquals(405, response.statusCode());
        assertEquals("GET", response.headers().firstValue("Allow").orElse(""));
        assertEquals("{\"error\":\"Method not allowed\"}", response.body());
    }

    @Test
    void refusesHeadWithoutABody() throws Exception {
        assertEquals(405, send("HEAD", "/api/health").statusCode());
    }

    @Test
    void errorsRevealNothing() throws Exception {
        sports.failure = new SQLException("Secret detail");
        assertError(500, "Internal server error", "/api/databases/sports2020/stats");
    }

    @Test
    void onlyAllowedOriginsGetCorsHeaders() throws Exception {
        String header = "Access-Control-Allow-Origin";
        assertEquals(APP, send("GET", "/api/health", "Origin", APP).headers().firstValue(header).orElse(""));
        // Errors too, or the app could not read them
        assertEquals(APP, send("GET", "/api/nope", "Origin", APP).headers().firstValue(header).orElse(""));
        assertTrue(send("GET", "/api/health", "Origin", "http://evil.example").headers().firstValue(header).isEmpty());
        assertTrue(send("GET", "/api/health").headers().firstValue(header).isEmpty());
    }

    @Test
    void answersBrowsersThatAskFirst() throws Exception {
        HttpResponse<String> allowed = send("OPTIONS", "/api/health", "Origin", APP, "Access-Control-Request-Method", "GET");
        assertEquals(204, allowed.statusCode());
        assertEquals("GET", allowed.headers().firstValue("Access-Control-Allow-Methods").orElse(""));
        assertEquals(405, send("OPTIONS", "/api/health", "Origin", "http://evil.example", "Access-Control-Request-Method", "GET")
                .statusCode());
    }

    /** The client of the JDK does not let the tests choose the host. */
    private String statusForHost(String header) throws Exception {
        return status("GET", header);
    }

    private String status(String method, String headers) throws Exception {
        URI url = URI.create(server.url());
        try (Socket socket = new Socket(url.getHost(), url.getPort())) {
            socket.getOutputStream().write((method + " /api/databases HTTP/1.1\r\n" + headers + "Connection: close\r\n\r\n")
                    .getBytes(StandardCharsets.US_ASCII));
            return new String(socket.getInputStream().readAllBytes(), StandardCharsets.UTF_8).split(" ")[1];
        }
    }

    @ParameterizedTest
    @ValueSource(strings = {"localhost", "localhost:8080", "LOCALHOST:8080", "127.0.0.1:8080", "192.168.1.10", "[::1]:8080",
        "server.example:8080", "Server.Example"})
    void answersToItsOwnNamesAndToAddresses(String host) throws Exception {
        assertEquals("200", statusForHost("Host: " + host + "\r\n"));
    }

    /** Otherwise a website whose name points to this computer could read the API. */
    @ParameterizedTest
    @ValueSource(strings = {"evil.example", "evil.example:8080", "localhost.evil.example", "127.0.0.1.evil.example", "localhost:x",
        "[evil.example]", ""})
    void refusesOtherHosts(String host) throws Exception {
        assertEquals("403", statusForHost("Host: " + host + "\r\n"));
    }

    @Test
    void refusesOtherHostsAlsoWhenBrowsersAskFirst() throws Exception {
        String headers = "Origin: " + APP + "\r\nAccess-Control-Request-Method: GET\r\n";
        assertEquals("204", status("OPTIONS", "Host: localhost\r\n" + headers));
        assertEquals("403", status("OPTIONS", "Host: evil.example\r\n" + headers));
    }

    /** The apps give up after 10 seconds. */
    @Test
    void hangingDatabasesDoNotHideTheOthers() throws Exception {
        CountDownLatch answer = new CountDownLatch(1);
        FakeType hanging = new FakeType();
        hanging.whileReading = () -> {
            try {
                answer.await();
            } catch (InterruptedException e) {
                throw new IllegalStateException(e);
            }
        };
        List<Database> databases = List.of(
                new Database("one", "One", hanging, () -> {
                    hanging.whileReading.run();
                    return hanging.connect();
                }),
                new Database("two", "Two", hanging, () -> {
                    hanging.whileReading.run();
                    return hanging.connect();
                }),
                new Database("sports2020", "Sports", sports, sports::connect));
        try (ApiServer other = new ApiServer("localhost", 0, Set.of(), Set.of(), new Responses(databases), new AppFiles(app))) {
            // Its turn comes first, so the list would have to wait twice
            client.sendAsync(HttpRequest.newBuilder(URI.create(other.url() + "/api/databases/one/stats")).build(),
                    BodyHandlers.discarding());
            Thread.sleep(200);
            HttpResponse<String> response = client.send(HttpRequest.newBuilder(URI.create(other.url() + "/api/databases"))
                    .timeout(Duration.ofSeconds(8)).build(), BodyHandlers.ofString());
            assertEquals("{\"databases\":[{\"db_id\":\"sports2020\",\"label\":\"Sports\",\"platform\":\"Fake\",\"type\":\"FAKE\"}],"
                            + "\"unavailable_db_ids\":[\"one\",\"two\"]}", response.body());
        } finally {
            answer.countDown();
        }
    }
}
