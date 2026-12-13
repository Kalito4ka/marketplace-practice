import java.io.PrintStream;

// Обычные исполняемые проверки без внешней библиотеки тестирования.
// Каждый сценарий получает новый набор данных.
public class MarketplaceTest {
    private static void equal(Object expected, Object actual) {
        if (expected == null ? actual != null : !expected.equals(actual)) {
            throw new AssertionError("Expected " + expected + ", got " + actual);
        }
    }

    private static void check(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }

    private static void validOrder() {
        ExampleData data = new ExampleData();
        data.order.setTotal(0);
        ValidationResult result = data.marketplace.validateOrder(data.order, data.items);
        check(result.isValid(), "Valid order was rejected");
        equal(Long.valueOf(555000), result.getTotal());
        equal(Long.valueOf(0), Long.valueOf(data.order.getTotal()));
        Checkable custom = data.items.get(1);
        equal(null, custom.check(10));
    }

    private static void emptyOrderAndDelivery() {
        ExampleData data = new ExampleData();
        data.items.clear();
        equal("Пустой заказ", data.marketplace.validateOrder(data.order, data.items).getMessage());
        data = new ExampleData(new Order(1, 10, -1));
        check(!data.marketplace.validateOrder(data.order, data.items).isValid(), "Negative delivery accepted");
    }

    private static void invalidItems() {
        ExampleData data = new ExampleData();
        data.items.set(0, new ReadyItem(101, 10, 0, 150000));
        check(!data.marketplace.validateOrder(data.order, data.items).isValid(), "Zero quantity accepted");
        data.items.set(0, new ReadyItem(101, 10, 1, -1));
        check(!data.marketplace.validateOrder(data.order, data.items).isValid(), "Negative price accepted");
        data.items.set(0, new ReadyItem(101, 99, 1, 150000));
        check(!data.marketplace.validateOrder(data.order, data.items).isValid(), "Foreign seller accepted");
    }

    private static void customTerms() {
        ExampleData data = new ExampleData();
        data.items.set(1, new CustomItem(102, 10, 1, 220000, null));
        check(!data.marketplace.validateOrder(data.order, data.items).isValid(), "Missing terms accepted");
        data.items.set(1, new CustomItem(102, 10, 1, 220000,
            new CustomTerms(102, "draft", 220000, "Кожа", "2026-11-20")));
        check(!data.marketplace.validateOrder(data.order, data.items).isValid(), "Draft terms accepted");
        data.items.set(1, new CustomItem(102, 10, 1, 220000,
            new CustomTerms(102, "agreed", 220001, "Кожа", "2026-11-20")));
        check(!data.marketplace.validateOrder(data.order, data.items).isValid(), "Wrong agreed price accepted");
        data.items.set(1, new CustomItem(102, 10, 1, 220000,
            new CustomTerms(102, "agreed", 220000, "Кожа", "2026-02-30")));
        check(!data.marketplace.validateOrder(data.order, data.items).isValid(), "Impossible date accepted");
    }

    private static void successAndDuplicate() {
        ExampleData data = new ExampleData();
        check(data.pay().shouldTransfer(), "Successful payment must allow transfer");
        equal("paid", data.order.getStatus());
        equal("succeeded", data.payments.get("pay-1").status);
        equal(data.date, data.payments.get("pay-1").confirmedAt);
        equal("pay-1", data.order.getPaidOperation());
        check(!data.pay().shouldTransfer(), "Duplicate transfer allowed");
        equal(1, data.order.getHistory().size());
        data.order.getHistory().clear();
        equal(1, data.order.getHistory().size());
    }

    private static void invalidPayment() {
        ExampleData data = new ExampleData();
        PaymentEvent event = new PaymentEvent("pay-1", 1, 1, "succeeded");
        check(!data.marketplace.processPayment(data.order, data.payments, event, data.date).shouldTransfer(), "Wrong amount accepted");
        event = new PaymentEvent("pay-1", 99, 555000, "succeeded");
        check(!data.marketplace.processPayment(data.order, data.payments, event, data.date).shouldTransfer(), "Foreign order accepted");
        event = new PaymentEvent("pay-1", 1, 555000, "unknown");
        check(!data.marketplace.processPayment(data.order, data.payments, event, data.date).shouldTransfer(), "Unknown status accepted");
        equal("pending", data.payments.get("pay-1").status);
        equal("awaiting_payment", data.order.getStatus());
        equal(0, data.order.getHistory().size());
    }

    private static void conflictAndSecondSuccess() {
        ExampleData data = new ExampleData();
        data.payments.get("pay-1").status = "failed";
        check(!data.pay().shouldTransfer(), "Changed final result accepted");
        equal(1, data.marketplace.getReviewEvents().size());
        equal("failed", data.payments.get("pay-1").status);
        data = new ExampleData();
        data.pay();
        data.payments.put("pay-2", new Payment(1, 555000, "pending"));
        PaymentEvent event = new PaymentEvent("pay-2", 1, 555000, "succeeded");
        check(!data.marketplace.processPayment(data.order, data.payments, event, data.date).shouldTransfer(), "Second payment accepted");
        equal("pay-1", data.order.getPaidOperation());
        equal("pending", data.payments.get("pay-2").status);
        equal(1, data.marketplace.getReviewEvents().size());
    }

    private static void latePayment() {
        ExampleData data = new ExampleData();
        data.order.changeStatus("cancelled", data.date);
        check(!data.pay().shouldTransfer(), "Late payment allowed transfer");
        equal("cancellation_pending", data.order.getStatus());
        equal("succeeded", data.payments.get("pay-1").status);
        equal("pay-1", data.order.getPaidOperation());
    }

    private static void completionAndClaim() {
        ExampleData data = new ExampleData();
        data.pay();
        equal("Ожидается ответ покупателя", data.close());
        data.order.setBuyerResponse("claim_received", data.date);
        data.claims.add(new Claim(1, "open"));
        equal("Есть открытое обращение", data.close());
        data.claims.get(0).status = "resolved";
        equal("Заказ выполнен", data.close());
        equal("completed", data.order.getStatus());
        equal("Заказ уже закрыт: completed", data.close());
        equal(2, data.order.getHistory().size());
    }

    private static void paidCancellation() {
        ExampleData data = new ExampleData();
        data.pay();
        data.acceptCancellation();
        data.claims.add(new Claim(1, "open"));
        equal("Ожидается полный возврат оплаты", data.close());
        equal("open", data.claims.get(0).status);
        data.confirmRefund();
        equal("Заказ отменён", data.close());
        equal("cancelled", data.order.getStatus());
        equal("resolved", data.claims.get(0).status);
        equal(data.date, data.claims.get(0).closedAt);
        equal("Заказ отменён, оплата урегулирована", data.claims.get(0).resolution);
    }

    private static void invalidRefund() {
        ExampleData data = new ExampleData();
        data.pay();
        data.acceptCancellation();
        data.refund = new Refund("pay-1", 8, 555000, "pending");
        equal("Ожидается полный возврат оплаты", data.close());
        data.refund = new Refund("pay-1", 8, 554999, "confirmed");
        equal("Ожидается полный возврат оплаты", data.close());
        data.refund = new Refund("pay-other", 8, 555000, "confirmed");
        equal("Ожидается полный возврат оплаты", data.close());
        data.refund = new Refund("pay-1", 99, 555000, "confirmed");
        equal("Ожидается полный возврат оплаты", data.close());
        equal("paid", data.order.getStatus());
    }

    private static void unpaidAndPendingCancellation() {
        ExampleData data = new ExampleData();
        data.acceptCancellation();
        equal("Заказ отменён", data.close());
        data = new ExampleData();
        data.order.changeStatus("cancellation_pending", data.date);
        equal("Ожидается решение об отмене", data.close());
    }

    private static void snapshotRestore() {
        ExampleData data = new ExampleData();
        data.claims.add(new Claim(1, "open"));
        StateSnapshot before = new StateSnapshot(data.order, data.payments.get("pay-1"), data.claims);
        data.order.changeStatus("paid", data.date);
        data.order.setPaidOperation("pay-1");
        data.payments.get("pay-1").status = "succeeded";
        data.payments.get("pay-1").confirmedAt = data.date;
        data.claims.get(0).status = "resolved";
        data.claims.get(0).resolution = "Решено";
        data.claims.get(0).closedAt = data.date;
        before.restore();
        equal("awaiting_payment", data.order.getStatus());
        equal(null, data.order.getPaidOperation());
        equal(0, data.order.getHistory().size());
        equal("pending", data.payments.get("pay-1").status);
        equal(null, data.payments.get("pay-1").confirmedAt);
        equal("open", data.claims.get(0).status);
        equal(null, data.claims.get(0).resolution);
        equal(null, data.claims.get(0).closedAt);
    }

    private static void overflow() {
        ExampleData data = new ExampleData();
        data.items.clear();
        data.items.add(new ReadyItem(101, 10, 2, Long.MAX_VALUE));
        equal("Сумма заказа слишком велика", data.marketplace.validateOrder(data.order, data.items).getMessage());
    }

    // J-01: на этапе4 setTotal принимал отрицательную сумму.
    private static void negativeTotal() {
        Order order = new Order(1, 10, 0);
        boolean rejected = false;
        try {
            order.setTotal(-1);
        } catch (IllegalArgumentException e) {
            rejected = true;
        }
        check(rejected, "J-01: negative total was accepted; total=" + order.getTotal());
        equal(Long.valueOf(0), Long.valueOf(order.getTotal()));
    }

    // J-02: изменение суммы после оплаты нарушало согласованность записей.
    private static void totalAfterPayment() {
        ExampleData data = new ExampleData();
        data.pay();
        boolean rejected = false;
        try {
            data.order.setTotal(1);
        } catch (IllegalStateException e) {
            rejected = true;
        }
        if (!rejected) {
            data.order.setBuyerResponse("confirmed", data.date);
            throw new AssertionError("J-02: paid order total was changed; closeOrder=" + data.close());
        }
        equal(Long.valueOf(555000), Long.valueOf(data.order.getTotal()));
        data.order.setTotal(555000); // Повторная запись той же суммы допустима.
        data.order.setBuyerResponse("confirmed", data.date);
        equal("Заказ выполнен", data.close());
    }

    private static void runCase(int number) {
        switch (number) {
            case 0: validOrder(); break;
            case 1: emptyOrderAndDelivery(); break;
            case 2: invalidItems(); break;
            case 3: customTerms(); break;
            case 4: successAndDuplicate(); break;
            case 5: invalidPayment(); break;
            case 6: conflictAndSecondSuccess(); break;
            case 7: latePayment(); break;
            case 8: completionAndClaim(); break;
            case 9: paidCancellation(); break;
            case 10: invalidRefund(); break;
            case 11: unpaidAndPendingCancellation(); break;
            case 12: snapshotRestore(); break;
            case 13: overflow(); break;
            case 14: negativeTotal(); break;
            case 15: totalAfterPayment(); break;
            default: throw new AssertionError("Unknown test");
        }
    }

    public static void main(String[] args) throws Exception {
        System.setOut(new PrintStream(System.out, true, "UTF-8"));
        String[] names = {
            "T01 valid_order_and_interface", "T02 empty_order_and_delivery",
            "T03 invalid_items", "T04 custom_terms", "T05 success_and_duplicate",
            "T06 invalid_payment", "T07 conflict_and_second_success", "T08 late_payment",
            "T09 completion_and_claim", "T10 paid_cancellation", "T11 invalid_refund",
            "T12 unpaid_and_pending_cancellation", "T13 snapshot_restore", "T14 overflow",
            "T15 regression_J01_negative_total", "T16 regression_J02_total_after_payment"
        };
        int failed = 0;
        for (int i = 0; i < names.length; i++) {
            try {
                runCase(i);
                System.out.println("PASS " + names[i]);
            } catch (AssertionError e) {
                failed++;
                System.out.println("FAIL " + names[i] + ": " + e.getMessage());
            }
        }
        System.out.println("TOTAL: " + names.length + "; PASSED: " + (names.length - failed) + "; FAILED: " + failed);
        if (failed > 0) System.exit(1);
    }
}
