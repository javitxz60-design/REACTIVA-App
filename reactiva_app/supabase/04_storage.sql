-- Reactiva App · 04 · Imágenes y comprobantes (buckets privados)
insert into storage.buckets (id, name, public) values
  ('product-images','product-images', false), ('receipts','receipts', false)
on conflict (id) do nothing;

create policy reactiva_read on storage.objects for select to authenticated
  using (bucket_id in ('product-images','receipts') and public.is_member());
create policy reactiva_upload on storage.objects for insert to authenticated
  with check (bucket_id in ('product-images','receipts') and public.is_member());
