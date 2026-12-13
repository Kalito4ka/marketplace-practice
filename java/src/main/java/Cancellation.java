public class Cancellation {
    final int id;
    final int orderId;
    final boolean accepted;

    public Cancellation(int id, int orderId, boolean accepted) {
        this.id = id;
        this.orderId = orderId;
        this.accepted = accepted;
    }
}
