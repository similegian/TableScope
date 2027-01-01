package tablescope.http;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.regex.Pattern;

/** The files of the built web app. They are read for each request, so they can be replaced while the server runs. */
public final class AppFiles {

    /** No name starts with a dot or has a colon or backslash, so no address leads out of the folder, on Windows either. */
    private static final Pattern FILE_PATH = Pattern.compile("(/[A-Za-z0-9_-][A-Za-z0-9._-]*)+");

    /** Not left to the JDK, which asks the operating system. Browsers refuse scripts and styles with the wrong type. */
    private static final Map<String, String> CONTENT_TYPES = Map.of(
            "html", "text/html; charset=utf-8",
            "js", "text/javascript; charset=utf-8",
            "css", "text/css; charset=utf-8",
            "json", "application/json",
            "svg", "image/svg+xml",
            "png", "image/png",
            "ico", "image/x-icon",
            "woff2", "font/woff2",
            "txt", "text/plain; charset=utf-8");

    private final Path folder;

    public AppFiles(Path folder) {
        this.folder = folder;
    }

    public Path folder() {
        return folder;
    }

    /** Without the app, the server has only the API. */
    public boolean exist() {
        return Files.isRegularFile(folder.resolve("index.html"));
    }

    record AppFile(String contentType, byte[] content) {
    }

    Optional<AppFile> read(String path) throws IOException {
        String filePath = path.equals("/") ? "/index.html" : path;
        if (!FILE_PATH.matcher(filePath).matches()) {
            return Optional.empty();
        }
        Path file = folder.resolve(filePath.substring(1));
        if (!Files.isRegularFile(file)) {
            return Optional.empty();
        }
        String extension = filePath.substring(filePath.lastIndexOf('.') + 1).toLowerCase(Locale.ROOT);
        return Optional.of(new AppFile(CONTENT_TYPES.getOrDefault(extension, "application/octet-stream"), Files.readAllBytes(file)));
    }
}
