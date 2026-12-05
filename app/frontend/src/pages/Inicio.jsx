import { Navigate, useNavigate } from 'react-router-dom';

export default function Inicio() {
    const navigate = useNavigate();
    const usuario = JSON.parse(localStorage.getItem('usuario') || 'null');

    // Sin sesión: se redirige con el componente Navigate (forma correcta en React)
    if (!usuario) return <Navigate to="/login" replace />;

    function cerrarSesion() {
        localStorage.removeItem('token');
        localStorage.removeItem('usuario');
        navigate('/login');
    }

    return (
        <div className="min-h-screen flex flex-col items-center justify-center gap-4 bg-slate-100">
            <h1 className="text-3xl font-bold text-blue-600">Tienda Deportiva</h1>
            <p className="text-slate-700">
                Sesión iniciada como <b>{usuario.nombreUsuario}</b> ({usuario.idRol === 1 ? 'Administrador' : 'Cliente'})
            </p>
            <p className="text-slate-500 text-sm">Panel de administración (en construcción)</p>
            <button onClick={cerrarSesion} className="bg-slate-700 text-white rounded-lg px-4 py-2 hover:bg-slate-800">
                Cerrar sesión
            </button>
        </div>
    );
}