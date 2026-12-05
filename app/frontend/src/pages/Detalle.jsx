import { useEffect, useState } from 'react';
import { useParams } from 'react-router-dom';
import { llamarAPI } from '../api';
import Barra from '../components/Barra';
import AgregarCarrito from '../components/AgregarCarrito';
import { colones } from '../utils';

const fecha = (f) => new Date(f).toLocaleDateString('es-CR');

export default function Detalle() {
    const { id } = useParams();
    const [datos, setDatos] = useState(null);
    const [imagenActiva, setImagenActiva] = useState(null);
    const [error, setError] = useState('');

    useEffect(() => {
        llamarAPI('/productos/' + id)
            .then((d) => {
                setDatos(d);
                setImagenActiva(d.producto.urlImagenPrincipal);
            })
            .catch((e) => setError(e instanceof TypeError ? 'No se pudo conectar con la API.' : e.message));
    }, [id]);

    if (error) {
        return (
            <div className="min-h-screen bg-slate-100">
                <Barra />
                <p className="max-w-6xl mx-auto m-4 text-sm text-red-600 bg-red-50 rounded-lg p-3">{error}</p>
            </div>
        );
    }

    if (!datos) {
        return (
            <div className="min-h-screen bg-slate-100">
                <Barra />
                <p className="p-4 text-slate-500">Cargando...</p>
            </div>
        );
    }

    const { producto: p, imagenes, resenas } = datos;
    const enOferta = Number(p.precioFinal) < Number(p.precioProducto);

    return (
        <div className="min-h-screen bg-slate-100">
            <Barra />
            <main className="max-w-6xl mx-auto p-4 space-y-4">
                <section className="bg-white rounded-xl shadow p-4 grid gap-6 md:grid-cols-2">
                    <div>
                        <div className="h-80 bg-slate-200 rounded-lg overflow-hidden">
                            {imagenActiva && <img src={imagenActiva} alt={p.nombreProducto} className="w-full h-full object-cover" />}
                        </div>
                        {imagenes.length > 1 && (
                            <div className="flex gap-2 mt-2">
                                {imagenes.map((img) => (
                                    <img
                                        key={img.idImagen}
                                        src={img.urlImagen}
                                        alt=""
                                        onClick={() => setImagenActiva(img.urlImagen)}
                                        className="h-16 w-16 object-cover rounded cursor-pointer border-2 border-slate-200 hover:border-blue-600"
                                    />
                                ))}
                            </div>
                        )}
                    </div>

                    <div className="space-y-2">
                        <p className="text-sm text-slate-500">{p.nombreMarca} · {p.nombreCategoria} · SKU {p.sku}</p>
                        <h1 className="text-2xl font-bold text-slate-800">{p.nombreProducto}</h1>
                        <p className="text-amber-600">{'★ ' + Number(p.calificacionPromedio).toFixed(1)} ({resenas.length} reseñas)</p>

                        <p>
                            <span className="text-3xl font-bold text-blue-600">{colones(p.precioFinal)}</span>
                            {enOferta && <span className="ml-3 text-slate-400 line-through">{colones(p.precioProducto)}</span>}
                        </p>
                        {enOferta && (
                            <p className="text-sm text-green-700 bg-green-50 rounded-lg p-2">
                                Oferta: {p.nombrePromocion}
                                {p.tipoDescuento === 'PORCENTAJE'
                                    ? ` (${Number(p.valorDescuento)}% de descuento)`
                                    : ` (${colones(p.valorDescuento)} de descuento)`}
                                {p.fechaFin ? ' · hasta el ' + fecha(p.fechaFin) : ''}
                            </p>
                        )}

                        <p className={p.cantidadDisponible > 0 ? 'text-green-700' : 'text-red-600'}>
                            {p.cantidadDisponible > 0 ? 'Disponibles: ' + p.cantidadDisponible : 'Agotado'}
                        </p>

                        <AgregarCarrito producto={p} />

                        {p.descripcionProducto && <p className="text-slate-700 pt-2">{p.descripcionProducto}</p>}
                    </div>
                </section>

                <section className="bg-white rounded-xl shadow p-4 space-y-3">
                    <h2 className="text-lg font-semibold text-slate-800">Reseñas</h2>
                    {resenas.length === 0 && <p className="text-slate-500">Este producto aún no tiene reseñas.</p>}
                    {resenas.map((r) => (
                        <div key={r.idResena} className="border-t border-slate-100 pt-3">
                            <p className="text-sm">
                                <b>{r.nombreCliente}</b> · <span className="text-amber-600">{'★'.repeat(r.calificacion)}</span> ·{' '}
                                <span className="text-slate-400">{fecha(r.fechaResena)}</span>
                            </p>
                            {r.comentario && <p className="text-slate-700">{r.comentario}</p>}
                        </div>
                    ))}
                </section>
            </main>
        </div>
    );
}