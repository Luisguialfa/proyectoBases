// Envuelve una ruta: responde { ok:true, data } o { ok:false, codigo, mensaje }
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

// Los valores de la URL llegan como texto: se convierten o quedan en NULL
const texto = (v) => (v === undefined || v === null || v === '' ? null : String(v));
const numero = (v) => {
    if (v === undefined || v === null || v === '') return null;
    const n = Number(v);
    return Number.isNaN(n) ? null : n;
};

module.exports = { ruta, texto, numero };