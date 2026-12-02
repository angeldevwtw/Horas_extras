import { FILIALES } from '../lib/reglas';

/** Filiales de un jefe: puede marcar varias. Sin ninguna (o con todas), sale en el formulario para todas. */
export function SelectorFiliales({ valor, deshabilitado, alCambiar, etiqueta }: {
  valor: string[] | null;
  deshabilitado?: boolean;
  alCambiar: (filiales: string[] | null) => void;
  etiqueta: string;
}) {
  const elegidas = valor ?? [];

  function alternar(filial: string) {
    const siguientes = elegidas.includes(filial)
      ? elegidas.filter((f) => f !== filial)
      : FILIALES.filter((f) => f === filial || elegidas.includes(f));
    alCambiar(siguientes.length && siguientes.length < FILIALES.length ? siguientes : null);
  }

  return (
    <div role="group" aria-label={etiqueta} className="flex flex-wrap gap-1.5">
      <Opcion nombre="Todas" elegida={!elegidas.length} deshabilitado={deshabilitado} alPulsar={() => alCambiar(null)} />
      {FILIALES.map((f) => (
        <Opcion key={f} nombre={f} elegida={elegidas.includes(f)} deshabilitado={deshabilitado}
          alPulsar={() => alternar(f)} />
      ))}
    </div>
  );
}

function Opcion({ nombre, elegida, deshabilitado, alPulsar }: {
  nombre: string;
  elegida: boolean;
  deshabilitado?: boolean;
  alPulsar: () => void;
}) {
  return (
    <button type="button" aria-pressed={elegida} disabled={deshabilitado} onClick={alPulsar}
      className={`rounded-full border px-2.5 py-1 text-xs transition-colors disabled:cursor-not-allowed disabled:opacity-50
        ${elegida ? 'border-primario bg-seleccion font-semibold text-primario' : 'border-borde bg-superficie hover:bg-suave'}`}>
      {nombre}
    </button>
  );
}
