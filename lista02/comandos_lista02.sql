-- QUESTÃO 1
CREATE ORREPLACE VIEW v_staff_performance AS 
WITH pagamentos_por_staff AS (
    
    SELECT 
        staff_id, 
        SUM(amount) AS valor_total_arrecadado
    FROM payment
    GROUP BY staff_id
)
SELECT
    s.staff_id,
    s.first_name || ' ' || s.last_name AS nome_completo,
    c.city || '/' || co.country AS endereco_loja,
    COALESCE(COUNT(DISTINCT r.rental_id), 0) AS total_locacoes,
    COALESCE(p.valor_total_arrecadado, 0.00) AS valor_total_arrecadado
FROM staff s 
left join store st ON s.store_id = st.store_id
left join address a ON st.address_id = a.address_id
left join city c ON a.city_id = c.city_id
left join country co ON c.country_id = co.country_id
left join rental r ON s.staff_id = r.staff_id
left join pagamentos_por_staff p ON s.staff_id = p.staff_id
group by
    s.staff_id,
    s.first_name,
    s.last_name,
    c.city,
    co.country,
    p.valor_total_arrecadado;

select * from v_staff_performance;

-- QUESTÃO 2:
create materialized VIEW mv_category_total_sales AS
select
    c.category_id,
    c.name as categoria,
    COALESCE(SUM(p.amount), 0.00) as total_receita
from category c
left join film_category fc on c.category_id = fc.category_id
left join film f on fc.film_id = f.film_id
left join inventory i on f.film_id = i.film_id
left join rental r on i.inventory_id = r.inventory_id
left join payment p on r.rental_id = p.rental_id
group by
    c.category_id,
    c.name;

create unique INDEX idx_mv_category_id on mv_category_total_sales(category_id);
REFRESH MATERIALIZED VIEW concurrently mv_category_total_sales;

select * from mv_category_total_sales ORDER BY total_receita DESC;

-- QUESTÃO 3
create INDEX idx_rental_pendentes
on rental(rental_date)
where return_date is null; 

explain analyze
select
    rental_id,
    rental_date,
    customer_id,
    inventory_id,
    staff_id
from rental
where return_date is null;


-- QUESTÃO 04
CREATE INDEX idx_film_description_btree
on film (description)
where description like 'act%';

explain analyze
select
    film_id,
    title,
    description
from film
where description like '%act%';


CREATE INDEX idx_film_description_gin
on film 
using gin(to_tsvector('english',description));

explain analyze
select
    film_id,
    title, 
    description
from film
where to_tsvector('english',description) @@ to_tsquery('english','documentary');


--QUESTÃO 5
CREATE INDEX idx_customer_payment_date
on payment(customer_id, payment_date DESC);


-- QUESTÃO 6 : Expression Index
CREATE INDEX idx_customer_email
on customer (lower(email));

explain analyze
select
    customer_id,
    first_name,
    last_name,
    email
from customer
where lower(email) = lower('MARY.smith@sakilacustomer.org');


-- QUESTÃO 07
create or replace function fn_rental_date_validation()
returns trigger as $$
begin

    if new.return_date is not null and new.return_date < new.rental_date then
        raise exception 'Erro de validação: A data de devolução (%) não pode ser anterior a data de locação (%).',
            new.return_date, new.rental_date;
    end if;
    return new;
end; 
$$ language plpgsql;

-- Trigger
create trigger trg_check_rental_dates
before insert or update on rental
for each row
execute function fn_rental_date_validation();

-- Teste de falha
INSERT INTO rental (rental_date, return_date, inventory_id, customer_id, staff_id)
VALUES (
    '2026-10-07 10:00:00', 
    '2026-10-06 08:00:00', 
    1, 
    1, 
    1
);

-- Teste Positivo
INSERT INTO rental (rental_date, return_date, inventory_id, customer_id, staff_id)
VALUES (
    '2026-10-07 10:00:00', 
    '2026-10-08 14:00:00', 
    1, 
    1, 
    1
);

--Teste positivo com NULL
INSERT INTO rental (rental_date, return_date, inventory_id, customer_id, staff_id)
VALUES (
    '2026-10-07 10:00:00', 
    NULL, 
    1, 
    1, 
    1
);

-- QUESTÃO 8

create table film_cost_audit(
    audit_id serial primary key,
    film_id int not null,
    old_cost numeric(5,2),
    new_cost numeric(5,2),
    changed_at timestamp default current_timestamp
    );

create or replace function fn_audit_film()
returns trigger as $$
begin
    insert into film_cost_audit(film_id, old_cost, new_cost, changed_at)
    values(old.film_id, old.replacement_cost, new.replacement_cost, now());
    return new;

end;
$$ language plpgsql;

create trigger tgr_audit_replacement_cost
after update on film           -- event
for each row 
when(old.replacement_cost is distinct from new.replacement_cost)  --condition
execute function fn_audit_film();        -- action

-- film teste 1
update film
set replacement_cost = 25.99
where film_id = 1;

-- teste 2
update film
set title = 'ACADEMY DINOSAUR REVISED'
where film_id = 1;

select * from film_cost_audit;

-- Questão 09

create or replace function fn_delete_condition()
returns trigger as $$
declare
    v_qtd_films int;
begin
    select COUNT(*) INTO v_qtd_films
    from film
    where language_id = OLD.language_id 
    or original_language_id = OLD.language_id;

    if v_qtd_films > 0 then
        raise exception 'Não é possível excluir o idioma "%" (ID%) pois existem % filmes viculados a ele.',
            old.name, old.language_id, v_qtd_films;
    end if;

    return old;

end;
$$ language plpgsql;

-- trigger
create or replace trigger trg_protect_condition
before delete on language
for each row
execute function fn_delete_condition();

-- teste
delete from language
where language_id = 1;

