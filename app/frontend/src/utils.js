export const colones = (n) => '₡' + Number(n).toLocaleString('es-CR', { maximumFractionDigits: 0 });

export const fechaHora = (f) =>
    new Date(f).toLocaleString('es-CR', { dateStyle: 'short', timeStyle: 'short' });

// Color de la etiqueta según el estado del pedido
export function claseEstado(estado) {
    const clases = {
        'Pendiente': 'bg-amber-100 text-amber-800',
        'Confirmado': 'bg-blue-100 text-blue-800',
        'En preparación': 'bg-indigo-100 text-indigo-800',
        'Enviado': 'bg-purple-100 text-purple-800',
        'Entregado': 'bg-green-100 text-green-800',
        'Cancelado': 'bg-red-100 text-red-800',
    };
    return clases[estado] || 'bg-slate-100 text-slate-700';
}

// Los IDs de los métodos de pago son fijos (regla del equipo, tabla METODO_PAGO)
export const METODOS_PAGO = [
    { id: 1, nombre: 'Tarjeta (simulada)' },
    { id: 2, nombre: 'SINPE (simulado)' },
    { id: 3, nombre: 'Contra entrega' },
];

// Los IDs de los estados del pedido son fijos (regla del equipo, tabla ESTADO_PEDIDO)
export const ESTADOS_PEDIDO = [
    { id: 1, nombre: 'Pendiente' },
    { id: 2, nombre: 'Confirmado' },
    { id: 3, nombre: 'En preparación' },
    { id: 4, nombre: 'Enviado' },
    { id: 5, nombre: 'Entregado' },
    { id: 6, nombre: 'Cancelado' },
];