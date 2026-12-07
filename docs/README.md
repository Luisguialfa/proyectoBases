# Tienda Deportiva – Proyecto II de Bases de Datos

Sistema de comercio electrónico para una tienda deportiva, construido sobre **Microsoft SQL Server**. Toda la lógica de negocio vive en la base de datos (restricciones, procedimientos almacenados, vistas y triggers); la aplicación web solo consume procedimientos almacenados.

## Integrantes

| Persona | Integrante | Responsabilidad |
| --- | --- | --- |
| 1 | Luis Guillermo Alfaro Chacón | Modelo de datos, esquema y restricciones, índices, seguridad (`app_tienda`), reporte R8, integración de scripts y documentación |
| 2 | Federick Fernández Calderón| Datos de prueba y procedimientos de catálogos, clientes, direcciones, promociones y reseñas |
| 3 | Ian Valerio | Carrito, checkout, pedidos, estados, cancelación, inventario, triggers de auditoría y pruebas |
| 4 | Sebastián Méndez | Vistas, reportes R1–R7 y R9, página de reportes y exportaciones |
| 5 | Efram Matarrita Sanabria | API (Node.js + Express), aplicación web (React + Tailwind), usuarios y reporte R10 |

## Prerrequisitos

- **SQL Server 2019 o superior** (probado también en **Azure SQL Database**).
- **SQL Server Management Studio (SSMS)** para ejecutar los scripts.
- **Node.js LTS** y npm para la API y la web.
- Para conectarse con el usuario `app_tienda`, SQL Server debe estar en **modo de autenticación mixta** (SQL Server y Windows).

## Estructura del repositorio

```
sql/
  01_esquema.sql          Base de datos, tablas, restricciones, índices y usuario app_tienda
  02_datos.sql            Datos de prueba (catálogos, 50 productos, 21 usuarios, 37 pedidos…)
  03_procedimientos.sql   Procedimientos almacenados (catálogos, usuarios, compra e inventario)
  04_vistas.sql           Vistas de lectura (catálogo, existencias bajas, ventas, resumen)
  05_triggers.sql         Triggers de auditoría de precios y de estados de pedido
  06_reportes.sql         Reportes R1–R9 como procedimientos almacenados
  07_pruebas.sql          Casos de prueba obligatorios con resultado esperado y obtenido
  dev/                    Archivos de desarrollo por integrante (respaldo; ya unidos en 03)
app/
  backend/                API REST (Node.js + Express + mssql)
  frontend/               Aplicación web (React + Vite + Tailwind)
docs/
  README.md               Este documento
  Proyecto_II_TiendaDeportiva_Documentacion.pdf   Documentación del proyecto
  diagramaActualizado.png Diagrama entidad-relación vigente
  evidencia*Indices.png   Capturas de la evidencia de índices (planes de ejecución)
```

## Instalación de la base de datos

Ejecutar los scripts **en este orden**, cada uno completo (F5 en SSMS), sobre un servidor sin la base `tiendaDeportiva`:

1. `sql/01_esquema.sql`
2. `sql/02_datos.sql`
3. `sql/03_procedimientos.sql`
4. `sql/04_vistas.sql`
5. `sql/05_triggers.sql`
6. `sql/06_reportes.sql`
7. `sql/07_pruebas.sql`

Cada script empieza con `USE tiendaDeportiva;` y usa `CREATE OR ALTER`, así que del 03 al 06 se pueden volver a ejecutar sin borrar nada. El 01 y el 02 sí requieren una base vacía.

Para reinstalar desde cero:

```sql
USE master;
DROP DATABASE IF EXISTS tiendaDeportiva;
```

### Si se usa Azure SQL Database

- Crear la base `tiendaDeportiva` desde el portal (o desde `master`) y conectarse **directamente a ella**; omitir las líneas `CREATE DATABASE` y `USE` del inicio de `01_esquema.sql`, porque Azure no permite cambiar de base con `USE`.
- El usuario `app_tienda` debe crearlo el **administrador del servidor** (una cuenta sin permisos de administración recibe el error 15247). El script detecta Azure y crea un usuario contenido.

### Usuario de mínimo privilegio

`01_esquema.sql` crea el usuario `app_tienda`, que **solo puede ejecutar procedimientos almacenados** (`GRANT EXECUTE ON SCHEMA::dbo`): no puede leer ni modificar tablas directamente. La contraseña del script (`CambiarEstaClave_2026!`) es solo de ejemplo y **debe cambiarse** en cada instalación; la real va únicamente en `app/backend/.env`, que no se sube al repositorio.

Comprobación:

```sql
EXECUTE AS USER = 'app_tienda';
SELECT * FROM PRODUCTO;                       -- error: permiso denegado
EXEC sp_Reporte_R8_ClientesSinCompras;        -- funciona
REVERT;
```

### Verificación después de instalar

- **`02_datos.sql`** termina con consultas de control:
  - A) conciliación de inventario (stock actual = suma de movimientos): **0 filas**.
  - B) conteos mínimos que pide la especificación (cada `cantidad` ≥ `minimo`).
  - C) toda reseña corresponde a una compra entregada: **0 filas**.
  - D) el total de cada pedido cuadra con sus líneas: **0 filas**.
- **`07_pruebas.sql`** imprime al final un resumen con **OK / FALLO** por cada verificación.

## Índices

Además de los índices que crean las PK y los UNIQUE, `01_esquema.sql` crea 4 índices no agrupados para las búsquedas más frecuentes que no van por la llave primaria:

| Índice | Columnas | Para qué consultas |
| --- | --- | --- |
| `IX_PEDIDO_idCliente_fechaPedido` | `PEDIDO(idCliente, fechaPedido)` + `INCLUDE (totalPedido, idEstadoPedido)` | "Mis pedidos", R8 y R10: pedidos de un cliente ordenados por fecha |
| `IX_DETALLE_PEDIDO_idProducto` | `DETALLE_PEDIDO(idProducto)` + `INCLUDE (idPedido, cantidad, subtotal, costoUnitario)` | R5 y R7: ventas, ingresos y costos por producto |
| `IX_PRODUCTO_idCategoria_idMarca` | `PRODUCTO(idCategoria, idMarca)` + `INCLUDE (nombreProducto, precioProducto, activo)` | Catálogo filtrado por categoría y marca |
| `IX_PEDIDO_idEstadoPedido_fechaPedido` | `PEDIDO(idEstadoPedido, fechaPedido)` + `INCLUDE (idCliente, totalPedido)` | Gestión de pedidos por estado (administración y R10) |

Las columnas de `INCLUDE` hacen que el índice sea **cubridor**: la consulta obtiene todo del índice sin volver a la tabla. La evidencia (planes de ejecución con *Index Seek* frente a *Scan*) está en [`docs/`](./). Con pocos datos la diferencia de lecturas es pequeña; lo relevante es que el plan cambia de *Scan* a *Seek*.

## Reportes

Todos son procedimientos almacenados. R1–R9 están en `06_reportes.sql`; R10 en `03_procedimientos.sql`. Ningún reporte cuenta los pedidos cancelados.

| Reporte | Procedimiento | Parámetros | Qué muestra |
| --- | --- | --- | --- |
| R1 | `sp_Reporte_R1_TopClientes` | `@anio` (NULL = todos) | Los 5 clientes que más han gastado |
| R2 | `sp_Reporte_R2_ClienteCategoria` | `@anio` (NULL = año actual) | Matriz cliente × categoría (PIVOT) |
| R3 | `sp_Reporte_R3_VentasMarcaMes` | `@anio` (NULL = año actual) | Ventas por marca y mes, incluidos los meses sin ventas |
| R4 | `sp_Reporte_R4_EvolucionMensual` | `@anio` (NULL = año actual) | Evolución de las ventas mes a mes |
| R5 | `sp_Reporte_R5_MasVendidos` | `@top` (10 por defecto) | Más vendidos por unidades y por ingresos (dos resultados) |
| R6 | `sp_Reporte_R6_InventarioCritico` | `@fechaCorte` (NULL = hoy) | Productos bajo el mínimo y cuánto pedir |
| R7 | `sp_Reporte_R7_Rentabilidad` | `@agrupar` = `'PRODUCTO'` o `'CATEGORIA'` | Ganancia con el costo histórico de cada venta |
| R8 | `sp_Reporte_R8_ClientesSinCompras` | `@fechaInicio`, `@fechaFin` (NULL = nunca han comprado) | Clientes activos sin compras en el rango (`NOT EXISTS`) |
| R9 | `sp_Reporte_R9_MesContraMes` | `@anio` (NULL = año actual) | Ventas de cada mes contra el mes anterior |
| R10 | `sp_Reporte_R10_ResumenPedidos` | `@idCliente`, `@idEstado`, `@fechaInicio`, `@fechaFin` (opcionales) | Resumen de pedidos con filtros |

## Códigos de error

Los procedimientos validan los datos y lanzan `THROW` con un mensaje en español que la web muestra tal cual. Cada integrante tiene su rango:

| Rango | Módulo |
| --- | --- |
| 50100 – 50199 | Catálogos, clientes, direcciones, promociones y reseñas (Persona 2) |
| 50200 – 50399 | Carrito, checkout, pedidos e inventario (Persona 3) |
| 50400 – 50499 | Reportes R1–R9 (Personas 4 y 1) |
| 50500 – 50599 | Usuarios, login y R10 (Persona 5) |

## Instalación y ejecución de la aplicación

Detalles en [`app/README.md`](../app/README.md). Resumen:

1. **API**
   ```bash
   cd app/backend
   npm install
   ```
   Copiar `.env.example` a `.env` y completar servidor, base, usuario `app_tienda`, su contraseña y `JWT_SECRET`. Luego:
   ```bash
   node server.js        # http://localhost:3000
   ```
2. **Web**
   ```bash
   cd app/frontend
   npm install
   npm run dev           # http://localhost:5173 (reenvía /api hacia la API)
   ```

## Usuarios de demostración

Todos con la contraseña **`Demo123!`** (en la base solo se guarda su hash bcrypt).

| Rol | Usuario |
| --- | --- |
| Administrador | `admin` |
| Cliente | `ana.mora` (y los demás clientes de `02_datos.sql`, por ejemplo `luis.solano`, `maria.jimenez`) |

## Pruebas

`sql/07_pruebas.sql` reproduce los casos obligatorios de la especificación: compra exitosa, compra sin stock con ROLLBACK, pedido con un producto sin stock, cancelación sin reintegro duplicado, transición de estado inválida, precio histórico, valores duplicados, auditoría multi-fila, verificación de reportes y compra concurrente sin sobreventa.

- Ejecutarlo **completo en una sola ventana** de SSMS después de los scripts 01–06.
- La prueba de concurrencia (10B) requiere abrir dos ventanas adicionales de SSMS; las instrucciones están en el propio script. Hasta que se ejecuten, aparece como PENDIENTE en el resumen.
- Es re-ejecutable: todos sus datos llevan el prefijo QA (SKU `QA-...`, correos `qa.%@test.local`, usuarios `qa_...`) y la sección 0.1 borra los de ejecuciones anteriores. No toca los datos de demostración; solo agrega los datos de referencia mínimos que falten (sección 0.2).
- Los errores esperados se capturan con `TRY/CATCH`, así que el script no se detiene en ellos.

Comprobaciones de los datos al final de `02_datos.sql`: ver [Verificación después de instalar](#verificación-después-de-instalar).

## Reglas principales del diseño

- Estados separados por entidad: `ESTADO_CARRITO`, `ESTADO_PEDIDO`, `ESTADO_PAGO`, `ESTADO_ENVIO`; cada uno empieza en 1. Pedido: 1 Pendiente, 2 Confirmado, 3 En preparación, 4 Enviado, 5 Entregado, 6 Cancelado.
- Transiciones válidas de pedido en `TRANSICION_ESTADO`: 1→2, 1→6, 2→3, 2→6, 3→4, 3→6, 4→5.
- El stock nunca es negativo (`CHECK`) y cada cambio queda registrado en `MOVIMIENTO_INVENTARIO`.
- Los pedidos guardan precio, costo y descuento históricos; los pedidos cancelados no cuentan como ventas.
- Borrado lógico (`activo`) en las entidades con historial.
- Toda lectura y escritura de la aplicación pasa por procedimientos almacenados. La API no tiene `SELECT`, `INSERT` ni `UPDATE`, y el nombre del procedimiento nunca viene del navegador.
- Las contraseñas se guardan solo como hash bcrypt (`USUARIO.passwordHash`); la API compara el hash al iniciar sesión.
