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

module.exports = router;