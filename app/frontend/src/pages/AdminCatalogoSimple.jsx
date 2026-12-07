import { useEffect, useState } from 'react';
import { llamarAPI } from '../api';
import Barra from '../components/Barra';

const vacio = { nombre: '', descripcion: '' };

export default function AdminCatalogoSimple({ tipo, titulo, singular }) {
    const [filas, setFilas] = useState([]);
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
            setFilas(await llamarAPI('/admin/' + tipo + '?' + q.toString()));
        } catch (e) {
            setError(e.message);
        }
    }

    useEffect(() => { cargar(); }, [soloActivos]);

    async function guardar(e) {
        e.preventDefault();
        setMensaje('');
        setError('');
        try {
            if (editando) {
                await llamarAPI('/admin/' + tipo + '/' + editando, { metodo: 'PUT', cuerpo: form });
                setMensaje('Cambios guardados.');
            } else {
                await llamarAPI('/admin/' + tipo, { metodo: 'POST', cuerpo: form });
                setMensaje(singular + ' creado.');
            }
            setForm(vacio);
            setEditando(null);
            await cargar();
        } catch (err) {
            setError(err.message);
        }
    }

    function editar(f) {
        setMensaje('');
        setError('');
        setForm({ nombre: f.nombre, descripcion: f.descripcion || '' });
        setEditando(f.id);
    }

    async function cambiarEstado(f) {
        setMensaje('');
        setError('');
        try {
            await llamarAPI('/admin/' + tipo + '/' + f.id + '/estado', { metodo: 'POST', cuerpo: { activo: !f.activo } });
            await cargar();
        } catch (err) {
            setError(err.message);
        }
    }

    const campo = 'border border-slate-300 rounded-lg px-3 py-2 bg-white';

    return (
        <div className="min-h-screen bg-slate-100">
            <Barra />
            <main className="max-w-4xl mx-auto p-4 space-y-4">
                <h1 className="text-2xl font-bold text-slate-800">{titulo}</h1>

                {mensaje && <p className="text-sm text-green-700 bg-green-50 rounded-lg p-3">{mensaje}</p>}
                {error && <p className="text-sm text-red-600 bg-red-50 rounded-lg p-3">{error}</p>}

                <form onSubmit={guardar} className="bg-white rounded-xl shadow p-4 space-y-3">
                    <h2 className="font-semibold text-slate-800">{editando ? 'Editar ' + singular.toLowerCase() : 'Nuevo ' + singular.toLowerCase()}</h2>
                    <input className={campo + ' w-full'} placeholder="Nombre" value={form.nombre}
                        onChange={(e) => setForm({ ...form, nombre: e.target.value })} />
                    <input className={campo + ' w-full'} placeholder="Descripción (opcional)" value={form.descripcion}
                        onChange={(e) => setForm({ ...form, descripcion: e.target.value })} />
                    <div className="flex gap-2">
                        <button type="submit" className="bg-blue-600 text-white font-semibold rounded-lg px-4 py-2 hover:bg-blue-700">
                            {editando ? 'Guardar cambios' : 'Crear'}
                        </button>
                        {editando && (
                            <button type="button" onClick={() => { setForm(vacio); setEditando(null); }}
                                className="bg-slate-200 text-slate-700 rounded-lg px-4 py-2 hover:bg-slate-300">Cancelar</button>
                        )}
                    </div>
                </form>

                <div className="bg-white rounded-xl shadow p-4 space-y-3">
                    <form onSubmit={(e) => { e.preventDefault(); cargar(); }} className="flex flex-wrap items-center gap-3">
                        <input className={campo + ' flex-1 min-w-48'} placeholder="Buscar por nombre" value={texto}
                            onChange={(e) => setTexto(e.target.value)} />
                        <button type="submit" className="bg-blue-600 text-white rounded-lg px-4 py-2 hover:bg-blue-700">Buscar</button>
                        <label className="flex items-center gap-2 text-sm text-slate-700">
                            <input type="checkbox" checked={soloActivos} onChange={(e) => setSoloActivos(e.target.checked)} />
                            Solo activos
                        </label>
                    </form>

                    <table className="w-full text-sm">
                        <thead>
                            <tr className="text-left text-slate-500 border-b">
                                <th className="py-1">Nombre</th><th>Descripción</th><th>Estado</th><th></th>
                            </tr>
                        </thead>
                        <tbody>
                            {filas.map((f) => (
                                <tr key={f.id} className="border-b border-slate-100">
                                    <td className="py-1 font-medium">{f.nombre}</td>
                                    <td className="text-slate-500">{f.descripcion}</td>
                                    <td>
                                        <span className={'rounded-full px-3 py-1 text-xs font-medium ' + (f.activo ? 'bg-green-100 text-green-800' : 'bg-slate-200 text-slate-600')}>
                                            {f.activo ? 'Activo' : 'Inactivo'}
                                        </span>
                                    </td>
                                    <td className="text-right space-x-3">
                                        <button onClick={() => editar(f)} className="text-blue-600 hover:underline">Editar</button>
                                        <button onClick={() => cambiarEstado(f)} className={f.activo ? 'text-red-600 hover:underline' : 'text-green-700 hover:underline'}>
                                            {f.activo ? 'Desactivar' : 'Activar'}
                                        </button>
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