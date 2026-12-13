-- Проверки PostgreSQL 16. Запускать через psql с ON_ERROR_STOP=1.
-- Все объекты создаются в отдельной схеме и удаляются откатом транзакции.
\set ON_ERROR_STOP on
\set QUIET 1
BEGIN;
CREATE SCHEMA marketplace_test;
SET LOCAL search_path TO marketplace_test, public;
\ir schema.sql
\ir seed.sql

-- Ошибка проверки останавливает psql, а не превращается в успешный результат.
CREATE FUNCTION pg_temp.assert_true(condition BOOLEAN, message TEXT)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    IF condition IS NOT TRUE THEN
        RAISE EXCEPTION 'Проверка не пройдена: %', message;
    END IF;
END;
$$;

-- Проверяем не просто наличие ошибки, а ожидаемый SQLSTATE.
-- Ошибочный запрос выполняется в под-транзакции блока EXCEPTION.
CREATE FUNCTION pg_temp.expect_error(command TEXT, expected_state TEXT)
RETURNS VOID LANGUAGE plpgsql AS $$
DECLARE
    actual_state TEXT;
BEGIN
    BEGIN
        EXECUTE command;
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS actual_state = RETURNED_SQLSTATE;
        IF actual_state <> expected_state THEN
            RAISE;
        END IF;
        RETURN;
    END;
    RAISE EXCEPTION 'Ожидалась ошибка SQLSTATE %, но запрос выполнен: %', expected_state, command;
END;
$$;

DO $$ BEGIN
    PERFORM pg_temp.assert_true((SELECT COUNT(*) = 14 FROM information_schema.tables
        WHERE table_schema = current_schema() AND table_type = 'BASE TABLE'), '14 таблиц');
    PERFORM pg_temp.assert_true((SELECT COUNT(*) = 15 FROM information_schema.table_constraints
        WHERE table_schema = current_schema() AND constraint_type = 'FOREIGN KEY'), '15 внешних ключей');
END $$;
\echo PASS D01 tables_and_foreign_keys

DO $$ BEGIN
    PERFORM pg_temp.assert_true(NOT EXISTS (SELECT 1 FROM pg_constraint c
        JOIN pg_namespace n ON n.oid = c.connamespace
        WHERE n.nspname = current_schema() AND NOT c.convalidated), 'ограничения проверены');
    PERFORM pg_temp.assert_true(current_setting('session_replication_role') = 'origin', 'триггеры не отключены');
    PERFORM pg_temp.assert_true((SELECT COUNT(*) = 8 FROM pg_trigger t
        JOIN pg_class c ON c.oid = t.tgrelid JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = current_schema() AND NOT t.tgisinternal), '8 пользовательских триггеров');
END $$;
\echo PASS D02 validated_constraints_and_triggers

DO $$ BEGIN
    PERFORM pg_temp.assert_true((SELECT SUM(i.quantity * i.price) + o.delivery_cost = 555000
        AND SUM(i.quantity * i.price) + o.delivery_cost = o.total
        FROM orders o JOIN order_items i ON i.order_id = o.id
        WHERE o.id = 1 GROUP BY o.id), 'контрольная сумма 555000');
END $$;
\echo PASS D03 control_order_total

DO $$ BEGIN
    PERFORM pg_temp.assert_true((SELECT ARRAY_AGG(status ORDER BY id) =
        ARRAY['awaiting_payment','completed','cancelled'] FROM orders), 'три состояния заказов');
END $$;
\echo PASS D04 three_order_states

DO $$ BEGIN
    PERFORM pg_temp.expect_error('UPDATE products SET base_price=-1 WHERE id=101', '23514');
    PERFORM pg_temp.expect_error('UPDATE products SET base_price=''не число'' WHERE id=101', '22P02');
    -- Текстовая дробь не является целым. Числовой SQL-литерал 0.5 мог бы округлиться при приведении.
    PERFORM pg_temp.expect_error('UPDATE products SET base_price=''0.5'' WHERE id=101', '22P02');
    INSERT INTO products VALUES (900,10,'Нулевой пример','Учебная запись',0,'ready');
    PERFORM pg_temp.assert_true((SELECT base_price = 0 FROM products WHERE id=900), 'нулевая цена допустима');
    DELETE FROM products WHERE id=900;
END $$;
\echo PASS D05 money_values_and_text_conversion

DO $$ BEGIN
    PERFORM pg_temp.expect_error('UPDATE order_items SET quantity=0 WHERE id=1011', '23514');
    PERFORM pg_temp.expect_error('UPDATE order_items SET quantity=-1 WHERE id=1011', '23514');
    PERFORM pg_temp.expect_error('UPDATE order_items SET quantity=''1.5'' WHERE id=1011', '22P02');
END $$;
\echo PASS D06 positive_quantity

DO $$ BEGIN
    PERFORM pg_temp.expect_error('UPDATE orders SET buyer_id=999 WHERE id=1', '23503');
    PERFORM pg_temp.expect_error('DELETE FROM buyers WHERE id=1', '23503');
END $$;
\echo PASS D07_foreign_key_and_parent_delete

DO $$ BEGIN
    PERFORM pg_temp.expect_error('UPDATE orders SET status=''unknown'' WHERE id=1', '23514');
    PERFORM pg_temp.expect_error('UPDATE payments SET status=''unknown'' WHERE id=1', '23514');
    PERFORM pg_temp.expect_error('UPDATE claims SET status=''unknown'' WHERE id=3', '23514');
END $$;
\echo PASS D08 allowed_statuses

DO $$ BEGIN
    PERFORM pg_temp.expect_error('UPDATE orders SET delivery_cost=-1 WHERE id=1', '23514');
END $$;
\echo PASS D09 nonnegative_delivery

DO $$ BEGIN
    PERFORM pg_temp.expect_error('INSERT INTO payments VALUES
        (90,1,''pay-1'',555000,''pending'',''2026-11-24'',NULL)', '23505');
END $$;
\echo PASS D10 unique_operation_id

DO $$ BEGIN
    PERFORM pg_temp.expect_error('INSERT INTO payments VALUES
        (90,2,''pay-extra'',185000,''succeeded'',''2026-11-24'',''2026-11-24'')', '23505');
    INSERT INTO payments VALUES (91,2,'pay-failed',185000,'failed','2026-11-24',NULL);
    PERFORM pg_temp.assert_true((SELECT status='failed' FROM payments WHERE id=91), 'неуспешная попытка допустима');
    DELETE FROM payments WHERE id=91;
END $$;
\echo PASS D11 one_successful_payment

DO $$ BEGIN
    PERFORM pg_temp.expect_error('INSERT INTO custom_terms VALUES
        (90,1012,1,''Пример'',230000,''2026-12-01'',''draft'',NULL)', '23505');
END $$;
\echo PASS D12 unique_terms_version

DO $$ BEGIN
    PERFORM pg_temp.expect_error('INSERT INTO custom_terms VALUES
        (90,1012,3,''Пример'',220000,''2026-12-01'',''agreed'',''2026-11-24'')', '23505');
    INSERT INTO custom_terms VALUES (91,1012,3,'Пример',220000,'2026-12-01','draft',NULL);
    PERFORM pg_temp.assert_true((SELECT status='draft' FROM custom_terms WHERE id=91), 'новая draft-версия допустима');
    DELETE FROM custom_terms WHERE id=91;
END $$;
\echo PASS D13 one_agreed_version

DO $$ BEGIN
    PERFORM pg_temp.expect_error('INSERT INTO order_items VALUES (90,1,103,1,50000)', 'P0001');
    PERFORM pg_temp.expect_error('UPDATE order_items SET product_id=103 WHERE id=1011', 'P0001');
END $$;
\echo PASS D14 item_seller_matches_order

DO $$ BEGIN
    PERFORM pg_temp.expect_error('UPDATE orders SET seller_id=20 WHERE id=1', 'P0001');
    PERFORM pg_temp.expect_error('UPDATE products SET seller_id=20 WHERE id=101', 'P0001');
END $$;
\echo PASS D15 parent_seller_protection

DO $$ BEGIN
    PERFORM pg_temp.expect_error('INSERT INTO shipments VALUES
        (90,2,1,''SECOND'',''created'',NULL,NULL)', '23505');
    PERFORM pg_temp.expect_error('INSERT INTO cancellations VALUES
        (90,3,''Повтор'',''seller'',''2026-11-26'',TRUE)', '23505');
END $$;
\echo PASS D16 one_shipment_and_cancellation

DO $$ BEGIN
    PERFORM pg_temp.expect_error('INSERT INTO refunds VALUES
        (90,3,3,53000,''confirmed'',''2026-11-26'',''2026-11-27'')', '23505');
END $$;
\echo PASS D17 one_refund

DO $$ BEGIN
    PERFORM pg_temp.expect_error('UPDATE refunds SET amount=amount-1 WHERE id=3', 'P0001');
    PERFORM pg_temp.expect_error('UPDATE refunds SET payment_id=2 WHERE id=3', 'P0001');
END $$;
\echo PASS D18 full_refund_of_same_order

DO $$ BEGIN
    PERFORM pg_temp.expect_error('UPDATE payments SET amount=amount+1 WHERE id=3', 'P0001');
    PERFORM pg_temp.expect_error('UPDATE cancellations SET accepted=FALSE WHERE id=3', 'P0001');
END $$;
\echo PASS D19 refund_parent_protection

DO $$ BEGIN
    PERFORM pg_temp.expect_error('UPDATE orders SET recipient_name=NULL WHERE id=1', '23514');
    INSERT INTO orders(id,buyer_id,seller_id,created_at,status)
    VALUES(90,1,10,'2026-11-24','draft');
    PERFORM pg_temp.assert_true((SELECT total IS NULL AND recipient_name IS NULL
        FROM orders WHERE id=90), 'неполный черновик допустим');
    DELETE FROM orders WHERE id=90;
END $$;
\echo PASS D20 incomplete_draft_and_required_recipient

DO $$ BEGIN
    PERFORM pg_temp.expect_error('UPDATE custom_terms SET ready_by=''2026-02-30'' WHERE id=1', '22008');
    PERFORM pg_temp.expect_error('UPDATE custom_terms SET ready_by=''2026-13-01'' WHERE id=1', '22008');
    PERFORM pg_temp.expect_error('UPDATE custom_terms SET ready_by=''не дата'' WHERE id=1', '22007');
END $$;
\echo PASS D21 invalid_calendar_dates

-- Явно откатываем изменения до SAVEPOINT после ожидаемой ошибки.
SAVEPOINT before_invalid_change;
UPDATE buyers SET name='Временно изменено' WHERE id=1;
DO $$ BEGIN
    PERFORM pg_temp.expect_error('UPDATE order_items SET quantity=0 WHERE id=1011', '23514');
END $$;
ROLLBACK TO SAVEPOINT before_invalid_change;
RELEASE SAVEPOINT before_invalid_change;
DO $$ BEGIN
    PERFORM pg_temp.assert_true((SELECT name='Анна Иванова' FROM buyers WHERE id=1), 'имя восстановлено откатом');
END $$;
\echo PASS D22 rollback_to_savepoint

-- ON_ERROR_STOP остановит весь запуск при ошибке любого примера запроса.
\ir queries.sql
\echo PASS D23 example_queries

DO $$ BEGIN
    PERFORM pg_temp.assert_true((SELECT COUNT(*)=3 FROM orders), 'три учебных заказа прочитаны');
    PERFORM pg_temp.assert_true((SELECT pg_typeof(total)::TEXT='bigint' FROM orders WHERE id=1), 'сумма BIGINT');
    PERFORM pg_temp.assert_true((SELECT pg_typeof(accepted)::TEXT='boolean' AND accepted
        FROM cancellations WHERE id=3), 'решение BOOLEAN');
    PERFORM pg_temp.expect_error('UPDATE cancellations SET accepted=''не boolean'' WHERE id=3', '22P02');
    UPDATE custom_terms SET ready_by=DATE '2028-02-29' WHERE id=1;
    PERFORM pg_temp.assert_true((SELECT pg_typeof(ready_by)::TEXT='date' AND ready_by=DATE '2028-02-29'
        FROM custom_terms WHERE id=1), 'високосная дата DATE допустима');
    UPDATE custom_terms SET ready_by=DATE '2026-12-01' WHERE id=1;
END $$;
\echo PASS D24 seed_reading_and_native_types

DO $$ BEGIN
    INSERT INTO buyers VALUES (90,'Учебный покупатель','+70000000090','test90@example.test');
    UPDATE buyers SET name='Новое имя' WHERE id=90;
    PERFORM pg_temp.assert_true((SELECT name='Новое имя' FROM buyers WHERE id=90), 'создание, чтение и изменение');
    DELETE FROM buyers WHERE id=90;
    PERFORM pg_temp.assert_true(NOT EXISTS (SELECT 1 FROM buyers WHERE id=90), 'удаление несвязанной записи');
END $$;
\echo PASS D25 basic_create_read_update_delete

DO $$ BEGIN
    PERFORM pg_temp.expect_error('INSERT INTO custom_terms VALUES
        (90,1011,1,''Пример'',150000,''2026-12-01'',''draft'',NULL)', 'P0001');
    PERFORM pg_temp.expect_error('UPDATE custom_terms SET price=price+1 WHERE id=2', 'P0001');
    PERFORM pg_temp.expect_error('UPDATE order_items SET price=price+1 WHERE id=1012', 'P0001');
END $$;
\echo PASS D26 custom_terms_and_price

DO $$ BEGIN
    PERFORM pg_temp.expect_error('UPDATE orders SET total=total+1 WHERE id=2', 'P0001');
    PERFORM pg_temp.expect_error('UPDATE orders SET delivery_cost=delivery_cost+1 WHERE id=2', 'P0001');
    UPDATE orders SET total=total WHERE id=2;
    PERFORM pg_temp.assert_true((SELECT total=185000 FROM orders WHERE id=2), 'повтор той же суммы допустим');
END $$;
\echo PASS D27 paid_total_is_fixed

DO $$ BEGIN
    PERFORM pg_temp.expect_error('UPDATE orders SET buyer_response_at=NULL WHERE id=2', '23514');
    PERFORM pg_temp.expect_error('UPDATE claims SET resolution=NULL WHERE id=3', '23514');
END $$;
\echo PASS D28 response_and_resolution_details

ROLLBACK;
\echo TOTAL: 28; PASSED: 28; FAILED: 0
\echo Test transaction rolled back; public schema unchanged.
