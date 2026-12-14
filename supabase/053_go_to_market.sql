-- Go to market (2026-12-13): pedido de Jessica, "en tablero armemos un espacio con los indicadores de este proceso y que se
-- llame go to market, queremos medir esto a detalle". Mide el camino completo, del primer contacto al cliente que crece:
--   1. Ritmo hacia US$1M de ingreso recurrente anual en diciembre de 2027 (tabla facturacion, que llena Siigo).
--   2. Meta comercial de la semana contra lo real (meta_comercial_semana de 051, con los reales que Jessica escribe en la hoja
--      Seguimiento semanal) y lo que Kommo registró solo en esas mismas semanas.
--   3. Embudo por cohorte: de las oportunidades creadas en el periodo, cuántas llegaron a reunión, propuesta y cliente.
--   4. Canales: lo mismo por origen de Kommo, para saber qué canal trae reuniones y cuál cierra.
--   5. Velocidad entre etapas, oportunidades quietas (sin movimiento) y motivos de pérdida.
--   6. Informe Panorama como gancho: lectores, quién leyó a fondo y quién pidió contacto.
--   7. Expansión: clientes que crecen, se mantienen, bajan, entran o salen, y retención neta de ingresos a 12 meses.
-- Solo el embudo principal de Kommo (el de ventas). Se corre una vez en el editor SQL de Supabase. Es idempotente.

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
    dia as (
      select h.*, (h.creado at time zone 'America/Bogota')::date d_creado, (h.agendada at time zone 'America/Bogota')::date d_agendada,
             (h.hecha at time zone 'America/Bogota')::date d_hecha, (h.propuesta at time zone 'America/Bogota')::date d_propuesta,
             (h.cliente at time zone 'America/Bogota')::date d_cliente
      from hitos h
    ),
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
              where l.embudo_id = embudo and e.tipo = 'perdida' and (l.cerrado at time zone 'America/Bogota')::date between p_desde and p_hasta
              group by 1) x
      ),
      -- 6. Informe Panorama
      'informe', jsonb_build_object(
        'enviados',   (select count(*) from lect where fuente = 'brevo'),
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
