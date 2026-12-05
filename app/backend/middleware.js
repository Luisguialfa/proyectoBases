const jwt = require('jsonwebtoken');

// Exige un token válido. Deja los datos del usuario en req.usuario
function autenticar(req, res, next) {
    const cabecera = req.headers.authorization || '';
    const token = cabecera.startsWith('Bearer ') ? cabecera.slice(7) : null;

    if (!token) {
        return res.status(401).json({ ok: false, codigo: 50511, mensaje: 'Debe iniciar sesión.' });
    }
    try {
        req.usuario = jwt.verify(token, process.env.JWT_SECRET);
        next();
    } catch (e) {
        res.status(401).json({ ok: false, codigo: 50512, mensaje: 'La sesión expiró. Inicie sesión de nuevo.' });
    }
}

// Solo administradores (rol 1). Se usa después de autenticar
function soloAdmin(req, res, next) {
    if (req.usuario.idRol !== 1) {
        return res.status(403).json({ ok: false, codigo: 50513, mensaje: 'No tiene permiso para esta acción.' });
    }
    next();
}

module.exports = { autenticar, soloAdmin };