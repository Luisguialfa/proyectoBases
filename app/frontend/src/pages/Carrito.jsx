import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { llamarAPI } from '../api';
import Barra from '../components/Barra';
import { colones } from '../utils';

export default function Carrito() {
    const [lineas, setLineas] = useState([]);
    const [cargando, setCargando] = useState(true);
    const [error, setError] = useState('');

    async function cargar() {
        try {
            const d = await llamarAPI('/mi/carrito');
            setLineas(d.lineas);
        } catch (e) {
            setError(e.message);
        } finally {
            setCargando(false);
        }
    }

    useEffect(() => { cargar(); }, []);

    async function cambiarCantidad(l, cantidad) {
        setError('');
        if (cantidad < 1) return;
        try {
            await llamarAPI('/mi/carrito/lineas/' + l.idDetalleCarrito, { metodo: 'PUT', cuerpo: { cantidad } });
            await cargar();
        } catch (e) {
            setError(e.message);
        }
    }

    async function quitar(l) {
        setError('');
        try {
            await llamarAPI('/mi/carrito/lineas/' + l.idDetalleCarrito, { metodo: 'DELETE' });
            await cargar();
        } catch (e) {
            setError(e.message);
        }
    }

    const subtotal = lineas.reduce((suma, l) => suma + Number(l.subtotalLinea), 0);

    return (
        <div className="min-h-screen bg-slate-100">
            <Barra />
            <main className="max-w-4xl mx-auto p-4 space-y-4">
                <h1 className="text-2xl font-bold text-slate-800">Mi carrito</h1>
                {error && <p className="text-sm text-red-600 bg-red-50 rounded-lg p-3">{error}</p>}
                {cargando && <p className="text-slate-500">Cargando...</p>}

                {!cargando && lineas.length === 0 && (
                    <div className="bg-white rounded-xl shadow p-6 text-center space-y-2">
                        <p className="text-slate-500">Su carrito está vacío.</p>
                        <Link to="/" className="text-blue-600 font-medium">Ver el catálogo</Link>
                    </div>
                )}

                {lineas.map((l) => (
                    <div key={l.idDetalleCarrito} className="bg-white rounded-xl shadow p-4 flex flex-wrap items-center gap-4">
                        <div className="h-16 w-16 bg-slate-200 rounded-lg overflow-hidden shrink-0">
                            {l.imagenPrincipal && <img src={l.imagenPrincipal} alt="" className="w-full h-full object-cover" />}
                        </div>
                        <div className="flex-1 min-w-40">
                            <Link to={'/producto/' + l.idProducto} className="font-semibold text-slate-800 hover:text-blue-600">
                                {l.nombreProducto}
                            </Link>
                            <p className="text-sm text-slate-500">SKU {l.sku} · {colones(l.precioUnitario)} c/u</p>
                            {!l.productoActivo && <p className="text-sm text-red-600">Este producto ya no está disponible. Elimínelo del carrito.</p>}
                            {l.productoActivo && l.cantidad > l.stockDisponible && (
                                <p className="text-sm text-red-600">Solo hay {l.stockDisponible} disponibles. Reduzca la cantidad.</p>
                            )}
                        </div>
                        <div className="flex items-center gap-2">
                            <button onClick={() => cambiarCantidad(l, l.cantidad - 1)} disabled={l.cantidad <= 1}
                                className="w-8 h-8 rounded-lg bg-slate-200 hover:bg-slate-300 disabled:opacity-40">−</button>
                            <span className="w-8 text-center font-medium">{l.cantidad}</span>
                            <button onClick={() => cambiarCantidad(l, l.cantidad + 1)}
                                className="w-8 h-8 rounded-lg bg-slate-200 hover:bg-slate-300">+</button>
                        </div>
                        <p className="w-28 text-right font-semibold text-slate-800">{colones(l.subtotalLinea)}</p>
                        <button onClick={() => quitar(l)} className="text-sm text-red-600 hover:underline">Quitar</button>
                    </div>
                ))}

                {lineas.length > 0 && (
                    <div className="bg-white rounded-xl shadow p-4 flex flex-wrap items-center justify-between gap-3">
                        <div>
                            <p className="text-slate-700">Subtotal: <b className="text-lg">{colones(subtotal)}</b></p>
                            <p className="text-xs text-slate-500">Los descuentos y el envío se calculan en el resumen de compra.</p>
                        </div>
                        <Link to="/checkout" className="bg-blue-600 text-white font-semibold rounded-lg px-5 py-2 hover:bg-blue-700">
                            Continuar con la compra
                        </Link>
                    </div>
                )}
            </main>
        </div>
    );
}