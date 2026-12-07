import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { llamarAPI } from '../api';
import Barra from '../components/Barra';
import { colones, fechaHora, claseEstado, ESTADOS_PEDIDO } from '../utils';

export default function AdminPedidos() {
    const [filtros, setFiltros] = useState({ idEstado: '', fechaInicio: '', fechaFin: '' });
    const [pedidos, setPedidos] = useState([]);
    const [cargando, setCargando] = useState(false);
    const [error, setError] = useState('');

    async function buscar(e) {
        if (e) e.preventDefault();
        setError('');
        setCargando(true);
        try {
            const params = new URLSearchParams();
            Object.entries(filtros).forEach(([clave, valor]) => {
                if (valor !== '') params.set(clave, valor);
            });
            setPedidos(await llamarAPI('/admin/pedidos?' + params.toString()));
        } catch (err) {
            setError(err.message);
        } finally {
            setCargando(false);
        }
    }

    useEffect(() => { buscar(); }, []);

    const cambiar = (campo) => (e) => setFiltros({ ...filtros, [campo]: e.target.value });
    const campo = 'border border-slate-300 rounded-lg px-3 py-2 bg-white';

    return (
        <div className="min-h-screen bg-slate-100">
            <Barra />
            <main className="max-w-6xl mx-auto p-4 space-y-4">
                <h1 className="text-2xl font-bold text-slate-800">Gestión de pedidos</h1>

                <form onSubmit={buscar} className="bg-white rounded-xl shadow p-4 flex flex-wrap items-end gap-3">
                    <div>
                        <label className="block text-sm text-slate-600 mb-1">Estado</label>
                        <select className={campo} value={filtros.idEstado} onChange={cambiar('idEstado')}>
                            <option value="">Todos</option>
                            {ESTADOS_PEDIDO.map((e) => <option key={e.id} value={e.id}>{e.nombre}</option>)}
                        </select>
                    </div>
                    <div>
                        <label className="block text-sm text-slate-600 mb-1">Desde</label>
                        <input type="date" className={campo} value={filtros.fechaInicio} onChange={cambiar('fechaInicio')} />
                    </div>
                    <div>
                        <label className="block text-sm text-slate-600 mb-1">Hasta</label>
                        <input type="date" className={campo} value={filtros.fechaFin} onChange={cambiar('fechaFin')} />
                    </div>
                    <button type="submit" className="bg-blue-600 text-white font-semibold rounded-lg px-5 py-2 hover:bg-blue-700">Filtrar</button>
                </form>

                {error && <p className="text-sm text-red-600 bg-red-50 rounded-lg p-3">{error}</p>}
                {cargando && <p className="text-slate-500">Cargando...</p>}
                {!cargando && !error && pedidos.length === 0 && <p className="text-slate-500">No hay pedidos con esos filtros.</p>}

                {pedidos.length > 0 && (
                    <div className="bg-white rounded-xl shadow overflow-x-auto">
                        <table className="w-full text-sm">
                            <thead>
                                <tr className="text-left text-slate-500 border-b">
                                    <th className="p-3">N.º</th><th>Fecha</th><th>Cliente</th><th>Estado</th><th>Líneas</th><th>Total</th><th></th>
                                </tr>
                            </thead>
                            <tbody>
                                {pedidos.map((p) => (
                                    <tr key={p.idPedido} className="border-b border-slate-100">
                                        <td className="p-3 font-medium">#{p.idPedido}</td>
                                        <td>{fechaHora(p.fechaPedido)}</td>
                                        <td>{p.cliente}</td>
                                        <td><span className={'rounded-full px-3 py-1 text-xs font-medium ' + claseEstado(p.estado)}>{p.estado}</span></td>
                                        <td>{p.numeroLineas}</td>
                                        <td className="font-semibold">{colones(p.totalPedido)}</td>
                                        <td><Link to={'/admin/pedidos/' + p.idPedido} className="text-blue-600 hover:underline">Ver</Link></td>
                                    </tr>
                                ))}
                            </tbody>
                        </table>
                    </div>
                )}
            </main>
        </div>
    );
}