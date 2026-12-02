import { Fragment, useCallback, useEffect, useState, type FormEvent } from 'react';
import { mensajeDeError, supabase } from '../lib/supabase';
import type { JefeAdmin } from '../lib/tipos';
import { SelectorFiliales } from './SelectorFiliales';
import { Aviso, Boton, Campo, claseEntrada, ConfirmarEliminar, Tarjeta } from './ui';

type Coordinador = Pick<JefeAdmin, 'id' | 'nombre' | 'correo' | 'filiales' | 'activo' | 'tiene_cuenta' | 'eliminable'>;

const VACIO = { nombre: '', correo: '', filiales: null as string[] | null };

/** Coordinadores, filiales y contraseñas de la línea del director. */
export function MisCoordinadores({ filialesIniciales }: { filialesIniciales: string[] | null }) {
  const [coordinadores, setCoordinadores] = useState<Coordinador[]>([]);
  const [misFiliales, setMisFiliales] = useState(filialesIniciales);
  const [nuevo, setNuevo] = useState(VACIO);
  const [error, setError] = useState('');
  const [exito, setExito] = useState('');
  const [claveDe, setClaveDe] = useState<string | null>(null);
  const [clave, setClave] = useState('');
  const [trabajando, setTrabajando] = useState(false);
  const [eliminando, setEliminando] = useState<string | null>(null);

  const cargar = useCallback(async () => {
    const { data, error } = await supabase.rpc('mis_coordinadores');
    if (error) { setError(mensajeDeError(error)); return; }
    setCoordinadores(data);
  }, []);

  useEffect(() => { void cargar(); }, [cargar]);

  async function guardar(id: string | null, nombre: string, correo: string, activo: boolean, filiales: string[] | null) {
    setTrabajando(true);
    const { data, error } = await supabase.rpc('guardar_coordinador', {
      p_id: id, p_nombre: nombre, p_correo: correo, p_activo: activo, p_filiales: filiales,
    });
    setTrabajando(false);
    if (error || !data.ok) { setError(error ? mensajeDeError(error) : data.mensaje); return false; }
    setError('');
    setExito('');
    await cargar();
    return true;
  }

  async function eliminar(id: string) {
    setTrabajando(true);
    const { data, error } = await supabase.rpc('eliminar_coordinador', { p_id: id });
    setTrabajando(false);
    setEliminando(null);
    if (error || !data.ok) { setError(error ? mensajeDeError(error) : data.mensaje); return; }
    setError('');
    setExito('');
    await cargar();
  }

  async function agregar(e: FormEvent) {
    e.preventDefault();
    if (await guardar(null, nuevo.nombre, nuevo.correo, true, nuevo.filiales)) setNuevo(VACIO);
  }

  async function asignarClave(e: FormEvent, coordinador: Coordinador) {
    e.preventDefault();
    setTrabajando(true);
    const { data: { session } } = await supabase.auth.getSession();
    const respuesta = await fetch('/api/contrasena-coordinador', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${session?.access_token ?? ''}` },
      body: JSON.stringify({ id: coordinador.id, contrasena: clave }),
    }).catch(() => null);
    const data = await respuesta?.json().catch(() => null);
    setTrabajando(false);
    if (!data?.ok) { setError(data?.mensaje ?? mensajeDeError(null)); return; }
    setError('');
    setExito(`Contraseña asignada a ${coordinador.nombre}. Entréguesela por un canal privado.`);
    setClaveDe(null);
    setClave('');
    await cargar();
  }

  async function cambiarMisFiliales(filiales: string[] | null) {
    setTrabajando(true);
    const { data, error } = await supabase.rpc('guardar_mis_filiales', { p_filiales: filiales });
    setTrabajando(false);
    if (error || !data.ok) { setError(error ? mensajeDeError(error) : data.mensaje); return; }
    setError('');
    setMisFiliales(filiales);
  }

  return (
    <Tarjeta titulo="Mis coordinadores"
      descripcion="Cada jefe sale en el formulario solo para sus filiales. Para entrar a Mi equipo, asigne a cada coordinador una contraseña; entra con su correo y esa contraseña. Si creó uno por error y aún no tiene registros, puede eliminarlo.">
      {error && <div className="mb-4"><Aviso tipo="error">{error}</Aviso></div>}
      {exito && <div className="mb-4"><Aviso tipo="exito">{exito}</Aviso></div>}

      <div className="mb-6 flex flex-col gap-1.5">
        <span className="text-sm font-medium">Mis filiales</span>
        <SelectorFiliales etiqueta="Mis filiales" valor={misFiliales} deshabilitado={trabajando}
          alCambiar={cambiarMisFiliales} />
      </div>

      <form onSubmit={agregar} className="mb-6 grid items-end gap-3 sm:grid-cols-2 lg:grid-cols-[1fr_1fr_auto]">
        <Campo etiqueta="Nombre" htmlFor="coordinador-nombre">
          <input id="coordinador-nombre" required value={nuevo.nombre} className={claseEntrada}
            onChange={(e) => setNuevo({ ...nuevo, nombre: e.target.value })} />
        </Campo>
        <Campo etiqueta="Correo" htmlFor="coordinador-correo">
          <input id="coordinador-correo" type="email" required value={nuevo.correo} className={claseEntrada}
            onChange={(e) => setNuevo({ ...nuevo, correo: e.target.value })} />
        </Campo>
        <Boton type="submit" disabled={trabajando}>Agregar</Boton>
        <div className="flex flex-col gap-1.5 sm:col-span-2 lg:col-span-3">
          <span className="text-sm font-medium">Filiales</span>
          <SelectorFiliales etiqueta="Filiales del nuevo coordinador" valor={nuevo.filiales}
            alCambiar={(filiales) => setNuevo({ ...nuevo, filiales })} />
        </div>
      </form>

      {!!coordinadores.length && (
        <div className="overflow-x-auto">
          <table className="w-full min-w-[760px] text-left text-sm">
            <thead className="border-b border-borde text-xs uppercase tracking-wide text-texto-suave">
              <tr>
                <th className="px-3 py-2.5">Nombre</th>
                <th className="px-3 py-2.5">Correo</th>
                <th className="px-3 py-2.5">Filiales</th>
                <th className="px-3 py-2.5">Cuenta</th>
                <th className="px-3 py-2.5"><span className="sr-only">Acciones</span></th>
              </tr>
            </thead>
            <tbody>
              {coordinadores.map((c) => (
                <Fragment key={c.id}>
                <tr className={`border-b border-borde last:border-b-0 ${c.activo ? '' : 'text-texto-suave'}`}>
                  <td className="px-3 py-2.5">{c.nombre}</td>
                  <td className="px-3 py-2.5">{c.correo}</td>
                  <td className="px-3 py-2.5">
                    <SelectorFiliales etiqueta={`Filiales de ${c.nombre}`} valor={c.filiales} deshabilitado={trabajando}
                      alCambiar={(filiales) => guardar(c.id, c.nombre, c.correo, c.activo, filiales)} />
                  </td>
                  <td className="px-3 py-2.5">{c.tiene_cuenta ? 'Creada' : 'Falta crearla'}</td>
                  <td className="px-3 py-2.5 text-right">
                    {eliminando === c.id ? (
                      <ConfirmarEliminar nombre={c.nombre} trabajando={trabajando}
                        alConfirmar={() => eliminar(c.id)} alCancelar={() => setEliminando(null)} />
                    ) : (
                    <div className="flex justify-end gap-2">
                      {c.activo && (
                        <Boton variante="borde" className="px-2 py-1" disabled={trabajando}
                          onClick={() => { setClaveDe(claveDe === c.id ? null : c.id); setClave(''); }}>
                          {c.tiene_cuenta ? 'Cambiar contraseña' : 'Asignar contraseña'}
                        </Boton>
                      )}
                      <Boton variante={c.activo ? 'peligro' : 'borde'} className="px-2 py-1" disabled={trabajando}
                        onClick={() => guardar(c.id, c.nombre, c.correo, !c.activo, c.filiales)}>
                        {c.activo ? 'Desactivar' : 'Activar'}
                      </Boton>
                      {c.eliminable && (
                        <Boton variante="peligro" className="px-2 py-1" disabled={trabajando}
                          onClick={() => setEliminando(c.id)}>Eliminar</Boton>
                      )}
                    </div>
                    )}
                  </td>
                </tr>
                {claveDe === c.id && (
                  <tr className="border-b border-borde">
                    <td colSpan={5} className="px-3 py-3">
                      <form onSubmit={(e) => asignarClave(e, c)} className="flex flex-wrap items-end gap-3">
                        <Campo etiqueta={`Nueva contraseña de ${c.nombre}`} htmlFor={`clave-${c.id}`}>
                          <input id={`clave-${c.id}`} type="password" required minLength={8} autoFocus
                            autoComplete="new-password" value={clave} className={claseEntrada}
                            onChange={(e) => setClave(e.target.value)} />
                        </Campo>
                        <Boton type="submit" disabled={trabajando || clave.length < 8}>Guardar</Boton>
                        <Boton type="button" variante="borde" onClick={() => { setClaveDe(null); setClave(''); }}>
                          Cancelar
                        </Boton>
                        <span className="text-xs text-texto-suave">
                          Mínimo 8 caracteres.{c.tiene_cuenta && ' Cierra las sesiones que tenga abiertas.'}
                        </span>
                      </form>
                    </td>
                  </tr>
                )}
                </Fragment>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </Tarjeta>
  );
}
