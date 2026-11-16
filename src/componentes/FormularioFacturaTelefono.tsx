'use client';

import { useRef, useState, useTransition } from 'react';
import { clienteNavegador } from '@/lib/supabase/navegador';
import { guardarFacturaTelefono } from '@/app/(tablero)/gastos/acciones';
import { MODO_EJEMPLO } from '@/lib/config';

const campo = 'rounded-lg border border-linea bg-superficie px-2.5 py-1.5 text-tinta';
const etiqueta = 'flex flex-col gap-1 text-[12.5px] text-suave';
const TIPOS: Record<string, string> = { 'application/pdf': 'pdf', 'image/png': 'png', 'image/jpeg': 'jpg', 'image/webp': 'webp' };

// Sube a mano una factura (pospago) o recarga (prepago) de una línea: el archivo va directo del navegador al bucket privado
// "facturas" (carpeta telefonos/<línea>/, solo el equipo puede subir ahí) y la fila se guarda con la acción del servidor.
export function FormularioFacturaTelefono({ linea, nombre, prepago }: { linea: string; nombre: string; prepago: boolean }) {
  const formulario = useRef<HTMLFormElement>(null);
  const [estado, setEstado] = useState<{ ok: boolean; mensaje: string } | null>(null);
  const [enviando, iniciar] = useTransition();

  const enviar = (datos: FormData) => iniciar(async () => {
    setEstado(null);
    const archivo = datos.get('archivo') as File | null;
    const id = `telefono-${linea}:${crypto.randomUUID()}`;
    let ruta = '';
    if (archivo && archivo.size) {
      const ext = TIPOS[archivo.type];
      if (!ext) return setEstado({ ok: false, mensaje: 'El archivo debe ser PDF o foto (PNG, JPG o WEBP).' });
      if (archivo.size > 10 * 1024 * 1024) return setEstado({ ok: false, mensaje: 'El archivo pasa de 10 MB.' });
      ruta = `telefonos/${linea}/${id.split(':')[1]}.${ext}`;
      if (!MODO_EJEMPLO) {
        const { error } = await clienteNavegador().storage.from('facturas').upload(ruta, archivo, { contentType: archivo.type });
        if (error) return setEstado({ ok: false, mensaje: 'No se pudo subir el archivo: ' + error.message });
      }
    }
    datos.delete('archivo');
    datos.set('id', id);
    datos.set('linea', linea);
    datos.set('nombre', nombre);
    datos.set('ruta', ruta);
    const r = await guardarFacturaTelefono(datos);
    setEstado(r);
    if (r.ok) formulario.current?.reset();
  });

  return (
    <form ref={formulario} action={enviar} className="grid grid-cols-1 gap-3 sm:grid-cols-2">
      <label className={etiqueta}>
        Fecha {prepago ? 'de la recarga' : 'de la factura'}
        <input name="fecha" type="date" required className={campo} />
      </label>
      {!prepago && (
        <label className={etiqueta}>
          Mes que cobra
          <input name="periodo" type="month" className={campo} />
        </label>
      )}
      <label className={etiqueta}>
        Valor en pesos
        <input name="valor" required inputMode="decimal" placeholder="85.000" className={`${campo} tabular-nums`} />
      </label>
      <label className={etiqueta}>
        {prepago ? 'Referencia (opcional)' : 'Número de factura'}
        <input name="numero" placeholder={prepago ? 'Ej.: recarga Nequi' : 'Ej.: 1234567890'} className={campo} />
      </label>
      <label className={etiqueta}>
        Estado
        <select name="estado" defaultValue="PAID" className={campo}>
          <option value="PAID">Pagada</option>
          <option value="SIN_PAGAR">Sin pagar</option>
        </select>
      </label>
      <label className={`${etiqueta} sm:col-span-2`}>
        Archivo (PDF o foto)
        <input name="archivo" type="file" accept="application/pdf,image/png,image/jpeg,image/webp" className={`${campo} file:mr-2 file:rounded file:border-0 file:bg-reja file:px-2 file:py-0.5 file:text-tinta`} />
      </label>
      <div className="flex items-center gap-3 sm:col-span-2">
        <button type="submit" disabled={enviando}
          className="rounded-full bg-tinta px-4 py-2 font-semibold text-fondo transition hover:opacity-90 disabled:opacity-60">
          {enviando ? 'Subiendo…' : prepago ? 'Guardar recarga' : 'Guardar factura'}
        </button>
        {estado && <span role="status" className={`text-[12.5px] ${estado.ok ? 'text-bueno' : 'text-malo'}`}>{estado.mensaje}</span>}
      </div>
    </form>
  );
}
