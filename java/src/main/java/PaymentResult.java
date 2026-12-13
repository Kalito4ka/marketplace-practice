public class PaymentResult {
    private final String message;
    private final boolean transfer;

    public PaymentResult(String message, boolean transfer) {
        this.message = message;
        this.transfer = transfer;
    }

    public String getMessage() { return message; }
    public boolean shouldTransfer() { return transfer; }
}
