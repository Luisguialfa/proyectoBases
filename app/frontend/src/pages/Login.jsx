import { useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { llamarAPI } from '../api';

export default function Login() {
    const [nombreUsuario, setNombreUsuario] = useState('');
    const [password, setPassword] = useState('');
    const [error, setError] = useState('');
    const [cargando, setCargando] = useState(false);
    const navigate = useNavigate();

    async function iniciarSesion(e) {
        e.preventDefault();
        setError('');
        setCargando(true);
        try {
            const data = await llamarAPI('/auth/login', {
                metodo: 'POST',
                cuerpo: { nombreUsuario, password },
            });
            localStorage.setItem('token', data.token);
            localStorage.setItem('usuario', JSON.stringify(data.usuario));
            navigate(data.usuario.idRol === 1 ? '/admin' : '/');
        } catch (err) {
            if (err instanceof TypeError) {
                setError('No se pudo conectar con la API. Verifique que esté encendida.');
            } else {
                setError(err.message);
            }
        } finally {
            setCargando(false);
        }
    }

    return (
        <div className="min-h-screen flex items-center justify-center bg-slate-100 p-4">
            <form onSubmit={iniciarSesion} className="w-full max-w-sm bg-white rounded-xl shadow p-6 space-y-4">
                <h1 className="text-2xl font-bold text-blue-600 text-center">Tienda Deportiva</h1>
                <p className="text-center text-slate-500">Iniciar sesión</p>

                <div>
                    <label className="block text-sm font-medium text-slate-700 mb-1">Usuario</label>
                    <input
                        className="w-full border border-slate-300 rounded-lg px-3 py-2"
                        value={nombreUsuario}
                        onChange={(e) => setNombreUsuario(e.target.value)}
                    />
                </div>

                <div>
                    <label className="block text-sm font-medium text-slate-700 mb-1">Contraseña</label>
                    <input
                        type="password"
                        className="w-full border border-slate-300 rounded-lg px-3 py-2"
                        value={password}
                        onChange={(e) => setPassword(e.target.value)}
                    />
                </div>

                {error && <p className="text-sm text-red-600 bg-red-50 rounded-lg p-2">{error}</p>}

                <button
                    type="submit"
                    disabled={cargando}
                    className="w-full bg-blue-600 text-white font-semibold rounded-lg py-2 hover:bg-blue-700 disabled:opacity-50"
                >
                    {cargando ? 'Ingresando...' : 'Entrar'}
                </button>

                <p className="text-center text-sm text-slate-500">
                    ¿No tiene cuenta? <Link to="/registro" className="text-blue-600 font-medium">Regístrese</Link>
                </p>
            </form>
        </div>
    );
}