const express = require('express');
const { ejecutarSP, sql } = require('./db');
const { autenticar } = require('./middleware');
const { ruta, texto, numero } = require('./util');

const router = express.Router();

// Todas las rutas de este archivo exigen sesión y que el usuario sea un cliente
router.use(autenticar);
router.use((req, res, next) => {
    if (!req.usuario.idCliente) {
        return res.status(403).json({ ok: false, codigo: 50513, mensaje: 'Esta sección es solo para clientes.' });
    }
    next();
});

// Comprueba que una dirección pertenezca al cliente de la sesión
async function verificarDireccion(idDireccion, idCliente) {
    const r = await ejecutarSP('sp_Direccion_Listar', { idCliente, soloActivas: 0 });
    if (!r.recordset.some((d) => d.idDireccion === idDireccion)) {
        const e = new Error('La dirección no pertenece al cliente.');
        e.number = 50108;
        throw e;
    }
}

// GET /mi/perfil
router.get('/perfil', ruta(async (req) => {
    const r = await ejecutarSP('sp_Cliente_ObtenerPorId', { idCliente: req.usuario.idCliente });
    return r.recordset[0];
}));

// PUT /mi/perfil
router.put('/perfil', ruta(async (req) => {
    const b = req.body;
    await ejecutarSP('sp_Cliente_Actualizar', {
        idCliente: req.usuario.idCliente,
        nombreCliente: texto(b.nombreCliente),
        apellidoCliente: texto(b.apellidoCliente),
        correoCliente: texto(b.correoCliente),
        telefonoCliente: texto(b.telefonoCliente),
        idUsuario: req.usuario.idUsuario,
    });
    return { actualizado: true };
}));

// GET /mi/direcciones
router.get('/direcciones', ruta(async (req) => {
    const r = await ejecutarSP('sp_Direccion_Listar', { idCliente: req.usuario.idCliente, soloActivas: 1 });
    return r.recordset;
}));

// POST /mi/direcciones
router.post('/direcciones', ruta(async (req) => {
    const r = await ejecutarSP(
        'sp_Direccion_Insertar',
        {
            idCliente: req.usuario.idCliente,
            idDistrito: numero(req.body.idDistrito),
            otrasReferencia: texto(req.body.otrasReferencia),
            idUsuario: req.usuario.idUsuario,
        },
        { idDireccion: sql.Int }
    );
    return { idDireccion: r.output.idDireccion };
}));

// PUT /mi/direcciones/:id
router.put('/direcciones/:id', ruta(async (req) => {
    const idDireccion = numero(req.params.id);
    await verificarDireccion(idDireccion, req.usuario.idCliente);
    await ejecutarSP('sp_Direccion_Actualizar', {
        idDireccion,
        idDistrito: numero(req.body.idDistrito),
        otrasReferencia: texto(req.body.otrasReferencia),
        idUsuario: req.usuario.idUsuario,
    });
    return { actualizado: true };
}));

// DELETE /mi/direcciones/:id  (desactivación lógica, no se borra la fila)
router.delete('/direcciones/:id', ruta(async (req) => {
    const idDireccion = numero(req.params.id);
    await verificarDireccion(idDireccion, req.usuario.idCliente);
    await ejecutarSP('sp_Direccion_Desactivar', { idDireccion, idUsuario: req.usuario.idUsuario });
    return { desactivada: true };
}));

// ------------------------------------------------------------------
// CARRITO
// ------------------------------------------------------------------

// Comprueba que una línea pertenezca al carrito activo del cliente de la sesión.
// (Los SP de línea de Ian no reciben idCliente, por eso se verifica aquí.)
async function verificarLinea(idDetalleCarrito, idCliente) {
    const r = await ejecutarSP('sp_Carrito_Obtener', { idCliente });
    if (!r.recordsets[1].some((l) => l.idDetalleCarrito === idDetalleCarrito)) {
        const e = new Error('La línea no pertenece a su carrito.');
        e.number = 50206;
        throw e;
    }
}

// GET /mi/carrito
router.get('/carrito', ruta(async (req) => {
    const r = await ejecutarSP('sp_Carrito_Obtener', { idCliente: req.usuario.idCliente });
    return { carrito: r.recordsets[0][0], lineas: r.recordsets[1] };
}));

// POST /mi/carrito/agregar  { idProducto, cantidad }
router.post('/carrito/agregar', ruta(async (req) => {
    await ejecutarSP('sp_Carrito_AgregarProducto', {
        idCliente: req.usuario.idCliente,
        idProducto: numero(req.body.idProducto),
        cantidad: numero(req.body.cantidad),
    });
    return { agregado: true };
}));

// PUT /mi/carrito/lineas/:id  { cantidad }
router.put('/carrito/lineas/:id', ruta(async (req) => {
    const idDetalleCarrito = numero(req.params.id);
    await verificarLinea(idDetalleCarrito, req.usuario.idCliente);
    await ejecutarSP('sp_Carrito_CambiarCantidad', { idDetalleCarrito, cantidad: numero(req.body.cantidad) });
    return { actualizado: true };
}));

// DELETE /mi/carrito/lineas/:id
router.delete('/carrito/lineas/:id', ruta(async (req) => {
    const idDetalleCarrito = numero(req.params.id);
    await verificarLinea(idDetalleCarrito, req.usuario.idCliente);
    await ejecutarSP('sp_Carrito_EliminarLinea', { idDetalleCarrito });
    return { eliminada: true };
}));

// ------------------------------------------------------------------
// CHECKOUT
// ------------------------------------------------------------------

// GET /mi/checkout/resumen?idDireccion=3   (solo calcula, no guarda nada)
router.get('/checkout/resumen', ruta(async (req) => {
    const r = await ejecutarSP('sp_Checkout_Resumen', {
        idCliente: req.usuario.idCliente,
        idDireccion: numero(req.query.idDireccion),
    });
    return { resumen: r.recordsets[0][0], lineas: r.recordsets[1] };
}));

// POST /mi/checkout/confirmar  { idDireccion, idMetodoPago }
router.post('/checkout/confirmar', ruta(async (req) => {
    const r = await ejecutarSP(
        'sp_Pedido_Confirmar',
        {
            idCliente: req.usuario.idCliente,
            idDireccion: numero(req.body.idDireccion),
            idMetodoPago: numero(req.body.idMetodoPago),
            idUsuario: req.usuario.idUsuario,
        },
        { idPedido: sql.Int }
    );
    return { idPedido: r.output.idPedido };
}));

// ------------------------------------------------------------------
// PEDIDOS DEL CLIENTE
// ------------------------------------------------------------------

// Lee un pedido y comprueba que sea del cliente de la sesión.
// Si es de otro, responde igual que si no existiera (no se revela su existencia).
async function pedidoDelCliente(idPedido, idCliente) {
    const r = await ejecutarSP('sp_Pedido_ObtenerDetalle', { idPedido });
    const cabecera = r.recordsets[0][0];
    if (!cabecera || cabecera.idCliente !== idCliente) {
        const e = new Error('El pedido no existe.');
        e.number = 50218;
        throw e;
    }
    return { pedido: cabecera, lineas: r.recordsets[1] };
}

// GET /mi/pedidos
router.get('/pedidos', ruta(async (req) => {
    const r = await ejecutarSP('sp_Reporte_R10_ResumenPedidos', { idCliente: req.usuario.idCliente });
    return r.recordset;
}));

// GET /mi/pedidos/:id
router.get('/pedidos/:id', ruta(async (req) => {
    return pedidoDelCliente(numero(req.params.id), req.usuario.idCliente);
}));

// POST /mi/pedidos/:id/cancelar  { motivo }
router.post('/pedidos/:id/cancelar', ruta(async (req) => {
    const idPedido = numero(req.params.id);
    await pedidoDelCliente(idPedido, req.usuario.idCliente);
    await ejecutarSP('sp_Pedido_Cancelar', {
        idPedido,
        idUsuario: req.usuario.idUsuario,
        motivo: texto(req.body.motivo),
    });
    return { cancelado: true };
}));

module.exports = router;