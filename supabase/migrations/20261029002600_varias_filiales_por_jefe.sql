-- Un director o un coordinador puede atender varias filiales sin atenderlas todas (por ejemplo,
-- Leasing y Sufi). La filial del jefe pasa a ser una lista; sin lista sigue sirviendo para todas.

alter table public.jefes
  add column filiales text[]
    check (cardinality(filiales) > 0
           and filiales <@ array['Banco', 'Sufi', 'Leasing', 'Empleados']::text[]);
update public.jefes set filiales = array[filial] where filial is not null;
alter table public.jefes drop column filial;

-- Ordena según la lista de filiales y quita repetidas; vacía o con todas queda en null.
create function privado.normalizar_filiales(p_filiales text[]) returns text[]
language plpgsql immutable
set search_path = ''
as $$
declare
  v_todas constant text[] := array['Banco', 'Sufi', 'Leasing', 'Empleados'];
  v_filiales text[];
begin
  if exists (select 1 from unnest(p_filiales) f where f is null or f <> all (v_todas)) then
    raise exception 'Elija una filial de la lista.';
  end if;
  select array_agg(t.f order by t.n) into v_filiales
  from unnest(v_todas) with ordinality t(f, n)
  where t.f = any (p_filiales);
  return case when cardinality(v_filiales) between 1 and cardinality(v_todas) - 1 then v_filiales end;
end
$$;

create or replace function privado.jefes_del_registro(
  p_coordinador uuid, p_director uuid, p_filial text, out coordinador_id uuid, out director_id uuid
)
language plpgsql stable
set search_path = ''
as $$
begin
  if p_coordinador is not null then
    select c.id, c.director_id into coordinador_id, director_id
    from public.jefes c
    join public.jefes d on d.id = c.director_id
    where c.id = p_coordinador and c.rol = 'coordinador' and c.activo and d.activo
      and (c.filiales is null or p_filial = any (c.filiales));
  elsif p_director is not null then
    select d.id into director_id
    from public.jefes d
    where d.id = p_director and d.rol = 'director' and d.activo
      and (d.filiales is null or p_filial = any (d.filiales));
  end if;

  if director_id is null then
    raise exception using
      message = 'Seleccione un coordinador o, si no tiene, un director activo de la filial.',
      detail = 'HE_JEFE', errcode = 'P0001';
  end if;
end
$$;

drop function public.jefes_formulario();
create function public.jefes_formulario()
returns table (id uuid, nombre text, rol text, director text, filiales text[])
language sql stable security definer
set search_path = ''
as $$
  select j.id, j.nombre, j.rol, d.nombre, j.filiales
  from public.jefes j
  left join public.jefes d on d.id = j.director_id
  where j.activo and (j.rol = 'director' or d.activo)
  order by j.nombre
$$;

create or replace function public.mi_perfil() returns jsonb
language sql stable security definer
set search_path = ''
as $$
  select case when j.id is not null
              then jsonb_build_object('nombre', j.nombre, 'rol', j.rol, 'filiales', j.filiales) end
  from privado.jefe_actual() j
$$;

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
                              where lower(u.email) = j.correo and u.email_confirmed_at is not null)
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
                              where lower(u.email) = c.correo and u.email_confirmed_at is not null)
    ) order by c.nombre)
    from public.jefes c
    where c.director_id = v_director.id
  ), '[]'::jsonb);
end
$$;

drop function public.guardar_jefe_admin(text, uuid, text, text, text, uuid, boolean, text);
drop function public.guardar_coordinador(uuid, text, text, boolean, text);
drop function public.guardar_mi_filial(text);
drop function privado.guardar_jefe(uuid, text, text, text, uuid, boolean, text);

create function privado.guardar_jefe(
  p_id uuid, p_nombre text, p_correo text, p_rol text, p_director uuid, p_activo boolean,
  p_filiales text[]
) returns void
language plpgsql
set search_path = ''
as $$
declare
  v_nombre text := regexp_replace(btrim(p_nombre), '\s+', ' ', 'g');
  v_correo text := lower(btrim(p_correo));
  v_director uuid := case when p_rol = 'coordinador' then p_director end;
  v_filiales text[] := privado.normalizar_filiales(p_filiales);
begin
  if coalesce(v_nombre, '') = '' or coalesce(v_correo, '') !~ '^[^@\s]+@[^@\s]+$' then
    raise exception 'Escriba el nombre y un correo válido.';
  end if;
  if p_rol is null or p_rol not in ('director', 'coordinador') then
    raise exception 'El rol debe ser director o coordinador.';
  end if;
  if p_rol = 'coordinador' and not exists (
    select 1 from public.jefes d
    where d.id = v_director and d.rol = 'director' and d.activo
  ) then
    raise exception 'Elija el director activo del coordinador.';
  end if;
  if exists (select 1 from public.jefes j where j.correo = v_correo and j.id is distinct from p_id) then
    raise exception 'Ya existe un jefe con ese correo.';
  end if;
  if (p_rol <> 'director' or not p_activo) and exists (
    select 1 from public.jefes c where c.director_id = p_id and c.activo
  ) then
    raise exception 'Este director tiene coordinadores activos: primero cámbielos de director o desactívelos.';
  end if;

  if p_id is null then
    insert into public.jefes (nombre, correo, rol, director_id, activo, filiales)
    values (v_nombre, v_correo, p_rol, v_director, p_activo, v_filiales);
  else
    update public.jefes
    set nombre = v_nombre, correo = v_correo, rol = p_rol, director_id = v_director, activo = p_activo,
        filiales = v_filiales
    where id = p_id;
    if not found then
      raise exception 'No existe ese jefe.';
    end if;
  end if;
end
$$;

create function public.guardar_jefe_admin(
  p_clave text, p_id uuid, p_nombre text, p_correo text, p_rol text, p_director uuid,
  p_activo boolean default true, p_filiales text[] default null
) returns jsonb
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
    perform privado.guardar_jefe(p_id, p_nombre, p_correo, p_rol, p_director, p_activo, p_filiales);
  exception when others then
    return jsonb_build_object('ok', false, 'codigo', 'HE_JEFE', 'mensaje', sqlerrm);
  end;
  return jsonb_build_object('ok', true);
end
$$;

create function public.guardar_coordinador(
  p_id uuid, p_nombre text, p_correo text, p_activo boolean default true, p_filiales text[] default null
) returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_director public.jefes := privado.director_actual();
begin
  if p_id is not null and not exists (
    select 1 from public.jefes c where c.id = p_id and c.director_id = v_director.id
  ) then
    raise exception using message = 'Ese coordinador no es de su línea.',
      detail = 'HE_SIN_PERMISO', errcode = '42501';
  end if;

  begin
    perform privado.guardar_jefe(p_id, p_nombre, p_correo, 'coordinador', v_director.id, p_activo,
                                 p_filiales);
  exception when others then
    return jsonb_build_object('ok', false, 'codigo', 'HE_JEFE', 'mensaje', sqlerrm);
  end;
  return jsonb_build_object('ok', true);
end
$$;

create function public.guardar_mis_filiales(p_filiales text[]) returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_director public.jefes := privado.director_actual();
begin
  begin
    perform privado.guardar_jefe(v_director.id, v_director.nombre, v_director.correo, 'director', null,
                                 true, p_filiales);
  exception when others then
    return jsonb_build_object('ok', false, 'codigo', 'HE_JEFE', 'mensaje', sqlerrm);
  end;
  return jsonb_build_object('ok', true);
end
$$;

revoke all on function privado.normalizar_filiales, privado.guardar_jefe from public, anon, authenticated;
revoke all on function public.jefes_formulario, public.guardar_jefe_admin, public.guardar_coordinador,
  public.guardar_mis_filiales from public;
grant execute on function public.jefes_formulario, public.guardar_jefe_admin to anon, authenticated;
grant execute on function public.guardar_coordinador, public.guardar_mis_filiales to authenticated;
