-- El super admin ve los pendientes de todos los meses y los aprueba o los niega.
select prueba.reloj('2026-11-04 08:00');

select prueba.como_postgres();
select privado.cambiar_clave_descarga('clave-de-prueba-admin');
insert into auth.users (id, email, email_confirmed_at) values
  ('10000000-0000-0000-0000-000000000001', 'ana@prueba.co', now());
insert into public.jefes (id, nombre, correo, rol, director_id) values
  ('20000000-0000-0000-0000-000000000001', 'Ana Directora', 'ana@prueba.co', 'director', null);

create function prueba.pendiente(p_identificacion text, p_fecha date) returns text language sql as $$
  select codigo from public.registrar_horas(p_identificacion, 'Colega ' || p_identificacion, 'Cargo', 68,
    'Banco', p_fecha, '17:00', '18:00', 'Motivo', null, null, '20000000-0000-0000-0000-000000000001')
$$;

select prueba.anonimo();
select prueba.pendiente('2301', '2026-10-27');
select prueba.pendiente('2302', '2026-11-03');
select prueba.pendiente('2303', '2026-11-03');
select prueba.pendiente('2304', '2026-10-28');
-- El admin entra con la clave, no con un rol: las consultas de apoyo leen la tabla como postgres.
select prueba.como_postgres();

select prueba.ok('Sin la clave no ve los pendientes',
  (select public.pendientes_admin('otra-clave') ->> 'ok' = 'false'));
select prueba.ok('Ve los pendientes de los dos meses',
  (select jsonb_array_length(public.pendientes_admin('clave-de-prueba-admin') -> 'registros') = 4));

select prueba.ok('Sin la clave no decide',
  (select public.decidir_registros_admin('otra-clave',
     array[(select codigo from public.registros where identificacion = '2301')], 'aprobada') ->> 'ok' = 'false'));
select prueba.ok('Negar pide motivo',
  (select public.decidir_registros_admin('clave-de-prueba-admin',
     array[(select codigo from public.registros where identificacion = '2302')], 'negada')
     ->> 'codigo' = 'HE_MOTIVO_DECISION'));
select prueba.ok('Aprueba varios de meses distintos a la vez',
  (select public.decidir_registros_admin('clave-de-prueba-admin',
     array(select codigo from public.registros where identificacion in ('2301', '2303')), 'aprobada')
     ->> 'cuantos' = '2'));
select prueba.ok('Niega con motivo',
  (select public.decidir_registros_admin('clave-de-prueba-admin',
     array[(select codigo from public.registros where identificacion = '2302')], 'negada', 'No aplica')
     ->> 'ok' = 'true'));
select prueba.ok('Quedan como decididos por la administración',
  (select bool_and(r ->> 'decidido_por' = 'Administración')
   from jsonb_array_elements(public.registros_admin('clave-de-prueba-admin', '2026-11-01') -> 'registros') r
   where r ->> 'identificacion' in ('2302', '2303')));
select prueba.ok('El negado libera sus horas',
  (select estado = 'negada' and motivo_decision = 'No aplica' from public.registros where identificacion = '2302'));
select prueba.ok('Solo queda el que falta',
  (select (public.pendientes_admin('clave-de-prueba-admin') -> 'registros' -> 0 ->> 'identificacion') = '2304'
      and jsonb_array_length(public.pendientes_admin('clave-de-prueba-admin') -> 'registros') = 1));
select prueba.debe_fallar('Lo ya decidido no se vuelve a decidir',
  $$select public.decidir_registros_admin('clave-de-prueba-admin',
      array[(select codigo from public.registros where identificacion = '2301')], 'negada', 'Otro')$$,
  'HE_YA_DECIDIDO');

create table prueba.codigo_2301 as select codigo from public.registros where identificacion = '2301';
grant select on prueba.codigo_2301 to authenticated;
select prueba.como_cuenta('10000000-0000-0000-0000-000000000001');
select prueba.debe_fallar('Ni el jefe lo cambia después',
  $$select public.decidir_registros(array[(select codigo from prueba.codigo_2301)], 'negada', 'Otro')$$,
  'HE_YA_DECIDIDO');
