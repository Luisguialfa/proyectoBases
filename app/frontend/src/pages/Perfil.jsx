import { useEffect, useState } from 'react';
import { llamarAPI } from '../api';
import Barra from '../components/Barra';

const vacia = { idProvincia: '', idCanton: '', idDistrito: '', otrasReferencia: '' };

export default function Perfil() {
    const [perfil, setPerfil] = useState(null);
    const [direcciones, setDirecciones] = useState([]);
    const [geo, setGeo] = useState({ provincias: [], cantones: [], distritos: [] });
    const [form, setForm] = useState(vacia);
    const [editando, setEditando] = useState(null);
    const [mensaje, setMensaje] = useState('');
    const [error, setError] = useState('');

    const limpiar = () => { setMensaje(''); setError(''); };

    async function cargar() {
        try {
            const p = await llamarAPI('/mi/perfil');
            setPerfil({ ...p, telefonoCliente: p.telefonoCliente || '' });
            setDirecciones(await llamarAPI('/mi/direcciones'));
        } catch (e) {
            setError(e.message);
        }
    }

    useEffect(() => {
        cargar();
        llamarAPI('/geografia').then(setGeo).catch((e) => setError(e.message));
    }, []);

    async function guardarPerfil(e) {
        e.preventDefault();
        limpiar();
        try {
            await llamarAPI('/mi/perfil', { metodo: 'PUT', cuerpo: perfil });
            setMensaje('Datos actualizados.');
        } catch (err) {
            setError(err.message);
        }
    }

    // Desplegables en cascada: al cambiar provincia se reinician cantón y distrito
    const cantones = geo.cantones.filter((c) => String(c.idProvincia) === String(form.idProvincia));
    const distritos = geo.distritos.filter((d) => String(d.idCanton) === String(form.idCanton));
    const cambiarProvincia = (e) => setForm({ ...form, idProvincia: e.target.value, idCanton: '', idDistrito: '' });
    const cambiarCanton = (e) => setForm({ ...form, idCanton: e.target.value, idDistrito: '' });

    async function guardarDireccion(e) {
        e.preventDefault();
        limpiar();
        try {
            const cuerpo = { idDistrito: form.idDistrito, otrasReferencia: form.otrasReferencia };
            if (editando) {
                await llamarAPI('/mi/direcciones/' + editando, { metodo: 'PUT', cuerpo });
                setMensaje('Dirección actualizada.');
            } else {
                await llamarAPI('/mi/direcciones', { metodo: 'POST', cuerpo });
                setMensaje('Dirección agregada.');
            }
            setForm(vacia);
            setEditando(null);
            setDirecciones(await llamarAPI('/mi/direcciones'));
        } catch (err) {
            setError(err.message);
        }
    }

    function editar(d) {
        limpiar();
        const distrito = geo.distritos.find((x) => x.idDistrito === d.idDistrito);
        setForm({
            idProvincia: distrito ? distrito.idProvincia : '',
            idCanton: distrito ? distrito.idCanton : '',
            idDistrito: d.idDistrito,
            otrasReferencia: d.otrasReferencia,
        });
        setEditando(d.idDireccion);
    }

    async function desactivar(d) {
        if (!window.confirm('¿Desactivar esta dirección?')) return;
        limpiar();
        try {
            await llamarAPI('/mi/direcciones/' + d.idDireccion, { metodo: 'DELETE' });
            setDirecciones(await llamarAPI('/mi/direcciones'));
        } catch (err) {
            setError(err.message);
        }
    }

    const campo = 'w-full border border-slate-300 rounded-lg px-3 py-2 bg-white';
    const etiqueta = 'block text-sm font-medium text-slate-700 mb-1';
    const cambiarPerfil = (clave) => (e) => setPerfil({ ...perfil, [clave]: e.target.value });

    return (
        <div className="min-h-screen bg-slate-100">
            <Barra />
            <main className="max-w-4xl mx-auto p-4 space-y-4">
                {mensaje && <p className="text-sm text-green-700 bg-green-50 rounded-lg p-3">{mensaje}</p>}
                {error && <p className="text-sm text-red-600 bg-red-50 rounded-lg p-3">{error}</p>}

                {perfil && (
                    <form onSubmit={guardarPerfil} className="bg-white rounded-xl shadow p-4 space-y-3">
                        <h1 className="text-lg font-semibold text-slate-800">Mis datos</h1>
                        <p className="text-sm text-slate-500">Usuario: {perfil.nombreUsuario}</p>
                        <div className="grid gap-3 sm:grid-cols-2">
                            <div><label className={etiqueta}>Nombre</label>
                                <input className={campo} value={perfil.nombreCliente} onChange={cambiarPerfil('nombreCliente')} /></div>
                            <div><label className={etiqueta}>Apellido</label>
                                <input className={campo} value={perfil.apellidoCliente} onChange={cambiarPerfil('apellidoCliente')} /></div>
                            <div><label className={etiqueta}>Correo electrónico</label>
                                <input className={campo} value={perfil.correoCliente} onChange={cambiarPerfil('correoCliente')} /></div>
                            <div><label className={etiqueta}>Teléfono</label>
                                <input className={campo} value={perfil.telefonoCliente} onChange={cambiarPerfil('telefonoCliente')} /></div>
                        </div>
                        <button type="submit" className="bg-blue-600 text-white font-semibold rounded-lg px-4 py-2 hover:bg-blue-700">
                            Guardar datos
                        </button>
                    </form>
                )}

                <section className="bg-white rounded-xl shadow p-4 space-y-3">
                    <h2 className="text-lg font-semibold text-slate-800">Mis direcciones</h2>
                    {direcciones.length === 0 && <p className="text-slate-500">Aún no tiene direcciones registradas.</p>}
                    {direcciones.map((d) => (
                        <div key={d.idDireccion} className="flex items-start justify-between gap-3 border-t border-slate-100 pt-3">
                            <div>
                                <p className="text-slate-800">{d.nombreProvincia}, {d.nombreCanton}, {d.nombreDistrito}</p>
                                <p className="text-sm text-slate-500">{d.otrasReferencia}</p>
                            </div>
                            <div className="flex gap-2 text-sm shrink-0">
                                <button onClick={() => editar(d)} className="text-blue-600 hover:underline">Editar</button>
                                <button onClick={() => desactivar(d)} className="text-red-600 hover:underline">Desactivar</button>
                            </div>
                        </div>
                    ))}
                </section>

                <form onSubmit={guardarDireccion} className="bg-white rounded-xl shadow p-4 space-y-3">
                    <h2 className="text-lg font-semibold text-slate-800">{editando ? 'Editar dirección' : 'Agregar dirección'}</h2>
                    <div className="grid gap-3 sm:grid-cols-3">
                        <select className={campo} value={form.idProvincia} onChange={cambiarProvincia}>
                            <option value="">Provincia</option>
                            {geo.provincias.map((p) => <option key={p.idProvincia} value={p.idProvincia}>{p.nombreProvincia}</option>)}
                        </select>
                        <select className={campo} value={form.idCanton} onChange={cambiarCanton} disabled={!form.idProvincia}>
                            <option value="">Cantón</option>
                            {cantones.map((c) => <option key={c.idCanton} value={c.idCanton}>{c.nombreCanton}</option>)}
                        </select>
                        <select className={campo} value={form.idDistrito}
                            onChange={(e) => setForm({ ...form, idDistrito: e.target.value })} disabled={!form.idCanton}>
                            <option value="">Distrito</option>
                            {distritos.map((d) => <option key={d.idDistrito} value={d.idDistrito}>{d.nombreDistrito}</option>)}
                        </select>
                    </div>
                    <input className={campo} placeholder="Otras señas (calle, casa, referencias)"
                        value={form.otrasReferencia} onChange={(e) => setForm({ ...form, otrasReferencia: e.target.value })} />
                    <div className="flex gap-2">
                        <button type="submit" className="bg-blue-600 text-white font-semibold rounded-lg px-4 py-2 hover:bg-blue-700">
                            {editando ? 'Guardar cambios' : 'Agregar dirección'}
                        </button>
                        {editando && (
                            <button type="button" onClick={() => { setForm(vacia); setEditando(null); }}
                                className="bg-slate-200 text-slate-700 rounded-lg px-4 py-2 hover:bg-slate-300">
                                Cancelar
                            </button>
                        )}
                    </div>
                </form>
            </main>
        </div>
    );
}