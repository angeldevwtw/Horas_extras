-- El super admin ve los pendientes de todos los meses y puede aprobarlos o negarlos, por ejemplo
-- los que un jefe dejó sin decidir. Vale igual la primera decisión. Lo que decide el admin queda
-- con fecha de decisión y sin jefe (decidido_por en null) y se muestra "Por Administración".

create or replace function privado.registro_json(p_registro public.registros) returns jsonb
language sql stable
set search_path = ''
as $$
  select jsonb_build_object(
    'codigo', p_registro.codigo, 'identificacion', p_registro.identificacion,
    'nombre_completo', (select c.nombre_completo from public.colegas c where c.id = p_registro.colega_id),
    'cargo', p_registro.cargo,
    'nivel', p_registro.nivel, 'filial', p_registro.filial,
    'fecha_horas_extras', p_registro.fecha_horas_extras,
    'hora_inicio', p_registro.hora_inicio, 'hora_final', p_registro.hora_final,
    'minutos_totales', p_registro.minutos_totales, 'tipo_dia', p_registro.tipo_dia,
    'justificacion', p_registro.justificacion, 'estado', p_registro.estado,
    'motivo_anulacion', p_registro.motivo_anulacion, 'aprobacion', p_registro.aprobacion,
    'motivo_decision', p_registro.motivo_decision,
    'coordinador', (select j.nombre from public.jefes j where j.id = p_registro.coordinador_id),
    'director', (select j.nombre from public.jefes j where j.id = p_registro.director_id),
    'decidido_por', coalesce(
      (select j.nombre from public.jefes j where j.id = p_registro.decidido_por),
      case when p_registro.fecha_decision is not null then 'Administración' end)
  )
$$;

create function public.pendientes_admin(p_clave text) returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_rechazo jsonb := privado.revisar_clave_admin(p_clave);
begin
  if v_rechazo is not null then
    return v_rechazo;
  end if;

  return jsonb_build_object('ok', true, 'registros', coalesce((
    select jsonb_agg(privado.registro_json(r)
                     order by r.fecha_horas_extras, c.nombre_completo, r.hora_inicio)
    from public.registros r
    join public.colegas c on c.id = r.colega_id
    where r.estado = 'registrada' and r.aprobacion = 'pendiente'
  ), '[]'::jsonb));
end
$$;

-- Decide todos los códigos o ninguno, como el de los jefes.
create function public.decidir_registros_admin(
  p_clave text, p_codigos text[], p_decision text, p_motivo text default null
) returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_rechazo jsonb := privado.revisar_clave_admin(p_clave);
  v_registro public.registros%rowtype;
  v_cuantos integer := 0;
begin
  if v_rechazo is not null then
    return v_rechazo;
  end if;
  if p_decision is null or p_decision not in ('aprobada', 'negada') then
    return jsonb_build_object('ok', false, 'codigo', 'HE_DECISION',
      'mensaje', 'La decisión debe ser aprobar o negar.');
  end if;
  if p_decision = 'negada' and coalesce(btrim(p_motivo), '') = '' then
    return jsonb_build_object('ok', false, 'codigo', 'HE_MOTIVO_DECISION',
      'mensaje', 'Indique el motivo para negar el registro.');
  end if;

  for v_registro in
    select * from public.registros where codigo = any(p_codigos) order by id for update
  loop
    if v_registro.estado <> 'registrada' or v_registro.aprobacion <> 'pendiente' then
      raise exception using
        message = format('El registro %s ya no está pendiente. Actualice la página.', v_registro.codigo),
        detail = 'HE_YA_DECIDIDO', errcode = 'P0001';
    end if;

    perform set_config('he.decidiendo', 'si', true);
    update public.registros
    set aprobacion = p_decision,
        estado = case p_decision when 'negada' then 'negada' else 'registrada' end,
        decidido_por = null,
        fecha_decision = now(),
        motivo_decision = nullif(btrim(p_motivo), '')
    where id = v_registro.id;
    perform set_config('he.decidiendo', '', true);
    v_cuantos := v_cuantos + 1;
  end loop;

  if v_cuantos = 0 or v_cuantos <> cardinality(p_codigos) then
    raise exception using message = 'Alguno de los registros no existe.',
      detail = 'HE_SIN_PERMISO', errcode = 'P0001';
  end if;
  return jsonb_build_object('ok', true, 'cuantos', v_cuantos);
end
$$;

revoke all on function public.pendientes_admin, public.decidir_registros_admin from public;
grant execute on function public.pendientes_admin, public.decidir_registros_admin to anon, authenticated;
