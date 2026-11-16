-- Operaciones › Gastos › Teléfonos (2026-11-16): las líneas celulares de la empresa, una pestaña por línea (proveedor
-- 'telefono-<número>' en proveedor_factura). Los operadores no mandan las facturas a misha@wiptool.com, así que se suben a
-- mano desde el tablero: el navegador sube el archivo al bucket "facturas" (carpeta telefonos/, solo el equipo) y luego
-- guarda la fila con subir_factura_telefono. Se aceptan PDF y fotos (comprobantes de recarga de las líneas prepago).
update storage.buckets set allowed_mime_types = array['application/pdf', 'text/csv', 'image/png', 'image/jpeg', 'image/webp']
 where id = 'facturas';

drop policy if exists facturas_equipo_sube_telefonos on storage.objects;
create policy facturas_equipo_sube_telefonos on storage.objects for insert to authenticated
  with check (bucket_id = 'facturas' and (storage.foldername(name))[1] = 'telefonos' and es_equipo_wip());

-- Guarda (o reemplaza, con el mismo p_id) una factura o recarga de una línea. p_estado: 'PAID' (pagada) o 'SIN_PAGAR'.
create or replace function subir_factura_telefono(p_id text, p_linea text, p_nombre text, p_fecha date, p_periodo text,
  p_numero text, p_monto numeric, p_estado text, p_archivo text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform exigir_equipo();
  if p_linea !~ '^\d{10}$' then raise exception 'Línea no válida: %', p_linea; end if;
  if p_estado not in ('PAID', 'SIN_PAGAR') then raise exception 'Estado no válido: %', p_estado; end if;
  if p_archivo <> '' and p_archivo not like 'telefonos/' || p_linea || '/%' then raise exception 'Archivo fuera de la carpeta de la línea'; end if;
  insert into proveedor_factura (id, proveedor, cuenta, numero, fecha, periodo, monto, moneda, archivo, estado, correo_url, actualizado)
  values (p_id, 'telefono-' || p_linea, p_nombre, coalesce(p_numero, ''), p_fecha, coalesce(p_periodo, ''), p_monto, 'COP',
          coalesce(p_archivo, ''), p_estado, '', now())
  on conflict (id) do update set cuenta = excluded.cuenta, numero = excluded.numero, fecha = excluded.fecha,
    periodo = excluded.periodo, monto = excluded.monto, estado = excluded.estado,
    archivo = case when excluded.archivo = '' then proveedor_factura.archivo else excluded.archivo end, actualizado = now();
end $$;
revoke all on function subir_factura_telefono(text, text, text, date, text, text, numeric, text, text) from anon;

-- Borra una factura subida a mano (solo de las líneas de teléfono; el archivo lo borra la acción del tablero, 040).
create or replace function borrar_factura_telefono(p_id text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform exigir_equipo();
  delete from proveedor_factura where id = p_id and proveedor like 'telefono-%';
  if not found then raise exception 'No existe la factura %', p_id; end if;
end $$;
revoke all on function borrar_factura_telefono(text) from anon;
