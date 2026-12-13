public class Claim {
    final int orderId;
    String status;
    String resolution;
    String closedAt;

    public Claim(int orderId, String status) {
        this.orderId = orderId;
        this.status = status;
    }
}
