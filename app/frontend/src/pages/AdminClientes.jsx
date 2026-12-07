import { useEffect, useState } from 'react';
import { llamarAPI } from '../api';
import Barra from '../components/Barra';

const fecha = (f) => String(f).slice(0, 10);

export default function AdminClientes() {
    const [filas, setFilas] = useState([]);
    const [texto, setTexto] = useState('');
    const [soloActivos, setSoloActivos] = useState(false);
    const [form, setForm] = useState(null);
    const [mensaje, setMensaje] = useState('');
    const [error, setError] = useState('');

    async function cargar() {
        try {
            const q = new URLSearchParams();
            if (texto) q.set('texto', texto);
            if (soloActivos) q.set('soloActivos', '1');
            setFilas(await llamarAPI('/admin/clientes?' + q.toString()));
        } catch (e) {
            setError(e.message);
        }
    }

    useEffect(() => { cargar(); }, [soloActivos]);

    function editar(c) {
        setMensaje('');
        setError('');
        setForm({
            idCliente: c.idCliente,
            nombreCliente: c.nombreCliente,
            apellidoCliente: c.apellidoCliente,
            correoCliente: c.correoCliente,
            telefonoCliente: c.telefonoCliente || '',
        });
        window.scrollTo({ top: 0, behavior: 'smooth' });
    }

    async function guardar(e) {
        e.preventDefault();
        setMensaje('');
        setError('');
        try {
            await llamarAPI('/admin/clientes/' + form.idCliente, { metodo: 'PUT', cuerpo: form });
            setMensaje('Cliente actualizado.');
            setForm(null);
            await cargar();
        } catch (err) {
            setError(err.message);
        }
    }

    async function desactivar(c) {
        if (!window.confirm('¿Desactivar al cliente ' + c.nombreCliente + ' ' + c.apellidoCliente + '?')) return;
        setMensaje('');
        setError('');
        try {
            await llamarAPI('/admin/clientes/' + c.idCliente + '/desactivar', { metodo: 'POST' });
            setMensaje('Cliente desactivado.');
            await cargar();
        } catch (err) {
            setError(err.message);
        }
    }

    const campo = 'border border-slate-300 rounded-lg px-3 py-2 bg-white w-full';
    const cambiar = (clave) => (e) => setForm({ ...form, [clave]: e.target.value });

    return (
        <div className="min-h-screen bg-slate-100">
            <Barra />
            <main className="max-w-6xl mx-auto p-4 space-y-4">
                <h1 className="text-2xl font-bold text-slate-800">Clientes</h1>

                {mensaje && <p className="text-sm text-green-700 bg-green-50 rounded-lg p-3">{mensaje}</p>}
                {error && <p className="text-sm text-red-600 bg-red-50 rounded-lg p-3">{error}</p>}

                {form && (
                    <form onSubmit={guardar} className="bg-white rounded-xl shadow p-4 space-y-3">
                        <h2 className="font-semibold text-slate-800">Editar cliente</h2>
                        <div className="grid gap-3 sm:grid-cols-2">
                            <input className={campo} placeholder="Nombre" value={form.nombreCliente} onChange={cambiar('nombreCliente')} />
                            <input className={campo} placeholder="Apellido" value={form.apellidoCliente} onChange={cambiar('apellidoCliente')} />
                            <input className={campo} placeholder="Correo" value={form.correoCliente} onChange={cambiar('correoCliente')} />
                            <input className={campo} placeholder="Teléfono" value={form.telefonoCliente} onChange={cambiar('telefonoCliente')} />
                        </div>
                        <div className="flex gap-2">
                            <button type="submit" className="bg-blue-600 text-white font-semibold rounded-lg px-4 py-2 hover:bg-blue-700">Guardar cambios</button>
                            <button type="button" onClick={() => setForm(null)} className="bg-slate-200 text-slate-700 rounded-lg px-4 py-2 hover:bg-slate-300">Cancelar</button>
                        </div>
                    </form>
                )}

                <div className="bg-white rounded-xl shadow p-4 space-y-3">
                    <form onSubmit={(e) => { e.preventDefault(); cargar(); }} className="flex flex-wrap items-center gap-3">
                        <input className={campo + ' flex-1 min-w-48'} placeholder="Buscar por nombre, apellido o correo"
                            value={texto} onChange={(e) => setTexto(e.target.value)} />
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
                                    <th className="py-1">Cliente</th><th>Correo</th><th>Teléfono</th><th>Registro</th><th>Estado</th><th></th>
                                </tr>
                            </thead>
                            <tbody>
                                {filas.map((c) => (
                                    <tr key={c.idCliente} className="border-b border-slate-100">
                                        <td className="py-1 font-medium">{c.apellidoCliente}, {c.nombreCliente}</td>
                                        <td>{c.correoCliente}</td>
                                        <td>{c.telefonoCliente}</td>
                                        <td>{fecha(c.fechaRegistro)}</td>
                                        <td>
                                            <span className={'rounded-full px-3 py-1 text-xs font-medium ' + (c.activo ? 'bg-green-100 text-green-800' : 'bg-slate-200 text-slate-600')}>
                                                {c.activo ? 'Activo' : 'Inactivo'}
                                            </span>
                                        </td>
                                        <td className="text-right whitespace-nowrap space-x-3">
                                            <button onClick={() => editar(c)} className="text-blue-600 hover:underline">Editar</button>
                                            {c.activo && <button onClick={() => desactivar(c)} className="text-red-600 hover:underline">Desactivar</button>}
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