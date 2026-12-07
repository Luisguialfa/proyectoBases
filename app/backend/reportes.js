const express = require('express');
const { ejecutarSP } = require('./db');
const { autenticar, soloAdmin } = require('./middleware');
const { ruta, texto, numero } = require('./util');

const router = express.Router();
router.use(autenticar, soloAdmin);

// Catálogo de reportes: el id de la URL elige el procedimiento y los parámetros permitidos.
// El nombre del SP lo fija este archivo, nunca viene del navegador.
// R1-R7 y R9: 06_reportes.sql (Persona 4). Todos devuelven UN solo resultado.
const REPORTES = {
    r1: { sp: 'sp_Reporte_R1_TopClientes', parametros: { anio: 'numero' } },
    r2: { sp: 'sp_Reporte_R2_ClienteCategoria', parametros: { anio: 'numero' } },
    r3: { sp: 'sp_Reporte_R3_VentasMarcaMes', parametros: { anio: 'numero' } },
    r4: { sp: 'sp_Reporte_R4_EvolucionMensual', parametros: { anio: 'numero' } },
    r5: { sp: 'sp_Reporte_R5_MasVendidos', parametros: { top: 'numero' } },
    r6: { sp: 'sp_Reporte_R6_InventarioCritico', parametros: { fechaCorte: 'texto' } },
    r7: { sp: 'sp_Reporte_R7_Rentabilidad', parametros: { agrupar: 'texto' } },
    r8: { sp: 'sp_Reporte_R8_ClientesSinCompras', parametros: { fechaInicio: 'texto', fechaFin: 'texto' } },
    r9: { sp: 'sp_Reporte_R9_MesContraMes', parametros: { anio: 'numero' } },
};

// GET /admin/reportes/r1?anio=2026   (devuelve las filas del reporte)
// Un parámetro que no llega va como NULL y el SP usa su valor por omisión
// (año actual, top 10, 'PRODUCTO', fecha de hoy). Si el SP lanza un error
// (50401-50404), ruta() lo devuelve tal cual: { ok:false, codigo, mensaje }.
router.get('/reportes/:id', ruta(async (req) => {
    const definicion = REPORTES[req.params.id];
    if (!definicion) throw new Error('El reporte no existe.');

    const params = {};
    for (const [nombre, tipo] of Object.entries(definicion.parametros)) {
        const valor = tipo === 'numero' ? numero(req.query[nombre]) : texto(req.query[nombre]);
        // Solo se envían los parámetros que llegaron: si se mandara NULL de forma
        // explícita, el SP no aplicaría su valor por omisión (p. ej. @top = 10).
        if (valor !== null) params[nombre] = valor;
    }

    const r = await ejecutarSP(definicion.sp, params);
    return r.recordset;
}));

module.exports = router;