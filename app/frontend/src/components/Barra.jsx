import { Link, useNavigate } from 'react-router-dom';

export default function Barra() {
    const navigate = useNavigate();
    const usuario = JSON.parse(localStorage.getItem('usuario') || 'null');

    function cerrarSesion() {
        localStorage.removeItem('token');
        localStorage.removeItem('usuario');
        navigate('/login');
    }

    return (
        <header className="bg-blue-600 text-white print:hidden">
            <div className="max-w-6xl mx-auto px-4 py-3 flex flex-wrap items-center justify-between gap-2">
                <Link to="/" className="text-xl font-bold">Tienda Deportiva</Link>
                <nav className="flex flex-wrap items-center gap-4 text-sm">
                    <Link to="/" className="hover:underline">Catálogo</Link>

                    {usuario?.idRol === 2 && (
                        <>
                            <Link to="/carrito" className="hover:underline">Carrito</Link>
                            <Link to="/pedidos" className="hover:underline">Mis pedidos</Link>
                            <Link to="/perfil" className="hover:underline">Mi perfil</Link>
                        </>
                    )}

                    {usuario?.idRol === 1 && (
                        <>
                            <Link to="/admin/pedidos" className="hover:underline">Pedidos</Link>
                            <Link to="/admin/inventario" className="hover:underline">Inventario</Link>
                            <Link to="/admin/reportes" className="hover:underline">Reportes</Link>
                            <Link to="/admin" className="hover:underline">Panel</Link>
                        </>
                    )}

                    {usuario ? (
                        <>
                            <span className="opacity-80">{usuario.nombreUsuario}</span>
                            <button onClick={cerrarSesion} className="bg-blue-800 rounded-lg px-3 py-1 hover:bg-blue-900">
                                Cerrar sesión
                            </button>
                        </>
                    ) : (
                        <>
                            <Link to="/registro" className="hover:underline">Crear cuenta</Link>
                            <Link to="/login" className="bg-blue-800 rounded-lg px-3 py-1 hover:bg-blue-900">Iniciar sesión</Link>
                        </>
                    )}
                </nav>
            </div>
        </header>
    );
}