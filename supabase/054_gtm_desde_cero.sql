-- Go to market desde cero (2026-12-13). Pedido de Jessica: "vamos a empezar todo este proceso muy de cero ... super medido desde ahora".
--   gtm_arranque: una sola fila con la fecha de arranque, las oportunidades de antes que sí siguen vivas (hoy solo Seguros Mundial)
--     y la fecha de envío del correo del informe (vacía hasta que salga). Lo creado antes del arranque no cuenta en embudo,
--     canales, velocidad, activas ni quietas; aparece solo como resumen "antes del arranque".
--   gtm_referente: los hitos reales de la última venta (Auxilia), sacados del correo y el calendario, como base del ciclo de ventas.
--   tablero_gtm: devuelve además arranque, mes_en_curso (facturación parcial del mes) y referente.
-- Se corre una vez en el editor SQL de Supabase. Es idempotente. Para cambiar el arranque o marcar el envío:
--   update gtm_arranque set informe_envio = '2026-12-15' where id = 1;

create table if not exists gtm_arranque (
  id int primary key default 1 check (id = 1),
  fecha date not null,
  leads_previos bigint[] not null default '{}',
  informe_envio date,
  nota text
);
insert into gtm_arranque (id, fecha, leads_previos, nota)
values (1, '2026-12-14', '{8344780}', 'Arranque desde cero. De antes solo sigue viva Seguros Mundial; lo demás de Kommo estaba quieto.')
on conflict (id) do nothing;

create table if not exists gtm_referente (
  cliente text not null,
  orden int not null,
  fase text not null,
  hito text not null,
  fecha date not null,
  nota text,
  primary key (cliente, orden)
);
delete from gtm_referente where cliente = 'Auxilia';
insert into gtm_referente (cliente, orden, fase, hito, fecha, nota) values
  ('Auxilia', 1, 'Descubrimiento', 'Primer contacto: Alfredo García escribe por LinkedIn', '2026-07-13', 'Llegó por LinkedIn, él buscó a Wip'),
  ('Auxilia', 2, 'Descubrimiento', 'Reunión de acercamiento', '2026-07-14', 'Ese mismo día Alfredo envió los dos modelos de operación de Auxilia'),
  ('Auxilia', 3, 'Descubrimiento', 'Demo de la plataforma (segunda sesión)', '2026-07-17', null),
  ('Auxilia', 4, 'Descubrimiento', 'Sesión de propuesta comercial', '2026-07-21', null),
  ('Auxilia', 5, 'Propuesta', 'Respuesta sobre migración y documentación técnica', '2026-08-11', null),
  ('Auxilia', 6, 'Propuesta', 'Presentación a Seguros Crecer, cliente de Auxilia', '2026-08-14', 'Auxilia llevó a Wip ante su cliente'),
  ('Auxilia', 7, 'Propuesta', 'Reunión de alcance de la migración', '2026-08-26', 'Pidieron cotización formal el 25 de agosto'),
  ('Auxilia', 8, 'Propuesta', 'Propuesta con alcance completo publicada', '2026-08-30', '/cotizaciones/auxilia01'),
  ('Auxilia', 9, 'Propuesta', 'Revisión de la propuesta con Alfredo', '2026-09-02', null),
  ('Auxilia', 10, 'Negociación', 'Acuerdo de confidencialidad enviado', '2026-09-25', 'Lo aprobaron el 6 de octubre'),
  ('Auxilia', 11, 'Negociación', 'Contrato y orden de servicio enviados', '2026-10-07', 'Revisión de precio el 8 de octubre, ajustes del 13 al 19'),
  ('Auxilia', 12, 'Negociación', 'Términos aceptados: cierre', '2026-10-28', 'Tres rondas con el área legal de Auxilia'),
  ('Auxilia', 13, 'Implementación', 'Cronograma de implementación acordado', '2026-10-30', null),
  ('Auxilia', 14, 'Implementación', 'Inicio de la parametrización', '2026-11-02', null),
  ('Auxilia', 15, 'Implementación', 'Primera factura (FEE 179)', '2026-11-13', null),
  ('Auxilia', 16, 'Implementación', 'Capacitación del equipo de Auxilia', '2026-11-17', 'Del 17 al 23 de noviembre'),
  ('Auxilia', 17, 'Implementación', 'Pago recibido', '2026-11-24', 'Por tarjeta de crédito'),
  ('Auxilia', 18, 'Implementación', 'Inicio de operación', '2026-11-25', 'Fecha del cronograma; capacitación a proveedores el 26');

alter table gtm_arranque enable row level security;
alter table gtm_referente enable row level security;
revoke all on gtm_arranque, gtm_referente from anon, authenticated;

create or replace function tablero_gtm(p_desde date, p_hasta date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  n int := p_hasta - p_desde + 1;
  a_desde date := p_desde - n;
  a_hasta date := p_desde - 1;
  hoy date := (now() at time zone 'America/Bogota')::date;
  embudo bigint := (select embudo_id from kommo_etapa where nombre ilike 'reuni%n hecha' limit 1);
  o_agendada int := (select orden from kommo_etapa where nombre ilike 'reuni%n agendada' and embudo_id = embudo limit 1);
  o_hecha    int := (select orden from kommo_etapa where nombre ilike 'reuni%n hecha' and embudo_id = embudo limit 1);
  o_propuesta int := (select orden from kommo_etapa where nombre ilike 'propuesta%' and embudo_id = embudo limit 1);
  o_cliente  int := 10000;
  ult date := (date_trunc('month', hoy) - interval '1 month')::date;  -- último mes completo
  tasa numeric := coalesce(trm_en(hoy), 3800);
  meta_mensual_usd numeric := 1000000 / 12.0;
  arr date := (select fecha from gtm_arranque where id = 1);
  previos bigint[] := coalesce((select leads_previos from gtm_arranque where id = 1), '{}');
  envio date := (select informe_envio from gtm_arranque where id = 1);
begin
  perform exigir_equipo();
  return (
    with
    llegadas as (
      select c.lead_id, case when e.tipo = 'ganada' then o_cliente else e.orden end orden, min(c.momento) momento
      from kommo_cambio_etapa c join kommo_etapa e on e.etapa_id = c.a_etapa
      where e.tipo in ('abierta', 'ganada') group by 1, 2
    ),
    hitos as (
      select l.lead_id, l.nombre, origen_kommo(l.origen, l.utm_source) origen, l.creado, l.actualizado, l.valor,
             e.nombre etapa, e.tipo, e.orden orden_actual,
             (select min(x.momento) from llegadas x where x.lead_id = l.lead_id and x.orden >= o_agendada) agendada,
             (select min(x.momento) from llegadas x where x.lead_id = l.lead_id and x.orden >= o_hecha) hecha,
             (select min(x.momento) from llegadas x where x.lead_id = l.lead_id and x.orden >= o_propuesta) propuesta,
             (select min(x.momento) from llegadas x where x.lead_id = l.lead_id and x.orden >= o_cliente) cliente
      from kommo_lead l left join kommo_etapa e on e.etapa_id = l.etapa_id
      where l.embudo_id = embudo
    ),
    todas as (
      select h.*, (h.creado at time zone 'America/Bogota')::date d_creado, (h.agendada at time zone 'America/Bogota')::date d_agendada,
             (h.hecha at time zone 'America/Bogota')::date d_hecha, (h.propuesta at time zone 'America/Bogota')::date d_propuesta,
             (h.cliente at time zone 'America/Bogota')::date d_cliente
      from hitos h
    ),
    -- Arranque desde cero: solo cuenta lo creado desde la fecha de arranque y las oportunidades que se traen a propósito.
    dia as (select * from todas where arr is null or d_creado >= arr or lead_id = any(previos)),
    previas as (select * from todas where arr is not null and d_creado < arr and not (lead_id = any(previos))),
    cohorte as (select * from dia where d_creado between p_desde and p_hasta),
    fac as (select mes, cliente, a_pesos(valor, moneda, mes) cop from facturacion),
    mrr as (select mes, sum(cop) cop, count(distinct cliente) clientes from fac group by 1),
    por_cliente as (
      select cliente,
             sum(cop) filter (where mes = ult) ahora,
             sum(cop) filter (where mes between (ult - interval '3 month')::date and (ult - interval '1 month')::date) / 3.0 antes,
             sum(cop) filter (where mes = (ult - interval '12 month')::date) hace_un_ano
      from fac where mes between (ult - interval '12 month')::date and ult group by 1
    ),
    sem as (
      select m.*,
             (select count(*) from dia where d_creado between m.lunes and m.lunes + 6) k_oportunidades,
             (select count(*) from dia where d_hecha between m.lunes and m.lunes + 6) k_reuniones,
             (select count(*) from dia where d_propuesta between m.lunes and m.lunes + 6) k_propuestas,
             (select count(*) from dia where d_cliente between m.lunes and m.lunes + 6) k_cierres
      from meta_comercial_semana m
    ),
    lect as (select *, cardinality(capitulos) caps,
                    clics && array['demo-barra','demo-resultados','demo-final','whatsapp','informe-personalizado'] contacto
             from informe_lector)
    select jsonb_build_object(
      'arranque', case when arr is null then null else jsonb_build_object('fecha', arr, 'dias', hoy - arr,
        'traidas', (select coalesce(jsonb_agg(jsonb_build_object('nombre', nombre, 'etapa', etapa, 'creado', d_creado)), '[]'::jsonb) from todas where lead_id = any(previos)),
        'previas_abiertas', (select count(*) from previas where tipo = 'abierta'),
        'previas_quietas', (select count(*) from previas where tipo = 'abierta' and hoy - (actualizado at time zone 'America/Bogota')::date > 14),
        'previas_por_etapa', (select coalesce(jsonb_agg(jsonb_build_object('etapa', etapa, 'oportunidades', c) order by o desc), '[]'::jsonb)
                              from (select etapa, max(orden_actual) o, count(*) c from previas where tipo = 'abierta' group by 1) x)) end,
      'mes_en_curso', (select jsonb_build_object('mes', date_trunc('month', hoy)::date, 'cop', round(coalesce(sum(cop), 0)), 'usd', round(coalesce(sum(cop), 0) / tasa),
                         'clientes', count(distinct cliente)) from fac where mes = date_trunc('month', hoy)::date),
      'referente', (select coalesce(jsonb_agg(jsonb_build_object('cliente', cliente, 'orden', orden, 'fase', fase, 'hito', hito, 'fecha', fecha, 'nota', nota,
                      'desde_inicio', desde_inicio, 'desde_anterior', desde_anterior) order by cliente, orden), '[]'::jsonb)
                    from (select *, fecha - first_value(fecha) over w desde_inicio, fecha - lag(fecha) over w desde_anterior
                          from gtm_referente window w as (partition by cliente order by orden)) x),
      'hoy', hoy, 'tasa', round(tasa), 'meta_mensual_usd', round(meta_mensual_usd), 'ultimo_mes', ult,
      'kpis', jsonb_build_object(
        'nuevas',       (select count(*) from dia where d_creado between p_desde and p_hasta),
        'nuevas_ant',   (select count(*) from dia where d_creado between a_desde and a_hasta),
        'reuniones',    (select count(*) from dia where d_hecha between p_desde and p_hasta),
        'reuniones_ant',(select count(*) from dia where d_hecha between a_desde and a_hasta),
        'propuestas',   (select count(*) from dia where d_propuesta between p_desde and p_hasta),
        'propuestas_ant',(select count(*) from dia where d_propuesta between a_desde and a_hasta),
        'clientes',     (select count(*) from dia where d_cliente between p_desde and p_hasta),
        'clientes_ant', (select count(*) from dia where d_cliente between a_desde and a_hasta),
        'abiertas',     (select count(*) from dia where tipo = 'abierta'),
        'valor_abierto',(select coalesce(sum(valor), 0) from dia where tipo = 'abierta'),
        'quietas',      (select count(*) from dia where tipo = 'abierta' and hoy - (actualizado at time zone 'America/Bogota')::date > 14)
      ),
      -- 1. Ritmo hacia US$1M
      'ritmo', jsonb_build_object(
        'mrr_cop',  (select round(cop) from mrr where mes = ult),
        'mrr_usd',  (select round(cop / tasa) from mrr where mes = ult),
        'clientes', (select clientes from mrr where mes = ult),
        'serie', (select coalesce(jsonb_agg(jsonb_build_object('mes', mes, 'cop', round(cop), 'usd', round(cop / tasa), 'clientes', clientes) order by mes), '[]'::jsonb)
                  from mrr where mes between (ult - interval '11 month')::date and ult)
      ),
      -- 2. Meta comercial: semana en curso, periodo y año
      'semanas', (
        select coalesce(jsonb_agg(jsonb_build_object('lunes', lunes, 'semana', semana,
                 'contactos_meta', round(contactos_meta, 1), 'contactos_real', contactos_real,
                 'reuniones_meta', round(reuniones_meta, 1), 'reuniones_real', reuniones_real, 'reuniones_kommo', k_reuniones,
                 'oportunidades_meta', round(oportunidades_meta, 1), 'oportunidades_real', oportunidades_real, 'oportunidades_kommo', k_oportunidades,
                 'propuestas_meta', round(propuestas_meta, 1), 'propuestas_real', propuestas_real, 'propuestas_kommo', k_propuestas,
                 'cierres_meta', round(cierres_meta, 1), 'cierres_real', cierres_real, 'cierres_kommo', k_cierres, 'nota', nota) order by lunes), '[]'::jsonb)
        from sem where lunes between least(p_desde, hoy - 49) - 6 and greatest(p_hasta, hoy) + 21
      ),
      'acumulado', (
        select jsonb_build_object('desde', min(lunes), 'hasta', max(lunes),
                 'contactos_meta', round(sum(contactos_meta)), 'contactos_real', sum(contactos_real),
                 'reuniones_meta', round(sum(reuniones_meta)), 'reuniones_real', sum(reuniones_real), 'reuniones_kommo', sum(k_reuniones),
                 'oportunidades_meta', round(sum(oportunidades_meta)), 'oportunidades_real', sum(oportunidades_real), 'oportunidades_kommo', sum(k_oportunidades),
                 'propuestas_meta', round(sum(propuestas_meta)), 'propuestas_real', sum(propuestas_real), 'propuestas_kommo', sum(k_propuestas),
                 'cierres_meta', round(sum(cierres_meta)), 'cierres_real', sum(cierres_real), 'cierres_kommo', sum(k_cierres))
        from sem where semana >= 1 and lunes <= hoy
      ),
      -- 3. Embudo por cohorte (oportunidades creadas en el periodo)
      'embudo', jsonb_build_object(
        'creadas',   (select count(*) from cohorte),
        'agendada',  (select count(*) from cohorte where agendada is not null),
        'hecha',     (select count(*) from cohorte where hecha is not null),
        'propuesta', (select count(*) from cohorte where propuesta is not null),
        'cliente',   (select count(*) from cohorte where cliente is not null),
        'perdidas',  (select count(*) from cohorte where tipo = 'perdida'),
        'abiertas',  (select count(*) from cohorte where tipo = 'abierta')
      ),
      -- 4. Canales (cohorte por origen)
      'canales', (
        select coalesce(jsonb_agg(jsonb_build_object('origen', origen, 'nuevas', c, 'reuniones', h, 'propuestas', p, 'clientes', g,
                 'a_reunion', case when c > 0 then round(h::numeric / c, 3) end, 'a_cliente', case when c > 0 then round(g::numeric / c, 3) end,
                 'abiertas', ab, 'valor_ganado', vg) order by c desc, origen), '[]'::jsonb)
        from (select origen, count(*) c, count(hecha) h, count(propuesta) p, count(cliente) g,
                     count(*) filter (where tipo = 'abierta') ab, coalesce(sum(valor) filter (where cliente is not null), 0) vg
              from cohorte group by 1) x
      ),
      -- 5. Velocidad, oportunidades quietas y pérdidas
      'velocidad', jsonb_build_object(
        'a_reunion',   (select round(avg(extract(epoch from hecha - creado) / 86400)::numeric, 1) from dia where d_hecha between p_desde and p_hasta),
        'a_propuesta', (select round(avg(extract(epoch from propuesta - coalesce(hecha, creado)) / 86400)::numeric, 1) from dia where d_propuesta between p_desde and p_hasta),
        'a_cierre',    (select round(avg(extract(epoch from cliente - coalesce(propuesta, hecha, creado)) / 86400)::numeric, 1) from dia where d_cliente between p_desde and p_hasta),
        'ciclo',       (select round(avg(extract(epoch from cliente - creado) / 86400)::numeric, 1) from dia where d_cliente between p_desde and p_hasta)
      ),
      'activas', (
        select coalesce(jsonb_agg(jsonb_build_object('nombre', nombre, 'etapa', etapa, 'origen', origen, 'valor', valor,
                 'creado', d_creado, 'actualizado', (actualizado at time zone 'America/Bogota')::date,
                 'dias_quieta', hoy - (actualizado at time zone 'America/Bogota')::date) order by orden_actual desc, actualizado), '[]'::jsonb)
        from dia where tipo = 'abierta' and orden_actual >= o_hecha
      ),
      'quietas', (
        select coalesce(jsonb_agg(jsonb_build_object('nombre', nombre, 'etapa', etapa, 'origen', origen,
                 'dias_quieta', hoy - (actualizado at time zone 'America/Bogota')::date) order by actualizado), '[]'::jsonb)
        from dia where tipo = 'abierta' and hoy - (actualizado at time zone 'America/Bogota')::date > 14
      ),
      'perdidas', (
        select coalesce(jsonb_agg(jsonb_build_object('motivo', motivo, 'oportunidades', c) order by c desc), '[]'::jsonb)
        from (select coalesce(nullif(l.motivo_perdida, ''), 'Sin motivo') motivo, count(*) c
              from kommo_lead l join kommo_etapa e on e.etapa_id = l.etapa_id
              where l.embudo_id = embudo and e.tipo = 'perdida' and (l.cerrado at time zone 'America/Bogota')::date between greatest(p_desde, coalesce(arr, p_desde)) and p_hasta
              group by 1) x
      ),
      -- 6. Informe Panorama
      'informe', jsonb_build_object(
        'listos',     (select count(*) from lect where fuente = 'brevo'),
        'envio',      coalesce(envio, (select min(primera_apertura at time zone 'America/Bogota')::date from lect where fuente = 'brevo')),
        'enviados',   case when envio is not null or exists (select 1 from lect where fuente = 'brevo' and aperturas > 0)
                           then (select count(*) from lect where fuente = 'brevo') else 0 end,
        'descargas',  (select count(*) from lect where fuente = 'formulario'),
        'abrieron',   (select count(*) from lect where aperturas > 0),
        'a_fondo',    (select count(*) from lect where caps >= 6),
        'contacto',   (select count(*) from lect where contacto),
        'en_kommo',   (select count(*) from lect where kommo_lead_id is not null),
        'abrieron_periodo', (select count(*) from lect where (primera_apertura at time zone 'America/Bogota')::date between p_desde and p_hasta),
        'por_lista', (select coalesce(jsonb_agg(jsonb_build_object('lista', lista, 'enviados', e, 'abrieron', a, 'a_fondo', f, 'contacto', k,
                        'tasa', case when e > 0 then round(a::numeric / e, 3) end) order by e desc), '[]'::jsonb)
                      from (select coalesce(nullif(lista, ''), fuente, 'Sin lista') lista, count(*) e, count(*) filter (where aperturas > 0) a,
                                   count(*) filter (where caps >= 6) f, count(*) filter (where contacto) k from lect group by 1) x),
        'calientes', (select coalesce(jsonb_agg(jsonb_build_object('empresa', coalesce(nullif(empresa, ''), split_part(correo, '@', 2)), 'lista', coalesce(nullif(lista, ''), fuente),
                        'capitulos', caps, 'aperturas', aperturas, 'contacto', contacto, 'ultima', (ultima_apertura at time zone 'America/Bogota')::date)
                        order by contacto desc, caps desc, ultima_apertura desc), '[]'::jsonb)
                      from (select * from lect where aperturas > 0 order by contacto desc, caps desc, ultima_apertura desc limit 15) x)
      ),
      -- 7. Expansión y retención (último mes completo frente al promedio de los 3 meses anteriores)
      'expansion', jsonb_build_object(
        'crecen',  (select count(*) from por_cliente where antes > 0 and ahora > antes * 1.1),
        'iguales', (select count(*) from por_cliente where antes > 0 and ahora between antes * 0.9 and antes * 1.1),
        'bajan',   (select count(*) from por_cliente where antes > 0 and ahora < antes * 0.9 and ahora > 0),
        'nuevos',  (select count(*) from por_cliente where coalesce(antes, 0) = 0 and ahora > 0),
        'salieron',(select count(*) from por_cliente where antes > 0 and coalesce(ahora, 0) = 0),
        'nrr_12m', (select round(sum(coalesce(ahora, 0)) / nullif(sum(hace_un_ano), 0), 3) from por_cliente where hace_un_ano > 0),
        'clientes', (select coalesce(jsonb_agg(jsonb_build_object('cliente', cliente, 'ahora', round(coalesce(ahora, 0)), 'antes', round(coalesce(antes, 0)),
                       'cambio', case when antes > 0 then round(coalesce(ahora, 0) / antes - 1, 3) end) order by coalesce(ahora, 0) desc), '[]'::jsonb)
                     from por_cliente where coalesce(ahora, 0) > 0 or coalesce(antes, 0) > 0)
      )
    )
  );
end $$;

revoke all on function tablero_gtm(date, date) from public, anon;
grant execute on function tablero_gtm(date, date) to authenticated;
