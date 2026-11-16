-- Gastos › Teléfonos (2026-11-16): al borrar una factura subida a mano también se borra su archivo del bucket (carpeta
-- telefonos/, solo el equipo).
drop policy if exists facturas_equipo_borra_telefonos on storage.objects;
create policy facturas_equipo_borra_telefonos on storage.objects for delete to authenticated
  using (bucket_id = 'facturas' and (storage.foldername(name))[1] = 'telefonos' and es_equipo_wip());
