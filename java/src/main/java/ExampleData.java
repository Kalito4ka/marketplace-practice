import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

// Одни и те же небольшие исходные данные для примера и проверок.
public class ExampleData {
    final String date = "2026-11-16";
    final Marketplace marketplace = new Marketplace();
    final Order order;
    final List<OrderItem> items = new ArrayList<OrderItem>();
    final Map<String, Payment> payments = new HashMap<String, Payment>();
    final PaymentEvent event = new PaymentEvent("pay-1", 1, 555000, "succeeded");
    Shipment shipment = new Shipment(1, "delivered");
    Cancellation cancellation;
    Refund refund;
    final List<Claim> claims = new ArrayList<Claim>();
    boolean settled = true;

    public ExampleData() {
        this(new Order(1, 10, 35000));
    }

    public ExampleData(Order order) {
        this.order = order;
        order.setTotal(555000);
        items.add(new ReadyItem(101, 10, 2, 150000));
        items.add(new CustomItem(102, 10, 1, 220000,
            new CustomTerms(102, "agreed", 220000, "Коричневая кожа", "2026-11-20")));
        payments.put("pay-1", new Payment(1, 555000, "pending"));
    }

    public PaymentResult pay() {
        return marketplace.processPayment(order, payments, event, date);
    }

    public String close() {
        return marketplace.closeOrder(order, payments, shipment, cancellation,
            refund, claims, settled, date);
    }

    public void confirmDelivery() {
        order.setBuyerResponse("confirmed", date);
    }

    public void acceptCancellation() {
        cancellation = new Cancellation(8, 1, true);
    }

    public void confirmRefund() {
        refund = new Refund("pay-1", 8, 555000, "confirmed");
    }
}
