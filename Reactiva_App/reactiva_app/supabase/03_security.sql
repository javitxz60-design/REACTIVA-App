-- Reactiva App · 03 · Seguridad (RLS), auditoría, tiempo real y Storage

do $$
declare t text;
begin
  foreach t in array array['app_members','app_settings','payment_methods','services',
    'product_categories','products','expense_categories','service_transactions',
    'service_transaction_items','sales','sale_items','sale_returns','sale_return_items',
    'expenses','inventory_purchases','inventory_purchase_items','inventory_movements',
    'financial_transactions','audit_log']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    if t <> 'app_members' then
      execute format('grant select on public.%I to authenticated', t);
      execute format('create policy members_read on public.%I for select to authenticated using (public.is_member())', t);
    end if;
  end loop;
  -- Solo los catálogos se editan directamente. Nada se borra.
  foreach t in array array['app_settings','payment_methods','services','product_categories','expense_categories']
  loop
    execute format('grant insert, update on public.%I to authenticated', t);
    execute format('create policy members_insert on public.%I for insert to authenticated with check (public.is_member())', t);
    execute format('create policy members_update on public.%I for update to authenticated using (public.is_member()) with check (public.is_member())', t);
  end loop;
end $$;

create or replace function audit_change() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into audit_log (entity, entity_id, action, detail, user_id)
  values (tg_table_name, new.id::text, 'update',
    jsonb_build_object('before', to_jsonb(old), 'after', to_jsonb(new)), auth.uid());
  return new;
end $$;

do $$
declare t text;
begin
  foreach t in array array['app_settings','payment_methods','services','product_categories','expense_categories','products']
  loop
    execute format('create trigger audit_%s after update on public.%I for each row execute function audit_change()', t, t);
  end loop;
end $$;

-- Funciones: nadie anónimo, y las internas no se llaman desde fuera
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function is_member(), register_service, register_sale, void_service, void_sale,
  return_sale, register_expense, void_expense, correct_expense, register_purchase, void_purchase,
  adjust_stock, save_product, service_breakdown, product_breakdown, monthly_summary
  to authenticated;

do $$
declare t text;
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    foreach t in array array['financial_transactions','products','services','payment_methods',
      'product_categories','expense_categories','app_settings']
    loop execute format('alter publication supabase_realtime add table public.%I', t); end loop;
  end if;
end $$;
