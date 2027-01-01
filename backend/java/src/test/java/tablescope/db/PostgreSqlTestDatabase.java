package tablescope.db;

import java.io.IOException;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.nio.file.Files;
import java.nio.file.Path;
import java.sql.Connection;
import java.sql.SQLException;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.concurrent.TimeUnit;
import java.util.stream.Stream;
import tablescope.DatabaseSettings;

/** A temporary server in the folder target, made with the programs in the folder of the environment variable POSTGRESQL_BIN. */
final class PostgreSqlTestDatabase {

    static final String NAME = "testdb";
    private static final String OWNER = "postgres";
    static final String PASSWORD = "only-for-this-test";

    private final Path programs = Path.of(System.getenv("POSTGRESQL_BIN"));
    private final Path folder;
    private final Path data;
    private final int port;
    private int files;

    PostgreSqlTestDatabase() throws Exception {
        folder = Files.createTempDirectory(Files.createDirectories(Path.of("target", "postgresql").toAbsolutePath()), "db");
        data = folder.resolve("data");
        try (ServerSocket socket = new ServerSocket(0, 1, InetAddress.getLoopbackAddress())) {
            port = socket.getLocalPort();
        }
        Path password = Files.writeString(folder.resolve("password"), PASSWORD);
        run("initdb", "-D", data.toString(), "-U", OWNER, "--auth=scram-sha-256", "--pwfile=" + password, "--encoding=UTF8",
                "--locale=C");
        start();
    }

    /** Without autovacuum, so that only the tests cause activity. */
    void start() throws Exception {
        run("pg_ctl", "start", "-w", "-D", data.toString(), "-l", folder.resolve("server.log").toString(), "-o",
                "-p " + port + " -c listen_addresses=127.0.0.1 -c unix_socket_directories= -c autovacuum=off -c fsync=off");
    }

    void stop() throws Exception {
        run("pg_ctl", "stop", "-w", "-D", data.toString(), "-m", "fast");
    }

    /** Ends without saving anything. The next start has to recover. */
    void crash() throws Exception {
        run("pg_ctl", "stop", "-w", "-D", data.toString(), "-m", "immediate");
    }

    Connection connectAsOwner(String database) throws SQLException {
        return connector(database, OWNER).connect();
    }

    Database connect(String user) {
        return new Database(NAME, "Test", new PostgreSql(), connector(NAME, user));
    }

    private Connector connector(String database, String user) {
        // The driver is a dependency of the tests, so the folder does not matter
        return new Drivers(folder).connector(new DatabaseSettings(NAME, "Test", new PostgreSql(),
                "jdbc:postgresql://127.0.0.1:" + port + "/" + database, user, PASSWORD));
    }

    /** With the output in a file, because a server that was started keeps it open. */
    private void run(String program, String... arguments) throws IOException, InterruptedException {
        Path output = folder.resolve(program + ++files + ".txt");
        List<String> command = new ArrayList<>(List.of(programs.resolve(program).toString()));
        command.addAll(List.of(arguments));
        Process process = new ProcessBuilder(command).redirectErrorStream(true).redirectOutput(output.toFile()).start();
        process.getOutputStream().close();
        if (!process.waitFor(90, TimeUnit.SECONDS)) {
            process.destroyForcibly();
            throw new IllegalStateException(program + " does not end. See " + output);
        }
        if (process.exitValue() != 0) {
            throw new IllegalStateException(program + " ended with " + process.exitValue() + ": " + Files.readString(output));
        }
    }

    void delete() throws Exception {
        if (Files.exists(data.resolve("postmaster.pid"))) {
            stop();
        }
        try (Stream<Path> content = Files.walk(folder)) {
            for (Path file : content.sorted(Comparator.reverseOrder()).toList()) {
                Files.delete(file);
            }
        }
    }
}
