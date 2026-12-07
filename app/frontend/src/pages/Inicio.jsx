import { Link } from 'react-router-dom';
import Barra from '../components/Barra';

export default function Inicio() {
    const grupos = [
        {
            titulo: 'Operación',
            opciones: [
                { ruta: '/admin/pedidos', titulo: 'Pedidos', texto: 'Ver todos los pedidos, cambiar su estado o cancelarlos.' },
                { ruta: '/admin/inventario', titulo: 'Inventario', texto: 'Registrar entradas y ajustes, y ver los productos bajo el mínimo.' },
                { ruta: '/admin/reportes', titulo: 'Reportes', texto: 'Ventas, clientes, productos, inventario crítico y rentabilidad.' },
            ],
        },
        {
            titulo: 'Mantenimiento de catálogos',
            opciones: [
                { ruta: '/admin/productos', titulo: 'Productos', texto: 'Crear, editar, activar y desactivar productos.' },
                { ruta: '/admin/marcas', titulo: 'Marcas', texto: 'Administrar las marcas del catálogo.' },
                { ruta: '/admin/categorias', titulo: 'Categorías', texto: 'Administrar las categorías del catálogo.' },
                { ruta: '/admin/clientes', titulo: 'Clientes', texto: 'Buscar, editar y desactivar clientes.' },
                { ruta: '/admin/promociones', titulo: 'Promociones', texto: 'Crear promociones y asignarlas a productos.' },
            ],
        },
    ];

    return (
        <div className="min-h-screen bg-slate-100">
            <Barra />
            <main className="max-w-4xl mx-auto p-4 space-y-6">
                <h1 className="text-2xl font-bold text-slate-800">Panel de administración</h1>
                {grupos.map((g) => (
                    <section key={g.titulo} className="space-y-3">
                        <h2 className="text-sm font-semibold uppercase tracking-wide text-slate-500">{g.titulo}</h2>
                        <div className="grid gap-4 sm:grid-cols-2">
                            {g.opciones.map((o) => (
                                <Link key={o.ruta} to={o.ruta} className="bg-white rounded-xl shadow p-5 hover:shadow-md">
                                    <h3 className="text-lg font-semibold text-blue-600">{o.titulo}</h3>
                                    <p className="text-sm text-slate-600">{o.texto}</p>
                                </Link>
                            ))}
                        </div>
                    </section>
                ))}
            </main>
        </div>
    );
}