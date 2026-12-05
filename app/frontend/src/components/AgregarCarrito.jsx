import { useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { llamarAPI } from '../api';

export default function AgregarCarrito({ producto }) {
    const [cantidad, setCantidad] = useState(1);
    const [mensaje, setMensaje] = useState('');
    const [error, setError] = useState('');
    const navigate = useNavigate();
    const usuario = JSON.parse(localStorage.getItem('usuario') || 'null');

    // Sin stock, o un administrador (los administradores no compran): no se muestra
    if (producto.cantidadDisponible <= 0) return null;
    if (usuario && usuario.idRol !== 2) return null;

    async function agregar() {
        setMensaje('');
        setError('');
        if (!usuario) {
            navigate('/login');
            return;
        }
        try {
            await llamarAPI('/mi/carrito/agregar', {
                metodo: 'POST',
                cuerpo: { idProducto: producto.idProducto, cantidad: Number(cantidad) },
            });
            setMensaje('Producto agregado al carrito.');
        } catch (e) {
            setError(e.message);
        }
    }

    return (
        <div className="space-y-2 pt-2">
            <div className="flex items-center gap-2">
                <input
                    type="number" min="1" max={producto.cantidadDisponible}
                    value={cantidad} onChange={(e) => setCantidad(e.target.value)}
                    className="w-20 border border-slate-300 rounded-lg px-3 py-2"
                />
                <button onClick={agregar} className="bg-blue-600 text-white font-semibold rounded-lg px-4 py-2 hover:bg-blue-700">
                    Agregar al carrito
                </button>
            </div>
            {mensaje && (
                <p className="text-sm text-green-700 bg-green-50 rounded-lg p-2">
                    {mensaje} <Link to="/carrito" className="font-medium underline">Ver carrito</Link>
                </p>
            )}
            {error && <p className="text-sm text-red-600 bg-red-50 rounded-lg p-2">{error}</p>}
        </div>
    );
}