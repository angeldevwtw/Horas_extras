-- Un jefe creado por error se elimina; uno con historia solo se desactiva.
select prueba.reloj('2026-11-30 08:00');

select prueba.como_postgres();
select privado.cambiar_clave_descarga('clave-de-prueba-admin');
insert into auth.users (id, email, email_confirmed_at) values
  ('10000000-0000-0000-0000-000000000001', 'ana@prueba.co', now()),
  ('10000000-0000-0000-0000-000000000003', 'caro@prueba.co', now()),
  ('10000000-0000-0000-0000-000000000004', 'error@prueba.co', now());
insert into public.jefes (id, nombre, correo, rol, director_id) values
  ('20000000-0000-0000-0000-000000000001', 'Ana Directora', 'ana@prueba.co', 'director', null),
  ('20000000-0000-0000-0000-000000000002', 'Beto Director', 'beto@prueba.co', 'director', null),
  ('20000000-0000-0000-0000-000000000003', 'Caro Coordinadora', 'caro@prueba.co', 'coordinador',
   '20000000-0000-0000-0000-000000000001'),
  ('20000000-0000-0000-0000-000000000004', 'Creado por error', 'error@prueba.co', 'coordinador',
   '20000000-0000-0000-0000-000000000001'),
  ('20000000-0000-0000-0000-000000000005', 'Otro error', 'otro@prueba.co', 'coordinador',
   '20000000-0000-0000-0000-000000000001'),
  ('20000000-0000-0000-0000-000000000006', 'De Beto', 'debeto@prueba.co', 'coordinador',
   '20000000-0000-0000-0000-000000000002');

select prueba.anonimo();
select public.registrar_horas('2201', 'Colega 2201', 'Cargo', 68, 'Banco', '2026-11-03', '17:00', '18:00',
  'Motivo', null, '20000000-0000-0000-0000-000000000003', null);

select prueba.como_cuenta('10000000-0000-0000-0000-000000000001');
select prueba.ok('La lista del director dice quién se puede eliminar',
  (select bool_and((c ->> 'eliminable')::boolean = (c ->> 'nombre' <> 'Caro Coordinadora'))
   from jsonb_array_elements(public.mis_coordinadores()) c));
select prueba.ok('El director elimina a un coordinador sin registros',
  (select public.eliminar_coordinador('20000000-0000-0000-0000-000000000004') ->> 'ok' = 'true'));
select prueba.ok('Ya no sale en su lista',
  (select not exists (select 1 from jsonb_array_elements(public.mis_coordinadores()) c
                      where c ->> 'nombre' = 'Creado por error')));
select prueba.ok('No elimina a uno con registros',
  (select public.eliminar_coordinador('20000000-0000-0000-0000-000000000003') ->> 'mensaje'
     like '%ya tiene registros%'));
select prueba.debe_fallar('Ni a uno de otro director',
  $$select public.eliminar_coordinador('20000000-0000-0000-0000-000000000006')$$, 'HE_SIN_PERMISO');

select prueba.como_cuenta('10000000-0000-0000-0000-000000000003');
select prueba.debe_fallar('Un coordinador no elimina a nadie',
  $$select public.eliminar_coordinador('20000000-0000-0000-0000-000000000005')$$, 'HE_SIN_PERMISO');

select prueba.anonimo();
select prueba.ok('Sin la clave no se elimina desde la administración',
  (select public.eliminar_jefe_admin('otra-clave', '20000000-0000-0000-0000-000000000005') ->> 'ok'
     is distinct from 'true'));
select prueba.ok('Un director con coordinadores no se elimina',
  (select public.eliminar_jefe_admin('clave-de-prueba-admin', '20000000-0000-0000-0000-000000000002')
     ->> 'mensaje' like '%tiene coordinadores%'));
select prueba.ok('El super admin elimina a un coordinador sin registros',
  (select public.eliminar_jefe_admin('clave-de-prueba-admin', '20000000-0000-0000-0000-000000000006')
     ->> 'ok' = 'true'));
select prueba.ok('Y luego a su director, que quedó sin coordinadores',
  (select public.eliminar_jefe_admin('clave-de-prueba-admin', '20000000-0000-0000-0000-000000000002')
     ->> 'ok' = 'true'));
select prueba.ok('La lista de la administración ya no los trae',
  (select not exists (select 1 from jsonb_array_elements(public.jefes_admin('clave-de-prueba-admin') -> 'jefes') j
                      where j ->> 'nombre' in ('Beto Director', 'De Beto', 'Creado por error'))));

select prueba.como_postgres();
select prueba.ok('La cuenta del eliminado se borra y las demás quedan',
  (select not exists (select 1 from auth.users where email = 'error@prueba.co')
      and exists (select 1 from auth.users where email = 'caro@prueba.co')));
