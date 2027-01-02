package tablescope.db;

import java.io.File;
import java.io.IOException;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.sql.Connection;
import java.sql.SQLException;
import java.sql.Statement;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.TimeUnit;
import java.util.stream.Stream;
import tablescope.DatabaseSettings;

/** A temporary database in the folder target, made with the OpenEdge installation in the environment variable DLC. */
final class OpenEdgeTestDatabase {

    static final String USER = "tablescope";
    static final String PASSWORD = "only-for-this-test";
    private static final String NAME = "testdb";
    private static final Path PROGRAMS = Path.of("src", "test", "openedge").toAbsolutePath();

    private final Path dlc = Path.of(System.getenv("DLC"));
    private final Path folder;
    private final int port;
    private final List<Process> clients = new ArrayList<>();
    private int files;

    OpenEdgeTestDatabase(List<String> tables) throws Exception {
        folder = Files.createTempDirectory(Files.createDirectories(Path.of("target", "openedge").toAbsolutePath()), "db");
        try (ServerSocket socket = new ServerSocket(0, 1, InetAddress.getLoopbackAddress())) {
            port = socket.getLocalPort();
        }
        run("prodb", NAME, "empty");
        Path schema = Files.writeString(folder.resolve("tables.df"), schema(tables));
        runProgram("load-schema.p", schema.toString(), "-1");
        start();
    }

    private static String schema(List<String> tables) {
        StringBuilder schema = new StringBuilder();
        for (String table : tables) {
            schema.append("""
                    ADD TABLE "%1$s"
                      AREA "Schema Area"
                      DUMP-NAME "%1$s"

                    ADD FIELD "name" OF "%1$s" AS character
                      FORMAT "x(20)"
                      INITIAL ""
                      ORDER 10

                    ADD FIELD "num" OF "%1$s" AS integer
                      FORMAT ">>9"
                      INITIAL "0"
                      ORDER 20

                    """.formatted(table));
            // The others get the index that OpenEdge makes for a table without one
            if (table.equals("customer")) {
                schema.append("""
                        ADD INDEX "ByName" ON "customer"
                          AREA "Schema Area"
                          PRIMARY
                          INDEX-FIELD "name" ASCENDING

                        ADD INDEX "ByNum" ON "customer"
                          AREA "Schema Area"
                          INDEX-FIELD "num" ASCENDING
                          INDEX-FIELD "name" ASCENDING

                        """);
            } else if (table.equals("table3")) {
                schema.append("""
                        ADD INDEX "OneName" ON "table3"
                          AREA "Schema Area"
                          UNIQUE
                          PRIMARY
                          INDEX-FIELD "name" ASCENDING

                        """);
            }
        }
        return schema.toString();
    }

    /** Counts the first 300 tables and indexes, and only the first 200 of them for each session. */
    void start() throws Exception {
        run("_mprosrv", NAME, "-H", "localhost", "-S", String.valueOf(port), "-n", "60", "-Mn", "5", "-Ma", "20",
                "-basetable", "1", "-tablerangesize", "300", "-usertablerangesize", "200",
                "-indexrangesize", "300", "-userindexrangesize", "200");
    }

    void stop() throws Exception {
        run("_mprshut", NAME, "-by");
    }

    void resetStatistics() throws Exception {
        run("_proutil", NAME, "-C", "zerostats");
    }

    /** As the server connects, with a user that may read only what the README says. */
    Database connect() {
        return new Database(NAME, "Test", new OpenEdge(), connector(USER, PASSWORD));
    }

    /** The user who made the database owns it. As long as the database has no users, every password is right. */
    Connection connectAsOwner() throws SQLException {
        return connector(System.getProperty("user.name"), "any").connect();
    }

    Database connectAs(String user) {
        return new Database(NAME, "Test", new OpenEdge(), connector(user, PASSWORD));
    }

    private Connector connector(String user, String password) {
        return new Drivers(dlc.resolve("java")).connector(new DatabaseSettings(NAME, "Test", new OpenEdge(),
                "jdbc:datadirect:openedge://localhost:" + port + ";databaseName=" + NAME, user, password));
    }

    /** The user of the server. The owner cannot connect after this. */
    static void createUser(Connection owner) throws SQLException {
        try (Statement statement = owner.createStatement()) {
            for (String table : List.of("_File", "_TableStat", "_UserTableStat", "_Connect", "_DbStatus")) {
                statement.execute("GRANT SELECT ON PUB.\"" + table + "\" TO " + USER);
            }
            for (String table : OpenEdge.INDEX_TABLES) {
                statement.execute("GRANT SELECT ON PUB.\"" + table + "\" TO " + USER);
            }
            statement.execute("CREATE USER '" + USER + "', '" + PASSWORD + "'");
        }
        owner.commit();
    }

    /** A user as an earlier version of the install guide made it, without the rights for index activity. */
    static void createUserWithoutIndexes(Connection owner, String name) throws SQLException {
        try (Statement statement = owner.createStatement()) {
            for (String table : List.of("_File", "_TableStat", "_UserTableStat", "_Connect", "_DbStatus")) {
                statement.execute("GRANT SELECT ON PUB.\"" + table + "\" TO " + name);
            }
            statement.execute("CREATE USER '" + name + "', '" + PASSWORD + "'");
        }
        owner.commit();
    }

    /** SQL refuses names that are longer than the SQL width of the field, but ABL does not. */
    void createUserInAbl(String name) throws Exception {
        runProgram("create-user.p", name + "," + PASSWORD, "-U", USER, "-P", PASSWORD);
    }

    /** One that prints only errors. */
    private void runProgram(String program, String parameter, String... options) throws Exception {
        List<String> arguments = new ArrayList<>(List.of("-b", "-db", NAME, "-p", PROGRAMS.resolve(program).toString(),
                "-param", parameter));
        arguments.addAll(List.of(options));
        String messages = run("_progres", arguments.toArray(String[]::new));
        if (!messages.isBlank()) {
            throw new IllegalStateException(messages);
        }
    }

    /** A client in ABL, which src/test/openedge/client.p describes. */
    final class Client {

        private final Path path = folder.resolve("client" + ++files);
        private final Process process;
        final long sessionId;

        Client(String... options) throws Exception {
            List<String> arguments = new ArrayList<>(List.of("-b", "-db", NAME, "-p", PROGRAMS.resolve("client.p").toString(),
                    "-param", path.toString()));
            arguments.addAll(List.of(options));
            process = launch(path + ".txt", "_progres", arguments.toArray(String[]::new));
            clients.add(process);
            sessionId = waitFor(".ready");
        }

        long pid() {
            return process.pid();
        }

        void change() throws Exception {
            tell(".change");
            waitFor(".changed");
        }

        /** After {@link #change()}. */
        void read() throws Exception {
            tell(".read");
            waitFor(".done");
        }

        void end() throws Exception {
            tell(".stop");
            if (!process.waitFor(30, TimeUnit.SECONDS)) {
                throw new IllegalStateException("The client does not end");
            }
        }

        private void tell(String ending) throws IOException {
            Files.write(Path.of(path + ending), new byte[0]);
        }

        private long waitFor(String ending) throws Exception {
            Path file = Path.of(path + ending);
            for (int i = 0; i < 300 && process.isAlive() && !Files.exists(file); i++) {
                Thread.sleep(100);
            }
            if (!Files.exists(file)) {
                throw new IllegalStateException("The client did not work: " + Files.readString(Path.of(path + ".txt")));
            }
            return Long.parseLong(Files.readString(file).strip());
        }
    }

    /** Runs a program of OpenEdge, and returns what it printed. */
    String run(String program, String... arguments) throws Exception {
        String output = folder.resolve(program + ++files + ".txt").toString();
        Process process = launch(output, program, arguments);
        if (!process.waitFor(90, TimeUnit.SECONDS)) {
            process.destroyForcibly();
            throw new IllegalStateException(program + " does not end. See " + output);
        }
        String text = Files.readString(Path.of(output), StandardCharsets.ISO_8859_1);
        if (process.exitValue() != 0) {
            throw new IllegalStateException(program + " ended with " + process.exitValue() + ": " + text);
        }
        return text;
    }

    /** Into a file, because a database that was started keeps the output open. */
    private Process launch(String output, String program, String... arguments) throws IOException {
        List<String> command = new ArrayList<>(List.of(dlc.resolve("bin").resolve(program).toString()));
        command.addAll(List.of(arguments));
        Path noInput = folder.resolve("no-input");
        if (!Files.exists(noInput)) {
            Files.createFile(noInput);
        }
        return new ProcessBuilder(command).directory(folder.toFile()).redirectErrorStream(true)
                .redirectInput(noInput.toFile()).redirectOutput(new File(output)).start();
    }

    void delete() throws Exception {
        clients.forEach(Process::destroy);
        if (Files.exists(folder.resolve(NAME + ".lk"))) {
            stop();
        }
        // Kept if something failed above
        try (Stream<Path> content = Files.list(folder)) {
            for (Path file : content.toList()) {
                Files.deleteIfExists(file);
            }
        }
        Files.delete(folder);
    }
}
