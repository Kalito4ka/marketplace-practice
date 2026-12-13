-- Физическая модель маркетплейса. PostgreSQL 16. Выполнять на пустой базе или в пустой схеме.

CREATE TABLE buyers (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL CHECK (length(trim(name)) > 0),
    phone TEXT NOT NULL,
    email TEXT NOT NULL
);

CREATE TABLE sellers (
    id INTEGER PRIMARY KEY,
    shop_name TEXT NOT NULL CHECK (length(trim(shop_name)) > 0),
    contacts TEXT NOT NULL
);

CREATE TABLE products (
    id INTEGER PRIMARY KEY,
    seller_id INTEGER NOT NULL REFERENCES sellers(id),
    name TEXT NOT NULL CHECK (length(trim(name)) > 0),
    description TEXT NOT NULL,
    base_price BIGINT NOT NULL CHECK (base_price >= 0),
    kind TEXT NOT NULL CHECK (kind IN ('ready', 'custom'))
);

CREATE TABLE orders (
    id INTEGER PRIMARY KEY,
    buyer_id INTEGER NOT NULL REFERENCES buyers(id),
    seller_id INTEGER NOT NULL REFERENCES sellers(id),
    created_at DATE NOT NULL,
    status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN
        ('draft', 'awaiting_payment', 'paid', 'preparing', 'shipped', 'delivered',
         'cancellation_pending', 'completed', 'cancelled')),
    delivery_cost BIGINT CHECK (delivery_cost >= 0),
    recipient_name TEXT,
    recipient_phone TEXT,
    address TEXT,
    delivery_method TEXT,
    total BIGINT CHECK (total >= 0),
    buyer_response TEXT CHECK (buyer_response IN ('confirmed', 'claim_received')),
    buyer_response_at DATE,
    CHECK ((buyer_response IS NULL AND buyer_response_at IS NULL) OR
           (buyer_response IS NOT NULL AND buyer_response_at IS NOT NULL)),
    CHECK (status = 'draft' OR
        (delivery_cost IS NOT NULL AND total IS NOT NULL
         AND recipient_name IS NOT NULL AND length(trim(recipient_name)) > 0
         AND recipient_phone IS NOT NULL AND length(trim(recipient_phone)) > 0
         AND address IS NOT NULL AND length(trim(address)) > 0
         AND delivery_method IS NOT NULL AND length(trim(delivery_method)) > 0))
);

CREATE TABLE order_items (
    id INTEGER PRIMARY KEY,
    order_id INTEGER NOT NULL REFERENCES orders(id),
    product_id INTEGER NOT NULL REFERENCES products(id),
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    price BIGINT NOT NULL CHECK (price >= 0)
);

CREATE TABLE custom_terms (
    id INTEGER PRIMARY KEY,
    item_id INTEGER NOT NULL REFERENCES order_items(id),
    version INTEGER NOT NULL CHECK (version > 0),
    parameters TEXT,
    price BIGINT NOT NULL CHECK (price >= 0),
    ready_by DATE,
    status TEXT NOT NULL CHECK (status IN ('draft', 'agreed', 'rejected', 'superseded')),
    agreed_at DATE,
    UNIQUE (item_id, version),
    CHECK (status <> 'agreed' OR
        (parameters IS NOT NULL AND length(trim(parameters)) > 0
         AND ready_by IS NOT NULL AND agreed_at IS NOT NULL AND ready_by >= agreed_at))
);

CREATE TABLE payments (
    id INTEGER PRIMARY KEY,
    order_id INTEGER NOT NULL REFERENCES orders(id),
    operation_id TEXT NOT NULL UNIQUE CHECK (length(trim(operation_id)) > 0),
    amount BIGINT NOT NULL CHECK (amount >= 0),
    status TEXT NOT NULL CHECK (status IN ('pending', 'failed', 'succeeded')),
    created_at DATE NOT NULL,
    confirmed_at DATE CHECK (confirmed_at >= created_at),
    CHECK (status <> 'succeeded' OR confirmed_at IS NOT NULL)
);

CREATE TABLE delivery_services (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL CHECK (length(trim(name)) > 0)
);

CREATE TABLE shipments (
    id INTEGER PRIMARY KEY,
    order_id INTEGER NOT NULL UNIQUE REFERENCES orders(id),
    delivery_service_id INTEGER NOT NULL REFERENCES delivery_services(id),
    tracking_number TEXT NOT NULL,
    status TEXT NOT NULL CHECK (status IN ('created', 'shipped', 'delivered', 'returned')),
    shipped_at DATE,
    delivered_at DATE,
    CHECK (status <> 'delivered' OR
        (shipped_at IS NOT NULL AND delivered_at IS NOT NULL AND delivered_at >= shipped_at))
);

CREATE TABLE cancellations (
    id INTEGER PRIMARY KEY,
    order_id INTEGER NOT NULL UNIQUE REFERENCES orders(id),
    reason TEXT NOT NULL CHECK (length(trim(reason)) > 0),
    initiator TEXT NOT NULL CHECK (initiator IN ('buyer', 'seller', 'support')),
    created_at DATE NOT NULL,
    accepted BOOLEAN NOT NULL
);

CREATE TABLE refunds (
    id INTEGER PRIMARY KEY,
    payment_id INTEGER NOT NULL UNIQUE REFERENCES payments(id),
    cancellation_id INTEGER NOT NULL UNIQUE REFERENCES cancellations(id),
    amount BIGINT NOT NULL CHECK (amount >= 0),
    status TEXT NOT NULL CHECK (status IN ('pending', 'failed', 'confirmed')),
    requested_at DATE NOT NULL,
    confirmed_at DATE CHECK (confirmed_at >= requested_at),
    CHECK (status <> 'confirmed' OR confirmed_at IS NOT NULL)
);

CREATE TABLE support_specialists (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL CHECK (length(trim(name)) > 0)
);

CREATE TABLE claims (
    id INTEGER PRIMARY KEY,
    order_id INTEGER NOT NULL REFERENCES orders(id),
    specialist_id INTEGER REFERENCES support_specialists(id),
    description TEXT NOT NULL CHECK (length(trim(description)) > 0),
    status TEXT NOT NULL CHECK (status IN ('open', 'in_progress', 'resolved')),
    resolution TEXT,
    created_at DATE NOT NULL,
    closed_at DATE CHECK (closed_at >= created_at),
    CHECK (status <> 'resolved' OR
        (resolution IS NOT NULL AND length(trim(resolution)) > 0 AND closed_at IS NOT NULL))
);

CREATE TABLE order_history (
    id INTEGER PRIMARY KEY,
    order_id INTEGER NOT NULL REFERENCES orders(id),
    status TEXT NOT NULL CHECK (status IN
        ('draft', 'awaiting_payment', 'paid', 'preparing', 'shipped', 'delivered',
         'cancellation_pending', 'completed', 'cancelled')),
    changed_at DATE NOT NULL
);

-- Обычные индексы для поиска связанных записей.
CREATE INDEX idx_products_seller ON products(seller_id);
CREATE INDEX idx_orders_buyer ON orders(buyer_id);
CREATE INDEX idx_orders_seller_status ON orders(seller_id, status);
CREATE INDEX idx_items_order ON order_items(order_id);
CREATE INDEX idx_items_product ON order_items(product_id);
CREATE INDEX idx_payments_order ON payments(order_id);
CREATE INDEX idx_shipments_service ON shipments(delivery_service_id);
CREATE INDEX idx_claims_order_status ON claims(order_id, status);
CREATE INDEX idx_claims_specialist ON claims(specialist_id);
CREATE INDEX idx_history_order_date ON order_history(order_id, changed_at);

-- Частичные уникальные индексы учитывают только действующие записи.
CREATE UNIQUE INDEX uq_successful_payment ON payments(order_id) WHERE status = 'succeeded';
CREATE UNIQUE INDEX uq_agreed_terms ON custom_terms(item_id) WHERE status = 'agreed';

-- CHECK сравнивает поля одной строки. Связи нескольких таблиц проверяют триггеры.
-- Каждая функция возвращает NEW: запись продолжает выполняться, если ошибка не найдена.
CREATE FUNCTION check_item_seller() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF (SELECT seller_id FROM orders WHERE id = NEW.order_id) <>
       (SELECT seller_id FROM products WHERE id = NEW.product_id) THEN
        RAISE EXCEPTION 'Продавец изделия не совпадает с продавцом заказа';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER item_seller_check BEFORE INSERT OR UPDATE OF order_id, product_id ON order_items
FOR EACH ROW EXECUTE FUNCTION check_item_seller();

CREATE FUNCTION protect_product() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.seller_id <> OLD.seller_id AND EXISTS
       (SELECT 1 FROM order_items WHERE product_id = OLD.id) THEN
        RAISE EXCEPTION 'Нельзя менять продавца изделия из заказа';
    END IF;
    IF NEW.kind <> OLD.kind AND EXISTS
       (SELECT 1 FROM custom_terms t JOIN order_items i ON i.id = t.item_id
        WHERE i.product_id = OLD.id) THEN
        RAISE EXCEPTION 'Нельзя менять тип изделия с сохраненными условиями';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER product_protection BEFORE UPDATE OF seller_id, kind ON products
FOR EACH ROW EXECUTE FUNCTION protect_product();

CREATE FUNCTION protect_order() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.seller_id <> OLD.seller_id AND EXISTS
       (SELECT 1 FROM order_items WHERE order_id = OLD.id) THEN
        RAISE EXCEPTION 'Нельзя менять продавца заказа с позициями';
    END IF;
    IF (NEW.total IS DISTINCT FROM OLD.total OR NEW.delivery_cost IS DISTINCT FROM OLD.delivery_cost)
       AND EXISTS (SELECT 1 FROM payments WHERE order_id = OLD.id AND status = 'succeeded') THEN
        RAISE EXCEPTION 'Нельзя менять сумму оплаченного заказа';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER order_protection BEFORE UPDATE OF seller_id, total, delivery_cost ON orders
FOR EACH ROW EXECUTE FUNCTION protect_order();

CREATE FUNCTION check_custom_terms() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF (SELECT p.kind FROM products p JOIN order_items i ON i.product_id = p.id
        WHERE i.id = NEW.item_id) <> 'custom'
       OR (NEW.status = 'agreed' AND NEW.price IS DISTINCT FROM
           (SELECT price FROM order_items WHERE id = NEW.item_id)) THEN
        RAISE EXCEPTION 'Условия должны относиться к индивидуальному изделию и согласованной цене';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER custom_terms_check BEFORE INSERT OR UPDATE ON custom_terms
FOR EACH ROW EXECUTE FUNCTION check_custom_terms();

CREATE FUNCTION protect_item_terms() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF (NEW.order_id <> OLD.order_id OR NEW.product_id <> OLD.product_id)
       AND EXISTS (SELECT 1 FROM custom_terms WHERE item_id = OLD.id) THEN
        RAISE EXCEPTION 'Нельзя переносить позицию с сохраненными условиями';
    END IF;
    IF EXISTS (SELECT 1 FROM custom_terms
               WHERE item_id = OLD.id AND status = 'agreed' AND price <> NEW.price) THEN
        RAISE EXCEPTION 'Цена позиции должна совпадать с согласованными условиями';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER item_terms_protection BEFORE UPDATE OF order_id, product_id, price ON order_items
FOR EACH ROW EXECUTE FUNCTION protect_item_terms();

CREATE FUNCTION check_payment() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'UPDATE' THEN
        IF (NEW.order_id <> OLD.order_id OR NEW.amount <> OLD.amount OR NEW.status <> OLD.status)
           AND EXISTS (SELECT 1 FROM refunds WHERE payment_id = OLD.id) THEN
            RAISE EXCEPTION 'Нельзя менять платеж со связанным возвратом';
        END IF;
    END IF;
    IF NEW.status = 'succeeded' AND NEW.amount IS DISTINCT FROM
       (SELECT total FROM orders WHERE id = NEW.order_id) THEN
        RAISE EXCEPTION 'Успешная оплата должна совпадать с суммой заказа';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER payment_check BEFORE INSERT OR UPDATE ON payments
FOR EACH ROW EXECUTE FUNCTION check_payment();

CREATE FUNCTION check_refund() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM payments p JOIN cancellations c ON c.order_id = p.order_id
        WHERE p.id = NEW.payment_id AND c.id = NEW.cancellation_id
          AND p.status = 'succeeded' AND c.accepted AND p.amount = NEW.amount) THEN
        RAISE EXCEPTION 'Возврат должен быть полным по успешному платежу и принятой отмене того же заказа';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER refund_check BEFORE INSERT OR UPDATE ON refunds
FOR EACH ROW EXECUTE FUNCTION check_refund();

CREATE FUNCTION protect_cancellation() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF (NEW.order_id <> OLD.order_id OR NEW.accepted IS DISTINCT FROM OLD.accepted)
       AND EXISTS (SELECT 1 FROM refunds WHERE cancellation_id = OLD.id) THEN
        RAISE EXCEPTION 'Нельзя менять решение об отмене со связанным возвратом';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER cancellation_protection BEFORE UPDATE OF order_id, accepted ON cancellations
FOR EACH ROW EXECUTE FUNCTION protect_cancellation();
