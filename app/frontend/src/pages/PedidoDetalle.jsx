import { useEffect, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import { llamarAPI } from '../api';
import Barra from '../components/Barra';
import { colones, fechaHora, claseEstado, ESTADOS_PEDIDO } from '../utils';

// Siguiente estado del flujo normal. La cancelación (6) tiene su propio botón.
const SIGUIENTE = { 1: 2, 2: 3, 3: 4, 4: 5 };

export default function PedidoDetalle({ admin = false }) {
    const { id } = useParams();
    const base = admin ? '/admin/pedidos/' : '/mi/pedidos/';
    const volver = admin ? '/admin/pedidos' : '/pedidos';

    const [datos, setDatos] = useState(null);
    const [motivo, setMotivo] = useState('');
    const [observacion, setObservacion] = useState('');
    const [mostrarCancelar, setMostrarCancelar] = useState(false);
    const [mensaje, setMensaje] = useState('');
    const [error, setError] = useState('');

    async function cargar() {
        try {
            setDatos(await llamarAPI(base + id));
        } catch (e) {
            setError(e.message);
        }
    }

    useEffect(() => { cargar(); }, [id]);

    async function cancelar() {
        setError('');
        setMensaje('');
        try {
            await llamarAPI(base + id + '/cancelar', { metodo: 'POST', cuerpo: { motivo } });
            setMostrarCancelar(false);
            setMotivo('');
            setMensaje('Pedido cancelado. El stock fue devuelto y el pago reembolsado.');
            await cargar();
        } catch (e) {
            setError(e.message);
        }
    }

    async function cambiarEstado(idEstadoNuevo) {
        setError('');
        setMensaje('');
        try {
            await llamarAPI(base + id + '/estado', { metodo: 'POST', cuerpo: { idEstadoNuevo, observacion } });
            setObservacion('');
            setMensaje('Estado actualizado.');
            await cargar();
        } catch (e) {
            setError(e.message);
        }
    }

    if (!datos) {
        return (
            <div className="min-h-screen bg-slate-100">
                <Barra />
                <main className="max-w-4xl mx-auto p-4">
                    {error ? <p className="text-sm text-red-600 bg-red-50 rounded-lg p-3">{error}</p> : <p className="text-slate-500">Cargando...</p>}
                </main>
            </div>
        );
    }

    const { pedido: p, lineas } = datos;
    const sePuedeCancelar = [1, 2, 3].includes(p.idEstadoPedido);
    const siguiente = SIGUIENTE[p.idEstadoPedido];
    const nombreSiguiente = ESTADOS_PEDIDO.find((e) => e.id === siguiente)?.nombre;

    return (
        <div className="min-h-screen bg-slate-100">
            <Barra />
            <main className="max-w-4xl mx-auto p-4 space-y-4">
                <div className="flex flex-wrap items-center justify-between gap-2 print:hidden">
                    <Link to={volver} className="text-blue-600">← {admin ? 'Pedidos' : 'Mis pedidos'}</Link>
                    <div className="flex gap-2">
                        <button onClick={() => window.print()} className="bg-slate-700 text-white rounded-lg px-4 py-2 hover:bg-slate-800">
                            Imprimir / PDF
                        </button>
                        {sePuedeCancelar && (
                            <button onClick={() => setMostrarCancelar(true)} className="bg-red-600 text-white rounded-lg px-4 py-2 hover:bg-red-700">
                                Cancelar pedido
                            </button>
                        )}
                    </div>
                </div>

                {mensaje && <p className="text-sm text-green-700 bg-green-50 rounded-lg p-3 print:hidden">{mensaje}</p>}
                {error && <p className="text-sm text-red-600 bg-red-50 rounded-lg p-3 print:hidden">{error}</p>}

                {admin && siguiente && (
                    <div className="bg-white rounded-xl shadow p-4 space-y-2 print:hidden">
                        <p className="font-medium text-slate-800">Cambiar estado del pedido</p>
                        <input className="w-full border border-slate-300 rounded-lg px-3 py-2" placeholder="Observación (opcional)"
                            value={observacion} onChange={(e) => setObservacion(e.target.value)} />
                        <button onClick={() => cambiarEstado(siguiente)} className="bg-blue-600 text-white font-semibold rounded-lg px-4 py-2 hover:bg-blue-700">
                            Pasar a {nombreSiguiente}
                        </button>
                    </div>
                )}

                {mostrarCancelar && (
                    <div className="bg-white rounded-xl shadow p-4 space-y-2 print:hidden">
                        <p className="font-medium text-slate-800">Motivo de la cancelación</p>
                        <input className="w-full border border-slate-300 rounded-lg px-3 py-2" placeholder="Motivo"
                            value={motivo} onChange={(e) => setMotivo(e.target.value)} />
                        <div className="flex gap-2">
                            <button onClick={cancelar} className="bg-red-600 text-white rounded-lg px-4 py-2 hover:bg-red-700">Confirmar cancelación</button>
                            <button onClick={() => setMostrarCancelar(false)} className="bg-slate-200 text-slate-700 rounded-lg px-4 py-2 hover:bg-slate-300">Volver</button>
                        </div>
                    </div>
                )}

                <section className="bg-white rounded-xl shadow p-4 space-y-3">
                    <div className="flex flex-wrap items-center justify-between gap-2">
                        <div>
                            <h1 className="text-xl font-bold text-slate-800">Pedido #{p.idPedido}</h1>
                            <p className="text-sm text-slate-500">{fechaHora(p.fechaPedido)}</p>
                        </div>
                        <span className={'text-sm font-medium rounded-full px-3 py-1 ' + claseEstado(p.estadoPedido)}>{p.estadoPedido}</span>
                    </div>

                    <div className="grid gap-4 sm:grid-cols-3 text-sm">
                        <div>
                            <p className="font-semibold text-slate-700">Cliente</p>
                            <p>{p.nombreCliente}</p>
                            <p className="text-slate-500">{p.correoCliente}</p>
                        </div>
                        <div>
                            <p className="font-semibold text-slate-700">Entrega</p>
                            <p>{p.nombreProvincia}, {p.nombreCanton}, {p.nombreDistrito}</p>
                            <p className="text-slate-500">{p.otrasReferencia}</p>
                            <p className="text-slate-500">Envío: {p.estadoEnvio}</p>
                        </div>
                        <div>
                            <p className="font-semibold text-slate-700">Pago</p>
                            <p>{p.metodoPago} · {p.estadoPago}</p>
                            <p className="text-slate-500">Ref. {p.referenciaSimulada}</p>
                        </div>
                    </div>

                    <table className="w-full text-sm">
                        <thead>
                            <tr className="text-left text-slate-500 border-b">
                                <th className="py-1">Producto</th><th>Cant.</th><th>Precio</th><th>Descuento</th><th className="text-right">Subtotal</th>
                            </tr>
                        </thead>
                        <tbody>
                            {lineas.map((l) => (
                                <tr key={l.idDetallePedido} className="border-b border-slate-100">
                                    <td className="py-1">{l.nombreProducto} <span className="text-xs text-slate-400">({l.sku})</span></td>
                                    <td>{l.cantidad}</td>
                                    <td>{colones(l.precioUnitario)}</td>
                                    <td>{Number(l.descuento) > 0 ? '−' + colones(l.descuento) : '—'}</td>
                                    <td className="text-right">{colones(l.subtotal)}</td>
                                </tr>
                            ))}
                        </tbody>
                    </table>

                    <div className="text-sm space-y-1 text-right">
                        <p>Subtotal: {colones(p.subtotalPedido)}</p>
                        <p>Descuento: −{colones(p.descuentoPedido)}</p>
                        <p>Envío: {colones(p.costoEnvio)}</p>
                        <p className="text-lg font-bold text-blue-600">Total: {colones(p.totalPedido)}</p>
                    </div>
                </section>
            </main>
        </div>
    );
}