import java.util.ArrayList;
import java.util.List;
import java.util.Map;

public class Marketplace {
    private final List<ReviewEvent> reviewEvents = new ArrayList<ReviewEvent>();

    public List<ReviewEvent> getReviewEvents() {
        return new ArrayList<ReviewEvent>(reviewEvents);
    }

    public ValidationResult validateOrder(Order order, List<OrderItem> items) {
        if (items.isEmpty())
            return new ValidationResult(null, "Пустой заказ");
        if (order.getDelivery() < 0) {
            return new ValidationResult(null, "Неверная стоимость доставки");
        }
        long total = 0;
        for (int i = 0; i < items.size(); i++) {
            OrderItem item = items.get(i);
            String error = item.check(order.getSellerId());
            if (error != null) {
                return new ValidationResult(null, "Позиция " + i + ": " + error);
            }
            try {
                total = Math.addExact(total, item.getCost());
            } catch (ArithmeticException e) {
                return new ValidationResult(null, "Сумма заказа слишком велика");
            }
        }
        try {
            total = Math.addExact(total, order.getDelivery());
        } catch (ArithmeticException e) {
            return new ValidationResult(null, "Сумма заказа слишком велика");
        }
        return new ValidationResult(total, "Заказ прошёл проверку");
    }

    // Все изменения через один объект Marketplace выполняются последовательно.
    public synchronized PaymentResult processPayment(Order order,
            Map<String, Payment> payments, PaymentEvent event, String date) {
        if (order == null)
            return new PaymentResult("Заказ не найден", false);
        Payment payment = payments.get(event.operationId);
        if (payment == null)
            return new PaymentResult("Платёж не найден", false);
        if (event.orderId != order.getId() || payment.orderId != order.getId()) {
            return new PaymentResult(
                    "Уведомление не относится к переданному заказу или найденный платёж не относится к переданному заказу",
                    false);
        }
        // amount уже имеет целочисленный тип long: проверка типа не нужна.
        if (event.amount != payment.amount || event.amount != order.getTotal()) {
            return new PaymentResult("Сумма уведомления не совпадает с суммой платежа или с итоговой суммой заказа",
                    false);
        }
        if (!"pending".equals(event.status) && !"failed".equals(event.status)
                && !"succeeded".equals(event.status)) {
            return new PaymentResult("Неизвестный статус уведомления", false);
        }
        if (event.status.equals(payment.status)) {
            return new PaymentResult("Повторное уведомление: изменений нет", false);
        }
        if ("failed".equals(payment.status) || "succeeded".equals(payment.status)
                || ("succeeded".equals(event.status) && order.getPaidOperation() != null)) {
            reviewEvents.add(new ReviewEvent(date, event));
            return new PaymentResult("Противоречивый результат: требуется специалист", false);
        }

        StateSnapshot before = new StateSnapshot(order, payment, new ArrayList<Claim>());
        try {
            payment.status = event.status;
            if ("failed".equals(payment.status)) {
                return new PaymentResult("Ошибка оплаты: можно создать новую попытку", false);
            }
            if ("pending".equals(payment.status)) {
                return new PaymentResult("Ожидается результат оплаты", false);
            }
            payment.confirmedAt = date;
            order.setPaidOperation(event.operationId);
            if ("cancellation_pending".equals(order.getStatus())
                    || "cancelled".equals(order.getStatus())) {
                order.changeStatus("cancellation_pending", date);
                return new PaymentResult("Поздняя оплата: требуется возврат", false);
            }
            order.changeStatus("paid", date);
            return new PaymentResult("Заказ оплачен: передать продавцу", true);
        } catch (RuntimeException e) {
            before.restore();
            throw e;
        }
    }

    public synchronized String closeOrder(Order order, Map<String, Payment> payments,
            Shipment shipment, Cancellation cancellation, Refund refund,
            List<Claim> claims, boolean settled, String date) {
        if ("completed".equals(order.getStatus()) || "cancelled".equals(order.getStatus())) {
            return "Заказ уже закрыт: " + order.getStatus();
        }
        if (shipment != null && shipment.orderId != order.getId()) {
            return "Отправление относится к другому заказу";
        }
        if (cancellation != null && cancellation.orderId != order.getId()) {
            return "Решение об отмене относится к другому заказу";
        }
        for (Claim claim : claims) {
            if (claim.orderId != order.getId())
                return "Обращение относится к другому заказу";
        }
        Payment payment = payments.get(order.getPaidOperation());
        if (order.getPaidOperation() != null) {
            if (payment == null || !"succeeded".equals(payment.status)
                    || payment.orderId != order.getId() || payment.amount != order.getTotal()) {
                return "Противоречивые сведения об оплате";
            }
        }
        if (cancellation != null && cancellation.accepted) {
            if (payment != null) {
                if (refund == null || !"confirmed".equals(refund.status)
                        || !order.getPaidOperation().equals(refund.operationId)
                        || refund.cancellationId != cancellation.id || refund.amount != payment.amount) {
                    return "Ожидается полный возврат оплаты";
                }
            }
            StateSnapshot before = new StateSnapshot(order, null, claims);
            try {
                for (Claim claim : claims) {
                    if (!"resolved".equals(claim.status)) {
                        claim.status = "resolved";
                        claim.resolution = "Заказ отменён, оплата урегулирована";
                        claim.closedAt = date;
                    }
                }
                order.changeStatus("cancelled", date);
                return "Заказ отменён";
            } catch (RuntimeException e) {
                before.restore();
                throw e;
            }
        }
        if ("cancellation_pending".equals(order.getStatus()))
            return "Ожидается решение об отмене";
        if (payment == null || shipment == null || !"delivered".equals(shipment.status)
                || !settled || refund != null) {
            return "Не подтверждены оплата, доставка или расчёты";
        }
        if ((!"confirmed".equals(order.getBuyerResponse())
                && !"claim_received".equals(order.getBuyerResponse()))
                || order.getBuyerResponseAt() == null || order.getBuyerResponseAt().isEmpty()
                || ("claim_received".equals(order.getBuyerResponse()) && claims.isEmpty())) {
            return "Ожидается ответ покупателя";
        }
        for (Claim claim : claims) {
            if (!"resolved".equals(claim.status))
                return "Есть открытое обращение";
        }
        StateSnapshot before = new StateSnapshot(order, null, new ArrayList<Claim>());
        try {
            order.changeStatus("completed", date);
            return "Заказ выполнен";
        } catch (RuntimeException e) {
            before.restore();
            throw e;
        }
    }
}
