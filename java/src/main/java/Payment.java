public class Payment {
    final int orderId;
    final long amount;
    String status;
    String confirmedAt;

    public Payment(int orderId, long amount, String status) {
        this.orderId = orderId;
        this.amount = amount;
        this.status = status;
    }
}
