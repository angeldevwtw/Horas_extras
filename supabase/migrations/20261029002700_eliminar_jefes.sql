-- Eliminar a un jefe creado por error. Solo si no tiene registros (ni a su nombre ni decididos por
-- él) y, si es director, ningún coordinador: lo que ya tiene historia se desactiva, no se borra.
-- Con el jefe se borra su cuenta de acceso, para que el correo no vuelva a entrar con la clave vieja.

create function privado.jefe_tiene_registros(p_id uuid) returns boolean
language sql stable
set search_path = ''
as $$
  select exists (select 1 from public.registros r
                 where r.coordinador_id = p_id or r.director_id = p_id or r.decidido_por = p_id)
$$;

create function privado.eliminar_jefe(p_id uuid) returns void
language plpgsql
set search_path = ''
as $$
declare
  v_jefe public.jefes;
begin
  select * into v_jefe from public.jefes j where j.id = p_id for update;
  if v_jefe.id is null then
    raise exception 'No existe ese jefe.';
  end if;
  if privado.jefe_tiene_registros(p_id) then
    raise exception '% ya tiene registros: desactívelo en lugar de eliminarlo.', v_jefe.nombre;
  end if;
  if exists (select 1 from public.jefes c where c.director_id = p_id) then
    raise exception '% tiene coordinadores: primero elimínelos o cámbielos de director.', v_jefe.nombre;
  end if;

  delete from public.jefes where id = p_id;
  begin
    delete from auth.users u where lower(u.email) = v_jefe.correo;
  exception when insufficient_privilege then
    null; -- Sin permiso sobre auth: la cuenta queda, pero sin jefe no ve nada.
  end;
end
$$;

create function public.eliminar_jefe_admin(p_clave text, p_id uuid) returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_rechazo jsonb := privado.revisar_clave_admin(p_clave);
begin
  if v_rechazo is not null then
    return v_rechazo;
  end if;

  begin
    perform privado.eliminar_jefe(p_id);
  exception when others then
    return jsonb_build_object('ok', false, 'codigo', 'HE_JEFE', 'mensaje', sqlerrm);
  end;
  return jsonb_build_object('ok', true);
end
$$;

-- El director solo elimina a coordinadores de su línea.
create function public.eliminar_coordinador(p_id uuid) returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_director public.jefes := privado.director_actual();
begin
  if not exists (select 1 from public.jefes c where c.id = p_id and c.director_id = v_director.id) then
    raise exception using message = 'Ese coordinador no es de su línea.',
      detail = 'HE_SIN_PERMISO', errcode = '42501';
  end if;

  begin
    perform privado.eliminar_jefe(p_id);
  exception when others then
    return jsonb_build_object('ok', false, 'codigo', 'HE_JEFE', 'mensaje', sqlerrm);
  end;
  return jsonb_build_object('ok', true);
end
$$;

-- Las listas dicen quién se puede eliminar, para mostrar el botón solo ahí.
create or replace function public.jefes_admin(p_clave text) returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_rechazo jsonb := privado.revisar_clave_admin(p_clave);
begin
  if v_rechazo is not null then
    return v_rechazo;
  end if;

  return jsonb_build_object('ok', true, 'jefes', coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', j.id, 'nombre', j.nombre, 'correo', j.correo, 'rol', j.rol,
      'director_id', j.director_id, 'filiales', j.filiales, 'activo', j.activo,
      'tiene_cuenta', exists (select 1 from auth.users u
                              where lower(u.email) = j.correo and u.email_confirmed_at is not null),
      'eliminable', not privado.jefe_tiene_registros(j.id)
                    and not exists (select 1 from public.jefes c where c.director_id = j.id)
    ) order by j.rol desc, j.nombre)
    from public.jefes j
  ), '[]'::jsonb));
end
$$;

create or replace function public.mis_coordinadores() returns jsonb
language plpgsql stable security definer
set search_path = ''
as $$
declare
  v_director public.jefes := privado.director_actual();
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', c.id, 'nombre', c.nombre, 'correo', c.correo, 'filiales', c.filiales, 'activo', c.activo,
      'tiene_cuenta', exists (select 1 from auth.users u
                              where lower(u.email) = c.correo and u.email_confirmed_at is not null),
      'eliminable', not privado.jefe_tiene_registros(c.id)
    ) order by c.nombre)
    from public.jefes c
    where c.director_id = v_director.id
  ), '[]'::jsonb);
end
$$;

revoke all on function privado.jefe_tiene_registros, privado.eliminar_jefe from public, anon, authenticated;
revoke all on function public.eliminar_jefe_admin, public.eliminar_coordinador from public;
grant execute on function public.eliminar_jefe_admin to anon, authenticated;
grant execute on function public.eliminar_coordinador to authenticated;
