public class ValidationResult {
    private final Long total;
    private final String message;

    public ValidationResult(Long total, String message) {
        this.total = total;
        this.message = message;
    }

    public Long getTotal() { return total; }
    public String getMessage() { return message; }
    public boolean isValid() { return total != null; }
}
