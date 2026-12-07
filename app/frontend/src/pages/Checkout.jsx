import { useEffect, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { llamarAPI } from '../api';
import Barra from '../components/Barra';
import { colones, METODOS_PAGO } from '../utils';

export default function Checkout() {
    const [direcciones, setDirecciones] = useState([]);
    const [idDireccion, setIdDireccion] = useState('');
    const [idMetodoPago, setIdMetodoPago] = useState(1);
    const [resumen, setResumen] = useState(null);
    const [errorResumen, setErrorResumen] = useState('');
    const [error, setError] = useState('');
    const [cargandoDirecciones, setCargandoDirecciones] = useState(true);
    const [confirmando, setConfirmando] = useState(false);
    const navigate = useNavigate();

    // 1. Cargar las direcciones del cliente
    useEffect(() => {
        llamarAPI('/mi/direcciones')
            .then((d) => {
                setDirecciones(d);
                if (d.length > 0) setIdDireccion(String(d[0].idDireccion));
            })
            .catch((e) => setError(e.message))
            .finally(() => setCargandoDirecciones(false));
    }, []);

    // 2. Cada vez que cambia la dirección, se recalcula el resumen (envío por provincia)
    useEffect(() => {
        if (!idDireccion) return;
        setResumen(null);
        setErrorResumen('');
        llamarAPI('/mi/checkout/resumen?idDireccion=' + idDireccion)
            .then(setResumen)
            .catch((e) => setErrorResumen(e.message));
    }, [idDireccion]);

    async function confirmar() {
        setError('');
        setConfirmando(true);
        try {
            const r = await llamarAPI('/mi/checkout/confirmar', {
                metodo: 'POST',
                cuerpo: { idDireccion: Number(idDireccion), idMetodoPago: Number(idMetodoPago) },
            });
            navigate('/pedidos/' + r.idPedido);
        } catch (e) {
            setError(e.message);
            setConfirmando(false);
        }
    }

    return (
        <div className="min-h-screen bg-slate-100">
            <Barra />
            <main className="max-w-4xl mx-auto p-4 space-y-4">
                <h1 className="text-2xl font-bold text-slate-800">Finalizar compra</h1>

                {!cargandoDirecciones && direcciones.length === 0 && (
                    <div className="bg-white rounded-xl shadow p-6 text-center space-y-2">
                        <p className="text-slate-600">Necesita una dirección de entrega para comprar.</p>
                        <Link to="/perfil" className="text-blue-600 font-medium">Agregar una dirección</Link>
                    </div>
                )}

                {direcciones.length > 0 && (
                    <>
                        <section className="bg-white rounded-xl shadow p-4 space-y-2">
                            <h2 className="font-semibold text-slate-800">1. Dirección de entrega</h2>
                            {direcciones.map((d) => (
                                <label key={d.idDireccion} className="flex items-start gap-2 text-slate-700">
                                    <input type="radio" name="direccion" className="mt-1"
                                        checked={String(d.idDireccion) === idDireccion}
                                        onChange={() => setIdDireccion(String(d.idDireccion))} />
                                    <span>
                                        {d.nombreProvincia}, {d.nombreCanton}, {d.nombreDistrito}
                                        <span className="block text-sm text-slate-500">{d.otrasReferencia}</span>
                                    </span>
                                </label>
                            ))}
                        </section>

                        <section className="bg-white rounded-xl shadow p-4 space-y-2">
                            <h2 className="font-semibold text-slate-800">2. Forma de pago</h2>
                            {METODOS_PAGO.map((m) => (
                                <label key={m.id} className="flex items-center gap-2 text-slate-700">
                                    <input type="radio" name="pago" checked={idMetodoPago === m.id}
                                        onChange={() => setIdMetodoPago(m.id)} />
                                    {m.nombre}
                                </label>
                            ))}
                            <p className="text-xs text-slate-500">El pago es simulado: no se realiza ningún cobro real.</p>
                        </section>

                        <section className="bg-white rounded-xl shadow p-4 space-y-3">
                            <h2 className="font-semibold text-slate-800">3. Resumen</h2>
                            {errorResumen && <p className="text-sm text-red-600 bg-red-50 rounded-lg p-3">{errorResumen}</p>}
                            {!resumen && !errorResumen && <p className="text-slate-500">Calculando...</p>}

                            {resumen && (
                                <>
                                    <table className="w-full text-sm">
                                        <thead>
                                            <tr className="text-left text-slate-500 border-b">
                                                <th className="py-1">Producto</th><th>Cant.</th><th>Precio</th><th>Descuento</th><th className="text-right">Subtotal</th>
                                            </tr>
                                        </thead>
                                        <tbody>
                                            {resumen.lineas.map((l) => (
                                                <tr key={l.idDetalleCarrito} className="border-b border-slate-100">
                                                    <td className="py-1">
                                                        {l.nombreProducto}
                                                        {l.nombrePromocion && <span className="block text-xs text-green-700">{l.nombrePromocion}</span>}
                                                    </td>
                                                    <td>{l.cantidad}</td>
                                                    <td>{colones(l.precioUnitario)}</td>
                                                    <td>{Number(l.descuento) > 0 ? '−' + colones(l.descuento) : '—'}</td>
                                                    <td className="text-right">{colones(l.subtotal)}</td>
                                                </tr>
                                            ))}
                                        </tbody>
                                    </table>

                                    <div className="text-sm space-y-1 text-right">
                                        <p>Subtotal: {colones(resumen.resumen.subtotalPedido)}</p>
                                        <p>Descuento: −{colones(resumen.resumen.descuentoPedido)}</p>
                                        <p>Envío ({resumen.resumen.provinciaEnvio}): {colones(resumen.resumen.costoEnvio)}</p>
                                        <p className="text-lg font-bold text-blue-600">Total: {colones(resumen.resumen.totalPedido)}</p>
                                    </div>
                                </>
                            )}
                        </section>

                        {error && <p className="text-sm text-red-600 bg-red-50 rounded-lg p-3">{error}</p>}

                        <button onClick={confirmar} disabled={!resumen || confirmando}
                            className="w-full bg-blue-600 text-white font-semibold rounded-lg py-3 hover:bg-blue-700 disabled:opacity-50">
                            {confirmando ? 'Confirmando...' : 'Confirmar pedido'}
                        </button>
                    </>
                )}
            </main>
        </div>
    );
}