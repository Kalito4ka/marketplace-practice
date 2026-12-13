import java.util.ArrayList;
import java.util.List;

public class Order {
    private final int id;
    private final int sellerId;
    private final long delivery;
    private long total;
    private String status = "awaiting_payment";
    private String paidOperation;
    private String buyerResponse;
    private String buyerResponseAt;
    private final List<HistoryEntry> history = new ArrayList<HistoryEntry>();

    public Order(int id, int sellerId, long delivery) {
        this.id = id;
        this.sellerId = sellerId;
        this.delivery = delivery;
    }

    public int getId() { return id; }
    public int getSellerId() { return sellerId; }
    public long getDelivery() { return delivery; }
    public long getTotal() { return total; }
    public String getStatus() { return status; }
    public String getPaidOperation() { return paidOperation; }
    public String getBuyerResponse() { return buyerResponse; }
    public String getBuyerResponseAt() { return buyerResponseAt; }

    public void setTotal(long total) {
        if (total < 0) {
            throw new IllegalArgumentException("Итоговая сумма не может быть отрицательной");
        }
        // После подтверждения оплаты сумма должна совпадать с платежом.
        if (paidOperation != null && total != this.total) {
            throw new IllegalStateException("Нельзя изменить сумму оплаченного заказа");
        }
        this.total = total;
    }
    public void setPaidOperation(String operationId) { paidOperation = operationId; }

    public void setBuyerResponse(String response, String date) {
        buyerResponse = response;
        buyerResponseAt = date;
    }

    public List<HistoryEntry> getHistory() {
        return new ArrayList<HistoryEntry>(history);
    }

    public void changeStatus(String newStatus, String date) {
        if (!newStatus.equals(status)) {
            status = newStatus;
            history.add(new HistoryEntry(newStatus, date));
        }
    }

    // Используется снимком при откате; запись в историю здесь не добавляется.
    void restore(String oldStatus, String oldOperation, List<HistoryEntry> oldHistory) {
        status = oldStatus;
        paidOperation = oldOperation;
        history.clear();
        history.addAll(oldHistory);
    }
}
