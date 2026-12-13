import unittest
from copy import deepcopy

from marketplace import (
    validate_order, change_status, process_payment, close_order,
    transaction, lock, review_events,
)


class TestMarketplace(unittest.TestCase):
    # Перед каждым тестом создаются свежие исходные данные.
    def setUp(self):
        review_events.clear()

        self.date = "2026-11-16"

        self.order = {
            "id": 1,
            "seller_id": 10,
            "delivery": 35000,
            "total": 555000,
            "status": "awaiting_payment",
            "paid_operation": None,
            "buyer_response": None,
            "buyer_response_at": None,
            "history": [],
        }

        self.positions = [
            {
                "id": 101,
                "seller_id": 10,
                "type": "ready",
                "quantity": 2,
                "price": 150000,
            },
            {
                "id": 102,
                "seller_id": 10,
                "type": "custom",
                "quantity": 1,
                "price": 220000,
                "terms": {
                    "position_id": 102,
                    "status": "agreed",
                    "price": 220000,
                    "parameters": "Коричневая кожа",
                    "ready_by": "2026-11-20",
                },
            },
        ]

        self.payments = {
            "pay-1": {
                "order_id": 1,
                "amount": 555000,
                "status": "pending",
            }
        }

        self.event = {
            "operation_id": "pay-1",
            "order_id": 1,
            "amount": 555000,
            "status": "succeeded",
        }

        self.shipment = {
            "order_id": 1,
            "status": "delivered",
        }

        self.cancellation = {
            "id": 8,
            "order_id": 1,
            "accepted": True,
        }

        self.refund = {
            "operation_id": "pay-1",
            "cancellation_id": 8,
            "amount": 555000,
            "status": "confirmed",
        }

    def pay_order(self):
        return process_payment(
            self.order,
            self.payments,
            self.event,
            self.date,
        )

    def close(self, **changes):
        arguments = {
            "order": self.order,
            "payments": self.payments,
            "shipment": self.shipment,
            "cancellation": None,
            "refund": None,
            "claims": [],
            "settled": True,
            "date": self.date,
        }
        arguments.update(changes)
        return close_order(**arguments)

    def test_valid_order(self):
        before = deepcopy((self.order, self.positions))

        total, message = validate_order(
            self.order, self.positions
        )

        self.assertEqual(total, 555000)
        self.assertEqual(message, "Заказ прошёл проверку")

        # Проверка заказа не должна менять исходные данные.
        self.assertEqual(
            (self.order, self.positions), before
        )

    def test_change_status(self):
        change_status(self.order, "paid", self.date)

        self.assertEqual(self.order["status"], "paid")
        self.assertEqual(
            self.order["history"],
            [{"status": "paid", "date": self.date}],
        )

        # Повтор не должен добавлять запись в историю.
        change_status(self.order, "paid", self.date)

        self.assertEqual(len(self.order["history"]), 1)

    def test_successful_payment(self):
        message, transfer = self.pay_order()

        self.assertTrue(transfer)
        self.assertEqual(
            message, "Заказ оплачен: передать продавцу"
        )
        self.assertEqual(self.order["status"], "paid")
        self.assertEqual(
            self.order["paid_operation"], "pay-1"
        )
        self.assertEqual(
            self.payments["pay-1"]["status"], "succeeded"
        )
        self.assertEqual(
            self.payments["pay-1"]["confirmed_at"],
            self.date,
        )
        self.assertEqual(len(self.order["history"]), 1)

    def test_duplicate_payment(self):
        self.pay_order()
        before = deepcopy((self.order, self.payments))

        message, transfer = self.pay_order()

        self.assertFalse(transfer)
        self.assertEqual(
            message, "Повторное уведомление: изменений нет"
        )
        self.assertEqual(
            (self.order, self.payments), before
        )

    def test_conflicting_payment(self):
        self.payments["pay-1"]["status"] = "failed"
        before = deepcopy((self.order, self.payments))

        message, transfer = self.pay_order()

        self.assertFalse(transfer)
        self.assertIn("требуется специалист", message)
        self.assertEqual(
            (self.order, self.payments), before
        )
        self.assertEqual(len(review_events), 1)
        self.assertEqual(
            review_events[0]["event"], self.event
        )

    def test_complete_order(self):
        self.pay_order()
        self.order["buyer_response"] = "confirmed"
        self.order["buyer_response_at"] = self.date

        message = self.close()

        self.assertEqual(message, "Заказ выполнен")
        self.assertEqual(
            self.order["status"], "completed"
        )
        self.assertEqual(
            self.order["history"][-1]["status"],
            "completed",
        )

    def test_open_claim_blocks_completion(self):
        self.pay_order()
        self.order["buyer_response"] = "claim_received"
        self.order["buyer_response_at"] = self.date

        claims = [{"order_id": 1, "status": "open"}]
        before = deepcopy((self.order, claims))

        message = self.close(claims=claims)

        self.assertEqual(
            message, "Есть открытое обращение"
        )
        self.assertEqual((self.order, claims), before)

    def test_transaction_rolls_back_all_records(self):
        payment = self.payments["pay-1"]
        claims = [{"order_id": 1, "status": "open"}]

        # Уже существующая история тоже должна сохраниться.
        self.order["history"].append({
            "status": "awaiting_payment",
            "date": "2026-11-15",
        })

        before = deepcopy(
            (self.order, payment, claims)
        )

        with self.assertRaises(RuntimeError):
            with lock:
                with transaction(
                    self.order, payment, claims
                ):
                    payment["status"] = "succeeded"
                    payment["confirmed_at"] = self.date
                    claims[0]["status"] = "resolved"
                    claims[0]["closed_at"] = self.date

                    change_status(
                        self.order, "cancelled", self.date
                    )

                    raise RuntimeError("Проверка отката")

        self.assertEqual(
            (self.order, payment, claims), before
        )

    def test_invalid_order(self):
        # Пустой заказ.
        total, _ = validate_order(self.order, [])
        self.assertIsNone(total)

        # Недопустимое количество.
        positions = deepcopy(self.positions)
        positions[0]["quantity"] = 0
        total, _ = validate_order(self.order, positions)
        self.assertIsNone(total)

        # Несогласованные условия индивидуального изделия.
        positions = deepcopy(self.positions)
        positions[1]["terms"]["status"] = "draft"
        total, _ = validate_order(self.order, positions)
        self.assertIsNone(total)

    def test_cancel_paid_order(self):
        self.pay_order()
        claims = [{"order_id": 1, "status": "open"}]
        before = deepcopy((self.order, claims))

        # Без возврата заказ и обращения не меняются.
        message = self.close(
            cancellation=self.cancellation, claims=claims,
        )
        self.assertEqual(message, "Ожидается полный возврат оплаты")
        self.assertEqual((self.order, claims), before)

        # После полного возврата заказ отменяется.
        message = self.close(
            cancellation=self.cancellation,
            refund=self.refund,
            claims=claims,
        )
        self.assertEqual(message, "Заказ отменён")
        self.assertEqual(self.order["status"], "cancelled")
        self.assertEqual(claims[0]["status"], "resolved")
        self.assertEqual(claims[0]["closed_at"], self.date)
        self.assertEqual(self.order["history"][-1]["status"], "cancelled")


if __name__ == "__main__":
    unittest.main(verbosity=2)
