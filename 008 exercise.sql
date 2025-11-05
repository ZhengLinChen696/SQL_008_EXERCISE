-- triggers

DELIMITER $$
CREATE TRIGGER payments_after_insert
AFTER INSERT ON payments
FOR EACH ROW
BEGIN
	UPDATE sql_invoicing.invoices 
	SET payment_total = payment_total + NEW.amount
    WHERE invoice_id =  NEW.invoice_id;
    -- AND payment_date = NEW.date;
END $$

DELIMITER ;

INSERT INTO payments
VALUES (DEFAULT, 5, 3, '2019-01-02', 10, 1);

DROP TRIGGER IF EXISTS payments_after_insert;


-- exercise
DELIMITER $$
CREATE TRIGGER payments_after_delete
	AFTER DELETE ON payments
	FOR EACH ROW
BEGIN
	UPDATE sql_invoicing.invoices 
	SET payment_total = payment_total - OLD.amount
    WHERE invoice_id =  OLD.invoice_id;
    -- AND payment_date = OLD.date;
END $$

DELIMITER ;

DELETE FROM payments 
WHERE client_id=5 AND invoice_id=3 AND date='2019-01-02' AND amount=10 AND payment_method=1;

DELETE FROM payments 
WHERE payment_id=26;


-- viewing triggers
SHOW TRIGGERS;
SHOW TRIGGERS LIKE 'payments%';

-- convention
-- table_before_insert
-- table_before_update
-- table_before_delete
-- table_after_insert
-- table_after_update
-- table_after_delete

-- dropping triggers
DROP TRIGGER IF EXISTS payments_after_delete;


DELIMITER $$
DROP TRIGGER IF EXISTS payments_after_delete;

CREATE TRIGGER payments_after_delete
	AFTER DELETE ON payments
	FOR EACH ROW
BEGIN
	UPDATE sql_invoicing.invoices 
	SET payment_total = payment_total - OLD.amount
    WHERE invoice_id =  OLD.invoice_id;
    -- AND payment_date = OLD.date;
END $$

DELIMITER ;


-- using triggers for auditing
DROP TRIGGER IF EXISTS payments_after_insert;
DELIMITER $$
-- DROP TRIGGER IF EXISTS payments_after_insert;
CREATE TRIGGER payments_after_insert
AFTER INSERT ON payments
FOR EACH ROW
BEGIN
	UPDATE sql_invoicing.invoices 
	SET payment_total = payment_total + NEW.amount
    WHERE invoice_id =  NEW.invoice_id;
    
	INSERT INTO sql_invoicing.payments_audit
    VALUES (NEW.client_id, NEW.date, NEW.amount, 'Insert', NOW());
END $$
DELIMITER ;

INSERT INTO payments
VALUES (DEFAULT, 5, 3, '2019-01-01', 10, 1);




DROP TRIGGER IF EXISTS payments_after_delete;
DELIMITER $$
CREATE TRIGGER payments_after_delete
	AFTER DELETE ON payments
	FOR EACH ROW
BEGIN
	UPDATE sql_invoicing.invoices 
	SET payment_total = payment_total - OLD.amount
    WHERE invoice_id =  OLD.invoice_id;
    
    INSERT INTO sql_invoicing.payments_audit
    VALUES (OLD.client_id, OLD.date, OLD.amount, 'Delete', NOW());

END $$
DELIMITER ;


DELETE FROM payments 
WHERE payment_id = 31;


-- events
SHOW VARIABLES LIKE 'event%';
SET GLOBAL event_scheduler = ON;


DELIMITER $$
CREATE EVENT yearly_delete_stale_audit_rows
ON SCHEDULE 
	-- AT '2019-05-01'
    EVERY 1 YEAR STARTS '2019-01-01' ENDS '2029-01-01'
DO BEGIN
	DELETE FROM payments_audit
    WHERE action_date < NOW() - INTERVAL 1 YEAR;
END $$

DELIMITER ;
 


-- viewing and dropping EVENTS
SHOW EVENTS;
SHOW EVENTS LIKE 'yearly%';

-- HERE IS THE 'EVENT' NOT 'EVENTS'
DROP EVENT IF EXISTS yearly_delete_stale_audit_rows;
ALTER EVENT yearly_delete_stale_audit_rows;
ALTER EVENT yearly_delete_stale_audit_rows DISABLE;
ALTER EVENT yearly_delete_stale_audit_rows ENABLE;


DELIMITER $$
ALTER EVENT yearly_delete_stale_audit_rows
ON SCHEDULE 
	-- AT '2019-05-01'
    EVERY 1 YEAR STARTS '2019-01-01' ENDS '2029-01-01'
DO BEGIN
	DELETE FROM payments_audit
    WHERE action_date < NOW() - INTERVAL 1 YEAR;
END $$

DELIMITER ;


 -- creating transactions
 -- here I did not select all the codes to execute
 -- I execute the codes line by line. 
START TRANSACTION;
 
INSERT INTO sql_store.orders (customer_id, order_date, status)
VALUES (1, '2019-01-01', 1);

SET @last_order_id = LAST_INSERT_ID();
 
INSERT INTO sql_store.order_items (order_id, product_id, quantity, unit_price) 
VALUES (@last_order_id, 1, 1, 1);
 
COMMIT;



-- ROLLBACK will rollback the transaciton and undo the changes inside of below codes
-- not the codes above which was already executed and can not be undo anymore.
START TRANSACTION;
 
INSERT INTO sql_store.orders (customer_id, order_date, status)
VALUES (1, '2019-01-01', 1);

SET @last_order_id = LAST_INSERT_ID();
 
INSERT INTO sql_store.order_items (order_id, product_id, quantity, unit_price) 
VALUES (@last_order_id, 1, 1, 1);
 
ROLLBACK;


SHOW VARIABLES LIKE 'autocommit';


-- concurrency and locking
-- just need to run the line of 199,200 and 203，do not need to run line 201 and 202.
START TRANSACTION;
UPDATE sql_store.customers
SET points = points + 10
WHERE customer_id =1;
COMMIT;


-- concurrency problems
-- lost updates(use locks, READ UNCOMMITTED),dirty reads(READ COMMITTED),
-- non-repeating reads(REPEATABLE-READ), phantom reads(SERIALIZABLE) 

SHOW VARIABLES LIKE 'transaction_isolation';
SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;
SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE; -- FOR THE CURRENT SESSION OR CONNECTION
SET GLOBAL TRANSACTION ISOLATION LEVEL SERIALIZABLE;  -- FOR ALL SESSION


-- READ UNCOMMITTED ISOLATION LEVEL
-- BELOW CODES SHOULD BE EXECUTED IN TWO DIFFERENT WINDOWS
-- THIS IS THE PROBLEM OF DIRTY READS
-- DIRTY READS 就是后面的其他人也在操作这个数据但是没有COMMINT或者ROLLBACK,
-- 但是前面读取数据的人仍然会读取这个没有COMMINT或者ROLLBACK的数据，以致读取了错误的信息。
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
SELECT points
FROM sql_store.customers
WHERE customer_id = 1
;

START TRANSACTION;
UPDATE sql_store.customers
SET points = 2100
WHERE customer_id =1;
COMMIT;


-- READ COMMITTED ISOLATION LEVEL
-- BELOW CODES SHOULD BE EXECUTED IN TWO DIFFERENT WINDOWS
-- HERE WE DO NOT HAVE THE PROBLEM OF DIRTY READS, BUT WE MAY
-- HAVE THE PROBLEM OF UNREPEATABLE READS WHICH MEANS WE READ THE 
-- SAME DATA AT DIFFERENT TIMES, THE RESULTS ARE DIFFERENT

SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
START TRANSACTION;
SELECT points FROM sql_store.customers WHERE customer_id = 1;
SELECT points FROM sql_store.customers WHERE customer_id = 1;
COMMIT;

START TRANSACTION;
UPDATE sql_store.customers
SET points = 2200
WHERE customer_id =1;
COMMIT;


-- REPEATABLE READ ISOLATION LEVEL
-- BELOW CODES SHOULD BE EXECUTED IN TWO DIFFERENT WINDOWS
-- HERE WE SOLVE THE PROBLEM OF non-repeating reads, 
-- WHICH MEANS WE READ THE SAME DATA AT DIFFERENT TIMES,THE RESULTS ARE SAME.
-- BUT WE MAY HAVE THE PROBLEM OF PHONTAM READS

-- SET TRANSACTION ISOLATION LEVEL REPEATABLE READ;
-- START TRANSACTION;
-- SELECT points FROM sql_store.customers WHERE customer_id = 1;
-- SELECT points FROM sql_store.customers WHERE customer_id = 1;
-- COMMIT;

START TRANSACTION;
UPDATE sql_store.customers
SET points = 2400
WHERE customer_id =1;
COMMIT;


-- REPEATABLE READ ISOLATION LEVEL
-- we use below REPEATABLE READ, there is a problem

-- SET TRANSACTION ISOLATION LEVEL REPEATABLE READ;
-- START TRANSACTION;
-- SELECT * FROM sql_store.customers WHERE state = 'VA';
-- COMMIT;

START TRANSACTION;
UPDATE sql_store.customers
SET state = 'VA'
WHERE customer_id =1;
COMMIT;


SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;
START TRANSACTION;
SELECT * FROM sql_store.customers WHERE state = 'VA';
COMMIT;


START TRANSACTION;
UPDATE sql_store.customers
SET state = 'VA'
WHERE customer_id =3;
COMMIT;

-- DEADLOCKS

START TRANSACTION;
UPDATE sql_store.customers SET state = 'VA' WHERE customer_id = 1;
UPDATE sql_store.orders SET status = 1 WHERE order_id = 1;
COMMIT;

START TRANSACTION;
UPDATE sql_store.orders SET status = 1 WHERE order_id = 1;
UPDATE sql_store.customers SET state = 'VA' WHERE customer_id = 1;
COMMIT;



