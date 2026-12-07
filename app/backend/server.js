const express = require('express');
const cors = require('cors');

const app = express();
app.use(cors());
app.use(express.json());

app.get('/ping', (req, res) => {
    res.json({ ok: true, data: 'La API funciona' });
});

app.use('/auth', require('./auth'));
app.use('/mi', require('./cliente'));
app.use('/admin', require('./admin'));
app.use('/admin', require('./mantenimiento'));
app.use('/', require('./catalogo'));
app.use('/admin', require('./reportes'));

app.listen(3000, () => {
    console.log('API escuchando en http://localhost:3000');
});