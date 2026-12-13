import java.util.ArrayList;
import java.util.List;

// Простой снимок только тех полей, которые меняют обработчики.
// Он не заменяет транзакцию базы данных.
public class StateSnapshot {
    private final Order order;
    private final String orderStatus;
    private final String paidOperation;
    private final List<HistoryEntry> history;
    private final Payment payment;
    private final String paymentStatus;
    private final String confirmedAt;
    private final List<Claim> claims;
    private final List<String> claimStatuses = new ArrayList<String>();
    private final List<String> resolutions = new ArrayList<String>();
    private final List<String> closedDates = new ArrayList<String>();

    public StateSnapshot(Order order, Payment payment, List<Claim> claims) {
        this.order = order;
        orderStatus = order.getStatus();
        paidOperation = order.getPaidOperation();
        history = order.getHistory();
        this.payment = payment;
        paymentStatus = payment == null ? null : payment.status;
        confirmedAt = payment == null ? null : payment.confirmedAt;
        this.claims = new ArrayList<Claim>(claims);
        for (Claim claim : claims) {
            claimStatuses.add(claim.status);
            resolutions.add(claim.resolution);
            closedDates.add(claim.closedAt);
        }
    }

    public void restore() {
        order.restore(orderStatus, paidOperation, history);
        if (payment != null) {
            payment.status = paymentStatus;
            payment.confirmedAt = confirmedAt;
        }
        for (int i = 0; i < claims.size(); i++) {
            Claim claim = claims.get(i);
            claim.status = claimStatuses.get(i);
            claim.resolution = resolutions.get(i);
            claim.closedAt = closedDates.get(i);
        }
    }
}
