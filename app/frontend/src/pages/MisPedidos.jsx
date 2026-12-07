import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { llamarAPI } from '../api';
import Barra from '../components/Barra';
import { colones, fechaHora, claseEstado } from '../utils';

export default function MisPedidos() {
    const [pedidos, setPedidos] = useState([]);
    const [cargando, setCargando] = useState(true);
    const [error, setError] = useState('');

    useEffect(() => {
        llamarAPI('/mi/pedidos')
            .then(setPedidos)
            .catch((e) => setError(e.message))
            .finally(() => setCargando(false));
    }, []);

    return (
        <div className="min-h-screen bg-slate-100">
            <Barra />
            <main className="max-w-4xl mx-auto p-4 space-y-4">
                <h1 className="text-2xl font-bold text-slate-800">Mis pedidos</h1>
                {error && <p className="text-sm text-red-600 bg-red-50 rounded-lg p-3">{error}</p>}
                {cargando && <p className="text-slate-500">Cargando...</p>}
                {!cargando && !error && pedidos.length === 0 && (
                    <p className="text-slate-500">Aún no tiene pedidos. <Link to="/" className="text-blue-600">Ir al catálogo</Link></p>
                )}

                {pedidos.map((p) => (
                    <Link key={p.idPedido} to={'/pedidos/' + p.idPedido}
                        className="bg-white rounded-xl shadow p-4 flex flex-wrap items-center justify-between gap-3 hover:shadow-md">
                        <div>
                            <p className="font-semibold text-slate-800">Pedido #{p.idPedido}</p>
                            <p className="text-sm text-slate-500">{fechaHora(p.fechaPedido)} · {p.numeroLineas} línea(s)</p>
                        </div>
                        <span className={'text-sm font-medium rounded-full px-3 py-1 ' + claseEstado(p.estado)}>{p.estado}</span>
                        <p className="font-bold text-blue-600">{colones(p.totalPedido)}</p>
                    </Link>
                ))}
            </main>
        </div>
    );
}