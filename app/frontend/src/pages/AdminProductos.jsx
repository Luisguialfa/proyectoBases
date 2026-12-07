import { useEffect, useState } from 'react';
import { llamarAPI } from '../api';
import Barra from '../components/Barra';
import { colones } from '../utils';

const vacio = {
    idMarca: '', idCategoria: '', sku: '', nombreProducto: '', descripcionProducto: '',
    precioProducto: '', costoProducto: '', stockMinimo: 0, cantidadInicial: 0, urlImagenPrincipal: '',
};

export default function AdminProductos() {
    const [filas, setFilas] = useState([]);
    const [marcas, setMarcas] = useState([]);
    const [categorias, setCategorias] = useState([]);
    const [texto, setTexto] = useState('');
    const [soloActivos, setSoloActivos] = useState(false);
    const [form, setForm] = useState(vacio);
    const [editando, setEditando] = useState(null);
    const [mensaje, setMensaje] = useState('');
    const [error, setError] = useState('');

    async function cargar() {
        try {
            const q = new URLSearchParams();
            if (texto) q.set('texto', texto);
            if (soloActivos) q.set('soloActivos', '1');
            setFilas(await llamarAPI('/admin/productos?' + q.toString()));
        } catch (e) {
            setError(e.message);
        }
    }

    useEffect(() => {
        llamarAPI('/admin/marcas?soloActivos=1').then(setMarcas).catch((e) => setError(e.message));
        llamarAPI('/admin/categorias?soloActivos=1').then(setCategorias).catch((e) => setError(e.message));
    }, []);

    useEffect(() => { cargar(); }, [soloActivos]);

    const cambiar = (campo) => (e) => setForm({ ...form, [campo]: e.target.value });

    async function guardar(e) {
        e.preventDefault();
        setMensaje('');
        setError('');
        try {
            if (editando) {
                await llamarAPI('/admin/productos/' + editando, { metodo: 'PUT', cuerpo: form });
                setMensaje('Producto actualizado.');
            } else {
                await llamarAPI('/admin/productos', { metodo: 'POST', cuerpo: form });
                setMensaje('Producto creado con su inventario inicial.');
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
            idMarca: String(p.idMarca),
            idCategoria: String(p.idCategoria),
            sku: p.sku,
            nombreProducto: p.nombreProducto,
            descripcionProducto: p.descripcionProducto || '',
            precioProducto: String(p.precioProducto),
            costoProducto: String(p.costoProducto),
            stockMinimo: p.stockMinimo,
            cantidadInicial: 0,
            urlImagenPrincipal: p.urlImagenPrincipal || '',
        });
        setEditando(p.idProducto);
        window.scrollTo({ top: 0, behavior: 'smooth' });
    }

    async function cambiarEstado(p) {
        setMensaje('');
        setError('');
        try {
            await llamarAPI('/admin/productos/' + p.idProducto + '/estado', { metodo: 'POST', cuerpo: { activo: !p.activo } });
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
                <h1 className="text-2xl font-bold text-slate-800">Productos</h1>

                {mensaje && <p className="text-sm text-green-700 bg-green-50 rounded-lg p-3">{mensaje}</p>}
                {error && <p className="text-sm text-red-600 bg-red-50 rounded-lg p-3">{error}</p>}

                <form onSubmit={guardar} className="bg-white rounded-xl shadow p-4 space-y-3">
                    <h2 className="font-semibold text-slate-800">{editando ? 'Editar producto' : 'Nuevo producto'}</h2>
                    <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
                        <div><label className={etiqueta}>SKU</label><input className={campo} value={form.sku} onChange={cambiar('sku')} /></div>
                        <div className="lg:col-span-3"><label className={etiqueta}>Nombre</label>
                            <input className={campo} value={form.nombreProducto} onChange={cambiar('nombreProducto')} /></div>
                        <div><label className={etiqueta}>Marca</label>
                            <select className={campo} value={form.idMarca} onChange={cambiar('idMarca')}>
                                <option value="">Seleccione</option>
                                {marcas.map((m) => <option key={m.id} value={m.id}>{m.nombre}</option>)}
                            </select></div>
                        <div><label className={etiqueta}>Categoría</label>
                            <select className={campo} value={form.idCategoria} onChange={cambiar('idCategoria')}>
                                <option value="">Seleccione</option>
                                {categorias.map((c) => <option key={c.id} value={c.id}>{c.nombre}</option>)}
                            </select></div>
                        <div><label className={etiqueta}>Precio de venta (₡)</label>
                            <input type="number" min="0" className={campo} value={form.precioProducto} onChange={cambiar('precioProducto')} /></div>
                        <div><label className={etiqueta}>Costo (₡)</label>
                            <input type="number" min="0" className={campo} value={form.costoProducto} onChange={cambiar('costoProducto')} /></div>
                        <div><label className={etiqueta}>Stock mínimo</label>
                            <input type="number" min="0" className={campo} value={form.stockMinimo} onChange={cambiar('stockMinimo')} /></div>
                        {!editando && (
                            <div><label className={etiqueta}>Stock inicial</label>
                                <input type="number" min="0" className={campo} value={form.cantidadInicial} onChange={cambiar('cantidadInicial')} /></div>
                        )}
                        <div className="sm:col-span-2"><label className={etiqueta}>URL de la imagen principal</label>
                            <input className={campo} value={form.urlImagenPrincipal} onChange={cambiar('urlImagenPrincipal')} /></div>
                        <div className="sm:col-span-2 lg:col-span-4"><label className={etiqueta}>Descripción</label>
                            <input className={campo} value={form.descripcionProducto} onChange={cambiar('descripcionProducto')} /></div>
                    </div>
                    <div className="flex gap-2">
                        <button type="submit" className="bg-blue-600 text-white font-semibold rounded-lg px-4 py-2 hover:bg-blue-700">
                            {editando ? 'Guardar cambios' : 'Crear producto'}
                        </button>
                        {editando && (
                            <button type="button" onClick={() => { setForm(vacio); setEditando(null); }}
                                className="bg-slate-200 text-slate-700 rounded-lg px-4 py-2 hover:bg-slate-300">Cancelar</button>
                        )}
                    </div>
                    {editando && <p className="text-xs text-slate-500">El stock no se cambia aquí: use la pantalla de Inventario (entradas y ajustes).</p>}
                </form>

                <div className="bg-white rounded-xl shadow p-4 space-y-3">
                    <form onSubmit={(e) => { e.preventDefault(); cargar(); }} className="flex flex-wrap items-center gap-3">
                        <input className={campo + ' flex-1 min-w-48'} placeholder="Buscar por nombre o SKU" value={texto}
                            onChange={(e) => setTexto(e.target.value)} />
                        <button type="submit" className="bg-blue-600 text-white rounded-lg px-4 py-2 hover:bg-blue-700">Buscar</button>
                        <label className="flex items-center gap-2 text-sm text-slate-700">
                            <input type="checkbox" checked={soloActivos} onChange={(e) => setSoloActivos(e.target.checked)} />
                            Solo activos
                        </label>
                    </form>

                    <div className="overflow-x-auto">
                        <table className="w-full text-sm">
                            <thead>
                                <tr className="text-left text-slate-500 border-b">
                                    <th className="py-1">SKU</th><th>Producto</th><th>Marca</th><th>Categoría</th>
                                    <th>Precio</th><th>Costo</th><th>Stock</th><th>Estado</th><th></th>
                                </tr>
                            </thead>
                            <tbody>
                                {filas.map((p) => (
                                    <tr key={p.idProducto} className="border-b border-slate-100">
                                        <td className="py-1">{p.sku}</td>
                                        <td className="font-medium">{p.nombreProducto}</td>
                                        <td>{p.nombreMarca}</td>
                                        <td>{p.nombreCategoria}</td>
                                        <td>{colones(p.precioProducto)}</td>
                                        <td>{colones(p.costoProducto)}</td>
                                        <td className={p.cantidadDisponible < p.stockMinimo ? 'text-red-600 font-medium' : ''}>{p.cantidadDisponible}</td>
                                        <td>
                                            <span className={'rounded-full px-3 py-1 text-xs font-medium ' + (p.activo ? 'bg-green-100 text-green-800' : 'bg-slate-200 text-slate-600')}>
                                                {p.activo ? 'Activo' : 'Inactivo'}
                                            </span>
                                        </td>
                                        <td className="text-right whitespace-nowrap space-x-3">
                                            <button onClick={() => editar(p)} className="text-blue-600 hover:underline">Editar</button>
                                            <button onClick={() => cambiarEstado(p)} className={p.activo ? 'text-red-600 hover:underline' : 'text-green-700 hover:underline'}>
                                                {p.activo ? 'Desactivar' : 'Activar'}
                                            </button>
                                        </td>
                                    </tr>
                                ))}
                            </tbody>
                        </table>
                    </div>
                </div>
            </main>
        </div>
    );
}