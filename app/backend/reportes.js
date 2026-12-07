const express = require('express');
const { ejecutarSP } = require('./db');
const { autenticar, soloAdmin } = require('./middleware');
const { ruta, texto, numero } = require('./util');

const router = express.Router();
router.use(autenticar, soloAdmin);

// Catálogo de reportes: el id de la URL elige el procedimiento y los parámetros permitidos.
// El nombre del SP lo fija este archivo, nunca viene del navegador.
// COMPLETAR los nombres 'COMPLETAR_Rx' con los de 06_reportes.sql (Persona 4).
const REPORTES = {
    r1: { sp: 'sp_Reporte_R1_TopClientes', parametros: { anio: 'numero' } },
    r2: { sp: 'COMPLETAR_R2', parametros: { anio: 'numero' } },
    r3: { sp: 'COMPLETAR_R3', parametros: { anio: 'numero' } },
    r4: { sp: 'COMPLETAR_R4', parametros: { anio: 'numero' } },
    r5: { sp: 'COMPLETAR_R5', parametros: { top: 'numero' } },
    r6: { sp: 'COMPLETAR_R6', parametros: {} },
    r7: { sp: 'COMPLETAR_R7', parametros: { agrupar: 'texto' } },
    r8: { sp: 'sp_Reporte_R8_ClientesSinCompras', parametros: { fechaInicio: 'texto', fechaFin: 'texto' } },
    r9: { sp: 'COMPLETAR_R9', parametros: { anio: 'numero' } },
};

// GET /admin/reportes/r1?anio=2026   (devuelve la lista de resultados del procedimiento)
router.get('/reportes/:id', ruta(async (req) => {
    const definicion = REPORTES[req.params.id];
    if (!definicion) throw new Error('El reporte no existe.');

    const params = {};
    for (const [nombre, tipo] of Object.entries(definicion.parametros)) {
        params[nombre] = tipo === 'numero' ? numero(req.query[nombre]) : texto(req.query[nombre]);
    }

    const r = await ejecutarSP(definicion.sp, params);
    return r.recordsets; // lista de resultados; R5 trae dos (por unidades y por ingresos)
}));

module.exports = router;