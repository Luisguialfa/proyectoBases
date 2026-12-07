# Aplicación (API y web)

## Requisitos
- Node.js LTS y npm.
- Acceso a la base `tiendaDeportiva` en SQL Server (scripts 01 a 07 ejecutados).
- En Windows, si PowerShell bloquea `npm`, usar `npm.cmd`.

## Estructura
- `backend/`: API en Node.js + Express. Solo ejecuta procedimientos almacenados.
- `frontend/`: web en React + Tailwind (Vite).

## Instalación
1. API:
   - `cd app/backend`
   - `npm install`
   - Copiar `.env.example` a `.env` y completar los datos de conexión y `JWT_SECRET`.
2. Web:
   - `cd app/frontend`
   - `npm install`

## Usuario de la base para la API
La API debe conectarse con un usuario de mínimo privilegio, que solo ejecute procedimientos:

    CREATE USER app_tienda WITH PASSWORD = '<clave-segura>';
    GRANT EXECUTE ON SCHEMA::dbo TO app_tienda;

## Ejecución
1. API: `cd app/backend` y `node server.js` (puerto 3000).
2. Web: `cd app/frontend` y `npm run dev` (puerto 5173). La web reenvía `/api` hacia la API.

## Usuarios de demostración
- Administrador: `admin` / `Demo123!`
- Cliente: `ana.mora` / `Demo123!`

## Notas de diseño
- La API no contiene sentencias SELECT, INSERT ni UPDATE: toda operación pasa por un procedimiento almacenado.
- La identidad del usuario y del cliente se toma del token de sesión, nunca de lo que envía el navegador.
- Los administradores acceden a `/admin`; los clientes, a carrito, pedidos y perfil.