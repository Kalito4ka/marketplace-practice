public class ReadyItem extends OrderItem {
    public ReadyItem(int id, int sellerId, int quantity, long price) {
        super(id, sellerId, quantity, price);
    }

    @Override
    public String getType() {
        return "ready";
    }
}
