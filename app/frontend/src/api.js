const API_URL = '/api';

// Función única para hablar con la API. Devuelve "data" o lanza un Error con el mensaje.
export async function llamarAPI(ruta, opciones = {}) {
    const token = localStorage.getItem('token');

    const respuesta = await fetch(API_URL + ruta, {
        method: opciones.metodo || 'GET',
        headers: {
            'Content-Type': 'application/json',
            ...(token ? { Authorization: 'Bearer ' + token } : {}),
        },
        body: opciones.cuerpo ? JSON.stringify(opciones.cuerpo) : undefined,
    });

    const json = await respuesta.json();
    if (!json.ok) throw new Error(json.mensaje);
    return json.data;
}