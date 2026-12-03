import { useCallback, useEffect, useMemo, useState } from 'react';
import { formatoFecha, NOMBRE_TIPO_DIA, nombreMes } from '../lib/fechas';
import { aplicarFiltros, type Filtros } from '../lib/filtrosAdmin';
import { formatoDuracion, formatoHoraAmPm, formatoTotalHoras } from '../lib/horas';
import { mensajeDeError, supabase } from '../lib/supabase';
import type { RegistroAdmin } from '../lib/tipos';
import { FiltrosAdmin } from './FiltrosAdmin';
import { Aviso, Boton, claseEntrada, Tarjeta, TextoRecortado } from './ui';

/** Pendientes de todos los meses: el super admin decide los que los jefes no han decidido. */
export function PendientesAdmin({ clave, alDecidir }: { clave: string; alDecidir: () => Promise<void> }) {
  const [pendientes, setPendientes] = useState<RegistroAdmin[]>([]);
  const [filtros, setFiltros] = useState<Filtros>({});
  const [busqueda, setBusqueda] = useState('');
  const [negando, setNegando] = useState<{ codigo: string; motivo: string } | null>(null);
  const [aviso, setAviso] = useState<{ tipo: 'error' | 'exito'; texto: string } | null>(null);
  const [trabajando, setTrabajando] = useState(false);
  const [confirmandoTodos, setConfirmandoTodos] = useState(false);

  const cargar = useCallback(async () => {
    const { data, error } = await supabase.rpc('pendientes_admin', { p_clave: clave });
    if (error || !data.ok) { setAviso({ tipo: 'error', texto: error ? mensajeDeError(error) : data.mensaje }); return; }
    setPendientes(data.registros);
  }, [clave]);

  useEffect(() => { void cargar(); }, [cargar]);

  const visibles = useMemo(() => aplicarFiltros(pendientes, filtros, busqueda), [pendientes, filtros, busqueda]);
  const filtrando = visibles.length !== pendientes.length;
  const meses = new Set(pendientes.map((r) => r.fecha_horas_extras.slice(0, 7))).size;

  async function decidir(codigos: string[], decision: 'aprobada' | 'negada', motivo?: string) {
    setTrabajando(true);
    setConfirmandoTodos(false);
    const { data, error } = await supabase.rpc('decidir_registros_admin', {
      p_clave: clave, p_codigos: codigos, p_decision: decision, p_motivo: motivo ?? null,
    });
    setTrabajando(false);
    if (error || !data.ok) setAviso({ tipo: 'error', texto: error ? mensajeDeError(error) : data.mensaje });
    else {
      setNegando(null);
      setAviso({ tipo: 'exito', texto: decision === 'aprobada'
        ? `Se aprobaron ${codigos.length} registro(s).`
        : `Se negó ${codigos[0]}. Sus horas quedaron libres.` });
    }
    await Promise.all([cargar(), alDecidir()]);
  }

  return (
    <Tarjeta titulo={`Pendientes de aprobar, todos los meses (${pendientes.length})`}
      descripcion={`Lo que los jefes aún no deciden${meses > 1 ? `, de ${meses} meses` : ''}. Vale la primera decisión: si usted aprueba o niega, queda "Por Administración" y el jefe ya no lo ve pendiente.`}
      acciones={visibles.length > 1 ? (confirmandoTodos ? (
        <div className="flex flex-wrap items-center gap-2">
          <span className="text-sm">¿Aprobar {visibles.length} registros? No se puede deshacer.</span>
          <Boton disabled={trabajando} onClick={() => decidir(visibles.map((r) => r.codigo), 'aprobada')}>
            Sí, aprobar
          </Boton>
          <Boton variante="borde" onClick={() => setConfirmandoTodos(false)}>No</Boton>
        </div>
      ) : (
        <Boton disabled={trabajando} onClick={() => setConfirmandoTodos(true)}>
          {filtrando ? `Aprobar los ${visibles.length} filtrados` : `Aprobar todos (${visibles.length})`}
        </Boton>
      )) : undefined}>
      {aviso && <div className="mb-4"><Aviso tipo={aviso.tipo}>{aviso.texto}</Aviso></div>}

      {pendientes.length > 3 && (
        <div className="mb-4">
          <FiltrosAdmin registros={pendientes} filtros={filtros} texto={busqueda} alCambiar={setFiltros}
            alBuscar={setBusqueda} desplegables={['mes', 'director', 'coordinador', 'colega', 'filial']}
            conEstado={false} />
        </div>
      )}

      {!pendientes.length ? <Vacio texto="No hay registros pendientes en ningún mes." />
        : !visibles.length ? <Vacio texto="Ningún pendiente coincide con la búsqueda o los filtros." /> : (
        <>
          {filtrando && (
            <p className="mb-2 text-sm text-texto-suave">
              {visibles.length} de {pendientes.length} pendientes ·{' '}
              {formatoTotalHoras(visibles.reduce((suma, r) => suma + r.minutos_totales, 0))}
            </p>
          )}
          <div className="overflow-x-auto">
            <table className="w-full min-w-[980px] text-left text-sm">
              <thead className="border-b border-borde text-xs uppercase tracking-wide text-texto-suave">
                <tr>
                  <th className="px-3 py-2.5">Código</th>
                  <th className="px-3 py-2.5">Fecha</th>
                  <th className="px-3 py-2.5">Colega</th>
                  <th className="px-3 py-2.5">A cargo de</th>
                  <th className="px-3 py-2.5">Horario</th>
                  <th className="px-3 py-2.5">Total</th>
                  <th className="px-3 py-2.5">Justificación</th>
                  <th className="px-3 py-2.5"><span className="sr-only">Acciones</span></th>
                </tr>
              </thead>
              <tbody>
                {visibles.map((r) => (
                  <tr key={r.codigo} className="border-b border-borde align-top last:border-b-0 hover:bg-fondo">
                    <td className="px-3 py-2.5 font-mono">{r.codigo}</td>
                    <td className="px-3 py-2.5 whitespace-nowrap">
                      {formatoFecha(r.fecha_horas_extras)}
                      <div className="text-xs text-texto-suave first-letter:uppercase">
                        {nombreMes(r.fecha_horas_extras)} · {NOMBRE_TIPO_DIA[r.tipo_dia]}
                      </div>
                    </td>
                    <td className="px-3 py-2.5">
                      {r.nombre_completo}
                      <div className="text-xs text-texto-suave">{r.identificacion} · {r.filial}</div>
                    </td>
                    <td className="px-3 py-2.5">
                      {r.coordinador ?? r.director ?? '—'}
                      {r.coordinador && <div className="text-xs text-texto-suave">{r.director}</div>}
                    </td>
                    <td className="px-3 py-2.5 whitespace-nowrap">
                      {formatoHoraAmPm(r.hora_inicio)} – {formatoHoraAmPm(r.hora_final)}
                    </td>
                    <td className="px-3 py-2.5">{formatoDuracion(r.minutos_totales)}</td>
                    <td className="w-72 min-w-56 px-3 py-2.5"><TextoRecortado texto={r.justificacion} /></td>
                    <td className="px-3 py-2.5">
                      {negando?.codigo === r.codigo ? (
                        <div className="flex min-w-56 flex-col gap-2">
                          <input autoFocus aria-label="Motivo para negar" placeholder="Motivo" value={negando.motivo}
                            className={claseEntrada}
                            onChange={(e) => setNegando({ codigo: r.codigo, motivo: e.target.value })} />
                          <div className="flex gap-2">
                            <Boton variante="peligro" className="px-2 py-1"
                              disabled={trabajando || !negando.motivo.trim()}
                              onClick={() => decidir([r.codigo], 'negada', negando.motivo)}>Negar registro</Boton>
                            <Boton variante="borde" className="px-2 py-1" onClick={() => setNegando(null)}>No negar</Boton>
                          </div>
                        </div>
                      ) : (
                        <div className="flex gap-2">
                          <Boton className="px-2 py-1" disabled={trabajando}
                            onClick={() => decidir([r.codigo], 'aprobada')}>Aprobar</Boton>
                          <Boton variante="peligro" className="px-2 py-1" disabled={trabajando}
                            onClick={() => setNegando({ codigo: r.codigo, motivo: '' })}>Negar</Boton>
                        </div>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </>
      )}
    </Tarjeta>
  );
}

function Vacio({ texto }: { texto: string }) {
  return (
    <p className="rounded-lg border border-dashed border-borde py-8 text-center text-sm text-texto-suave">{texto}</p>
  );
}
