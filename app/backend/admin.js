const express = require('express');
const { ejecutarSP } = require('./db');
const { autenticar, soloAdmin } = require('./middleware');
const { ruta, texto, numero } = require('./util');

const router = express.Router();

// Todo lo de este archivo exige sesión y rol de administrador (rol 1)
router.use(autenticar, soloAdmin);

// ------------------------------------------------------------------
// PEDIDOS
// ------------------------------------------------------------------

// GET /admin/pedidos?idEstado=2&fechaInicio=2026-11-01&fechaFin=2026-11-30&idCliente=5
router.get('/pedidos', ruta(async (req) => {
    const q = req.query;
    const r = await ejecutarSP('sp_Reporte_R10_ResumenPedidos', {
        idCliente: numero(q.idCliente),
        idEstado: numero(q.idEstado),
        fechaInicio: texto(q.fechaInicio),
        fechaFin: texto(q.fechaFin),
    });
    return r.recordset;
}));

// GET /admin/pedidos/:id
router.get('/pedidos/:id', ruta(async (req) => {
    const r = await ejecutarSP('sp_Pedido_ObtenerDetalle', { idPedido: numero(req.params.id) });
    return { pedido: r.recordsets[0][0], lineas: r.recordsets[1] };
}));

// POST /admin/pedidos/:id/estado  { idEstadoNuevo, observacion }
router.post('/pedidos/:id/estado', ruta(async (req) => {
    await ejecutarSP('sp_Pedido_CambiarEstado', {
        idPedido: numero(req.params.id),
        idEstadoNuevo: numero(req.body.idEstadoNuevo),
        idUsuario: req.usuario.idUsuario,
        observacion: texto(req.body.observacion),
    });
    return { actualizado: true };
}));

// POST /admin/pedidos/:id/cancelar  { motivo }
router.post('/pedidos/:id/cancelar', ruta(async (req) => {
    await ejecutarSP('sp_Pedido_Cancelar', {
        idPedido: numero(req.params.id),
        idUsuario: req.usuario.idUsuario,
        motivo: texto(req.body.motivo),
    });
    return { cancelado: true };
}));

// ------------------------------------------------------------------
// INVENTARIO
// ------------------------------------------------------------------

// GET /admin/inventario/bajo-minimo
router.get('/inventario/bajo-minimo', ruta(async () => {
    const r = await ejecutarSP('sp_Inventario_BajoMinimo');
    return r.recordset;
}));

// GET /admin/inventario/:idProducto/movimientos
router.get('/inventario/:idProducto/movimientos', ruta(async (req) => {
    const r = await ejecutarSP('sp_Inventario_Movimientos', { idProducto: numero(req.params.idProducto) });
    return r.recordset;
}));

// POST /admin/inventario/movimiento  { idProducto, tipoMovimiento, cantidad, motivo }
router.post('/inventario/movimiento', ruta(async (req) => {
    const r = await ejecutarSP('sp_Inventario_RegistrarMovimiento', {
        idProducto: numero(req.body.idProducto),
        tipoMovimiento: texto(req.body.tipoMovimiento),
        cantidad: numero(req.body.cantidad),
        motivo: texto(req.body.motivo),
        idUsuario: req.usuario.idUsuario,
    });
    return r.recordset[0];
}));

module.exports = router;