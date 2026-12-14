// Páginas del tablero, en secciones que se cambian con el selector de la barra lateral: WIP General (indicadores de la
// empresa), Marketing (sitio, pauta, correo, embudo…) y Operaciones (uso de la plataforma WIP, con datos de su base MongoDB).
export type Seccion = 'general' | 'marketing' | 'operaciones';
// menu: nombre en la barra lateral, si es distinto del título de la página.
export interface Pagina { id: string; titulo: string; sub: string; seccion?: Seccion; etapa?: string; puntos?: string[]; menu?: string }

export const SECCIONES: { id: Seccion; titulo: string; inicio: string }[] = [
  { id: 'general', titulo: 'WIP General', inicio: 'general' },
  { id: 'marketing', titulo: 'Marketing', inicio: 'resumen' },
  { id: 'operaciones', titulo: 'Operaciones', inicio: 'servicios' },
];

export const PAGINAS: Pagina[] = [
  { id: 'general', titulo: 'WIP General', menu: 'Indicadores', sub: 'Servicios registrados, crecimiento, clientes, retención, embudo y unidad económica de WIP', seccion: 'general' },
  { id: 'go-to-market', titulo: 'Go to market', sub: 'Del primer contacto al cliente que crece: ritmo hacia US$1M, meta de la semana, embudo, canales, informe y expansión', seccion: 'general' },
  { id: 'resumen', titulo: 'Resumen', sub: 'Visitas al sitio, conversiones y de dónde llegan' },
  { id: 'sitio', titulo: 'Sitio web', sub: 'Qué hace la gente en wiptool.com' },
  { id: 'seo', titulo: 'SEO sitio web', sub: 'Cómo nos encuentran en Google: wiptool.com' },
  { id: 'seo-plataforma', titulo: 'SEO plataforma', sub: 'Cómo nos encuentran en Google: platform.wiptool.com' },
  { id: 'pauta', titulo: 'Pauta', sub: 'Meta Ads, Google Ads e inversión total en pesos' },
  { id: 'email', titulo: 'Email marketing', sub: 'Correos de Brevo: automatizaciones, campañas y clics' },
  { id: 'prospeccion', titulo: 'Prospección', sub: 'Correos en frío de Explee: respuestas, leads calientes y costo' },
  { id: 'embudo', titulo: 'Embudo', sub: 'Oportunidades de Kommo por etapa y origen, y lo que cuesta cada reunión y cada cliente' },
  { id: 'agente', titulo: 'Agente de WhatsApp', sub: 'Conversaciones que atiende el agente con Claude: respuestas, traspasos a una persona y reuniones' },
  { id: 'costos', titulo: 'Costos de marketing', sub: 'Licencias, consumo, pauta y pagos: todo lo que cuesta el marketing, mes a mes' },
  { id: 'inversion', titulo: 'Inversión', sub: 'Facturas y cobros de la pauta y de las herramientas de marketing: Meta, Kommo, n8n, Brevo y más' },
  { id: 'links', titulo: 'Links de interés', sub: 'Accionadores que suman datos en Analytics, propuestas enviadas a clientes y proyectos en curso' },
  { id: 'servicios', titulo: 'Servicios', sub: 'Servicios que se crean cada mes en la plataforma WIP, en total y por cliente', seccion: 'operaciones' },
  { id: 'descargas', titulo: 'Descargas de la app', menu: 'Descargas app', sub: 'Descargas de la app WIP Colaboradores en Google Play (Android) y App Store (iOS), por día y por país', seccion: 'operaciones' },
  { id: 'gastos', titulo: 'Gastos', sub: 'Facturas, pagos y cobros rechazados de los proveedores de la plataforma', seccion: 'operaciones' },
  { id: 'pendientes-misha', titulo: 'Pendientes Misha', sub: 'Correos que le piden algo a Misha, resumidos por Claude: hechos, descartados o con una instrucción para Claude', seccion: 'operaciones' },
];

export const PROXIMAS: Pagina[] = [];

export const seccionDe = (p?: Pagina): Seccion => p?.seccion ?? 'marketing';
export const buscarPagina = (id: string) => [...PAGINAS, ...PROXIMAS].find((p) => p.id === id);
