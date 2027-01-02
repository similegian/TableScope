package tablescope.http;

import com.sun.net.httpserver.Headers;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.lang.System.Logger;
import java.lang.System.Logger.Level;
import java.net.InetSocketAddress;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.sql.SQLException;
import java.util.Locale;
import java.util.Optional;
import java.util.Set;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import tablescope.api.Responses;

/** The addresses, errors and CORS headers of docs/api-contract.md. All addresses outside /api belong to the web app. */
public final class ApiServer implements AutoCloseable {

    private static final Logger LOG = System.getLogger(ApiServer.class.getName());
    private static final int THREADS = 16;
    private static final Pattern DATABASE_PATH = Pattern.compile("/api/databases/([^/]+)/(stats|sessions|indexes)");
    private static final Pattern POSITIVE_INTEGER = Pattern.compile("0*[1-9][0-9]*");

    /** The value of the header Host: a name or an address, and maybe a port. */
    private static final Pattern HOST = Pattern.compile("(\\[[0-9a-f:.]+]|[^:\\[]+)(:[0-9]*)?");
    private static final Pattern IP_ADDRESS = Pattern.compile("\\[.+]|[0-9]{1,3}(\\.[0-9]{1,3}){3}");

    private final Responses responses;
    private final AppFiles appFiles;
    private final Set<String> allowedOrigins;
    private final Set<String> allowedHosts;
    private final HttpServer server;
    private final ExecutorService threads = Executors.newFixedThreadPool(THREADS);
    private final String host;

    /** Starts at once. The allowed hosts are in small letters. */
    public ApiServer(String host, int port, Set<String> allowedOrigins, Set<String> allowedHosts, Responses responses,
            AppFiles appFiles) throws IOException {
        this.host = host;
        this.allowedOrigins = allowedOrigins;
        this.allowedHosts = allowedHosts;
        this.responses = responses;
        this.appFiles = appFiles;
        this.server = HttpServer.create();
        try {
            InetSocketAddress address = new InetSocketAddress(host, port);
            if (address.isUnresolved()) {
                throw new IOException("unknown host");
            }
            server.bind(address, 0);
        } catch (IOException e) {
            threads.shutdown();
            throw e;
        }
        server.setExecutor(threads);
        server.createContext("/", this::handle);
        server.start();
    }

    public String url() {
        return "http://" + (host.contains(":") ? "[" + host + "]" : host) + ":" + server.getAddress().getPort();
    }

    @Override
    public void close() {
        server.stop(0);
        threads.shutdown();
    }

    private record Answer(int status, String contentType, String cacheControl, byte[] body) {

        static Answer json(int status, String body) {
            return new Answer(status, "application/json", "no-store", body.getBytes(StandardCharsets.UTF_8));
        }

        /** Browsers have to ask again each time, so that a reload gives the new version of the app. */
        static Answer file(AppFiles.AppFile file) {
            return new Answer(200, file.contentType(), "no-cache", file.content());
        }

        static Answer error(int status, String message) {
            return json(status, "{\"error\":\"" + message + "\"}");
        }

        static Answer ofDatabase(Optional<String> body) {
            return body.map(json -> json(200, json)).orElseGet(() -> error(404, "Database not found"));
        }
    }

    private void handle(HttpExchange exchange) throws IOException {
        try (exchange) {
            Headers headers = exchange.getResponseHeaders();
            String origin = exchange.getRequestHeaders().getFirst("Origin");
            boolean allowed = origin != null && allowedOrigins.contains(origin);
            headers.set("Vary", "Origin");
            if (allowed) {
                headers.set("Access-Control-Allow-Origin", origin);
            }

            String method = exchange.getRequestMethod();
            boolean allowedHost = isAllowedHost(exchange.getRequestHeaders().getFirst("Host"));
            // Browsers may ask first whether the app may use this address
            if (allowedHost && allowed && method.equals("OPTIONS")
                    && exchange.getRequestHeaders().containsKey("Access-Control-Request-Method")) {
                headers.set("Access-Control-Allow-Methods", "GET");
                exchange.sendResponseHeaders(204, -1);
                return;
            }

            Answer answer;
            if (!allowedHost) {
                answer = Answer.error(403, "Host name not allowed. See allowed.hosts in the settings");
            } else if (method.equals("GET")) {
                answer = get(exchange);
            } else {
                headers.set("Allow", "GET");
                answer = Answer.error(405, "Method not allowed");
            }
            headers.set("Content-Type", answer.contentType());
            headers.set("Cache-Control", answer.cacheControl());
            headers.set("X-Content-Type-Options", "nosniff");
            if (method.equals("HEAD")) {
                exchange.sendResponseHeaders(answer.status(), -1);
            } else {
                exchange.sendResponseHeaders(answer.status(), answer.body().length);
                exchange.getResponseBody().write(answer.body());
            }
        }
    }

    /**
     * A website can let its own name point to this computer. For the browser, the API would then belong to that website, and CORS
     * would not protect it. That does not work with an IP address, so those are always allowed.
     */
    private boolean isAllowedHost(String header) {
        Matcher matcher = HOST.matcher(header == null ? "" : header.toLowerCase(Locale.ROOT));
        if (!matcher.matches()) {
            return false;
        }
        String name = matcher.group(1);
        return name.equals("localhost") || name.equalsIgnoreCase(host) || allowedHosts.contains(name)
                || IP_ADDRESS.matcher(name).matches();
    }

    /** The details of an unexpected error go to the log and never to the client. */
    private Answer get(HttpExchange exchange) {
        try {
            return route(exchange.getRequestURI().getPath(), exchange.getRequestURI().getRawQuery());
        } catch (SQLException | IOException | RuntimeException e) {
            LOG.log(Level.ERROR, "Could not answer " + exchange.getRequestURI(), e);
            return Answer.error(500, "Internal server error");
        }
    }

    private Answer route(String path, String query) throws SQLException, IOException {
        if (!path.equals("/api") && !path.startsWith("/api/")) {
            return appFiles.read(path).map(Answer::file).orElseGet(() -> Answer.error(404, "Not found"));
        }
        if (path.equals("/api/health")) {
            return Answer.json(200, responses.health());
        }
        if (path.equals("/api/databases")) {
            return Answer.json(200, responses.databases());
        }
        Matcher matcher = DATABASE_PATH.matcher(path);
        if (!matcher.matches()) {
            return Answer.error(404, "Not found");
        }
        String databaseId = matcher.group(1);
        if (matcher.group(2).equals("sessions")) {
            return Answer.ofDatabase(responses.sessions(databaseId));
        }
        if (matcher.group(2).equals("indexes")) {
            return Answer.ofDatabase(responses.indexes(databaseId));
        }
        boolean indexes = parameter(query, "indexes").map("true"::equalsIgnoreCase).orElse(false);
        Optional<String> sessionId = parameter(query, "session_id");
        if (sessionId.isEmpty()) {
            return Answer.ofDatabase(responses.stats(databaseId, indexes));
        }
        if (!POSITIVE_INTEGER.matcher(sessionId.get()).matches()) {
            return Answer.error(400, "Invalid session_id");
        }
        return Answer.ofDatabase(responses.sessionStats(databaseId, toLong(sessionId.get()), indexes));
    }

    /** A number that is too large is still a positive integer. No session has it, nor the largest long. */
    private static long toLong(String digits) {
        try {
            return Long.parseLong(digits);
        } catch (NumberFormatException e) {
            return Long.MAX_VALUE;
        }
    }

    private static Optional<String> parameter(String query, String name) {
        if (query != null) {
            for (String part : query.split("&")) {
                String[] nameAndValue = part.split("=", 2);
                if (decode(nameAndValue[0]).equals(name)) {
                    return Optional.of(nameAndValue.length == 1 ? "" : decode(nameAndValue[1]));
                }
            }
        }
        return Optional.empty();
    }

    private static String decode(String text) {
        return URLDecoder.decode(text, StandardCharsets.UTF_8);
    }
}
