package tablescope;

/** Something that the user has to correct before the server can start. The message is for them. */
public final class SettingsException extends RuntimeException {

    private static final long serialVersionUID = 1L;

    public SettingsException(String message) {
        super(message);
    }
}
