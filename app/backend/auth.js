const express = require('express');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const { ejecutarSP, sql } = require('./db');
const { autenticar } = require('./middleware');

const router = express.Router();

// Responde con el formato de la guía: { ok:false, codigo, mensaje }
function responderError(res, e, estado = 400) {
    console.error('Error:', e.number || '', e.message);
    res.status(estado).json({ ok: false, codigo: e.number || null, mensaje: e.message });
}

// POST /auth/registro
router.post('/registro', async (req, res) => {
    try {
        const { nombreCliente, apellidoCliente, correoCliente, telefonoCliente, nombreUsuario, password } = req.body;

        if (!password || password.length < 6) {
            return res.status(400).json({ ok: false, codigo: 50509, mensaje: 'La contraseña debe tener al menos 6 caracteres.' });
        }

        const passwordHash = await bcrypt.hash(password, 10);

        const r = await ejecutarSP(
            'sp_Usuario_Registrar',
            {
                nombreCliente: nombreCliente || null,
                apellidoCliente: apellidoCliente || null,
                correoCliente: correoCliente || null,
                telefonoCliente: telefonoCliente || null,
                nombreUsuario: nombreUsuario || null,
                passwordHash,
            },
            { idUsuario: sql.Int, idCliente: sql.Int }
        );

        res.json({ ok: true, data: { idUsuario: r.output.idUsuario, idCliente: r.output.idCliente } });
    } catch (e) {
        responderError(res, e);
    }
});

// POST /auth/login
router.post('/login', async (req, res) => {
    try {
        const { nombreUsuario, password } = req.body;

        const r = await ejecutarSP('sp_Usuario_ObtenerParaLogin', { nombreUsuario: nombreUsuario || null });
        const usuario = r.recordset[0];

        const correcta = usuario && (await bcrypt.compare(password || '', usuario.passwordHash));
        if (!correcta) {
            return res.status(401).json({ ok: false, codigo: 50510, mensaje: 'Usuario o contraseña incorrectos.' });
        }

        const token = jwt.sign(
            { idUsuario: usuario.idUsuario, idCliente: usuario.idCliente, idRol: usuario.idRol },
            process.env.JWT_SECRET,
            { expiresIn: '8h' }
        );

        res.json({
            ok: true,
            data: {
                token,
                usuario: { idUsuario: usuario.idUsuario, idCliente: usuario.idCliente, idRol: usuario.idRol, nombreUsuario: usuario.nombreUsuario },
            },
        });
    } catch (e) {
        responderError(res, e);
    }
});

// GET /auth/yo : devuelve los datos del token (sirve para probar la sesión)
router.get('/yo', autenticar, (req, res) => {
    res.json({ ok: true, data: req.usuario });
});

module.exports = router;