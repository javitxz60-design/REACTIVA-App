-- Pruebas contables y de seguridad (solo PostgreSQL local, después de stub + 01..03)
\set ON_ERROR_STOP on
insert into auth.users values ('11111111-1111-1111-1111-111111111111','equipo@reactiva.app');
insert into auth.users values ('22222222-2222-2222-2222-222222222222','intruso@x.com');
insert into app_members values ('11111111-1111-1111-1111-111111111111');
set role authenticated;
set test.uid = '11111111-1111-1111-1111-111111111111';

create or replace function pg_temp.check_eq(label text, got numeric, want numeric) returns void
language plpgsql as $$ begin
  if got is distinct from want then raise exception 'FALLA %: % <> %', label, got, want; end if;
  raise notice 'OK %', label;
end $$;
create or replace function pg_temp.must_fail(label text, q text) returns void
language plpgsql as $$ begin
  begin execute q; exception when others then raise notice 'OK % (%)', label, sqlerrm; return; end;
  raise exception 'FALLA %: se permitió', label;
end $$;
create or replace function pg_temp.net() returns numeric language sql as
  $$ select coalesce(sum(service_income+sales_income-cogs-operating_expense),0) from financial_transactions $$;
create or replace function pg_temp.cash() returns numeric language sql as
  $$ select coalesce(sum(cash_flow),0) from financial_transactions $$;

do $$
declare
  m uuid; svc uuid; cat uuid; p uuid := gen_random_uuid(); s uuid; s2 uuid; e uuid; c uuid;
  item uuid; req uuid := gen_random_uuid(); d uuid := gen_random_uuid(); t uuid;
begin
  select id into m from payment_methods where name='Efectivo';
  select id into svc from services where name='Quiropraxia';
  select id into cat from expense_categories where name='Agua';
  perform save_product(p,'Rodillera',null,'',4,10,0,2,null,true);

  c := register_purchase(gen_random_uuid(), now(), m, 'Prov', '', jsonb_build_array(
        jsonb_build_object('product_id',p,'quantity',10,'unit_cost',4)));
  perform pg_temp.check_eq('compra no reduce ganancia', pg_temp.net(), 0);
  perform pg_temp.check_eq('compra sí reduce caja', pg_temp.cash(), -40);

  s := register_sale(req, now(), m, 1.00, '', jsonb_build_array(
        jsonb_build_object('product_id',p,'quantity',3)), 29);
  s2 := register_sale(req, now(), m, 1.00, '', jsonb_build_array(
        jsonb_build_object('product_id',p,'quantity',3)), 29);
  perform pg_temp.check_eq('reintento no duplica', (select count(*) from sales), 1);
  perform pg_temp.check_eq('stock tras venta', (select stock from products where id=p), 7);
  perform pg_temp.check_eq('ganancia = venta - costo', pg_temp.net(), 17);
  perform pg_temp.must_fail('sin sobreventa', format(
    'select register_sale(gen_random_uuid(), now(), %L, 0, %L, %L::jsonb)', m, '',
    jsonb_build_array(jsonb_build_object('product_id',p,'quantity',8))));

  -- cambia el costo: la venta conserva el histórico
  perform register_purchase(gen_random_uuid(), now(), m, '', '', jsonb_build_array(
        jsonb_build_object('product_id',p,'quantity',7,'unit_cost',6)));
  perform pg_temp.check_eq('costo promedio', (select cost from products where id=p), 5);
  perform pg_temp.check_eq('costo histórico', (select unit_cost from sale_items where sale_id=s), 4);

  select id into item from sale_items where sale_id=s;
  perform return_sale(gen_random_uuid(), s, m, 'Talla', jsonb_build_array(
        jsonb_build_object('sale_item_id',item,'quantity',1)));
  perform pg_temp.check_eq('devolución parcial', (select refunded from sale_items where id=item), 9.67);
  perform pg_temp.must_fail('no anular con devolución', format('select void_sale(%L,%L)', s, 'x'));
  perform return_sale(gen_random_uuid(), s, m, 'Talla', jsonb_build_array(
        jsonb_build_object('sale_item_id',item,'quantity',2)));
  perform pg_temp.check_eq('devolución total exacta', pg_temp.net(), 0);
  perform pg_temp.check_eq('stock restaurado', (select stock from products where id=p), 17);

  t := register_service(gen_random_uuid(), now(), m, 'Ana', 5, '', jsonb_build_array(
        jsonb_build_object('service_id',svc,'quantity',1,'unit_price',25),
        jsonb_build_object('service_id',svc,'quantity',2,'unit_price',10)));
  perform pg_temp.check_eq('consulta con descuento', pg_temp.net(), 40);
  perform pg_temp.check_eq('líneas suman el total',
    (select sum(line_total) from service_transaction_items where transaction_id=t), 40);

  e := register_expense(gen_random_uuid(), now(), m, cat, 'Agua', 12.50, '', null);
  e := correct_expense(e, gen_random_uuid(), now(), m, cat, 'Agua', 15, '', null);
  perform pg_temp.check_eq('gasto corregido', pg_temp.net(), 25);
  perform void_expense(e, 'duplicado');
  perform pg_temp.check_eq('gasto anulado', pg_temp.net(), 40);
  perform pg_temp.must_fail('no anular dos veces', format('select void_expense(%L,%L)', e, 'x'));

  perform adjust_stock(d, p, -2, 'Dañados', true);
  perform adjust_stock(d, p, -2, 'Dañados', true);
  perform pg_temp.check_eq('merma una sola vez', (select stock from products where id=p), 15);
  perform pg_temp.check_eq('merma reduce ganancia', pg_temp.net(),
    40 - round(2 * (select cost from products where id=p), 2));

  perform void_service(t, 'error');
  perform void_purchase(c, 'error');
  perform pg_temp.check_eq('stock tras anular compra', (select stock from products where id=p), 5);
  s := register_sale(gen_random_uuid(), now(), m, 0, '', jsonb_build_array(
        jsonb_build_object('product_id',p,'quantity',5)));
  perform void_sale(s, 'error');
  perform pg_temp.check_eq('anular venta restaura stock', (select stock from products where id=p), 5);

  perform pg_temp.must_fail('no borrar el libro', 'delete from financial_transactions');
  perform pg_temp.must_fail('no editar stock directo', 'update products set stock = 999');
  perform pg_temp.must_fail('función interna cerrada', format('select _reverse(%L,%L)', t, 'x'));
end $$;

select count(*) from monthly_summary(now() - interval '1 year');
select * from product_breakdown(now() - interval '1 day', now() + interval '1 day');

set test.uid = '22222222-2222-2222-2222-222222222222';
select pg_temp.check_eq('intruso no ve datos', (select count(*) from financial_transactions), 0);
select pg_temp.must_fail('intruso no registra',
  $q$select adjust_stock(gen_random_uuid(), gen_random_uuid(), 1, 'x', false)$q$);
reset role;
set role anon;
select pg_temp.must_fail('anónimo sin acceso', 'select * from products');
