public class PaymentEvent {
    public final String operationId;
    public final int orderId;
    public final long amount;
    public final String status;

    public PaymentEvent(String operationId, int orderId, long amount, String status) {
        this.operationId = operationId;
        this.orderId = orderId;
        this.amount = amount;
        this.status = status;
    }
}
