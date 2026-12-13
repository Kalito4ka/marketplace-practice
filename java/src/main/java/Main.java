// точка входа
import java.io.PrintStream;

public class Main {
    public static void main(String[] args) throws Exception {
        System.setOut(new PrintStream(System.out, true, "UTF-8"));

        String date = "2026-11-20";

        ExampleData data = new ExampleData();

        ValidationResult result = data.marketplace.validateOrder(data.order, data.items);

        System.out.println("1. " + result.getMessage());

        if (!result.isValid())
            return;
        // Проверка возвращает сумму, а вызывающий код сохраняет её отдельно.

        data.order.setTotal(result.getTotal());

        System.out.println("Сумма: " + result.getTotal() + " копеек (5550 рублей)");

        System.out.println("2. " + data.marketplace.processPayment(
                data.order, data.payments, data.event, date).getMessage());

        System.out.println("3. " + data.marketplace.processPayment(
                data.order, data.payments, data.event, date).getMessage());

        data.order.setBuyerResponse("confirmed", date);

        System.out.println("4. " + data.marketplace.closeOrder(data.order,
                data.payments, data.shipment, null, null, data.claims, true, date));

        System.out.println("История первого заказа:");

        for (HistoryEntry entry : data.order.getHistory()) {
            System.out.println(entry.date + ": " + entry.status);
        }

        ExampleData cancelled = new ExampleData();

        cancelled.marketplace.processPayment(cancelled.order, cancelled.payments,
                cancelled.event, date);

        cancelled.acceptCancellation();

        cancelled.claims.add(new Claim(1, "open"));

        System.out.println("5. Отмена второго заказа: " + cancelled.marketplace.closeOrder(
                cancelled.order, cancelled.payments, cancelled.shipment, cancelled.cancellation,
                null, cancelled.claims, true, date));

        cancelled.confirmRefund();

        System.out.println("6. После возврата: " + cancelled.marketplace.closeOrder(
                cancelled.order, cancelled.payments, cancelled.shipment, cancelled.cancellation,
                cancelled.refund, cancelled.claims, true, date));

        System.out.println("Обращение: " + cancelled.claims.get(0).status);
    }
}
