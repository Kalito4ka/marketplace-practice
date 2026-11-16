from datetime import datetime
from contextlib import contextmanager
from threading import RLock

# Блокировка
lock = RLock()
# Журнал спорных уведомлений
review_events = []

# Функция отката 
@contextmanager
def transaction(order, payment=None, claims=()):
    # Сохраняем состояние до изменений
    old_order = order.copy()
    history_length = len(order["history"])

    old_payment = payment.copy() if payment is not None else None
    old_claims = [claim.copy() for claim in claims]

    try:
        yield
    except Exception:
        # Убираем записи, добавленные в историю.
        del old_order["history"][history_length:]

        # Восстанавливаем заказ.
        order.clear()
        order.update(old_order)

        # Восстанавливаем платёж.
        if payment is not None:
            payment.clear()
            payment.update(old_payment)

        # Восстанавливаем обращения.
        for claim, old_claim in zip(claims, old_claims):
            claim.clear()
            claim.update(old_claim)

        raise


# Проверяет заказ и рассчитывает его стоимость
def validate_order(order, position):
    if not position:
        return None, "Пустой заказ"
    if type(order["delivery"]) is not int or order["delivery"] < 0:
        return None, "Неверная стоимость доставки"
    total = 0
    i = 0
    while i < len(position):
        item = position[i]
        
        if type(item["quantity"]) is not int or item["quantity"] <= 0:
            return None, f"Позиция {i}: неверное количество"
        
        if type(item["price"]) is not int or item["price"] < 0:
            return None, f"Позиция {i}: неверная цена"
        
        if item["seller_id"] != order["seller_id"]:
            return None, f"Позиция {i}: продавец позиции не совпадает с продавцом заказа"
        
        if item["type"] not in ("ready", "custom"):
            return None, f"Позиция {i}: неизвестный тип изделия"
        
        if item["type"] == "custom":
            terms = item.get("terms")
            if not terms:
                return None, f"Позиция {i}: условия отсутствуют"
            
            if terms["status"] != "agreed":
                return None, f"Позиция {i}: условия не согласованы"
            
            if terms["position_id"] != item["id"]:
                return None, f"Позиция {i}: условия относятся к другой позиции"
            
            if terms["price"] != item["price"]:
                return None, f"Позиция {i}: согласованная цена не совпадает"
            
            parameters = terms.get("parameters")
            if not parameters or not parameters.strip():
                return None, f"Позиция {i}: параметры изделия не заполнены"

            ready_by = terms.get("ready_by")
            if not ready_by or not ready_by.strip():
                return None, f"Позиция {i}: срок готовности не указан"

            try:
                datetime.strptime(ready_by, "%Y-%m-%d")
            except (ValueError, TypeError):
                return None, f"Позиция {i}: неверная дата готовности"

        total += item["quantity"] * item["price"]
        i += 1

    total += order["delivery"]
    return total, "Заказ прошёл проверку"
            
# Изменяет статус заказа и сохраняет запись в истории
def change_status(order, status, date):
    if order["status"] != status:
        order["status"] = status
        order["history"].append({"status": status,
                                "date": date})


# Обработка результата оплаты
def process_payment(order, payments, event, date):
    with lock:
        if order is None:
            return "Заказ не найден", False

        payment = payments.get(event["operation_id"])
        if payment is None:
            return "Платёж не найден", False

        if event["order_id"] != order["id"] or payment["order_id"] != order["id"]:
            return "Уведомление не относится к переданному заказу или найденный платёж не относится к переданному заказу", False

        if type(event["amount"]) is not int:
            return "Сумма платежа не целое число", False

        if event["amount"] != payment["amount"] or event["amount"] != order["total"]:
            return "Сумма уведомления не совпадает с суммой платежа или с итоговой суммой заказа", False

        if event["status"] not in ("pending", "failed", "succeeded"):
            return "Неизвестный статус уведомления", False

        if payment["status"] == event["status"]:
            return "Повторное уведомление: изменений нет", False

        if payment["status"] in ("failed", "succeeded") or (event["status"] == "succeeded" and order["paid_operation"] is not None):
            review_events.append({
                "date": date,
                "event": event.copy()
            })
            return "Противоречивый результат: требуется специалист", False
        
        with transaction(order, payment):
            payment["status"] = event["status"]

            if payment["status"] == "failed":
                return "Ошибка оплаты: можно создать новую попытку", False

            if payment["status"] == "pending":
                return "Ожидается результат оплаты", False

            payment["confirmed_at"] = date
            order["paid_operation"] = event["operation_id"]

            if order["status"] in ("cancellation_pending", "cancelled"):
                change_status(order, "cancellation_pending", date)
                return "Поздняя оплата: требуется возврат", False

            change_status(order, "paid", date)
            return "Заказ оплачен: передать продавцу", True

# Проверка возможности закрытия заказа
def close_order(
  order, payments, shipment, cancellation,
  refund, claims, settled, date      
):
    with lock:
        if order["status"] in ("completed", "cancelled"):
            return "Заказ уже закрыт: " + order["status"]

        if shipment is not None:
            if shipment["order_id"] != order["id"]:
                return "Отправление относится к другому заказу"

        if cancellation is not None:
            if cancellation["order_id"] != order["id"]:
                return "Решение об отмене относится к другому заказу"

        for claim in claims:
            if claim["order_id"] != order["id"]:
                return "Обращение относится к другому заказу"

        payment = payments.get(order["paid_operation"])

        if order["paid_operation"] is not None:
            if (
                payment is None
                or payment["status"] != "succeeded"
                or payment["order_id"] != order["id"]
                or payment["amount"] != order["total"]
            ):
                return "Противоречивые сведения об оплате"

        if cancellation is not None and cancellation["accepted"]:
            if payment is not None:
                if (
                    refund is None
                    or refund["status"] != "confirmed"
                    or refund["operation_id"] != order["paid_operation"]
                    or refund["cancellation_id"] != cancellation["id"]
                    or refund["amount"] != payment["amount"]
                ):
                    return "Ожидается полный возврат оплаты" 

            with transaction(order, claims=claims):
                for claim in claims:
                    if claim["status"] != "resolved":
                        claim["status"] = "resolved"
                        claim["resolution"] = "Заказ отменён, оплата урегулирована"
                        claim["closed_at"] = date

                change_status(order, "cancelled", date)
                return "Заказ отменён"  

        if order["status"] == "cancellation_pending":
            return "Ожидается решение об отмене"

        if (
            payment is None
            or shipment is None
            or shipment["status"] != "delivered"
            or not settled
            or refund is not None
        ):
            return "Не подтверждены оплата, доставка или расчёты"

        if (
            order["buyer_response"] not in ("confirmed", "claim_received")
            or not order["buyer_response_at"]
            or (
                order["buyer_response"] == "claim_received"
                and not claims
            )
        ):
            return "Ожидается ответ покупателя"

        for claim in claims:
            if claim["status"] != "resolved":
                return "Есть открытое обращение"

        with transaction(order):
            change_status(order, "completed", date)
            return "Заказ выполнен"