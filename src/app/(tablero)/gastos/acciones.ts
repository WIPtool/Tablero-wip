'use server';

import { revalidatePath } from 'next/cache';
import { clienteServidor } from '@/lib/supabase/servidor';
import { esDelEquipo, MODO_EJEMPLO } from '@/lib/config';

// Marca a mano una factura de Gastos o Inversión como pagada o sin pagar; con estado '' vuelve al estado automático.
// Lo guarda la función marcar_estado_factura (solo el equipo) en estado_manual, que las cargas automáticas no tocan.
const ESTADOS = ['', 'PAID', 'SIN_PAGAR'];

export async function marcarEstadoFactura(datos: FormData) {
  if (MODO_EJEMPLO) return;
  const supabase = await clienteServidor();
  const { data } = await supabase.auth.getClaims();
  if (!esDelEquipo((data?.claims?.email as string | undefined) ?? '')) return;
  const id = String(datos.get('id') ?? '');
  const estado = String(datos.get('estado') ?? '');
  if (!id || !ESTADOS.includes(estado)) return;
  await supabase.rpc('marcar_estado_factura', { p_id: id, p_estado: estado });
  revalidatePath('/gastos');
  revalidatePath('/inversion');
}

// Teléfonos: guarda la factura o recarga que FormularioFacturaTelefono ya subió al bucket (ruta) con la función
// subir_factura_telefono, que revisa que la persona sea del equipo y que el archivo esté en la carpeta de la línea.
// El valor acepta "85.000", "85000" o "85.000,50".
const pesos = (v: string) => {
  const x = v.replace(/[\s$]/g, '');
  if (x.includes(',')) return Number(x.replace(/\./g, '').replace(',', '.'));
  return Number(x.replace(/\./g, ''));
};

export async function guardarFacturaTelefono(datos: FormData): Promise<{ ok: boolean; mensaje: string }> {
  if (MODO_EJEMPLO) return { ok: true, mensaje: 'Modo de ejemplo: no se guardó nada.' };
  const supabase = await clienteServidor();
  const { data } = await supabase.auth.getClaims();
  if (!esDelEquipo((data?.claims?.email as string | undefined) ?? '')) return { ok: false, mensaje: 'Solo el equipo puede subir facturas.' };
  const campo = (c: string) => String(datos.get(c) ?? '').trim();
  const valor = pesos(campo('valor'));
  if (!/^\d{4}-\d{2}-\d{2}$/.test(campo('fecha'))) return { ok: false, mensaje: 'Falta la fecha.' };
  if (!(valor > 0)) return { ok: false, mensaje: 'El valor no es válido.' };
  const { error } = await supabase.rpc('subir_factura_telefono', {
    p_id: campo('id'), p_linea: campo('linea'), p_nombre: campo('nombre'), p_fecha: campo('fecha'),
    p_periodo: /^\d{4}-\d{2}$/.test(campo('periodo')) ? campo('periodo') : '', p_numero: campo('numero'), p_monto: valor,
    p_estado: campo('estado') === 'SIN_PAGAR' ? 'SIN_PAGAR' : 'PAID', p_archivo: campo('ruta'),
  });
  if (error) return { ok: false, mensaje: 'No se pudo guardar: ' + error.message };
  revalidatePath('/gastos');
  return { ok: true, mensaje: 'Guardada.' };
}

export async function borrarFacturaTelefono(datos: FormData) {
  if (MODO_EJEMPLO) return;
  const supabase = await clienteServidor();
  const { data } = await supabase.auth.getClaims();
  if (!esDelEquipo((data?.claims?.email as string | undefined) ?? '')) return;
  const id = String(datos.get('id') ?? '');
  const { data: fila } = await supabase.from('proveedor_factura').select('archivo').eq('id', id).maybeSingle();
  const { error } = await supabase.rpc('borrar_factura_telefono', { p_id: id });
  // El archivo también se borra (el equipo solo puede borrar en la carpeta telefonos/ del bucket).
  if (!error && fila?.archivo?.startsWith('telefonos/')) await supabase.storage.from('facturas').remove([fila.archivo]);
  revalidatePath('/gastos');
}
