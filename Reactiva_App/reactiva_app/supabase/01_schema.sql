-- Reactiva App · 01 · Tablas, índices y datos iniciales (ejecutar una sola vez)

create table app_members (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table app_settings (
  id boolean primary key default true check (id),
  clinic_name text not null default 'Reactiva',
  tax_id text not null default '',
  address text not null default '',
  phone text not null default '',
  email text not null default '',
  report_footer text not null default ''
);

create table payment_methods (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (length(trim(name)) > 0),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table services (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (length(trim(name)) > 0),
  default_price numeric(12,2) not null default 0 check (default_price >= 0),
  description text not null default '',
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table product_categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (length(trim(name)) > 0),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table products (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) > 0),
  category_id uuid references product_categories(id),
  description text not null default '',
  cost numeric(14,4) not null default 0 check (cost >= 0),   -- costo promedio ponderado
  price numeric(12,2) not null default 0 check (price >= 0),
  stock integer not null default 0 check (stock >= 0),
  min_stock integer not null default 0 check (min_stock >= 0),
  image_path text,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table expense_categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (length(trim(name)) > 0),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table service_transactions (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique,
  patient_name text not null default '',
  occurred_at timestamptz not null,
  payment_method_id uuid not null references payment_methods(id),
  subtotal numeric(12,2) not null check (subtotal >= 0),
  discount numeric(12,2) not null default 0 check (discount >= 0),
  total numeric(12,2) not null check (total >= 0),
  notes text not null default '',
  status text not null default 'active' check (status in ('active','voided')),
  created_at timestamptz not null default now()
);

create table service_transaction_items (
  id uuid primary key default gen_random_uuid(),
  transaction_id uuid not null references service_transactions(id),
  service_id uuid not null references services(id),
  service_name text not null,
  quantity integer not null check (quantity > 0),
  unit_price numeric(12,2) not null check (unit_price >= 0),
  line_total numeric(12,2) not null check (line_total >= 0)  -- ya con la parte del descuento
);

create table sales (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique,
  occurred_at timestamptz not null,
  payment_method_id uuid not null references payment_methods(id),
  subtotal numeric(12,2) not null check (subtotal >= 0),
  discount numeric(12,2) not null default 0 check (discount >= 0),
  total numeric(12,2) not null check (total >= 0),
  cost_total numeric(12,2) not null check (cost_total >= 0),
  notes text not null default '',
  status text not null default 'active'
    check (status in ('active','voided','partially_returned','returned')),
  created_at timestamptz not null default now()
);

create table sale_items (
  id uuid primary key default gen_random_uuid(),
  sale_id uuid not null references sales(id),
  product_id uuid not null references products(id),
  product_name text not null,
  quantity integer not null check (quantity > 0),
  unit_price numeric(12,2) not null check (unit_price >= 0),
  unit_cost numeric(14,4) not null check (unit_cost >= 0),   -- costo histórico
  line_total numeric(12,2) not null check (line_total >= 0),
  line_cost numeric(12,2) not null check (line_cost >= 0),
  returned_qty integer not null default 0 check (returned_qty >= 0),
  refunded numeric(12,2) not null default 0,
  returned_cost numeric(12,2) not null default 0,
  check (returned_qty <= quantity)
);

create table sale_returns (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique,
  sale_id uuid not null references sales(id),
  occurred_at timestamptz not null default now(),
  payment_method_id uuid not null references payment_methods(id),
  refund_total numeric(12,2) not null,
  cost_total numeric(12,2) not null,
  reason text not null
);

create table sale_return_items (
  id uuid primary key default gen_random_uuid(),
  return_id uuid not null references sale_returns(id),
  sale_item_id uuid not null references sale_items(id),
  quantity integer not null check (quantity > 0),
  refund numeric(12,2) not null,
  cost numeric(12,2) not null
);

create table expenses (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique,
  concept text not null check (length(trim(concept)) > 0),
  category_id uuid not null references expense_categories(id),
  amount numeric(12,2) not null check (amount > 0),
  occurred_at timestamptz not null,
  payment_method_id uuid not null references payment_methods(id),
  description text not null default '',
  receipt_path text,
  status text not null default 'active' check (status in ('active','voided')),
  replaces_id uuid references expenses(id),
  created_at timestamptz not null default now()
);

create table inventory_purchases (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique,
  occurred_at timestamptz not null,
  payment_method_id uuid not null references payment_methods(id),
  supplier text not null default '',
  total numeric(12,2) not null check (total >= 0),
  notes text not null default '',
  status text not null default 'active' check (status in ('active','voided')),
  created_at timestamptz not null default now()
);

create table inventory_purchase_items (
  id uuid primary key default gen_random_uuid(),
  purchase_id uuid not null references inventory_purchases(id),
  product_id uuid not null references products(id),
  product_name text not null,
  quantity integer not null check (quantity > 0),
  unit_cost numeric(14,4) not null check (unit_cost >= 0),
  line_total numeric(12,2) not null
);

create table inventory_movements (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references products(id),
  type text not null check (type in
    ('initial','purchase','purchase_void','sale','sale_void','return','adjustment')),
  quantity integer not null,
  stock_after integer not null check (stock_after >= 0),
  unit_cost numeric(14,4) not null default 0,
  reference_id uuid,
  note text not null default '',
  created_at timestamptz not null default now()
);

-- Libro único: alimenta Inicio, Wallet y reportes. Nunca se edita ni se borra.
create table financial_transactions (
  id uuid primary key default gen_random_uuid(),
  occurred_at timestamptz not null,
  kind text not null check (kind in ('service','sale','expense','purchase','return','adjustment')),
  is_reversal boolean not null default false,
  source_id uuid not null,
  description text not null,
  category text not null,
  payment_method text not null default '',
  amount numeric(12,2) not null,                 -- importe que se muestra
  service_income numeric(12,2) not null default 0,
  sales_income numeric(12,2) not null default 0,
  cogs numeric(12,2) not null default 0,         -- costo de productos vendidos
  operating_expense numeric(12,2) not null default 0,
  cash_flow numeric(12,2) not null default 0,    -- dinero que entra (+) o sale (-)
  units integer not null default 0,              -- consultas o productos
  operations integer not null default 0,         -- +1 operación, -1 anulación
  created_at timestamptz not null default now()
);

create table audit_log (
  id uuid primary key default gen_random_uuid(),
  entity text not null,
  entity_id text not null,
  action text not null,
  detail jsonb not null default '{}',
  user_id uuid,
  created_at timestamptz not null default now()
);

create index on financial_transactions (occurred_at desc);
create index on financial_transactions (source_id);
create index on service_transactions (occurred_at);
create index on service_transaction_items (transaction_id);
create index on sales (occurred_at);
create index on sale_items (sale_id);
create index on sale_returns (sale_id);
create index on sale_return_items (return_id);
create index on expenses (occurred_at);
create index on inventory_purchase_items (purchase_id);
create index on inventory_movements (product_id, created_at desc);
create index on products (active, name);

insert into app_settings default values;
insert into payment_methods (name) values
  ('Efectivo'), ('Transferencia bancaria'), ('Tarjeta'), ('Otros');
insert into services (name) values
  ('Terapia física'), ('Quiropraxia'), ('Rehabilitación física'),
  ('Curaciones de heridas'), ('Inyectología'), ('Otros servicios');
insert into product_categories (name) values
  ('Rodilleras'), ('Colágeno'), ('Vendas'), ('Cartílago'), ('Otros productos');
-- "Compra de mercadería" NO es categoría de gasto: se registra como compra de inventario.
insert into expense_categories (name) values
  ('Arriendo'), ('Agua'), ('Electricidad'), ('Internet'), ('Materiales médicos'),
  ('Equipamiento'), ('Mantenimiento'), ('Sueldos'), ('Transporte'), ('Otros');
