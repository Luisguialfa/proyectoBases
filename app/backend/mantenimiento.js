const express = require('express');
const { ejecutarSP, sql } = require('./db');
const { autenticar, soloAdmin } = require('./middleware');
const { ruta, texto, numero } = require('./util');

const router = express.Router();
router.use(autenticar, soloAdmin);

const soloActivos = (req) => (req.query.soloActivos === '1' ? 1 : 0);

// Los campos de fecha llegan como "2026-12-05T10:00"; se completan los segundos
const fechaSQL = (v) => {
    const s = texto(v);
    return s && s.length === 16 ? s + ':00' : s;
};

// ------------------------------------------------------------------
// MARCAS y CATEGORÍAS (misma estructura, se generan con una función)
// El nombre del SP lo fija este código, nunca viene del navegador.
// ------------------------------------------------------------------
function catalogoSimple(nombreRuta, S) {
    router.get('/' + nombreRuta, ruta(async (req) => {
        const r = await ejecutarSP(`sp_${S}_Listar`, { texto: texto(req.query.texto), soloActivos: soloActivos(req) });
        return r.recordset.map((f) => ({
            id: f['id' + S], nombre: f['nombre' + S], descripcion: f['descripcion' + S], activo: f.activo,
        }));
    }));

    router.post('/' + nombreRuta, ruta(async (req) => {
        const r = await ejecutarSP(
            `sp_${S}_Insertar`,
            {
                ['nombre' + S]: texto(req.body.nombre),
                ['descripcion' + S]: texto(req.body.descripcion),
                idUsuario: req.usuario.idUsuario,
            },
            { ['id' + S]: sql.Int }
        );
        return { id: r.output['id' + S] };
    }));

    router.put('/' + nombreRuta + '/:id', ruta(async (req) => {
        await ejecutarSP(`sp_${S}_Actualizar`, {
            ['id' + S]: numero(req.params.id),
            ['nombre' + S]: texto(req.body.nombre),
            ['descripcion' + S]: texto(req.body.descripcion),
            idUsuario: req.usuario.idUsuario,
        });
        return { actualizado: true };
    }));

    // Borrado lógico: activar o desactivar
    router.post('/' + nombreRuta + '/:id/estado', ruta(async (req) => {
        await ejecutarSP(req.body.activo ? `sp_${S}_Activar` : `sp_${S}_Desactivar`, {
            ['id' + S]: numero(req.params.id),
            idUsuario: req.usuario.idUsuario,
        });
        return { actualizado: true };
    }));
}

catalogoSimple('marcas', 'Marca');
catalogoSimple('categorias', 'Categoria');

// ------------------------------------------------------------------
// PRODUCTOS
// ------------------------------------------------------------------
function paramsProducto(b) {
    return {
        idMarca: numero(b.idMarca),
        idCategoria: numero(b.idCategoria),
        sku: texto(b.sku),
        nombreProducto: texto(b.nombreProducto),
        descripcionProducto: texto(b.descripcionProducto),
        precioProducto: numero(b.precioProducto),
        costoProducto: numero(b.costoProducto),
        stockMinimo: numero(b.stockMinimo) ?? 0,
        urlImagenPrincipal: texto(b.urlImagenPrincipal),
    };
}

router.get('/productos', ruta(async (req) => {
    const r = await ejecutarSP('sp_Producto_Listar', { texto: texto(req.query.texto), soloActivos: soloActivos(req) });
    return r.recordset;
}));

router.post('/productos', ruta(async (req) => {
    const r = await ejecutarSP(
        'sp_Producto_Insertar',
        {
            ...paramsProducto(req.body),
            cantidadInicial: numero(req.body.cantidadInicial) ?? 0,
            idUsuario: req.usuario.idUsuario,
        },
        { idProducto: sql.Int }
    );
    return { idProducto: r.output.idProducto };
}));

router.put('/productos/:id', ruta(async (req) => {
    await ejecutarSP('sp_Producto_Actualizar', {
        idProducto: numero(req.params.id),
        ...paramsProducto(req.body),
        idUsuario: req.usuario.idUsuario,
    });
    return { actualizado: true };
}));

router.post('/productos/:id/estado', ruta(async (req) => {
    await ejecutarSP(req.body.activo ? 'sp_Producto_Activar' : 'sp_Producto_Desactivar', {
        idProducto: numero(req.params.id),
        idUsuario: req.usuario.idUsuario,
    });
    return { actualizado: true };
}));

// ------------------------------------------------------------------
// CLIENTES (el alta la hace el registro; aquí se editan y desactivan)
// ------------------------------------------------------------------
router.get('/clientes', ruta(async (req) => {
    const r = await ejecutarSP('sp_Cliente_Listar', { texto: texto(req.query.texto), soloActivos: soloActivos(req) });
    return r.recordset;
}));

router.put('/clientes/:id', ruta(async (req) => {
    const b = req.body;
    await ejecutarSP('sp_Cliente_Actualizar', {
        idCliente: numero(req.params.id),
        nombreCliente: texto(b.nombreCliente),
        apellidoCliente: texto(b.apellidoCliente),
        correoCliente: texto(b.correoCliente),
        telefonoCliente: texto(b.telefonoCliente),
        idUsuario: req.usuario.idUsuario,
    });
    return { actualizado: true };
}));

router.post('/clientes/:id/desactivar', ruta(async (req) => {
    await ejecutarSP('sp_Cliente_Desactivar', { idCliente: numero(req.params.id), idUsuario: req.usuario.idUsuario });
    return { desactivado: true };
}));

// ------------------------------------------------------------------
// PROMOCIONES
// ------------------------------------------------------------------
function paramsPromocion(b) {
    return {
        nombrePromocion: texto(b.nombrePromocion),
        descripcionPromocion: texto(b.descripcionPromocion),
        tipoDescuento: texto(b.tipoDescuento),
        valorDescuento: numero(b.valorDescuento),
        fechaInicio: fechaSQL(b.fechaInicio),
        fechaFin: fechaSQL(b.fechaFin),
        activa: b.activa === false ? 0 : 1,
    };
}

router.get('/promociones', ruta(async (req) => {
    const r = await ejecutarSP('sp_Promocion_Listar', {
        texto: texto(req.query.texto),
        idProducto: numero(req.query.idProducto),
        soloVigentes: req.query.soloVigentes === '1' ? 1 : 0,
    });
    return r.recordset;
}));

router.post('/promociones', ruta(async (req) => {
    const r = await ejecutarSP(
        'sp_Promocion_Insertar',
        { ...paramsPromocion(req.body), idUsuario: req.usuario.idUsuario },
        { idPromocion: sql.Int }
    );
    return { idPromocion: r.output.idPromocion };
}));

router.put('/promociones/:id', ruta(async (req) => {
    await ejecutarSP('sp_Promocion_Actualizar', {
        idPromocion: numero(req.params.id),
        ...paramsPromocion(req.body),
        idUsuario: req.usuario.idUsuario,
    });
    return { actualizado: true };
}));

router.post('/promociones/:id/productos', ruta(async (req) => {
    await ejecutarSP('sp_Promocion_AsignarProducto', {
        idPromocion: numero(req.params.id),
        idProducto: numero(req.body.idProducto),
        idUsuario: req.usuario.idUsuario,
    });
    return { asignado: true };
}));

module.exports = router;