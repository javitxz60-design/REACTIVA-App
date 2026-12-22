-- Reactiva App · 05 · Autoriza la cuenta del consultorio.
-- Antes: Authentication > Users > Add user (marca "Auto Confirm User").
-- Cambia el correo si usaste otro.
insert into public.app_members (user_id)
select id from auth.users where email = 'equipo@reactiva.app'
on conflict do nothing;

select count(*) as cuentas_autorizadas from public.app_members;  -- debe ser 1
