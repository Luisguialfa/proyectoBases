import { useEffect, useState } from 'react';
import { llamarAPI } from '../api';
import Barra from '../components/Barra';

const vacio = {
    nombrePromocion: '', descripcionPromocion: '', tipoDescuento: 'PORCENTAJE',
    valorDescuento: '', fechaInicio: '', fechaFin: '', activa: true,
};

// Las fechas se muestran tal como están guardadas, sin conversión de zona horaria
const mostrar = (f) => String(f).slice(0, 16).replace('T', ' ');

export default function AdminPromociones() {
    const [filas, setFilas] = useState([]);
    const [productos, setProductos] = useState([]);
    const [form, setForm] = useState(vacio);
    const [editando, setEditando] = useState(null);
    const [asignar, setAsignar] = useState({ idPromocion: '', idProducto: '' });
    const [mensaje, setMensaje] = useState('');
    const [error, setError] = useState('');

    async function cargar() {
        try {
            setFilas(await llamarAPI('/admin/promociones'));
        } catch (e) {
            setError(e.message);
        }
    }

    useEffect(() => {
        cargar();
        llamarAPI('/admin/productos?soloActivos=1').then(setProductos).catch((e) => setError(e.message));
    }, []);

    const cambiar = (clave) => (e) => setForm({ ...form, [clave]: e.target.value });

    async function guardar(e) {
        e.preventDefault();
        setMensaje('');
        setError('');
        try {
            if (editando) {
                await llamarAPI('/admin/promociones/' + editando, { metodo: 'PUT', cuerpo: form });
                setMensaje('Promoción actualizada.');
            } else {
                await llamarAPI('/admin/promociones', { metodo: 'POST', cuerpo: form });
                setMensaje('Promoción creada. Asígnela a uno o más productos para que se aplique.');
            }
            setForm(vacio);
            setEditando(null);
            await cargar();
        } catch (err) {
            setError(err.message);
        }
    }

    function editar(p) {
        setMensaje('');
        setError('');
        setForm({
            nombrePromocion: p.nombrePromocion,
            descripcionPromocion: p.descripcionPromocion || '',
            tipoDescuento: p.tipoDescuento,
            valorDescuento: String(p.valorDescuento),
            fechaInicio: String(p.fechaInicio).slice(0, 16),
            fechaFin: String(p.fechaFin).slice(0, 16),
            activa: !!p.activa,
        });
        setEditando(p.idPromocion);
        window.scrollTo({ top: 0, behavior: 'smooth' });
    }

    async function asignarProducto(e) {
        e.preventDefault();
        setMensaje('');
        setError('');
        try {
            await llamarAPI('/admin/promociones/' + asignar.idPromocion + '/productos', {
                metodo: 'POST',
                cuerpo: { idProducto: Number(asignar.idProducto) },
            });
            setMensaje('Promoción asignada al producto.');
            setAsignar({ idPromocion: '', idProducto: '' });
            await cargar();
        } catch (err) {
            setError(err.message);
        }
    }

    const campo = 'border border-slate-300 rounded-lg px-3 py-2 bg-white w-full';
    const etiqueta = 'block text-sm font-medium text-slate-700 mb-1';

    return (
        <div className="min-h-screen bg-slate-100">
            <Barra />
            <main className="max-w-6xl mx-auto p-4 space-y-4">
                <h1 className="text-2xl font-bold text-slate-800">Promociones</h1>

                {mensaje && <p className="text-sm text-green-700 bg-green-50 rounded-lg p-3">{mensaje}</p>}
                {error && <p className="text-sm text-red-600 bg-red-50 rounded-lg p-3">{error}</p>}

                <form onSubmit={guardar} className="bg-white rounded-xl shadow p-4 space-y-3">
                    <h2 className="font-semibold text-slate-800">{editando ? 'Editar promoción' : 'Nueva promoción'}</h2>
                    <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
                        <div className="lg:col-span-2"><label className={etiqueta}>Nombre</label>
                            <input className={campo} value={form.nombrePromocion} onChange={cambiar('nombrePromocion')} /></div>
                        <div><label className={etiqueta}>Tipo</label>
                            <select className={campo} value={form.tipoDescuento} onChange={cambiar('tipoDescuento')}>
                                <option value="PORCENTAJE">Porcentaje (%)</option>
                                <option value="MONTO">Monto fijo por unidad (₡)</option>
                            </select></div>
                        <div><label className={etiqueta}>Valor</label>
                            <input type="number" min="0" step="0.01" className={campo} value={form.valorDescuento} onChange={cambiar('valorDescuento')} /></div>
                        <div><label className={etiqueta}>Inicio</label>
                            <input type="datetime-local" className={campo} value={form.fechaInicio} onChange={cambiar('fechaInicio')} /></div>
                        <div><label className={etiqueta}>Fin</label>
                            <input type="datetime-local" className={campo} value={form.fechaFin} onChange={cambiar('fechaFin')} /></div>
                        <div className="lg:col-span-2"><label className={etiqueta}>Descripción</label>
                            <input className={campo} value={form.descripcionPromocion} onChange={cambiar('descripcionPromocion')} /></div>
                    </div>
                    <label className="flex items-center gap-2 text-sm text-slate-700">
                        <input type="checkbox" checked={form.activa} onChange={(e) => setForm({ ...form, activa: e.target.checked })} />
                        Promoción activa
                    </label>
                    <div className="flex gap-2">
                        <button type="submit" className="bg-blue-600 text-white font-semibold rounded-lg px-4 py-2 hover:bg-blue-700">
                            {editando ? 'Guardar cambios' : 'Crear promoción'}
                        </button>
                        {editando && (
                            <button type="button" onClick={() => { setForm(vacio); setEditando(null); }}
                                className="bg-slate-200 text-slate-700 rounded-lg px-4 py-2 hover:bg-slate-300">Cancelar</button>
                        )}
                    </div>
                    <p className="text-xs text-slate-500">
                        Si un producto tiene varias promociones vigentes se aplica solo la de mayor descuento; nunca se suman.
                    </p>
                </form>

                <form onSubmit={asignarProducto} className="bg-white rounded-xl shadow p-4 flex flex-wrap items-end gap-3">
                    <div className="flex-1 min-w-48">
                        <label className={etiqueta}>Promoción</label>
                        <select className={campo} value={asignar.idPromocion} onChange={(e) => setAsignar({ ...asignar, idPromocion: e.target.value })}>
                            <option value="">Seleccione</option>
                            {filas.map((p) => <option key={p.idPromocion} value={p.idPromocion}>{p.nombrePromocion}</option>)}
                        </select>
                    </div>
                    <div className="flex-1 min-w-48">
                        <label className={etiqueta}>Producto</label>
                        <select className={campo} value={asignar.idProducto} onChange={(e) => setAsignar({ ...asignar, idProducto: e.target.value })}>
                            <option value="">Seleccione</option>
                            {productos.map((p) => <option key={p.idProducto} value={p.idProducto}>{p.nombreProducto} ({p.sku})</option>)}
                        </select>
                    </div>
                    <button type="submit" disabled={!asignar.idPromocion || !asignar.idProducto}
                        className="bg-blue-600 text-white font-semibold rounded-lg px-4 py-2 hover:bg-blue-700 disabled:opacity-50">
                        Asignar al producto
                    </button>
                </form>

                <div className="bg-white rounded-xl shadow p-4 overflow-x-auto">
                    <table className="w-full text-sm">
                        <thead>
                            <tr className="text-left text-slate-500 border-b">
                                <th className="py-1">Promoción</th><th>Descuento</th><th>Vigencia</th><th>Productos</th><th>Estado</th><th></th>
                            </tr>
                        </thead>
                        <tbody>
                            {filas.map((p) => (
                                <tr key={p.idPromocion} className="border-b border-slate-100">
                                    <td className="py-1 font-medium">{p.nombrePromocion}</td>
                                    <td>{p.tipoDescuento === 'PORCENTAJE' ? Number(p.valorDescuento) + '%' : '₡' + Number(p.valorDescuento).toLocaleString('es-CR') + ' c/u'}</td>
                                    <td>{mostrar(p.fechaInicio)} → {mostrar(p.fechaFin)}</td>
                                    <td>{p.cantidadProductos}</td>
                                    <td>
                                        <span className={'rounded-full px-3 py-1 text-xs font-medium ' + (p.vigenteHoy ? 'bg-green-100 text-green-800' : 'bg-slate-200 text-slate-600')}>
                                            {p.vigenteHoy ? 'Vigente' : p.activa ? 'Fuera de fecha' : 'Inactiva'}
                                        </span>
                                    </td>
                                    <td className="text-right">
                                        <button onClick={() => editar(p)} className="text-blue-600 hover:underline">Editar</button>
                                    </td>
                                </tr>
                            ))}
                        </tbody>
                    </table>
                </div>
            </main>
        </div>
    );
}