import { useCallback, useState, type ButtonHTMLAttributes, type ReactNode } from 'react';
import type { Aprobacion, Estado } from '../lib/tipos';

const VARIANTES = {
  primario: 'bg-primario text-sobre-color hover:bg-primario-hover',
  secundario: 'bg-secundario text-sobre-color hover:bg-primario',
  borde: 'border border-borde bg-superficie text-primario hover:bg-suave',
  peligro: 'border border-error bg-superficie text-error hover:bg-error-suave',
};

export function Boton({
  variante = 'primario',
  className = '',
  ...props
}: ButtonHTMLAttributes<HTMLButtonElement> & { variante?: keyof typeof VARIANTES }) {
  return (
    <button
      className={`rounded-md px-4 py-2 text-sm font-semibold transition-colors
        disabled:cursor-not-allowed disabled:opacity-50 ${VARIANTES[variante]} ${className}`}
      {...props}
    />
  );
}

export function Campo({ etiqueta, error, ayuda, htmlFor, children }: {
  etiqueta: string;
  error?: string;
  ayuda?: ReactNode;
  htmlFor?: string;
  children: ReactNode;
}) {
  return (
    <div className="flex flex-col gap-1.5">
      <label htmlFor={htmlFor} className="text-sm font-medium">{etiqueta}</label>
      {children}
      {error
        ? <p role="alert" className="text-sm text-error">{error}</p>
        : ayuda && <p className="text-xs text-texto-suave">{ayuda}</p>}
    </div>
  );
}

export const claseEntrada = `w-full rounded-md border border-borde bg-superficie px-3 py-2 text-sm
  transition-colors hover:border-texto-suave focus:border-primario focus:outline-none
  focus:ring-3 focus:ring-primario/15 disabled:bg-fondo disabled:text-texto-suave
  disabled:hover:border-borde aria-invalid:border-error`;

/** Texto que puede ser largo (justificación, motivo): muestra pocas líneas y se despliega al pedirlo. */
export function TextoRecortado({ texto, lineas = 2, className = '' }: { texto: string; lineas?: 2 | 3; className?: string }) {
  const [abierto, setAbierto] = useState(false);
  const [recortado, setRecortado] = useState(false);
  const medir = useCallback((nodo: HTMLParagraphElement | null) => {
    if (nodo) setRecortado(nodo.scrollHeight > nodo.clientHeight + 1);
  }, []);
  return (
    <div className={className}>
      <p ref={abierto ? undefined : medir} title={abierto ? undefined : texto}
        className={`whitespace-pre-line break-words ${abierto ? '' : lineas === 2 ? 'line-clamp-2' : 'line-clamp-3'}`}>
        {texto}
      </p>
      {(recortado || abierto) && (
        <button type="button" onClick={() => setAbierto(!abierto)}
          className="mt-0.5 text-xs font-semibold text-primario hover:underline">
          {abierto ? 'Ver menos' : 'Ver más'}
        </button>
      )}
    </div>
  );
}

/** Confirmación en la misma fila, sin ventanas emergentes. */
export function ConfirmarEliminar({ nombre, trabajando, alConfirmar, alCancelar }: {
  nombre: string;
  trabajando: boolean;
  alConfirmar: () => void;
  alCancelar: () => void;
}) {
  return (
    <div className="flex flex-wrap items-center justify-end gap-2">
      <span className="text-xs text-texto-suave">¿Eliminar a {nombre}?</span>
      <Boton variante="peligro" className="px-2 py-1" disabled={trabajando} onClick={alConfirmar}>Sí, eliminar</Boton>
      <Boton variante="borde" className="px-2 py-1" disabled={trabajando} onClick={alCancelar}>No</Boton>
    </div>
  );
}

export function Tarjeta({ titulo, descripcion, children, acciones, guia }: {
  titulo?: string;
  descripcion?: string;
  children: ReactNode;
  acciones?: ReactNode;
  guia?: string;
}) {
  return (
    <section data-guia={guia} className="rounded-xl border border-borde bg-superficie p-5 shadow-xs sm:p-6">
      {(titulo || acciones) && (
        <div className="mb-5 flex flex-wrap items-start justify-between gap-3">
          <div>
            {titulo && <h2 className="text-base font-semibold">{titulo}</h2>}
            {descripcion && <p className="mt-1 text-sm text-texto-suave">{descripcion}</p>}
          </div>
          {acciones}
        </div>
      )}
      {children}
    </section>
  );
}

/** Paso numerado dentro del formulario. */
export function Paso({ numero, titulo, descripcion, children, guia }: {
  numero: number;
  titulo: string;
  descripcion?: string;
  children: ReactNode;
  guia?: string;
}) {
  return (
    <section aria-labelledby={`paso-${numero}`} data-guia={guia}
      className="grid gap-5 border-t border-borde px-5 py-6 first:border-t-0 sm:px-6">
      <div className="flex items-start gap-3">
        <span aria-hidden className="grid size-7 shrink-0 place-items-center rounded-full bg-suave
          text-sm font-semibold text-primario">{numero}</span>
        <div>
          <h2 id={`paso-${numero}`} className="text-base font-semibold">{titulo}</h2>
          {descripcion && <p className="mt-0.5 text-sm text-texto-suave">{descripcion}</p>}
        </div>
      </div>
      {children}
    </section>
  );
}

export function Aviso({ tipo, children }: { tipo: 'error' | 'exito'; children: ReactNode }) {
  const clase = tipo === 'error'
    ? 'border-error bg-error-suave text-error'
    : 'border-estado-registrada bg-superficie text-estado-registrada';
  return <div role="status" className={`rounded-md border px-4 py-3 text-sm ${clase}`}>{children}</div>;
}

const INSIGNIAS = {
  pendiente: ['Pendiente', 'bg-alerta text-tinta'],
  aprobada: ['Aprobada', 'bg-estado-registrada text-sobre-color'],
  negada: ['Negada', 'bg-error text-sobre-color'],
  anulada: ['Anulada', 'bg-estado-anulada text-sobre-color'],
} as const;

export function InsigniaEstado({ estado, aprobacion }: { estado: Estado; aprobacion: Aprobacion }) {
  const [texto, clase] = INSIGNIAS[estado === 'registrada' ? aprobacion : estado];
  return <span className={`rounded-full px-2 py-0.5 text-xs font-semibold ${clase}`}>{texto}</span>;
}
