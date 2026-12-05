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

    // Sesión vencida: se limpia y se envía al login (excepto al intentar iniciar sesión)
    if (respuesta.status === 401 && token && ruta !== '/auth/login') {
        localStorage.removeItem('token');
        localStorage.removeItem('usuario');
        window.location.href = '/login';
    }

    if (!json.ok) throw new Error(json.mensaje);
    return json.data;
}