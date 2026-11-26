-- Links de interés › Proyectos (2026-11-26): las presentaciones de proyectos con clientes van en la misma tabla
-- propuestas con tipo = 'Proyecto'; la pestaña Propuestas las excluye y la pestaña Proyectos muestra solo esas.
insert into propuestas (cliente, documento, tipo, enlace, fecha, actualizado_por)
select 'Auxilia', 'Mejorar procesos Auxilia', 'Proyecto', 'https://www.wiptool.com/cotizaciones/auxilia01/procesos', '2026-11-26', 'carga inicial'
where not exists (select 1 from propuestas p where p.enlace = 'https://www.wiptool.com/cotizaciones/auxilia01/procesos');
