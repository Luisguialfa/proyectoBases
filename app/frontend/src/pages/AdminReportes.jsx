import { useEffect, useRef, useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import {
    ResponsiveContainer, BarChart, Bar, ComposedChart, Line,
    XAxis, YAxis, CartesianGrid, Tooltip, Legend, ReferenceLine,
} from 'recharts';
import { llamarAPI } from '../api';
import Barra from '../components/Barra';
import { colones } from '../utils';

// Reportes de 06_reportes.sql (Persona 4). La API los sirve en GET /admin/reportes/:id.
//   filtros : qué controles se muestran (cada uno es un parámetro del SP)
//   moneda  : columnas que se muestran en colones ('*' = todas las numéricas, para R2)
//   porcentaje: columnas que se muestran con %
//   fechas  : columnas de fecha que se muestran DD/MM/AAAA (R8)
//   totales : columnas que se suman en la última fila de la tabla
//   grafico : 'barras' (R4) o 'variacion' (R9)
//   excel   : muestra el botón "Exportar a Excel"
const REPORTES = [
    {
        id: 'r1', titulo: 'R1 · Top 5 clientes', archivo: 'R1_TopClientes',
        texto: 'Los 5 clientes que más compraron. Sin año = todos los años.',
        filtros: ['anio'], anioOpcional: true, moneda: ['montoComprado'], excel: true,
    },
    {
        id: 'r2', titulo: 'R2 · Compras por cliente y categoría', archivo: 'R2_ClienteCategoria',
        texto: 'Matriz (PIVOT): una columna por categoría con lo que compró cada cliente en el año.',
        filtros: ['anio'], moneda: '*',
    },
    {
        id: 'r3', titulo: 'R3 · Ventas por marca y mes', archivo: 'R3_VentasMarcaMes',
        texto: 'Ventas de cada marca en los 12 meses del año (los meses sin ventas salen en 0).',
        filtros: ['anio'], moneda: ['totalVentas'], totales: ['totalVentas'],
    },
    {
        id: 'r4', titulo: 'R4 · Evolución mensual', archivo: 'R4_EvolucionMensual',
        texto: 'Ventas, pedidos y ticket promedio de cada mes del año.',
        filtros: ['anio'], moneda: ['ventas', 'ticketPromedio'], totales: ['ventas', 'cantidadPedidos'], grafico: 'barras',
    },
    {
        id: 'r5', titulo: 'R5 · Productos más vendidos', archivo: 'R5_MasVendidos',
        texto: 'Ranking por unidades y por ingresos (RANK). Sale el producto si está en el top en cualquiera de los dos.',
        filtros: ['top'], moneda: ['ingresos'], excel: true,
    },
    {
        id: 'r6', titulo: 'R6 · Inventario crítico', archivo: 'R6_InventarioCritico',
        texto: 'Productos bajo el mínimo, ventas diarias de los 30 días hasta la fecha de corte y reposición sugerida.',
        filtros: ['fechaCorte'],
    },
    {
        id: 'r7', titulo: 'R7 · Rentabilidad', archivo: 'R7_Rentabilidad',
        texto: 'Ingresos, costo histórico, utilidad bruta y margen, por producto o por categoría.',
        filtros: ['agrupar'], moneda: ['ingresos', 'costo', 'utilidadBruta'], porcentaje: ['margenPorcentaje'],
        totales: ['ingresos', 'costo', 'utilidadBruta'],
    },
    {
        id: 'r8', titulo: 'R8 · Clientes sin compras', archivo: 'R8_ClientesSinCompras',
        texto: 'Clientes activos sin pedidos (no cancelados) en el rango. Sin fechas = clientes que nunca han comprado.',
        filtros: ['fechaInicio', 'fechaFin'], fechas: ['fechaRegistro', 'ultimaCompra'], excel: true,
    },
    {
        id: 'r9', titulo: 'R9 · Mes contra mes', archivo: 'R9_MesContraMes',
        texto: 'Cada mes contra el anterior (LAG). En el año actual llega hasta el último mes completo.',
        filtros: ['anio'], moneda: ['ventas', 'ventasMesAnterior', 'variacionAbsoluta'], porcentaje: ['variacionPorcentual'],
        grafico: 'variacion',
    },
];

const MESES = ['Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'];
const FILTROS_INICIALES = { anio: '', top: '10', agrupar: 'PRODUCTO', fechaCorte: '', fechaInicio: '', fechaFin: '' };
const hoy = () => new Date().toLocaleDateString('en-CA'); // AAAA-MM-DD en hora local

// Encabezados que necesitan tilde o un nombre más corto; el resto se arma del nombre
// de la columna: "montoComprado" -> "Monto comprado". Las categorías de R2 quedan igual.
const ETIQUETAS = {
    anio: 'Año',
    sku: 'SKU',
    categoria: 'Categoría',
    variacionAbsoluta: 'Variación absoluta',
    variacionPorcentual: 'Variación %',
    margenPorcentaje: 'Margen %',
    reposicionSugerida: 'Reposición sugerida',
    promedioSalidasDiarias: 'Salidas diarias (prom.)',
    stockMinimo: 'Stock mínimo',
    cantidadPedidos: 'Pedidos',
    rankUnidades: 'Puesto por unidades',
    rankIngresos: 'Puesto por ingresos',
    idCliente: 'ID',
    nombreCompleto: 'Cliente',
    correoCliente: 'Correo',
    fechaRegistro: 'Fecha de registro',
    ultimaCompra: 'Última compra',
};

function etiqueta(clave) {
    if (ETIQUETAS[clave]) return ETIQUETAS[clave];
    const texto = clave.replace(/([a-z])([A-Z])/g, '$1 $2').toLowerCase();
    return texto.charAt(0).toUpperCase() + texto.slice(1);
}

// Colones con el signo menos delante: −₡467 700 (no ₡-467 700)
const monto = (v) => (Number(v) < 0 ? '−' + colones(-v) : colones(v));

const esMoneda = (rep, clave, valor) =>
    rep.moneda === '*' ? typeof valor === 'number' : (rep.moneda || []).includes(clave);

function formatear(rep, clave, valor) {
    if (valor === null || valor === undefined) return clave === 'ultimaCompra' ? 'Nunca' : '—';
    if (clave === 'mes') return MESES[valor - 1] || valor;
    // Fechas de SQL Server: llegan como "AAAA-MM-DDThh:mm:ssZ"; se muestran DD/MM/AAAA
    // tomando solo la parte de la fecha (sin convertir de zona horaria).
    if ((rep.fechas || []).includes(clave)) return String(valor).slice(0, 10).split('-').reverse().join('/');
    if (clave === 'idCliente') return String(valor);
    if ((rep.porcentaje || []).includes(clave)) return Number(valor).toLocaleString('es-CR', { maximumFractionDigits: 2 }) + ' %';
    if (esMoneda(rep, clave, valor)) return monto(valor);
    if (typeof valor === 'number') return valor.toLocaleString('es-CR', { maximumFractionDigits: 2 });
    return String(valor);
}

// Pide un reporte a la API. Solo manda los filtros que tienen valor; los vacíos
// los resuelve el SP con su valor por omisión (año actual, hoy, etc.).
function pedirReporte(rep, f) {
    const q = new URLSearchParams();
    rep.filtros.forEach((nombre) => { if (f[nombre] !== '') q.set(nombre, f[nombre]); });
    return llamarAPI('/admin/reportes/' + rep.id + (q.toString() ? '?' + q : ''));
}

export default function AdminReportes() {
    const [params, setParams] = useSearchParams();
    const reporte = REPORTES.find((r) => r.id === params.get('r')) || REPORTES[0];

    // key={reporte.id}: al cambiar de reporte React crea un panel nuevo, con filtros y
    // resultados en su estado inicial (sin tener que limpiarlos a mano).
    return (
        <div className="min-h-screen bg-slate-100">
            <Barra />
            <main className="max-w-6xl mx-auto p-4 space-y-4">
                <h1 className="text-2xl font-bold text-slate-800">Reportes</h1>
                <PanelReporte key={reporte.id} reporte={reporte} cambiarReporte={(id) => setParams({ r: id })} />
            </main>
        </div>
    );
}

function PanelReporte({ reporte, cambiarReporte }) {
    const [filtros, setFiltros] = useState(FILTROS_INICIALES);
    const [filas, setFilas] = useState([]);
    const [cargando, setCargando] = useState(true);
    const [error, setError] = useState('');
    const ultimaConsulta = useRef(0); // ignora respuestas viejas si se pulsa "Generar" varias veces

    // Al abrir el reporte se genera con los filtros por omisión
    useEffect(() => {
        let vigente = true;
        pedirReporte(reporte, FILTROS_INICIALES)
            .then((datos) => { if (vigente) setFilas(datos || []); })
            .catch((e) => { if (vigente) setError(e.message); })
            .finally(() => { if (vigente) setCargando(false); });
        return () => { vigente = false; };
    }, [reporte]);

    async function enviar(e) {
        e.preventDefault();
        const consulta = ++ultimaConsulta.current;
        setError('');
        setCargando(true);
        try {
            const datos = await pedirReporte(reporte, filtros);
            if (consulta === ultimaConsulta.current) setFilas(datos || []);
        } catch (err) {
            if (consulta === ultimaConsulta.current) { setFilas([]); setError(err.message); }
        } finally {
            if (consulta === ultimaConsulta.current) setCargando(false);
        }
    }

    async function exportarExcel() {
        const XLSX = await import('xlsx'); // se carga solo cuando se usa
        const hoja = XLSX.utils.json_to_sheet(filas);
        const libro = XLSX.utils.book_new();
        XLSX.utils.book_append_sheet(libro, hoja, reporte.archivo.slice(0, 31));
        XLSX.writeFile(libro, reporte.archivo + '_' + hoy() + '.xlsx');
    }

    const cambiar = (campo) => (e) => setFiltros({ ...filtros, [campo]: e.target.value });
    const campo = 'border border-slate-300 rounded-lg px-3 py-2 bg-white';
    const columnas = filas.length > 0 ? Object.keys(filas[0]) : []; // R2 trae columnas dinámicas
    const totales = (reporte.totales || []).filter((c) => columnas.includes(c));

    return (
        <>
                {/* noValidate: los límites (año 2000-2100, top 1-100, fecha no futura) los valida
                    el SP y su mensaje (50401-50404) se muestra tal cual en la página. */}
                <form onSubmit={enviar} noValidate className="bg-white rounded-xl shadow p-4 space-y-3">
                    <div className="flex flex-wrap items-end gap-3">
                        <div className="flex-1 min-w-64">
                            <label className="block text-sm text-slate-600 mb-1">Reporte</label>
                            <select className={campo + ' w-full'} value={reporte.id} onChange={(e) => cambiarReporte(e.target.value)}>
                                {REPORTES.map((r) => <option key={r.id} value={r.id}>{r.titulo}</option>)}
                            </select>
                        </div>

                        {reporte.filtros.includes('anio') && (
                            <div>
                                <label className="block text-sm text-slate-600 mb-1">Año</label>
                                <input type="number" min="2000" max="2100" className={campo + ' w-32'} value={filtros.anio} onChange={cambiar('anio')}
                                    placeholder={reporte.anioOpcional ? 'Todos' : 'Actual'} />
                            </div>
                        )}
                        {reporte.filtros.includes('top') && (
                            <div>
                                <label className="block text-sm text-slate-600 mb-1">Top</label>
                                <input type="number" min="1" max="100" className={campo + ' w-24'} value={filtros.top} onChange={cambiar('top')} />
                            </div>
                        )}
                        {reporte.filtros.includes('agrupar') && (
                            <div>
                                <label className="block text-sm text-slate-600 mb-1">Agrupar por</label>
                                <select className={campo} value={filtros.agrupar} onChange={cambiar('agrupar')}>
                                    <option value="PRODUCTO">Producto</option>
                                    <option value="CATEGORIA">Categoría</option>
                                </select>
                            </div>
                        )}
                        {reporte.filtros.includes('fechaCorte') && (
                            <div>
                                <label className="block text-sm text-slate-600 mb-1">Fecha de corte</label>
                                <input type="date" max={hoy()} className={campo} value={filtros.fechaCorte} onChange={cambiar('fechaCorte')} />
                            </div>
                        )}
                        {reporte.filtros.includes('fechaInicio') && (
                            <div>
                                <label className="block text-sm text-slate-600 mb-1">Desde</label>
                                <input type="date" className={campo} value={filtros.fechaInicio} onChange={cambiar('fechaInicio')} />
                            </div>
                        )}
                        {reporte.filtros.includes('fechaFin') && (
                            <div>
                                <label className="block text-sm text-slate-600 mb-1">Hasta</label>
                                <input type="date" className={campo} value={filtros.fechaFin} onChange={cambiar('fechaFin')} />
                            </div>
                        )}

                        <button type="submit" className="bg-blue-600 text-white font-semibold rounded-lg px-5 py-2 hover:bg-blue-700">Generar</button>
                        {reporte.excel && (
                            <button type="button" onClick={exportarExcel} disabled={filas.length === 0}
                                className="bg-green-600 text-white font-semibold rounded-lg px-5 py-2 hover:bg-green-700 disabled:opacity-50">
                                Exportar a Excel
                            </button>
                        )}
                    </div>
                    <p className="text-sm text-slate-500">{reporte.texto}</p>
                </form>

                {error && <p className="text-sm text-red-600 bg-red-50 rounded-lg p-3">{error}</p>}
                {cargando && <p className="text-slate-500">Cargando...</p>}
                {!cargando && !error && filas.length === 0 && <p className="text-slate-500">El reporte no tiene datos con esos filtros.</p>}

                {!cargando && filas.length > 0 && reporte.grafico && <Grafico tipo={reporte.grafico} filas={filas} />}

                {!cargando && filas.length > 0 && (
                    <div className="bg-white rounded-xl shadow overflow-x-auto">
                        <table className="w-full text-sm">
                            <thead>
                                <tr className="text-left text-slate-500 border-b">
                                    {columnas.map((c) => (
                                        <th key={c} className={'p-3 whitespace-nowrap ' + (typeof filas[0][c] === 'number' && c !== 'mes' ? 'text-right' : '')}>
                                            {etiqueta(c)}
                                        </th>
                                    ))}
                                </tr>
                            </thead>
                            <tbody>
                                {filas.map((f, i) => (
                                    <tr key={i} className="border-b border-slate-100">
                                        {columnas.map((c) => (
                                            <td key={c} className={'px-3 py-2 whitespace-nowrap ' + (typeof f[c] === 'number' && c !== 'mes' ? 'text-right tabular-nums' : '')}>
                                                {formatear(reporte, c, f[c])}
                                            </td>
                                        ))}
                                    </tr>
                                ))}
                            </tbody>
                            {totales.length > 0 && (
                                <tfoot>
                                    <tr className="font-semibold text-slate-800 bg-slate-50">
                                        {columnas.map((c, i) => (
                                            <td key={c} className={'px-3 py-2 whitespace-nowrap ' + (totales.includes(c) ? 'text-right tabular-nums' : '')}>
                                                {totales.includes(c)
                                                    ? formatear(reporte, c, filas.reduce((s, f) => s + Number(f[c] || 0), 0))
                                                    : i === 0 ? 'Total' : ''}
                                            </td>
                                        ))}
                                    </tr>
                                </tfoot>
                            )}
                        </table>
                    </div>
                )}
                {!cargando && filas.length > 0 && <p className="text-xs text-slate-400">{filas.length} filas</p>}
        </>
    );
}

// Gráficos con Recharts: R4 (barras de ventas por mes) y R9 (ventas + variación %)
function Grafico({ tipo, filas }) {
    const datos = filas.map((f) => ({ ...f, nombreMes: MESES[f.mes - 1]?.slice(0, 3) }));
    const ejeColones = (v) => '₡' + (v / 1000000).toLocaleString('es-CR', { maximumFractionDigits: 2 }) + ' M';

    return (
        <div className="bg-white rounded-xl shadow p-4 h-80">
            <ResponsiveContainer width="100%" height="100%">
                {tipo === 'barras' ? (
                    <BarChart data={datos} margin={{ top: 8, right: 16, bottom: 0, left: 8 }}>
                        <CartesianGrid strokeDasharray="3 3" vertical={false} />
                        <XAxis dataKey="nombreMes" />
                        <YAxis tickFormatter={ejeColones} width={70} />
                        <Tooltip formatter={(v, nombre) => [nombre === 'Ventas' ? monto(v) : v, nombre]} />
                        <Legend />
                        <Bar dataKey="ventas" name="Ventas" fill="#2563eb" radius={[4, 4, 0, 0]} />
                    </BarChart>
                ) : (
                    <ComposedChart data={datos} margin={{ top: 8, right: 16, bottom: 0, left: 8 }}>
                        <CartesianGrid strokeDasharray="3 3" vertical={false} />
                        <XAxis dataKey="nombreMes" />
                        <YAxis yAxisId="ventas" tickFormatter={ejeColones} width={70} />
                        <YAxis yAxisId="pct" orientation="right" tickFormatter={(v) => v + ' %'} width={60} />
                        <Tooltip formatter={(v, nombre) => [v === null ? '—' : nombre === 'Variación %' ? v + ' %' : monto(v), nombre]} />
                        <Legend />
                        <ReferenceLine yAxisId="pct" y={0} stroke="#94a3b8" />
                        <Bar yAxisId="ventas" dataKey="ventas" name="Ventas" fill="#2563eb" radius={[4, 4, 0, 0]} />
                        <Line yAxisId="pct" dataKey="variacionPorcentual" name="Variación %" stroke="#ea580c" strokeWidth={2} connectNulls={false} />
                    </ComposedChart>
                )}
            </ResponsiveContainer>
        </div>
    );
}
