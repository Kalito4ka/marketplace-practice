-- Учебные вымышленные данные. Суммы в копейках, даты YYYY-MM-DD.

INSERT INTO buyers VALUES
    (1, 'Анна Иванова', '+70000000001', 'anna@example.test'),
    (2, 'Павел Петров', '+70000000002', 'pavel@example.test');
INSERT INTO sellers VALUES
    (10, 'Кожаная мастерская', 'leather@example.test'),
    (20, 'Керамика', 'ceramics@example.test');
INSERT INTO products VALUES
    (101, 10, 'Кожаная обложка', 'Готовое изделие', 150000, 'ready'),
    (102, 10, 'Кошелек на заказ', 'Изготовление по параметрам', 220000, 'custom'),
    (103, 20, 'Кружка', 'Готовая керамическая кружка', 50000, 'ready');

INSERT INTO orders (id, buyer_id, seller_id, created_at, status, delivery_cost,
    recipient_name, recipient_phone, address, delivery_method, total, buyer_response, buyer_response_at)
VALUES
    (1, 1, 10, '2026-11-24', 'awaiting_payment', 35000,
     'Анна Иванова', '+70000000001', 'Учебный адрес 1', 'courier', 555000, NULL, NULL),
    (2, 2, 10, '2026-11-24', 'completed', 35000,
     'Павел Петров', '+70000000002', 'Учебный адрес 2', 'courier', 185000, 'confirmed', '2026-11-28'),
    (3, 1, 20, '2026-11-25', 'cancelled', 3000,
     'Анна Иванова', '+70000000001', 'Учебный адрес 1', 'pickup_point', 53000, NULL, NULL);

INSERT INTO order_items VALUES
    (1011, 1, 101, 2, 150000), (1012, 1, 102, 1, 220000),
    (2011, 2, 101, 1, 150000), (3011, 3, 103, 1, 50000);
INSERT INTO custom_terms VALUES
    (1, 1012, 1, 'Черная кожа', 230000, '2026-12-01', 'superseded', NULL),
    (2, 1012, 2, 'Коричневая кожа', 220000, '2026-12-01', 'agreed', '2026-11-24');
INSERT INTO payments VALUES
    (1, 1, 'pay-1', 555000, 'pending', '2026-11-24', NULL),
    (2, 2, 'pay-2', 185000, 'succeeded', '2026-11-24', '2026-11-24'),
    (3, 3, 'pay-3', 53000, 'succeeded', '2026-11-25', '2026-11-25'),
    (4, 1, 'pay-1-failed', 555000, 'failed', '2026-11-24', NULL);
INSERT INTO delivery_services VALUES (1, 'Учебная служба доставки');
INSERT INTO shipments VALUES
    (2, 2, 1, 'DEMO-002', 'delivered', '2026-11-26', '2026-11-28');
INSERT INTO cancellations VALUES
    (3, 3, 'Продавец не может исполнить заказ', 'seller', '2026-11-26', TRUE);
INSERT INTO refunds VALUES
    (3, 3, 3, 53000, 'confirmed', '2026-11-26', '2026-11-27');
INSERT INTO support_specialists VALUES (1, 'Елена Смирнова');
INSERT INTO claims VALUES
    (1, 1, NULL, 'Вопрос о параметрах изделия', 'open', NULL, '2026-11-24', NULL),
    (3, 3, 1, 'Согласование возврата', 'resolved', 'Заказ отменен, оплата урегулирована', '2026-11-26', '2026-11-27');
INSERT INTO order_history VALUES
    (1, 1, 'awaiting_payment', '2026-11-24'),
    (2, 2, 'awaiting_payment', '2026-11-24'),
    (3, 2, 'paid', '2026-11-24'),
    (4, 2, 'shipped', '2026-11-26'),
    (5, 2, 'completed', '2026-11-28'),
    (6, 3, 'paid', '2026-11-25'),
    (7, 3, 'cancellation_pending', '2026-11-26'),
    (8, 3, 'cancelled', '2026-11-27');
