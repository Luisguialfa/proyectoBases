import { useEffect, useState } from 'react';
import { llamarAPI } from '../api';
import Barra from '../components/Barra';
import { fechaHora } from '../utils';

const formVacio = { tipoMovimiento: 'ENTRADA', cantidad: '', motivo: '' };

export default function AdminInventario() {
    const [alerta, setAlerta] = useState([]);
    const [errorAlerta, setErrorAlerta] = useState('');
    const [texto, setTexto] = useState('');
    const [productos, setProductos] = useState([]);
    const [seleccionado, setSeleccionado] = useState(null);
    const [form, setForm] = useState(formVacio);
    const [movimientos, setMovimientos] = useState([]);
    const [mensaje, setMensaje] = useState('');
    const [error, setError] = useState('');

    async function cargarAlerta() {
        try {
            setAlerta(await llamarAPI('/admin/inventario/bajo-minimo'));
            setErrorAlerta('');
        } catch (e) {
            setErrorAlerta(e.message);
        }
    }

    async function buscar(e) {
        if (e) e.preventDefault();
        try {
            const q = texto ? '?texto=' + encodeURIComponent(texto) : '';
            setProductos(await llamarAPI('/productos/buscar' + q));
        } catch (err) {
            setError(err.message);
        }
    }

    async function cargarHistorial(idProducto) {
        try {
            setMovimientos(await llamarAPI('/admin/inventario/' + idProducto + '/movimientos'));
        } catch (err) {
            setError(err.message);
        }
    }

    useEffect(() => {
        cargarAlerta();
        buscar();
    }, []);

    function elegir(p) {
        setSeleccionado(p);
        setMensaje('');
        setError('');
        cargarHistorial(p.idProducto);
    }

    async function registrar(e) {
        e.preventDefault();
        setMensaje('');
        setError('');
        try {
            const r = await llamarAPI('/admin/inventario/movimiento', {
                metodo: 'POST',
                cuerpo: {
                    idProducto: seleccionado.idProducto,
                    tipoMovimiento: form.tipoMovimiento,
                    cantidad: Number(form.cantidad),
                    motivo: form.motivo,
                },
            });
            setMensaje('Movimiento registrado. Stock de ' + seleccionado.nombreProducto + ': ' + r.stockAnterior + ' → ' + r.stockNuevo);
            setForm(formVacio);
            await Promise.all([cargarAlerta(), buscar(), cargarHistorial(seleccionado.idProducto)]);
        } catch (err) {
            setError(err.message);
        }
    }

    const campo = 'border border-slate-300 rounded-lg px-3 py-2 bg-white';

    return (
        <div className="min-h-screen bg-slate-100">
            <Barra />
            <main className="max-w-6xl mx-auto p-4 space-y-4">
                <h1 className="text-2xl font-bold text-slate-800">Inventario</h1>

                {/* Alerta de productos bajo el mínimo (vista de existencias bajas) */}
                <section className="bg-white rounded-xl shadow p-4 space-y-2">
                    <h2 className="font-semibold text-slate-800">Productos bajo el stock mínimo</h2>
                    {errorAlerta && <p className="text-sm text-red-600 bg-red-50 rounded-lg p-3">No se pudo cargar la alerta: {errorAlerta}</p>}
                    {!errorAlerta && alerta.length === 0 && <p className="text-green-700 text-sm">Ningún producto está bajo el mínimo.</p>}
                    {alerta.length > 0 && (
                        <table className="w-full text-sm">
                            <thead>
                                <tr className="text-left text-slate-500 border-b">
                                    <th className="py-1">SKU</th><th>Producto</th><th>Disponible</th><th>Mínimo</th><th>Faltan</th>
                                </tr>
                            </thead>
                            <tbody>
                                {alerta.map((a, i) => (
                                    <tr key={a.sku || i} className="border-b border-slate-100">
                                        <td className="py-1">{a.sku}</td>
                                        <td>{a.nombreProducto}</td>
                                        <td className="text-red-600 font-medium">{a.cantidadDisponible}</td>
                                        <td>{a.stockMinimo}</td>
                                        <td>{a.unidadesFaltantes}</td>
                                    </tr>
                                ))}
                            </tbody>
                        </table>
                    )}
                </section>

                {mensaje && <p className="text-sm text-green-700 bg-green-50 rounded-lg p-3">{mensaje}</p>}
                {error && <p className="text-sm text-red-600 bg-red-50 rounded-lg p-3">{error}</p>}

                <div className="grid gap-4 lg:grid-cols-2">
                    {/* Lista de productos */}
                    <section className="bg-white rounded-xl shadow p-4 space-y-3">
                        <h2 className="font-semibold text-slate-800">Productos</h2>
                        <form onSubmit={buscar} className="flex gap-2">
                            <input className={campo + ' flex-1'} placeholder="Buscar por nombre o SKU" value={texto} onChange={(e) => setTexto(e.target.value)} />
                            <button type="submit" className="bg-blue-600 text-white rounded-lg px-4 hover:bg-blue-700">Buscar</button>
                        </form>
                        <div className="max-h-96 overflow-y-auto">
                            <table className="w-full text-sm">
                                <thead>
                                    <tr className="text-left text-slate-500 border-b">
                                        <th className="py-1">Producto</th><th>Stock</th><th></th>
                                    </tr>
                                </thead>
                                <tbody>
                                    {productos.map((p) => (
                                        <tr key={p.idProducto}
                                            className={'border-b border-slate-100 ' + (seleccionado?.idProducto === p.idProducto ? 'bg-blue-50' : '')}>
                                            <td className="py-1">{p.nombreProducto} <span className="text-xs text-slate-400">({p.sku})</span></td>
                                            <td>{p.cantidadDisponible}</td>
                                            <td><button onClick={() => elegir(p)} className="text-blue-600 hover:underline">Seleccionar</button></td>
                                        </tr>
                                    ))}
                                </tbody>
                            </table>
                        </div>
                    </section>

                    {/* Movimiento e historial */}
                    <section className="bg-white rounded-xl shadow p-4 space-y-3">
                        {!seleccionado && <p className="text-slate-500">Seleccione un producto para registrar un movimiento o ver su historial.</p>}
                        {seleccionado && (
                            <>
                                <h2 className="font-semibold text-slate-800">{seleccionado.nombreProducto}</h2>
                                <form onSubmit={registrar} className="space-y-2">
                                    <div className="flex gap-2">
                                        <select className={campo} value={form.tipoMovimiento}
                                            onChange={(e) => setForm({ ...form, tipoMovimiento: e.target.value })}>
                                            <option value="ENTRADA">Entrada (llegó mercadería)</option>
                                            <option value="AJUSTE">Ajuste (use negativo para mermas)</option>
                                        </select>
                                        <input type="number" className={campo + ' w-28'} placeholder="Cantidad"
                                            value={form.cantidad} onChange={(e) => setForm({ ...form, cantidad: e.target.value })} />
                                    </div>
                                    <input className={campo + ' w-full'} placeholder="Motivo (obligatorio)"
                                        value={form.motivo} onChange={(e) => setForm({ ...form, motivo: e.target.value })} />
                                    <button type="submit" className="bg-blue-600 text-white font-semibold rounded-lg px-4 py-2 hover:bg-blue-700">
                                        Registrar movimiento
                                    </button>
                                </form>

                                <h3 className="font-medium text-slate-700 pt-2">Historial</h3>
                                <div className="max-h-64 overflow-y-auto">
                                    <table className="w-full text-sm">
                                        <thead>
                                            <tr className="text-left text-slate-500 border-b">
                                                <th className="py-1">Fecha</th><th>Tipo</th><th>Cant.</th><th>Motivo</th><th>Usuario</th>
                                            </tr>
                                        </thead>
                                        <tbody>
                                            {movimientos.map((m) => (
                                                <tr key={m.idMovimiento} className="border-b border-slate-100">
                                                    <td className="py-1">{fechaHora(m.fechaMovimiento)}</td>
                                                    <td>{m.tipoMovimiento}</td>
                                                    <td>{m.cantidad}</td>
                                                    <td>{m.motivo}{m.idPedido ? ' (pedido #' + m.idPedido + ')' : ''}</td>
                                                    <td>{m.nombreUsuario}</td>
                                                </tr>
                                            ))}
                                        </tbody>
                                    </table>
                                </div>
                            </>
                        )}
                    </section>
                </div>
            </main>
        </div>
    );
}