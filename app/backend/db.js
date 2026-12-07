require('dotenv').config();
const sql = require('mssql');

const config = {
    server: process.env.DB_SERVER,
    database: process.env.DB_NAME,
    user: process.env.DB_USER,
    password: process.env.DB_PASSWORD,
    options: {
        encrypt: true,
        trustServerCertificate: process.env.DB_TRUST_CERT === 'true',
    },
};

let poolPromise = null;

function obtenerPool() {
    if (!poolPromise) {
        poolPromise = new sql.ConnectionPool(config).connect().catch((err) => {
            poolPromise = null;
            throw err;
        });
    }
    return poolPromise;
}

// Única función que habla con la base: ejecuta un procedimiento almacenado.
// parametros: valores de entrada, por ejemplo { texto: 'tenis' }
// salidas: parámetros OUTPUT, por ejemplo { idUsuario: sql.Int }
async function ejecutarSP(nombreSP, parametros = {}, salidas = {}) {
    const pool = await obtenerPool();
    const req = pool.request();
    for (const [nombre, valor] of Object.entries(parametros)) req.input(nombre, valor);
    for (const [nombre, tipo] of Object.entries(salidas)) req.output(nombre, tipo);
    return req.execute(nombreSP);
}

module.exports = { ejecutarSP, sql };