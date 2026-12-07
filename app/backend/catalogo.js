const express = require('express');
const { ejecutarSP } = require('./db');

const router = express.Router();

// Envuelve cada ruta: responde { ok:true, data } o { ok:false, codigo, mensaje }
function ruta(fn) {
    return async (req, res) => {
        try {
            res.json({ ok: true, data: await fn(req) });
        } catch (e) {
            console.error('Error:', e.number || '', e.message);
            res.status(400).json({ ok: false, codigo: e.number || null, mensaje: e.message });
        }
    };
}

// Los parámetros de la URL llegan como texto; se convierten o se dejan en NULL.
const texto = (v) => (v === undefined || v === '' ? null : String(v));
const numero = (v) => {
    if (v === undefined || v === '') return null;
    const n = Number(v);
    return Number.isNaN(n) ? null : n;
};

// GET /marcas  y  GET /categorias (para los filtros)
router.get('/marcas', ruta(async (req) => {
    const r = await ejecutarSP('sp_Marca_Listar', { texto: texto(req.query.texto), soloActivos: 1 });
    return r.recordset;
}));

router.get('/categorias', ruta(async (req) => {
    const r = await ejecutarSP('sp_Categoria_Listar', { texto: texto(req.query.texto), soloActivos: 1 });
    return r.recordset;
}));

// GET /productos/buscar?texto=tenis&idMarca=1&precioMin=1000...
// IMPORTANTE: va ANTES de /productos/:id, si no "buscar" se leería como un id.
router.get('/productos/buscar', ruta(async (req) => {
    const q = req.query;
    const r = await ejecutarSP('sp_Producto_Buscar', {
        texto: texto(q.texto),
        idMarca: numero(q.idMarca),
        idCategoria: numero(q.idCategoria),
        precioMin: numero(q.precioMin),
        precioMax: numero(q.precioMax),
        soloOfertas: q.soloOfertas === 'true' ? 1 : null,
    });
    return r.recordset;
}));

// GET /productos/:id  (ficha, imágenes y reseñas)
router.get('/productos/:id', ruta(async (req) => {
    const idProducto = numero(req.params.id);
    const detalle = await ejecutarSP('sp_Producto_ObtenerDetalle', { idProducto });
    const ficha = detalle.recordsets[0][0];
    if (!ficha || !ficha.activo) throw new Error('El producto no está disponible.');

    // El costo y las reservas son internos: no se envían al navegador
    const { costoProducto, cantidadReservada, ...producto } = ficha;

    const resenas = await ejecutarSP('sp_Resena_Listar', { idProducto });
    return { producto, imagenes: detalle.recordsets[1], resenas: resenas.recordset };
}));

// GET /geografia : provincias, cantones y distritos para los desplegables en cascada
router.get('/geografia', ruta(async () => {
    const r = await ejecutarSP('sp_Geografia_Listar');
    return { provincias: r.recordsets[0], cantones: r.recordsets[1], distritos: r.recordsets[2] };
}));

module.exports = router;