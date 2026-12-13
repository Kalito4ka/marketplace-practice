public class Refund {
    final String operationId;
    final int cancellationId;
    final long amount;
    final String status;

    public Refund(String operationId, int cancellationId, long amount, String status) {
        this.operationId = operationId;
        this.cancellationId = cancellationId;
        this.amount = amount;
        this.status = status;
    }
}
