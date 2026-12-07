import { useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { llamarAPI } from '../api';

export default function Registro() {
    const [f, setF] = useState({
        nombreCliente: '', apellidoCliente: '', correoCliente: '',
        telefonoCliente: '', nombreUsuario: '', password: '', confirmar: '',
    });
    const [error, setError] = useState('');
    const [cargando, setCargando] = useState(false);
    const navigate = useNavigate();

    const cambiar = (campo) => (e) => setF({ ...f, [campo]: e.target.value });

    async function registrar(e) {
        e.preventDefault();
        setError('');
        if (f.password !== f.confirmar) {
            setError('Las contraseñas no coinciden.');
            return;
        }
        setCargando(true);
        try {
            const { confirmar, ...datos } = f;
            await llamarAPI('/auth/registro', { metodo: 'POST', cuerpo: datos });

            // Cuenta creada: se inicia sesión automáticamente
            const sesion = await llamarAPI('/auth/login', {
                metodo: 'POST',
                cuerpo: { nombreUsuario: f.nombreUsuario, password: f.password },
            });
            localStorage.setItem('token', sesion.token);
            localStorage.setItem('usuario', JSON.stringify(sesion.usuario));
            navigate('/');
        } catch (err) {
            setError(err instanceof TypeError ? 'No se pudo conectar con la API.' : err.message);
        } finally {
            setCargando(false);
        }
    }

    const campo = 'w-full border border-slate-300 rounded-lg px-3 py-2';
    const etiqueta = 'block text-sm font-medium text-slate-700 mb-1';

    return (
        <div className="min-h-screen flex items-center justify-center bg-slate-100 p-4">
            <form onSubmit={registrar} className="w-full max-w-md bg-white rounded-xl shadow p-6 space-y-3">
                <h1 className="text-2xl font-bold text-blue-600 text-center">Crear cuenta</h1>

                <div className="grid grid-cols-2 gap-3">
                    <div><label className={etiqueta}>Nombre</label>
                        <input className={campo} value={f.nombreCliente} onChange={cambiar('nombreCliente')} /></div>
                    <div><label className={etiqueta}>Apellido</label>
                        <input className={campo} value={f.apellidoCliente} onChange={cambiar('apellidoCliente')} /></div>
                </div>
                <div><label className={etiqueta}>Correo electrónico</label>
                    <input type="email" className={campo} value={f.correoCliente} onChange={cambiar('correoCliente')} /></div>
                <div><label className={etiqueta}>Teléfono (opcional)</label>
                    <input className={campo} value={f.telefonoCliente} onChange={cambiar('telefonoCliente')} /></div>
                <div><label className={etiqueta}>Usuario</label>
                    <input className={campo} value={f.nombreUsuario} onChange={cambiar('nombreUsuario')} /></div>
                <div className="grid grid-cols-2 gap-3">
                    <div><label className={etiqueta}>Contraseña</label>
                        <input type="password" className={campo} value={f.password} onChange={cambiar('password')} /></div>
                    <div><label className={etiqueta}>Confirmar</label>
                        <input type="password" className={campo} value={f.confirmar} onChange={cambiar('confirmar')} /></div>
                </div>

                {error && <p className="text-sm text-red-600 bg-red-50 rounded-lg p-2">{error}</p>}

                <button type="submit" disabled={cargando}
                    className="w-full bg-blue-600 text-white font-semibold rounded-lg py-2 hover:bg-blue-700 disabled:opacity-50">
                    {cargando ? 'Creando...' : 'Crear cuenta'}
                </button>
                <p className="text-center text-sm text-slate-500">
                    ¿Ya tiene cuenta? <Link to="/login" className="text-blue-600 font-medium">Inicie sesión</Link>
                </p>
            </form>
        </div>
    );
}