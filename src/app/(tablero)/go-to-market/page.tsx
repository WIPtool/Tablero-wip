import type { Metadata } from 'next';
import { Encabezado, Cifras, Rejilla, Tarjeta, Aviso } from '@/componentes/Bloques';
import { Tabla } from '@/componentes/Tabla';
import { pedir } from '@/lib/datos';
import { num, pct, pesos, fechaLarga, mesLargo, mesCorto } from '@/lib/formato';
import { leerRango, type ParametrosBusqueda } from '@/lib/rango';
import { buscarPagina } from '@/lib/paginas';

export const metadata: Metadata = { title: 'Go to market' };

// Respuesta de tablero_gtm (supabase/053_go_to_market.sql).
type N = number | null;
interface Semana {
  lunes: string; semana: number; nota: string | null;
  contactos_meta: N; contactos_real: N;
  reuniones_meta: N; reuniones_real: N; reuniones_kommo: N;
  oportunidades_meta: N; oportunidades_real: N; oportunidades_kommo: N;
  propuestas_meta: N; propuestas_real: N; propuestas_kommo: N;
  cierres_meta: N; cierres_real: N; cierres_kommo: N;
}
interface Gtm {
  hoy: string; tasa: number; meta_mensual_usd: number; ultimo_mes: string;
  kpis: Record<string, N>;
  ritmo: { mrr_cop: N; mrr_usd: N; clientes: N; serie: { mes: string; cop: number; usd: number; clientes: number }[] };
  semanas: Semana[];
  acumulado: Partial<Semana> & { desde: string | null; hasta: string | null };
  embudo: { creadas: number; agendada: number; hecha: number; propuesta: number; cliente: number; perdidas: number; abiertas: number };
  canales: { origen: string; nuevas: number; reuniones: number; propuestas: number; clientes: number; a_reunion: N; a_cliente: N; abiertas: number; valor_ganado: number }[];
  velocidad: { a_reunion: N; a_propuesta: N; a_cierre: N; ciclo: N };
  activas: { nombre: string; etapa: string; origen: string; valor: number; creado: string; actualizado: string; dias_quieta: number }[];
  quietas: { nombre: string; etapa: string; origen: string; dias_quieta: number }[];
  perdidas: { motivo: string; oportunidades: number }[];
  informe: {
    enviados: number; descargas: number; abrieron: number; a_fondo: number; contacto: number; en_kommo: number; abrieron_periodo: number;
    por_lista: { lista: string; enviados: number; abrieron: number; a_fondo: number; contacto: number; tasa: N }[];
    calientes: { empresa: string; lista: string; capitulos: number; aperturas: number; contacto: boolean; ultima: string }[];
  };
  expansion: { crecen: number; iguales: number; bajan: number; nuevos: number; salieron: number; nrr_12m: N;
    clientes: { cliente: string; ahora: number; antes: number; cambio: N }[] };
}

const usd = (v: N | undefined) => (v == null ? '—' : 'US$ ' + num(v));
const dias = (v: N) => (v == null ? '—' : `${v.toLocaleString('es-CO')} ${v === 1 ? 'día' : 'días'}`);
const uno = (v: N | undefined) => (v == null ? '—' : v.toLocaleString('es-CO', { maximumFractionDigits: 1 }));
const tasaDe = (a: number, b: number) => (b > 0 ? a / b : null);

// Meta y real de una semana en una sola celda: "real / meta", con lo que registró Kommo entre paréntesis.
function MetaReal({ meta, real, kommo }: { meta: N | undefined; real: N | undefined; kommo?: N }) {
  const r = real ?? null;
  const color = r == null || meta == null ? '' : r >= meta ? 'text-bueno' : r >= meta * 0.7 ? 'text-aviso' : 'text-malo';
  return (
    <span className="whitespace-nowrap tabular-nums">
      <b className={`font-semibold ${color}`}>{r == null ? '—' : uno(r)}</b>
      <span className="text-suave"> / {uno(meta)}</span>
      {kommo != null && <span className="text-tenue"> · K {num(kommo)}</span>}
    </span>
  );
}

const th = 'border-b border-linea px-2 py-1.5 text-left text-xs font-medium text-suave';
const td = 'border-b border-reja px-2 py-2 align-top text-[13px]';

export default async function PaginaGoToMarket({ searchParams }: { searchParams: Promise<ParametrosBusqueda> }) {
  const rango = leerRango(await searchParams);
  const d = await pedir<Gtm>('tablero_gtm', { p_desde: rango.desde, p_hasta: rango.hasta });
  const k = d.kpis, r = d.ritmo, e = d.embudo, inf = d.informe, x = d.expansion;

  // Ritmo hacia US$1M: lo que falta y cuánto hay que sumar cada mes hasta diciembre de 2027.
  const metaMes = d.meta_mensual_usd;
  const avance = r.mrr_usd != null ? r.mrr_usd / metaMes : null;
  const mesesRestantes = Math.max(1, (2027 - Number(d.ultimo_mes.slice(0, 4))) * 12 + (12 - Number(d.ultimo_mes.slice(5, 7))));
  const sumarPorMes = r.mrr_usd != null ? Math.max(0, (metaMes - r.mrr_usd) / mesesRestantes) : null;
  const maxUsd = Math.max(metaMes, ...r.serie.map((m) => m.usd));

  const pasos = [
    { etiqueta: 'Oportunidades creadas', n: e.creadas },
    { etiqueta: 'Reunión agendada', n: e.agendada },
    { etiqueta: 'Reunión hecha', n: e.hecha },
    { etiqueta: 'Propuesta enviada', n: e.propuesta },
    { etiqueta: 'Cliente', n: e.cliente },
  ];
  const sinOrigen = d.canales.find((c) => c.origen === 'Sin origen');
  const semanaActual = d.semanas.filter((s) => s.lunes <= d.hoy).at(-1);
  const a = d.acumulado;

  return (
    <>
      <Encabezado pagina={buscarPagina('go-to-market')!} rango={rango} />
      <Cifras items={[
        { etiqueta: `Ingreso recurrente de ${mesLargo(d.ultimo_mes)}`, valor: r.mrr_usd, formato: usd, principal: true,
          nota: `${pesos(r.mrr_cop)} · ${num(r.clientes)} clientes` },
        { etiqueta: 'Avance hacia US$1M al año', valor: avance, formato: pct, nota: `Meta: ${usd(metaMes)} al mes en diciembre de 2027` },
        { etiqueta: 'Oportunidades nuevas', valor: k.nuevas, anterior: k.nuevas_ant },
        { etiqueta: 'Reuniones hechas', valor: k.reuniones, anterior: k.reuniones_ant },
        { etiqueta: 'Propuestas enviadas', valor: k.propuestas, anterior: k.propuestas_ant },
        { etiqueta: 'Clientes nuevos', valor: k.clientes, anterior: k.clientes_ant },
      ]} />

      <Rejilla>
        {/* 1. Ritmo */}
        <Tarjeta titulo="1 · Ritmo hacia US$1M" col={7} nota={`Ingreso recurrente por mes, en dólares a ${pesos(d.tasa)}. Sale de Siigo.`}>
          <div className="flex flex-col gap-1.5">
            {r.serie.map((m) => (
              <div key={m.mes} className="grid grid-cols-[72px_1fr_96px] items-center gap-2 text-[13px]">
                <span className="text-suave">{mesCorto(m.mes)}</span>
                <span className="h-3 rounded-sm bg-reja"><i className="block h-3 rounded-sm bg-[var(--serie-1)]" style={{ width: `${(m.usd / maxUsd) * 100}%` }} /></span>
                <span className="text-right tabular-nums">{usd(m.usd)}</span>
              </div>
            ))}
            <div className="grid grid-cols-[72px_1fr_96px] items-center gap-2 text-[13px]">
              <span className="font-semibold">Meta dic 27</span>
              <span className="h-3 rounded-sm border border-dashed border-linea" />
              <span className="text-right font-semibold tabular-nums">{usd(metaMes)}</span>
            </div>
          </div>
        </Tarjeta>
        <Tarjeta titulo="Lo que falta" col={5}>
          <dl className="flex flex-col">
            {[
              ['Falta por mes para la meta', usd(r.mrr_usd != null ? metaMes - r.mrr_usd : null)],
              ['Meses hasta diciembre de 2027', num(mesesRestantes)],
              ['Hay que sumar cada mes', usd(sumarPorMes)],
              ['Equivale a cuentas de US$1.700 al mes', uno(sumarPorMes != null ? sumarPorMes / 1700 : null)],
              ['Retención neta de ingresos a 12 meses', pct(x.nrr_12m)],
            ].map(([t, v]) => (
              <div key={t} className="flex items-baseline justify-between gap-4 border-b border-reja py-2.5 last:border-0">
                <dt className="text-[13px] text-suave">{t}</dt>
                <dd className="whitespace-nowrap font-display text-lg font-bold tabular-nums">{v}</dd>
              </div>
            ))}
          </dl>
        </Tarjeta>

        {/* 2. Meta de la semana */}
        <Tarjeta titulo="2 · Meta comercial por semana" nota="Real / meta. Lo real lo escribes en la hoja Seguimiento semanal; «K» es lo que registró Kommo esa semana.">
          {semanaActual?.nota && <Aviso>Semana {semanaActual.semana}: {semanaActual.nota}</Aviso>}
          <div className="overflow-x-auto">
            <table className="w-full min-w-[760px] border-collapse">
              <thead><tr>{['Semana', 'Contactos', 'Reuniones', 'Oportunidades', 'Propuestas', 'Cierres'].map((h) => <th key={h} className={th}>{h}</th>)}</tr></thead>
              <tbody>
                {d.semanas.map((s) => (
                  <tr key={s.lunes} className={s.lunes === semanaActual?.lunes ? 'bg-superficie-2' : ''}>
                    <td className={td}><b className="font-semibold">{s.semana === 0 ? 'Arranque' : `S${s.semana}`}</b> <span className="text-suave">{fechaLarga(s.lunes)}</span></td>
                    <td className={td}><MetaReal meta={s.contactos_meta} real={s.contactos_real} /></td>
                    <td className={td}><MetaReal meta={s.reuniones_meta} real={s.reuniones_real} kommo={s.reuniones_kommo} /></td>
                    <td className={td}><MetaReal meta={s.oportunidades_meta} real={s.oportunidades_real} kommo={s.oportunidades_kommo} /></td>
                    <td className={td}><MetaReal meta={s.propuestas_meta} real={s.propuestas_real} kommo={s.propuestas_kommo} /></td>
                    <td className={td}><MetaReal meta={s.cierres_meta} real={s.cierres_real} kommo={s.cierres_kommo} /></td>
                  </tr>
                ))}
                {a.desde && (
                  <tr className="font-semibold">
                    <td className={td}>Acumulado 2027</td>
                    <td className={td}><MetaReal meta={a.contactos_meta} real={a.contactos_real} /></td>
                    <td className={td}><MetaReal meta={a.reuniones_meta} real={a.reuniones_real} kommo={a.reuniones_kommo} /></td>
                    <td className={td}><MetaReal meta={a.oportunidades_meta} real={a.oportunidades_real} kommo={a.oportunidades_kommo} /></td>
                    <td className={td}><MetaReal meta={a.propuestas_meta} real={a.propuestas_real} kommo={a.propuestas_kommo} /></td>
                    <td className={td}><MetaReal meta={a.cierres_meta} real={a.cierres_real} kommo={a.cierres_kommo} /></td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>
          {!a.desde && <span className="text-[12.5px] text-suave">Las metas semanales empiezan el lunes 4 de enero de 2027. Antes de eso está la semana de arranque.</span>}
        </Tarjeta>

        {/* 3. Embudo */}
        <Tarjeta titulo="3 · Embudo del periodo" col={7} nota="De las oportunidades creadas en el periodo, cuántas llegaron a cada etapa (hasta hoy).">
          <div className="flex flex-col gap-2">
            {pasos.map((p, i) => {
              const prev = i ? pasos[i - 1].n : null;
              return (
                <div key={p.etiqueta} className="grid grid-cols-[150px_1fr_120px] items-center gap-3 text-[13px]">
                  <span>{p.etiqueta}</span>
                  <span className="h-5 rounded-sm bg-reja"><i className="block h-5 rounded-sm bg-[var(--serie-1)]" style={{ width: `${e.creadas ? Math.max(1, (p.n / e.creadas) * 100) : 0}%` }} /></span>
                  <span className="text-right tabular-nums"><b className="font-semibold">{num(p.n)}</b>{prev != null && <span className="text-suave"> · {pct(tasaDe(p.n, prev))}</span>}</span>
                </div>
              );
            })}
            <span className="text-[12.5px] text-suave">De esas, {num(e.abiertas)} siguen abiertas y {num(e.perdidas)} se perdieron. El porcentaje es contra la etapa anterior.</span>
          </div>
        </Tarjeta>
        <Tarjeta titulo="Velocidad" col={5} nota="Días promedio entre etapas, de lo que avanzó en el periodo.">
          <dl className="flex flex-col">
            {[['De oportunidad a reunión hecha', d.velocidad.a_reunion], ['De reunión a propuesta', d.velocidad.a_propuesta],
              ['De propuesta a cierre', d.velocidad.a_cierre], ['Ciclo completo', d.velocidad.ciclo]].map(([t, v]) => (
              <div key={t as string} className="flex items-baseline justify-between gap-4 border-b border-reja py-2.5 last:border-0">
                <dt className="text-[13px] text-suave">{t}</dt>
                <dd className="whitespace-nowrap font-display text-lg font-bold tabular-nums">{dias(v as N)}</dd>
              </div>
            ))}
          </dl>
        </Tarjeta>

        {/* 4. Canales */}
        <Tarjeta titulo="4 · Qué canal trae reuniones y cuál cierra" nota="Oportunidades creadas en el periodo, por el campo Origen de Kommo.">
          {sinOrigen && sinOrigen.nuevas > 0 && (
            <Aviso>{num(sinOrigen.nuevas)} oportunidades no tienen <strong className="font-semibold">Origen</strong> en Kommo. Sin ese campo no se sabe qué canal funciona: llénalo en cada una (Referido, LinkedIn, Correo, Informe, Evento, Red de proveedores…).</Aviso>
          )}
          <Tabla total filas={d.canales} vacio="Sin oportunidades nuevas en este periodo." columnas={[
            { campo: 'origen', etiqueta: 'Canal' },
            { campo: 'nuevas', etiqueta: 'Oportunidades', tipo: 'numero', barra: true },
            { campo: 'reuniones', etiqueta: 'Reuniones', tipo: 'numero' },
            { campo: 'propuestas', etiqueta: 'Propuestas', tipo: 'numero' },
            { campo: 'clientes', etiqueta: 'Clientes', tipo: 'numero' },
            { campo: 'a_reunion', etiqueta: '% a reunión', tipo: 'pct', sinTotal: true },
            { campo: 'a_cliente', etiqueta: '% a cliente', tipo: 'pct', sinTotal: true },
            { campo: 'abiertas', etiqueta: 'Abiertas', tipo: 'numero' },
            { campo: 'valor_ganado', etiqueta: 'Valor ganado', tipo: 'pesos' },
          ]} />
        </Tarjeta>

        {/* 5. Oportunidades en curso */}
        <Tarjeta titulo="5 · Oportunidades en curso" nota="Desde reunión hecha en adelante. Cada una necesita un siguiente paso con fecha.">
          <Tabla orden="dias_quieta" filas={d.activas} vacio="No hay oportunidades con reunión hecha abiertas." columnas={[
            { campo: 'nombre', etiqueta: 'Oportunidad' },
            { campo: 'etapa', etiqueta: 'Etapa' },
            { campo: 'origen', etiqueta: 'Canal' },
            { campo: 'valor', etiqueta: 'Valor', tipo: 'pesos' },
            { campo: 'dias_quieta', etiqueta: 'Días sin movimiento', tipo: 'numero' },
          ]} />
        </Tarjeta>
        <Tarjeta titulo="Quietas más de 14 días" col={6} nota={`${num(k.quietas)} de ${num(k.abiertas)} abiertas`}>
          <Tabla orden="dias_quieta" limite={12} filas={d.quietas} vacio="Ninguna oportunidad abierta lleva más de 14 días quieta." columnas={[
            { campo: 'nombre', etiqueta: 'Oportunidad' },
            { campo: 'etapa', etiqueta: 'Etapa' },
            { campo: 'dias_quieta', etiqueta: 'Días', tipo: 'numero' },
          ]} />
        </Tarjeta>
        <Tarjeta titulo="Perdidas por motivo" col={6} nota="Cerradas como perdidas en el periodo.">
          <Tabla total filas={d.perdidas} vacio="Sin oportunidades perdidas en este periodo." columnas={[
            { campo: 'motivo', etiqueta: 'Motivo' },
            { campo: 'oportunidades', etiqueta: 'Oportunidades', tipo: 'numero', barra: true },
          ]} />
        </Tarjeta>

        {/* 6. Informe */}
        <Tarjeta titulo="6 · Informe Panorama como puerta de entrada" nota={`${num(inf.abrieron_periodo)} lo abrieron por primera vez en el periodo.`}>
          <div className="grid grid-cols-[repeat(auto-fit,minmax(110px,1fr))] gap-3">
            {[['Enviados por correo', inf.enviados], ['Descargas en el sitio', inf.descargas], ['Lo abrieron', inf.abrieron],
              ['Leyeron a fondo', inf.a_fondo], ['Pidieron contacto', inf.contacto], ['En Kommo', inf.en_kommo]].map(([t, v]) => (
              <div key={t as string} className="flex flex-col gap-0.5 rounded-[10px] border border-reja px-3 py-2">
                <span className="text-xs text-suave">{t}</span>
                <span className="font-display text-xl font-bold tabular-nums">{num(v as number)}</span>
              </div>
            ))}
          </div>
          <Tabla filas={inf.por_lista} vacio="Sin lectores todavía." columnas={[
            { campo: 'lista', etiqueta: 'Lista o fuente' },
            { campo: 'enviados', etiqueta: 'Lectores', tipo: 'numero' },
            { campo: 'abrieron', etiqueta: 'Abrieron', tipo: 'numero', barra: true },
            { campo: 'tasa', etiqueta: '% apertura', tipo: 'pct' },
            { campo: 'a_fondo', etiqueta: 'A fondo', tipo: 'numero' },
            { campo: 'contacto', etiqueta: 'Pidieron contacto', tipo: 'numero' },
          ]} />
        </Tarjeta>
        <Tarjeta titulo="Lectores más interesados" nota="A fondo = 6 o más de los 12 capítulos.">
          <Tabla filas={inf.calientes.map((c) => ({ ...c, contacto: c.contacto ? 'Sí' : '' }))} vacio="Todavía nadie ha abierto el informe." columnas={[
            { campo: 'empresa', etiqueta: 'Empresa' },
            { campo: 'capitulos', etiqueta: 'Capítulos', tipo: 'numero' },
            { campo: 'aperturas', etiqueta: 'Visitas', tipo: 'numero' },
            { campo: 'contacto', etiqueta: 'Pidió contacto' },
            { campo: 'ultima', etiqueta: 'Última', tipo: 'fecha' },
          ]} />
        </Tarjeta>

        {/* 7. Expansión */}
        <Tarjeta titulo="7 · Expansión y retención" nota={`${mesLargo(d.ultimo_mes)} frente al promedio de los 3 meses anteriores. Crece o baja = más de 10 %.`}>
          <div className="grid grid-cols-[repeat(auto-fit,minmax(110px,1fr))] gap-3">
            {[['Crecen', x.crecen, 'text-bueno'], ['Se mantienen', x.iguales, ''], ['Bajan', x.bajan, 'text-malo'],
              ['Nuevos', x.nuevos, 'text-bueno'], ['Salieron', x.salieron, 'text-malo']].map(([t, v, c]) => (
              <div key={t as string} className="flex flex-col gap-0.5 rounded-[10px] border border-reja px-3 py-2">
                <span className="text-xs text-suave">{t}</span>
                <span className={`font-display text-xl font-bold tabular-nums ${c}`}>{num(v as number)}</span>
              </div>
            ))}
          </div>
          <Tabla orden="ahora" limite={15} filas={x.clientes} vacio="Sin facturación cargada." columnas={[
            { campo: 'cliente', etiqueta: 'Cliente' },
            { campo: 'ahora', etiqueta: mesLargo(d.ultimo_mes), tipo: 'pesos', barra: true },
            { campo: 'antes', etiqueta: 'Promedio 3 meses antes', tipo: 'pesos' },
            { campo: 'cambio', etiqueta: 'Cambio', tipo: 'pct', sinTotal: true },
          ]} />
        </Tarjeta>
      </Rejilla>
    </>
  );
}
