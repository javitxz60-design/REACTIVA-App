-- Reactiva App · 02 · Operaciones atómicas. Se puede volver a ejecutar.

create or replace function is_member() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from app_members where user_id = auth.uid())
$$;

create or replace function _guard(p_request uuid default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_member() then raise exception 'Este usuario no está autorizado'; end if;
  -- serializa reintentos del mismo registro para que no se duplique
  if p_request is not null then
    perform pg_advisory_xact_lock(hashtext(p_request::text));
  end if;
end $$;

create or replace function _method(p_id uuid) returns text
language plpgsql security definer set search_path = public as $$
declare v text;
begin
  select name into v from payment_methods where id = p_id;
  if v is null then raise exception 'Selecciona un método de pago'; end if;
  return v;
end $$;

create or replace function _check_date(p_at timestamptz) returns void
language plpgsql as $$
begin
  if p_at is null or p_at > now() + interval '1 day' then
    raise exception 'La fecha no puede ser futura';
  end if;
end $$;

create or replace function _audit(p_entity text, p_id text, p_action text, p_detail jsonb default '{}')
returns void language sql security definer set search_path = public as $$
  insert into audit_log (entity, entity_id, action, detail, user_id)
  values (p_entity, p_id, p_action, p_detail, auth.uid())
$$;

-- Inserta la contrapartida de una operación, con la fecha original,
-- para que el período donde ocurrió el error quede corregido.
create or replace function _reverse(p_source uuid, p_reason text) returns void
language sql security definer set search_path = public as $$
  insert into financial_transactions (occurred_at, kind, is_reversal, source_id, description,
    category, payment_method, amount, service_income, sales_income, cogs, operating_expense,
    cash_flow, units, operations)
  select occurred_at, kind, true, source_id, 'ANULACIÓN: ' || description || ' (' || p_reason || ')',
    category, payment_method, -amount, -service_income, -sales_income, -cogs, -operating_expense,
    -cash_flow, -units, -operations
  from financial_transactions where source_id = p_source and not is_reversal
$$;

-- CONSULTAS. p_items: [{"service_id":..,"quantity":1,"unit_price":20.00}]
create or replace function register_service(
  p_request uuid, p_at timestamptz, p_method uuid, p_patient text,
  p_discount numeric, p_notes text, p_items jsonb
) returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid; v_method text; v_sub numeric(12,2) := 0; v_left numeric(12,2);
  v_units int := 0; v_names text := ''; r record; v_line numeric(12,2); v_share numeric(12,2);
  v_count int; v_i int := 0;
begin
  perform _guard(p_request);
  select id into v_id from service_transactions where request_id = p_request;
  if found then return v_id; end if;
  perform _check_date(p_at);
  v_method := _method(p_method);
  p_discount := round(coalesce(p_discount, 0), 2);
  v_count := coalesce(jsonb_array_length(p_items), 0);
  if v_count = 0 then raise exception 'Agrega al menos un servicio'; end if;

  for r in select * from jsonb_to_recordset(p_items)
           as x(service_id uuid, quantity int, unit_price numeric) loop
    if r.quantity is null or r.quantity <= 0 or r.unit_price is null or r.unit_price < 0 then
      raise exception 'Cantidad o precio no válido';
    end if;
    v_sub := v_sub + round(r.quantity * r.unit_price, 2);
    v_units := v_units + r.quantity;
  end loop;
  if p_discount < 0 or p_discount > v_sub then raise exception 'Descuento no válido'; end if;

  insert into service_transactions (request_id, patient_name, occurred_at, payment_method_id,
    subtotal, discount, total, notes)
  values (p_request, trim(coalesce(p_patient,'')), p_at, p_method, v_sub, p_discount,
    v_sub - p_discount, coalesce(p_notes,''))
  returning id into v_id;

  v_left := p_discount;
  for r in select x.*, s.name from jsonb_to_recordset(p_items)
           as x(service_id uuid, quantity int, unit_price numeric)
           left join services s on s.id = x.service_id loop
    v_i := v_i + 1;
    if r.name is null then raise exception 'Servicio no encontrado'; end if;
    v_line := round(r.quantity * r.unit_price, 2);
    v_share := case when v_i = v_count then v_left
                    when v_sub = 0 then 0
                    else least(v_left, round(p_discount * v_line / v_sub, 2)) end;
    v_left := v_left - v_share;
    insert into service_transaction_items (transaction_id, service_id, service_name, quantity, unit_price, line_total)
    values (v_id, r.service_id, r.name, r.quantity, r.unit_price, greatest(v_line - v_share, 0));
    v_names := v_names || case when v_names = '' then '' else ', ' end || r.name;
  end loop;

  insert into financial_transactions (occurred_at, kind, source_id, description, category,
    payment_method, amount, service_income, cash_flow, units, operations)
  values (p_at, 'service', v_id,
    v_names || case when trim(coalesce(p_patient,'')) = '' then '' else ' · ' || trim(p_patient) end,
    'Consultas', v_method, v_sub - p_discount, v_sub - p_discount, v_sub - p_discount, v_units, 1);
  return v_id;
end $$;

-- VENTAS. p_items: [{"product_id":..,"quantity":2}] (precio y costo salen de la base)
create or replace function register_sale(
  p_request uuid, p_at timestamptz, p_method uuid, p_discount numeric,
  p_notes text, p_items jsonb, p_expected_total numeric default null
) returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid; v_method text; v_sub numeric(12,2) := 0; v_cost numeric(12,2) := 0;
  v_left numeric(12,2); v_share numeric(12,2); v_line numeric(12,2); v_units int := 0;
  v_names text := ''; p products%rowtype; r record; v_count int; v_i int := 0;
begin
  perform _guard(p_request);
  select id into v_id from sales where request_id = p_request;
  if found then return v_id; end if;
  perform _check_date(p_at);
  v_method := _method(p_method);
  p_discount := round(coalesce(p_discount, 0), 2);

  -- bloquea los productos siempre en el mismo orden (evita sobreventa e interbloqueos)
  perform 1 from products where id in
    (select (e->>'product_id')::uuid from jsonb_array_elements(p_items) e)
    order by id for update;

  create temp table _cart on commit drop as
    select product_id, sum(quantity)::int as quantity, bool_or(coalesce(quantity,0) <= 0) as bad
    from jsonb_to_recordset(p_items) as x(product_id uuid, quantity int) group by product_id;
  select count(*) into v_count from _cart;
  if v_count = 0 then raise exception 'El carrito está vacío'; end if;

  for r in select * from _cart order by product_id loop
    select * into p from products where id = r.product_id;
    if not found or not p.active then raise exception 'Producto no disponible'; end if;
    if r.bad then raise exception 'Cantidad no válida'; end if;
    if r.quantity > p.stock then
      raise exception 'Stock insuficiente de %: quedan %', p.name, p.stock;
    end if;
    v_sub := v_sub + p.price * r.quantity;
    v_cost := v_cost + round(p.cost * r.quantity, 2);
    v_units := v_units + r.quantity;
  end loop;
  if p_discount < 0 or p_discount > v_sub then raise exception 'Descuento no válido'; end if;
  if p_expected_total is not null and p_expected_total <> v_sub - p_discount then
    raise exception 'Los precios cambiaron. Revisa el carrito antes de confirmar';
  end if;

  insert into sales (request_id, occurred_at, payment_method_id, subtotal, discount, total, cost_total, notes)
  values (p_request, p_at, p_method, v_sub, p_discount, v_sub - p_discount, v_cost, coalesce(p_notes,''))
  returning id into v_id;

  v_left := p_discount;
  for r in select * from _cart order by product_id loop
    v_i := v_i + 1;
    select * into p from products where id = r.product_id;
    v_line := p.price * r.quantity;
    v_share := case when v_i = v_count then v_left
                    when v_sub = 0 then 0
                    else least(v_left, round(p_discount * v_line / v_sub, 2)) end;
    v_left := v_left - v_share;
    insert into sale_items (sale_id, product_id, product_name, quantity, unit_price, unit_cost, line_total, line_cost)
    values (v_id, p.id, p.name, r.quantity, p.price, p.cost, greatest(v_line - v_share, 0),
      round(p.cost * r.quantity, 2));
    update products set stock = stock - r.quantity where id = p.id;
    insert into inventory_movements (product_id, type, quantity, stock_after, unit_cost, reference_id)
    values (p.id, 'sale', -r.quantity, p.stock - r.quantity, p.cost, v_id);
    v_names := v_names || case when v_names = '' then '' else ', ' end || r.quantity || ' × ' || p.name;
  end loop;
  drop table _cart;

  insert into financial_transactions (occurred_at, kind, source_id, description, category,
    payment_method, amount, sales_income, cogs, cash_flow, units, operations)
  values (p_at, 'sale', v_id, v_names, 'Productos', v_method, v_sub - p_discount,
    v_sub - p_discount, v_cost, v_sub - p_discount, v_units, 1);
  return v_id;
end $$;

create or replace function void_service(p_id uuid, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform _guard();
  if trim(coalesce(p_reason,'')) = '' then raise exception 'Indica el motivo'; end if;
  update service_transactions set status = 'voided' where id = p_id and status = 'active';
  if not found then raise exception 'Esta consulta ya fue anulada'; end if;
  perform _reverse(p_id, trim(p_reason));
  perform _audit('service_transactions', p_id::text, 'void', jsonb_build_object('reason', p_reason));
end $$;

create or replace function void_sale(p_id uuid, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
declare r record; v_stock int;
begin
  perform _guard();
  if trim(coalesce(p_reason,'')) = '' then raise exception 'Indica el motivo'; end if;
  update sales set status = 'voided' where id = p_id and status = 'active';
  if not found then
    raise exception 'Solo se anula una venta activa y sin devoluciones';
  end if;
  for r in select * from sale_items where sale_id = p_id order by product_id loop
    -- el producto vuelve con su costo histórico
    update products set
      cost = case when stock + r.quantity = 0 then cost
                  else (stock * cost + r.quantity * r.unit_cost) / (stock + r.quantity) end,
      stock = stock + r.quantity
    where id = r.product_id returning stock into v_stock;
    insert into inventory_movements (product_id, type, quantity, stock_after, unit_cost, reference_id, note)
    values (r.product_id, 'sale_void', r.quantity, v_stock, r.unit_cost, p_id, p_reason);
  end loop;
  perform _reverse(p_id, trim(p_reason));
  perform _audit('sales', p_id::text, 'void', jsonb_build_object('reason', p_reason));
end $$;

-- DEVOLUCIONES. p_items: [{"sale_item_id":..,"quantity":1}]
create or replace function return_sale(
  p_request uuid, p_sale uuid, p_method uuid, p_reason text, p_items jsonb
) returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid; v_method text; s sales%rowtype; i sale_items%rowtype; r record;
  v_ref numeric(12,2); v_cost numeric(12,2); v_tref numeric(12,2) := 0; v_tcost numeric(12,2) := 0;
  v_units int := 0; v_stock int; v_names text := '';
begin
  perform _guard(p_request);
  select id into v_id from sale_returns where request_id = p_request;
  if found then return v_id; end if;
  if trim(coalesce(p_reason,'')) = '' then raise exception 'Indica el motivo'; end if;
  v_method := _method(p_method);
  select * into s from sales where id = p_sale for update;
  if not found or s.status in ('voided','returned') then
    raise exception 'Esta venta no admite devoluciones';
  end if;
  insert into sale_returns (request_id, sale_id, payment_method_id, refund_total, cost_total, reason)
  values (p_request, p_sale, p_method, 0, 0, trim(p_reason)) returning id into v_id;

  for r in select sale_item_id, sum(quantity)::int as quantity
           from jsonb_to_recordset(p_items) as x(sale_item_id uuid, quantity int)
           group by sale_item_id loop
    select * into i from sale_items where id = r.sale_item_id and sale_id = p_sale for update;
    if not found or r.quantity <= 0 or r.quantity > i.quantity - i.returned_qty then
      raise exception 'Cantidad a devolver no válida';
    end if;
    if r.quantity = i.quantity - i.returned_qty then
      v_ref := i.line_total - i.refunded;           -- la última toma el saldo exacto
      v_cost := i.line_cost - i.returned_cost;
    else
      v_ref := round(i.line_total * r.quantity / i.quantity, 2);
      v_cost := round(i.line_cost * r.quantity / i.quantity, 2);
    end if;
    update sale_items set returned_qty = returned_qty + r.quantity,
      refunded = refunded + v_ref, returned_cost = returned_cost + v_cost where id = i.id;
    update products set
      cost = (stock * cost + r.quantity * i.unit_cost) / (stock + r.quantity),
      stock = stock + r.quantity
    where id = i.product_id returning stock into v_stock;
    insert into inventory_movements (product_id, type, quantity, stock_after, unit_cost, reference_id, note)
    values (i.product_id, 'return', r.quantity, v_stock, i.unit_cost, v_id, p_reason);
    insert into sale_return_items (return_id, sale_item_id, quantity, refund, cost)
    values (v_id, i.id, r.quantity, v_ref, v_cost);
    v_tref := v_tref + v_ref; v_tcost := v_tcost + v_cost; v_units := v_units + r.quantity;
    v_names := v_names || case when v_names = '' then '' else ', ' end || r.quantity || ' × ' || i.product_name;
  end loop;
  if v_units = 0 then raise exception 'Selecciona qué se devuelve'; end if;

  update sale_returns set refund_total = v_tref, cost_total = v_tcost where id = v_id;
  update sales set status = case when exists
      (select 1 from sale_items where sale_id = p_sale and returned_qty < quantity)
    then 'partially_returned' else 'returned' end where id = p_sale;
  insert into financial_transactions (occurred_at, kind, source_id, description, category,
    payment_method, amount, sales_income, cogs, cash_flow, units)
  values (now(), 'return', v_id, 'Devolución: ' || v_names, 'Productos', v_method,
    -v_tref, -v_tref, -v_tcost, -v_tref, -v_units);
  perform _audit('sales', p_sale::text, 'return', jsonb_build_object('reason', p_reason, 'refund', v_tref));
  return v_id;
end $$;

-- GASTOS
create or replace function register_expense(
  p_request uuid, p_at timestamptz, p_method uuid, p_category uuid,
  p_concept text, p_amount numeric, p_description text, p_receipt text,
  p_replaces uuid default null
) returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_method text; v_cat text;
begin
  perform _guard(p_request);
  select id into v_id from expenses where request_id = p_request;
  if found then return v_id; end if;
  perform _check_date(p_at);
  v_method := _method(p_method);
  select name into v_cat from expense_categories where id = p_category;
  if v_cat is null then raise exception 'Selecciona una categoría'; end if;
  if lower(v_cat) like 'compra de mercader%' then
    raise exception 'La mercadería se registra como compra de inventario';
  end if;
  p_amount := round(p_amount, 2);
  if p_amount is null or p_amount <= 0 then raise exception 'El valor debe ser mayor que cero'; end if;
  insert into expenses (request_id, concept, category_id, amount, occurred_at, payment_method_id,
    description, receipt_path, replaces_id)
  values (p_request, trim(p_concept), p_category, p_amount, p_at, p_method,
    coalesce(p_description,''), p_receipt, p_replaces)
  returning id into v_id;
  insert into financial_transactions (occurred_at, kind, source_id, description, category,
    payment_method, amount, operating_expense, cash_flow, operations)
  values (p_at, 'expense', v_id, trim(p_concept), v_cat, v_method, p_amount, p_amount, -p_amount, 1);
  return v_id;
end $$;

create or replace function void_expense(p_id uuid, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform _guard();
  if trim(coalesce(p_reason,'')) = '' then raise exception 'Indica el motivo'; end if;
  update expenses set status = 'voided' where id = p_id and status = 'active';
  if not found then raise exception 'Este gasto ya fue anulado'; end if;
  perform _reverse(p_id, trim(p_reason));
  perform _audit('expenses', p_id::text, 'void', jsonb_build_object('reason', p_reason));
end $$;

-- Editar = anular y volver a registrar, en una sola transacción
create or replace function correct_expense(
  p_id uuid, p_request uuid, p_at timestamptz, p_method uuid, p_category uuid,
  p_concept text, p_amount numeric, p_description text, p_receipt text
) returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  perform _guard(p_request);
  select id into v_id from expenses where request_id = p_request;
  if found then return v_id; end if;
  perform void_expense(p_id, 'Corrección');
  return register_expense(p_request, p_at, p_method, p_category, p_concept, p_amount,
    p_description, p_receipt, p_id);
end $$;

-- COMPRA DE MERCADERÍA. p_items: [{"product_id":..,"quantity":5,"unit_cost":3.50}]
create or replace function register_purchase(
  p_request uuid, p_at timestamptz, p_method uuid, p_supplier text, p_notes text, p_items jsonb
) returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_method text; v_total numeric(12,2) := 0; r record; p products%rowtype; v_names text := ''; v_units int := 0;
begin
  perform _guard(p_request);
  select id into v_id from inventory_purchases where request_id = p_request;
  if found then return v_id; end if;
  perform _check_date(p_at);
  v_method := _method(p_method);
  if coalesce(jsonb_array_length(p_items),0) = 0 then raise exception 'Agrega al menos un producto'; end if;
  insert into inventory_purchases (request_id, occurred_at, payment_method_id, supplier, total, notes)
  values (p_request, p_at, p_method, coalesce(p_supplier,''), 0, coalesce(p_notes,''))
  returning id into v_id;
  for r in select * from jsonb_to_recordset(p_items)
           as x(product_id uuid, quantity int, unit_cost numeric) order by product_id loop
    select * into p from products where id = r.product_id for update;
    if not found or r.quantity is null or r.quantity <= 0 or r.unit_cost is null or r.unit_cost < 0 then
      raise exception 'Producto, cantidad o costo no válido';
    end if;
    update products set
      cost = (p.stock * p.cost + r.quantity * r.unit_cost) / (p.stock + r.quantity),
      stock = p.stock + r.quantity
    where id = p.id;
    insert into inventory_purchase_items (purchase_id, product_id, product_name, quantity, unit_cost, line_total)
    values (v_id, p.id, p.name, r.quantity, r.unit_cost, round(r.quantity * r.unit_cost, 2));
    insert into inventory_movements (product_id, type, quantity, stock_after, unit_cost, reference_id)
    values (p.id, 'purchase', r.quantity, p.stock + r.quantity, r.unit_cost, v_id);
    v_total := v_total + round(r.quantity * r.unit_cost, 2);
    v_units := v_units + r.quantity;
    v_names := v_names || case when v_names = '' then '' else ', ' end || r.quantity || ' × ' || p.name;
  end loop;
  update inventory_purchases set total = v_total where id = v_id;
  -- sale dinero (cash_flow) pero NO es gasto: el costo se descuenta al vender
  insert into financial_transactions (occurred_at, kind, source_id, description, category,
    payment_method, amount, cash_flow, units, operations)
  values (p_at, 'purchase', v_id, 'Compra: ' || v_names, 'Compra de mercadería', v_method,
    v_total, -v_total, v_units, 1);
  return v_id;
end $$;

create or replace function void_purchase(p_id uuid, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
declare r record; p products%rowtype; v_value numeric;
begin
  perform _guard();
  if trim(coalesce(p_reason,'')) = '' then raise exception 'Indica el motivo'; end if;
  update inventory_purchases set status = 'voided' where id = p_id and status = 'active';
  if not found then raise exception 'Esta compra ya fue anulada'; end if;
  for r in select * from inventory_purchase_items where purchase_id = p_id order by product_id loop
    select * into p from products where id = r.product_id for update;
    if p.stock < r.quantity then
      raise exception 'No se puede anular: ya se vendieron unidades de %', p.name;
    end if;
    v_value := p.stock * p.cost - r.quantity * r.unit_cost;
    update products set stock = p.stock - r.quantity,
      cost = case when p.stock - r.quantity > 0 and v_value >= 0
                  then v_value / (p.stock - r.quantity) else p.cost end
    where id = p.id;
    insert into inventory_movements (product_id, type, quantity, stock_after, unit_cost, reference_id, note)
    values (p.id, 'purchase_void', -r.quantity, p.stock - r.quantity, r.unit_cost, p_id, p_reason);
  end loop;
  perform _reverse(p_id, trim(p_reason));
  perform _audit('inventory_purchases', p_id::text, 'void', jsonb_build_object('reason', p_reason));
end $$;

-- AJUSTES. p_is_loss = true (daño, vencimiento, pérdida) descuenta el costo de la ganancia.
-- false = corrección de conteo, sin efecto en la ganancia.
create or replace function adjust_stock(
  p_request uuid, p_product uuid, p_delta int, p_reason text, p_is_loss boolean
) returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid; p products%rowtype; v_value numeric(12,2);
begin
  perform _guard(p_request);
  select id into v_id from inventory_movements where reference_id = p_request and type = 'adjustment';
  if found then return v_id; end if;
  if trim(coalesce(p_reason,'')) = '' then raise exception 'Indica el motivo'; end if;
  select * into p from products where id = p_product for update;
  if not found or coalesce(p_delta,0) = 0 or p.stock + p_delta < 0 then
    raise exception 'Ajuste no válido';
  end if;
  if p_is_loss and p_delta > 0 then raise exception 'Una merma solo puede restar unidades'; end if;
  update products set stock = stock + p_delta where id = p.id;
  insert into inventory_movements (product_id, type, quantity, stock_after, unit_cost, reference_id, note)
  values (p.id, 'adjustment', p_delta, p.stock + p_delta, p.cost, p_request, trim(p_reason))
  returning id into v_id;
  v_value := round(abs(p_delta) * p.cost, 2);
  insert into financial_transactions (occurred_at, kind, source_id, description, category,
    amount, operating_expense, units)
  values (now(), 'adjustment', v_id,
    'Ajuste ' || case when p_delta > 0 then '+' else '' end || p_delta || ' ' || p.name || ' (' || trim(p_reason) || ')',
    case when p_is_loss then 'Merma de inventario' else 'Ajuste de inventario' end,
    v_value, case when p_is_loss then v_value else 0 end, p_delta);
  return v_id;
end $$;

-- PRODUCTOS. El stock solo se fija al crear; después cambia con compras, ventas y ajustes.
create or replace function save_product(
  p_id uuid, p_name text, p_category uuid, p_description text, p_cost numeric,
  p_price numeric, p_stock int, p_min_stock int, p_image text, p_active boolean
) returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid := p_id;
begin
  perform _guard(p_id);
  if exists (select 1 from products where id = p_id) then
    update products set name = trim(p_name), category_id = p_category,
      description = coalesce(p_description,''), cost = p_cost, price = round(p_price,2),
      min_stock = p_min_stock, image_path = p_image, active = p_active
    where id = p_id;
  else
    insert into products (id, name, category_id, description, cost, price, stock, min_stock, image_path, active)
    values (p_id, trim(p_name), p_category, coalesce(p_description,''), p_cost, round(p_price,2),
      p_stock, p_min_stock, p_image, p_active);
    if p_stock > 0 then
      insert into inventory_movements (product_id, type, quantity, stock_after, unit_cost, note)
      values (p_id, 'initial', p_stock, p_stock, p_cost, 'Existencia inicial');
    end if;
  end if;
  return v_id;
end $$;

-- Resúmenes para los gráficos
create or replace function service_breakdown(p_from timestamptz, p_to timestamptz)
returns table (name text, units bigint, total numeric)
language sql stable security invoker set search_path = public as $$
  select i.service_name, sum(i.quantity)::bigint, sum(i.line_total)
  from service_transaction_items i join service_transactions t on t.id = i.transaction_id
  where t.status = 'active' and t.occurred_at >= p_from and t.occurred_at < p_to
  group by 1 order by 3 desc
$$;

create or replace function product_breakdown(p_from timestamptz, p_to timestamptz)
returns table (name text, units bigint, total numeric)
language sql stable security invoker set search_path = public as $$
  select i.product_name, sum(i.quantity - i.returned_qty)::bigint, sum(i.line_total - i.refunded)
  from sale_items i join sales s on s.id = i.sale_id
  where s.status <> 'voided' and s.occurred_at >= p_from and s.occurred_at < p_to
  group by 1 having sum(i.quantity - i.returned_qty) > 0 order by 3 desc
$$;

create or replace function monthly_summary(p_from timestamptz)
returns table (month date, income numeric, expense numeric, profit numeric)
language sql stable security invoker set search_path = public as $$
  select date_trunc('month', occurred_at at time zone 'America/Guayaquil')::date,
    sum(service_income + sales_income), sum(operating_expense),
    sum(service_income + sales_income - cogs - operating_expense)
  from financial_transactions where occurred_at >= p_from group by 1 order by 1
$$;
