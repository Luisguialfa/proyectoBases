const express = require('express');
const cors = require('cors');
const { ejecutarSP } = require('./db');

const app = express();
app.use(cors());
app.use(express.json());

app.get('/ping', (req, res) => {
    res.json({ ok: true, data: 'La API funciona' });
});

// RUTA TEMPORAL: solo para comprobar que la API llega a la base. Se borra después.
app.get('/db-test', async (req, res) => {
    try {
        const resultado = await ejecutarSP('sp_Reporte_R10_ResumenPedidos');
        res.json({ ok: true, data: resultado.recordset });
    } catch (e) {
        res.status(500).json({ ok: false, codigo: e.number || null, mensaje: e.message });
    }
});

app.use('/auth', require('./auth'));

app.listen(3000, () => {
    console.log('API escuchando en http://localhost:3000');
});