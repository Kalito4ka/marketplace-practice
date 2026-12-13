-- 1. Список заказов с покупателем, магазином и суммой в рублях.
SELECT o.id, b.name AS buyer, s.shop_name, o.status, o.total / 100.0 AS total_rubles
FROM orders o
JOIN buyers b ON b.id = o.buyer_id
JOIN sellers s ON s.id = o.seller_id
ORDER BY o.id;

-- 2. Состав заказа 1.
SELECT i.id, p.name, p.kind, i.quantity, i.price, i.quantity * i.price AS item_total
FROM order_items i JOIN products p ON p.id = i.product_id
WHERE i.order_id = 1
ORDER BY i.id;

-- 3. Сверка сохраненной суммы с расчетом по позициям и доставке.
SELECT o.id, o.total AS saved_total,
       SUM(i.quantity * i.price) + o.delivery_cost AS calculated_total,
       o.total = SUM(i.quantity * i.price) + o.delivery_cost AS totals_match
FROM orders o JOIN order_items i ON i.order_id = o.id
GROUP BY o.id ORDER BY o.id;

-- 4. Действующие согласованные условия индивидуальных позиций.
SELECT i.order_id, t.item_id, t.version, t.parameters, t.price, t.ready_by
FROM custom_terms t JOIN order_items i ON i.id = t.item_id
WHERE t.status = 'agreed' ORDER BY t.item_id;

-- 5. Все попытки оплаты, включая неуспешные.
SELECT order_id, operation_id, amount, status, confirmed_at
FROM payments ORDER BY order_id, id;

-- 6. Принятые отмены с подтвержденным полным возвратом.
SELECT c.order_id, p.operation_id, r.amount, r.status, r.confirmed_at
FROM refunds r
JOIN payments p ON p.id = r.payment_id
JOIN cancellations c ON c.id = r.cancellation_id
WHERE c.accepted AND r.status = 'confirmed'
ORDER BY c.order_id;

-- 7. Незакрытые обращения, специалист может быть еще не назначен.
SELECT c.id, c.order_id, c.description, c.status, s.name AS specialist
FROM claims c LEFT JOIN support_specialists s ON s.id = c.specialist_id
WHERE c.status <> 'resolved' ORDER BY c.id;

-- 8. История заказа 2. При одинаковой дате порядок задает id.
SELECT status, changed_at FROM order_history WHERE order_id = 2 ORDER BY changed_at, id;

-- 9. Число заказов каждого состояния.
SELECT status, COUNT(*) AS order_count FROM orders GROUP BY status ORDER BY status;

-- 10. Диагностика состава физической модели текущей схемы.
SELECT constraint_type, COUNT(*) AS constraint_count
FROM information_schema.table_constraints
WHERE table_schema = current_schema()
GROUP BY constraint_type ORDER BY constraint_type;

SELECT indexname, indexdef FROM pg_indexes
WHERE schemaname = current_schema()
ORDER BY indexname;
