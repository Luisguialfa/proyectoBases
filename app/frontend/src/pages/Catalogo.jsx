import { useEffect, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { llamarAPI } from '../api';

const colones = (n) => '₡' + Number(n).toLocaleString('es-CR', { maximumFractionDigits: 0 });

export default function Catalogo() {
    const navigate = useNavigate();
    const usuario = JSON.parse(localStorage.getItem('usuario') || 'null');

    const [marcas, setMarcas] = useState([]);
    const [categorias, setCategorias] = useState([]);
    const [productos, setProductos] = useState([]);
    const [filtros, setFiltros] = useState({
        texto: '', idMarca: '', idCategoria: '', precioMin: '', precioMax: '', soloOfertas: false,
    });
    const [error, setError] = useState('');
    const [cargando, setCargando] = useState(false);

    // Al abrir la pantalla: cargar los filtros y la primera búsqueda
    useEffect(() => {
        llamarAPI('/marcas').then(setMarcas).catch((e) => setError(e.message));
        llamarAPI('/categorias').then(setCategorias).catch((e) => setError(e.message));
        buscar();
    }, []);

    async function buscar(e) {
        if (e) e.preventDefault();
        setError('');
        setCargando(true);
        try {
            const params = new URLSearchParams();
            Object.entries(filtros).forEach(([clave, valor]) => {
                if (valor !== '' && valor !== false) params.set(clave, valor);
            });
            setProductos(await llamarAPI('/productos/buscar?' + params.toString()));
        } catch (err) {
            setError(err instanceof TypeError ? 'No se pudo conectar con la API. Verifique que esté encendida.' : err.message);
        } finally {
            setCargando(false);
        }
    }

    const cambiar = (campo) => (e) =>
        setFiltros({ ...filtros, [campo]: e.target.type === 'checkbox' ? e.target.checked : e.target.value });

    function cerrarSesion() {
        localStorage.removeItem('token');
        localStorage.removeItem('usuario');
        navigate('/login');
    }

    const campo = 'border border-slate-300 rounded-lg px-3 py-2 bg-white';

    return (
        <div className="min-h-screen bg-slate-100">
            <header className="bg-blue-600 text-white">
                <div className="max-w-6xl mx-auto px-4 py-3 flex items-center justify-between">
                    <span className="text-xl font-bold">Tienda Deportiva</span>
                    {usuario ? (
                        <div className="flex items-center gap-3 text-sm">
                            <span>{usuario.nombreUsuario}</span>
                            <button onClick={cerrarSesion} className="bg-blue-800 rounded-lg px-3 py-1 hover:bg-blue-900">
                                Cerrar sesión
                            </button>
                        </div>
                    ) : (
                        <Link to="/login" className="bg-blue-800 rounded-lg px-3 py-1 text-sm hover:bg-blue-900">
                            Iniciar sesión
                        </Link>
                    )}
                </div>
            </header>

            <main className="max-w-6xl mx-auto p-4 space-y-4">
                <form onSubmit={buscar} className="bg-white rounded-xl shadow p-4 grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
                    <input className={campo + ' lg:col-span-2'} placeholder="Buscar por nombre o SKU"
                        value={filtros.texto} onChange={cambiar('texto')} />
                    <select className={campo} value={filtros.idMarca} onChange={cambiar('idMarca')}>
                        <option value="">Todas las marcas</option>
                        {marcas.map((m) => <option key={m.idMarca} value={m.idMarca}>{m.nombreMarca}</option>)}
                    </select>
                    <select className={campo} value={filtros.idCategoria} onChange={cambiar('idCategoria')}>
                        <option value="">Todas las categorías</option>
                        {categorias.map((c) => <option key={c.idCategoria} value={c.idCategoria}>{c.nombreCategoria}</option>)}
                    </select>
                    <input className={campo} type="number" min="0" placeholder="Precio mínimo"
                        value={filtros.precioMin} onChange={cambiar('precioMin')} />
                    <input className={campo} type="number" min="0" placeholder="Precio máximo"
                        value={filtros.precioMax} onChange={cambiar('precioMax')} />
                    <label className="flex items-center gap-2 text-slate-700">
                        <input type="checkbox" checked={filtros.soloOfertas} onChange={cambiar('soloOfertas')} />
                        Solo ofertas
                    </label>
                    <button type="submit" className="bg-blue-600 text-white font-semibold rounded-lg py-2 hover:bg-blue-700">
                        Buscar
                    </button>
                </form>

                {error && <p className="text-sm text-red-600 bg-red-50 rounded-lg p-3">{error}</p>}
                {cargando && <p className="text-slate-500">Cargando...</p>}
                {!cargando && !error && productos.length === 0 && (
                    <p className="text-slate-500">No se encontraron productos con esos filtros.</p>
                )}

                <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
                    {productos.map((p) => {
                        const enOferta = Number(p.precioFinal) < Number(p.precioProducto);
                        return (
                            <article key={p.idProducto} className="bg-white rounded-xl shadow overflow-hidden flex flex-col">
                                <div className="h-44 bg-slate-200">
                                    {p.urlImagenPrincipal && (
                                        <img src={p.urlImagenPrincipal} alt={p.nombreProducto} className="w-full h-full object-cover" />
                                    )}
                                </div>
                                <div className="p-4 flex flex-col gap-1">
                                    <p className="text-xs text-slate-500">{p.nombreMarca} · {p.nombreCategoria}</p>
                                    <h2 className="font-semibold text-slate-800">
                                        <Link to={'/producto/' + p.idProducto} className="hover:text-blue-600">{p.nombreProducto}</Link>
                                    </h2>
                                    <p className="text-sm text-amber-600">
                                        {'★ ' + Number(p.calificacionPromedio).toFixed(1)}
                                    </p>
                                    <p>
                                        <span className="text-lg font-bold text-blue-600">{colones(p.precioFinal)}</span>
                                        {enOferta && (
                                            <span className="ml-2 text-sm text-slate-400 line-through">{colones(p.precioProducto)}</span>
                                        )}
                                    </p>
                                    <p className={'text-sm ' + (p.cantidadDisponible > 0 ? 'text-green-700' : 'text-red-600')}>
                                        {p.cantidadDisponible > 0 ? 'Disponibles: ' + p.cantidadDisponible : 'Agotado'}
                                    </p>
                                </div>
                            </article>
                        );
                    })}
                </div>
            </main>
        </div>
    );
}