public abstract class OrderItem implements Checkable {
    protected final int id;
    private final int sellerId;
    private final int quantity;
    protected final long price;

    public OrderItem(int id, int sellerId, int quantity, long price) {
        this.id = id;
        this.sellerId = sellerId;
        this.quantity = quantity;
        this.price = price;
    }

    public String check(int orderSellerId) {
        if (quantity <= 0) return "неверное количество";
        if (price < 0) return "неверная цена";
        if (sellerId != orderSellerId) {
            return "продавец позиции не совпадает с продавцом заказа";
        }
        return null;
    }

    public long getCost() {
        // long имеет ограниченный диапазон, в отличие от Python int.
        return Math.multiplyExact((long) quantity, price);
    }

    public abstract String getType();
}
