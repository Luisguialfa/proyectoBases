/*
==========================================================================================
 04_vistas.sql  —  Vistas de tiendaDeportiva (Persona 4: vistas y reportes)

 Se ejecuta DESPUÉS de 01_esquema.sql y 02_datos.sql. Usa CREATE OR ALTER, así que se
 puede volver a correr cuantas veces haga falta.

 Contenido (en este orden):
   1. vw_ExistenciasBajas     -> productos activos por debajo de su stock mínimo
                                 (la usa sp_Inventario_BajoMinimo de la Persona 3)
   2. vw_CatalogoDisponible   -> catálogo de la tienda con precio final y oferta
                                 (la usará sp_Producto_Buscar de la Persona 2)
   3. vw_VentasDetalle        -> una fila por línea vendida (sin pedidos cancelados)
                                 base de los reportes de ventas
   4. vw_ResumenComercial     -> ventas, pedidos y ticket promedio por año y mes

 Reglas del equipo que se respetan aquí:
   * Pedido cancelado = idEstadoPedido 6. No cuenta como venta.
   * Promoción vigente = activa = 1 y la fecha actual entre fechaInicio y fechaFin.
     Si un producto tiene varias, se aplica SOLO la de mayor descuento (no se suman).
     PORCENTAJE = precio * valor / 100;  MONTO = monto fijo por unidad.
   * DETALLE_PEDIDO.subtotal ya trae el descuento restado y DETALLE_PEDIDO.costoUnitario
     es el costo del día de la compra; por eso las ventas se calculan con el detalle
     y no con los precios actuales de PRODUCTO.
==========================================================================================
*/
USE tiendaDeportiva;
GO

/* ==========================================================================================
   1. vw_ExistenciasBajas
   ¿Qué productos hay que reabastecer?
   - Une PRODUCTO con su INVENTARIO.
   - Solo productos activos (un producto descontinuado no se reabastece).
   - Condición: cantidadDisponible < stockMinimo. Estrictamente menor: si el producto
     está justo en el mínimo, todavía no se considera bajo.
   - unidadesFaltantes = cuánto falta para llegar al mínimo.
   - NO muestra costoProducto: sp_Inventario_BajoMinimo hace SELECT * de esta vista y
     el costo no debe llegar a la web.
   ========================================================================================== */
CREATE OR ALTER VIEW dbo.vw_ExistenciasBajas
AS
SELECT  p.idProducto,
        p.sku,
        p.nombreProducto,
        i.cantidadDisponible,
        p.stockMinimo,
        p.stockMinimo - i.cantidadDisponible AS unidadesFaltantes
FROM dbo.PRODUCTO AS p
INNER JOIN dbo.INVENTARIO AS i ON i.idProducto = p.idProducto
WHERE p.activo = 1
  AND i.cantidadDisponible < p.stockMinimo;
GO

/* ==========================================================================================
   2. vw_CatalogoDisponible
   Lo que ve el cliente en la tienda: una sola fila por producto.
   - Solo productos activos cuya marca y categoría también estén activas.
   - Sí incluye productos sin existencias (cantidadDisponible = 0): se muestran como
     agotados; la compra la bloquean los SP de la Persona 3.
   - Si un producto no tiene fila en INVENTARIO se toma como 0 unidades.
   - oferta (OUTER APPLY + TOP 1): de las promociones vigentes del producto, toma la de
     MAYOR descuento por unidad. Como devuelve como máximo una fila, el producto nunca
     se duplica aunque tenga varias promociones. Si no hay ninguna, viene NULL.
   - precioFinal = precio - descuento, nunca menor que 0. Sin promoción = precio normal.
   - enOferta = 1 si tiene promoción vigente, 0 si no.
   - imagen (OUTER APPLY + TOP 1): primero la marcada como principal; si no hay, la de
     menor idImagen. Si el producto no tiene imágenes, viene NULL.
   - calificacionPromedio: promedio de sus reseñas; NULL si no tiene ninguna.
   ========================================================================================== */
CREATE OR ALTER VIEW dbo.vw_CatalogoDisponible
AS
SELECT  p.idProducto,
        p.sku,
        p.nombreProducto,
        m.idMarca,
        m.nombreMarca,
        c.idCategoria,
        c.nombreCategoria,
        p.precioProducto,
        CAST(CASE WHEN oferta.descuento IS NULL             THEN p.precioProducto
                  WHEN p.precioProducto - oferta.descuento < 0 THEN 0
                  ELSE p.precioProducto - oferta.descuento
             END AS DECIMAL(12,2))                                   AS precioFinal,
        CAST(CASE WHEN oferta.descuento IS NULL THEN 0 ELSE 1 END AS BIT) AS enOferta,
        ISNULL(i.cantidadDisponible, 0)                              AS cantidadDisponible,
        r.calificacionPromedio,
        imagen.urlImagen                                             AS urlImagenPrincipal
FROM dbo.PRODUCTO AS p
INNER JOIN dbo.MARCA     AS m ON m.idMarca     = p.idMarca
INNER JOIN dbo.CATEGORIA AS c ON c.idCategoria = p.idCategoria
LEFT  JOIN dbo.INVENTARIO AS i ON i.idProducto = p.idProducto
-- Promedio de reseñas por producto (los que no tienen reseñas quedan en NULL)
LEFT JOIN (SELECT idProducto,
                  CAST(AVG(CAST(calificacion AS DECIMAL(4,2))) AS DECIMAL(3,2)) AS calificacionPromedio
             FROM dbo.RESENA
            GROUP BY idProducto) AS r ON r.idProducto = p.idProducto
-- La mejor promoción vigente (una sola)
OUTER APPLY (
    SELECT TOP (1)
           CASE WHEN pr.tipoDescuento = N'PORCENTAJE'
                THEN ROUND(p.precioProducto * pr.valorDescuento / 100, 2)
                ELSE pr.valorDescuento
           END AS descuento
    FROM dbo.PROMOCION_PRODUCTO AS pp
    INNER JOIN dbo.PROMOCION    AS pr ON pr.idPromocion = pp.idPromocion
    WHERE pp.idProducto = p.idProducto
      AND pr.activa = 1
      AND SYSDATETIME() BETWEEN pr.fechaInicio AND pr.fechaFin
    ORDER BY descuento DESC, pr.idPromocion      -- empate: la promoción más antigua
) AS oferta
-- La imagen principal, o la primera que se subió
OUTER APPLY (
    SELECT TOP (1) img.urlImagen
    FROM dbo.IMAGEN_PRODUCTO AS img
    WHERE img.idProducto = p.idProducto
    ORDER BY img.esPrincipal DESC, img.idImagen
) AS imagen
WHERE p.activo = 1
  AND m.activo = 1
  AND c.activo = 1;
GO

/* ==========================================================================================
   3. vw_VentasDetalle
   Base de los reportes de ventas: una fila por cada línea de DETALLE_PEDIDO.
   - Excluye los pedidos cancelados (idEstadoPedido = 6): ese dinero no entró.
   - NO filtra productos ni clientes inactivos: lo que se vendió en el pasado se vendió,
     aunque hoy el producto esté descontinuado o el cliente desactivado.
   - Usa precio y costo guardados en el detalle (los del día de la compra), no los de hoy.
   - ingreso  = subtotal de la línea (cantidad * precio - descuento). Sin envío.
   - costo    = cantidad * costoUnitario.
   - utilidad = ingreso - costo.
   ========================================================================================== */
CREATE OR ALTER VIEW dbo.vw_VentasDetalle
AS
SELECT  pe.idPedido,
        pe.fechaPedido,
        cl.idCliente,
        cl.nombreCliente + N' ' + cl.apellidoCliente      AS nombreCliente,
        pr.idProducto,
        pr.sku,
        pr.nombreProducto,
        m.idMarca,
        m.nombreMarca,
        c.idCategoria,
        c.nombreCategoria,
        d.cantidad,
        d.precioUnitario,
        d.descuento,
        d.subtotal                                         AS ingreso,
        CAST(d.cantidad * d.costoUnitario AS DECIMAL(12,2)) AS costo,
        CAST(d.subtotal - d.cantidad * d.costoUnitario AS DECIMAL(12,2)) AS utilidad
FROM dbo.DETALLE_PEDIDO AS d
INNER JOIN dbo.PEDIDO    AS pe ON pe.idPedido    = d.idPedido
INNER JOIN dbo.CLIENTE   AS cl ON cl.idCliente   = pe.idCliente
INNER JOIN dbo.PRODUCTO  AS pr ON pr.idProducto  = d.idProducto
INNER JOIN dbo.MARCA     AS m  ON m.idMarca      = pr.idMarca
INNER JOIN dbo.CATEGORIA AS c  ON c.idCategoria  = pr.idCategoria
WHERE pe.idEstadoPedido <> 6;
GO

/* ==========================================================================================
   4. vw_ResumenComercial
   Resumen mensual del negocio, calculado a partir de vw_VentasDetalle (así hereda la
   regla de no contar cancelados).
   - ventas          = suma de los ingresos de las líneas (sin costo de envío).
   - cantidadPedidos = pedidos distintos del mes (COUNT DISTINCT, porque un pedido
                       tiene varias líneas).
   - ticketPromedio  = ventas / cantidadPedidos: cuánto gasta en promedio cada pedido.
   Las vistas no llevan ORDER BY: para verlas en orden use ORDER BY anio, mes.
   ========================================================================================== */
CREATE OR ALTER VIEW dbo.vw_ResumenComercial
AS
SELECT  YEAR(v.fechaPedido)                AS anio,
        MONTH(v.fechaPedido)               AS mes,
        SUM(v.ingreso)                     AS ventas,
        COUNT(DISTINCT v.idPedido)         AS cantidadPedidos,
        CAST(SUM(v.ingreso) / COUNT(DISTINCT v.idPedido) AS DECIMAL(12,2)) AS ticketPromedio
FROM dbo.vw_VentasDetalle AS v
GROUP BY YEAR(v.fechaPedido), MONTH(v.fechaPedido);
GO

/* ==========================================================================================
   VERIFICACIONES (con los datos de 02_datos.sql)
   ========================================================================================== */

-- V1) Los pedidos cancelados 8, 22 y 34 NO deben aparecer en ventas. Esperado: 0 filas.
SELECT DISTINCT idPedido AS pedidoCanceladoQueNoDebeSalir
FROM dbo.vw_VentasDetalle
WHERE idPedido IN (8, 22, 34);

-- V2) Existencias bajas: deben salir 12, 23 y 41; NO debe salir el 30 (está justo en el mínimo).
SELECT * FROM dbo.vw_ExistenciasBajas ORDER BY idProducto;

SELECT idProducto,
       CASE WHEN idProducto IN (SELECT idProducto FROM dbo.vw_ExistenciasBajas)
            THEN 'SALE' ELSE 'NO SALE' END AS enExistenciasBajas,
       CASE WHEN idProducto = 30 THEN 'NO SALE' ELSE 'SALE' END AS esperado
FROM (VALUES (12), (23), (30), (41)) AS casos(idProducto);

-- V3) Producto 11: está en dos promociones (12 % y 25 %). Debe salir UNA sola vez y con la
--     mayor de las que estén vigentes HOY. (Black Friday 25 % vence el 30-nov-2026; después
--     de esa fecha lo correcto es que salga con el 12 %.)
SELECT COUNT(*) AS vecesQueSaleElProducto11 FROM dbo.vw_CatalogoDisponible WHERE idProducto = 11;

SELECT idProducto, nombreProducto, precioProducto, precioFinal, enOferta,
       CAST(100 * (precioProducto - precioFinal) / precioProducto AS DECIMAL(5,2)) AS porcentajeAplicado
FROM dbo.vw_CatalogoDisponible
WHERE idProducto = 11;

SELECT pr.idPromocion, pr.nombrePromocion, pr.valorDescuento, pr.fechaInicio, pr.fechaFin,
       CASE WHEN pr.activa = 1 AND SYSDATETIME() BETWEEN pr.fechaInicio AND pr.fechaFin
            THEN 'VIGENTE' ELSE 'NO VIGENTE' END AS hoy
FROM dbo.PROMOCION_PRODUCTO pp
JOIN dbo.PROMOCION pr ON pr.idPromocion = pp.idPromocion
WHERE pp.idProducto = 11;

-- V4) Ningún producto se repite en el catálogo. Esperado: 0 filas.
SELECT idProducto, COUNT(*) AS veces
FROM dbo.vw_CatalogoDisponible
GROUP BY idProducto
HAVING COUNT(*) > 1;

-- V5) Resumen comercial por mes.
SELECT * FROM dbo.vw_ResumenComercial ORDER BY anio, mes;
GO
