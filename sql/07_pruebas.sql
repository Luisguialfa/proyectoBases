/* =============================================================================
   Archivo : sql/07_pruebas.sql
   Proyecto: tiendaDeportiva (SQL Server)
   Objetivo: probar y demostrar compra, stock, estados, cancelación y triggers.

   REQUISITOS PREVIOS (ya cargados en la base):
     - Tablas (script de creación), SP de catálogos (Persona 2),
       03_p3_compra.sql (SP del módulo de compra), 04_vistas.sql, 05_triggers.sql.

   CÓMO EJECUTARLO
     - Ejecutar el script COMPLETO en UNA sola ventana de SSMS (usa tablas
       temporales de sesión: #Resultados, #QA).
     - Es re-ejecutable: la sección 0.1 borra los datos QA anteriores.
     - Todos los datos de prueba llevan el prefijo QA (SKU 'QA-...', correos
       'qa.%@test.local', usuarios 'qa_...'). No toca datos que no sean QA, salvo
       insertar los datos de referencia mínimos que falten (sección 0.2).
     - La PRUEBA 10B (concurrencia) requiere abrir 2 ventanas adicionales de SSMS.
     - Al final se imprime un resumen con OK / FALLO por verificación (PENDIENTE
       solo en la 10B, hasta que se ejecuten las dos sesiones).

   OBJETOS DE 04_vistas.sql (Persona 4) QUE ESTE SCRIPT PRUEBA:
     vw_CatalogoDisponible (PRUEBA 1), vw_VentasDetalle y vw_ResumenComercial
     (PRUEBA 9) y vw_ExistenciasBajas, a través de sp_Inventario_BajoMinimo
     (PRUEBA 9B). 04_vistas.sql no trae una vista de conciliación de inventario:
     la sección CONC usa una consulta directa (ver su nota).

   NOTAS
     - Los errores esperados se capturan con TRY/CATCH; el script no se detiene.
     - Por qué la compra sin stock se prueba "bajando el stock después de llenar
       el carrito": sp_Carrito_AgregarProducto ya valida stock al agregar, así que
       la única forma de llegar a sp_Pedido_Confirmar sin stock es que el stock
       baje entre el carrito y el pago (otra compra o una merma). Eso es justo
       lo que protege sp_Pedido_Confirmar.
     - El error de stock insuficiente de este módulo es 50205 (50201 es
       "parámetro obligatorio nulo").
   ============================================================================= */

USE tiendaDeportiva;
GO
SET NOCOUNT ON;
GO

/* =============================================================================
   SECCIÓN 0. PREPARACIÓN
   ============================================================================= */

-- 0.0 Estructuras auxiliares de la sesión de pruebas -------------------------
IF OBJECT_ID('tempdb..#Resultados') IS NOT NULL DROP TABLE #Resultados;
CREATE TABLE #Resultados (
    id           INT IDENTITY(1,1) PRIMARY KEY,
    prueba       NVARCHAR(10)  NOT NULL,
    verificacion NVARCHAR(200) NOT NULL,
    resultado    NVARCHAR(12)  NOT NULL,      -- OK / FALLO / PENDIENTE
    detalle      NVARCHAR(500) NULL
);

IF OBJECT_ID('tempdb..#QA') IS NOT NULL DROP TABLE #QA;
CREATE TABLE #QA (clave NVARCHAR(40) NOT NULL PRIMARY KEY, valor INT NOT NULL);   -- ids compartidos entre bloques
GO

-- "Huella" de tablas clave: sirve para demostrar que un ROLLBACK no dejó nada
IF OBJECT_ID('tempdb..#Huella') IS NOT NULL DROP PROCEDURE #Huella;
GO
CREATE PROCEDURE #Huella @huella NVARCHAR(300) OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @huella = CONCAT(
        (SELECT COUNT(*) FROM dbo.PEDIDO),                    N'|',
        (SELECT COUNT(*) FROM dbo.DETALLE_PEDIDO),            N'|',
        (SELECT COUNT(*) FROM dbo.PAGO),                      N'|',
        (SELECT COUNT(*) FROM dbo.ENVIO),                     N'|',
        (SELECT COUNT(*) FROM dbo.HISTORIAL_ESTADO_PEDIDO),   N'|',
        (SELECT COUNT(*) FROM dbo.MOVIMIENTO_INVENTARIO),     N'|',
        (SELECT COUNT(*) FROM dbo.AUDITORIA_ESTADO_PEDIDO),   N'|',
        (SELECT ISNULL(SUM(cantidadDisponible), 0) FROM dbo.INVENTARIO));
END
GO

-- 0.1 Limpieza de datos QA de ejecuciones anteriores --------------------------
-- (para dejar la base limpia al terminar, basta volver a ejecutar este bloque)
BEGIN TRY
    BEGIN TRANSACTION;

    DECLARE @qaProd  TABLE (idProducto  INT PRIMARY KEY);
    DECLARE @qaCli   TABLE (idCliente   INT PRIMARY KEY);
    DECLARE @qaUsr   TABLE (idUsuario   INT PRIMARY KEY);
    DECLARE @qaPed   TABLE (idPedido    INT PRIMARY KEY);
    DECLARE @qaPromo TABLE (idPromocion INT PRIMARY KEY);

    INSERT @qaProd  SELECT idProducto  FROM dbo.PRODUCTO  WHERE sku LIKE N'QA-%';
    INSERT @qaCli   SELECT idCliente   FROM dbo.CLIENTE   WHERE correoCliente LIKE N'qa.%@test.local';
    INSERT @qaUsr   SELECT idUsuario   FROM dbo.USUARIO   WHERE nombreUsuario LIKE N'qa[_]%';
    INSERT @qaPed   SELECT idPedido    FROM dbo.PEDIDO    WHERE idCliente IN (SELECT idCliente FROM @qaCli);
    INSERT @qaPromo SELECT idPromocion FROM dbo.PROMOCION WHERE nombrePromocion LIKE N'QA %';

    DELETE FROM dbo.AUDITORIA_ESTADO_PEDIDO  WHERE idPedido   IN (SELECT idPedido   FROM @qaPed);
    DELETE FROM dbo.AUDITORIA_PRECIO         WHERE idProducto IN (SELECT idProducto FROM @qaProd);
    DELETE FROM dbo.HISTORIAL_ESTADO_PEDIDO  WHERE idPedido   IN (SELECT idPedido   FROM @qaPed);
    DELETE FROM dbo.PEDIDO_PROMOCION         WHERE idPedido   IN (SELECT idPedido   FROM @qaPed)
                                                OR idPromocion IN (SELECT idPromocion FROM @qaPromo);
    DELETE FROM dbo.MOVIMIENTO_INVENTARIO    WHERE idPedido   IN (SELECT idPedido   FROM @qaPed)
                                                OR idUsuario  IN (SELECT idUsuario  FROM @qaUsr)
                                                OR idInventario IN (SELECT idInventario FROM dbo.INVENTARIO
                                                                     WHERE idProducto IN (SELECT idProducto FROM @qaProd));
    DELETE FROM dbo.PAGO                     WHERE idPedido   IN (SELECT idPedido   FROM @qaPed);
    DELETE FROM dbo.ENVIO                    WHERE idPedido   IN (SELECT idPedido   FROM @qaPed);
    DELETE FROM dbo.DETALLE_PEDIDO           WHERE idPedido   IN (SELECT idPedido   FROM @qaPed);
    DELETE FROM dbo.PEDIDO                   WHERE idPedido   IN (SELECT idPedido   FROM @qaPed);
    DELETE FROM dbo.DETALLE_CARRITO          WHERE idCarrito  IN (SELECT idCarrito FROM dbo.CARRITO
                                                                   WHERE idCliente IN (SELECT idCliente FROM @qaCli))
                                                OR idProducto IN (SELECT idProducto FROM @qaProd);
    DELETE FROM dbo.CARRITO                  WHERE idCliente  IN (SELECT idCliente  FROM @qaCli);
    DELETE FROM dbo.RESENA                   WHERE idCliente  IN (SELECT idCliente  FROM @qaCli)
                                                OR idProducto IN (SELECT idProducto FROM @qaProd);
    DELETE FROM dbo.PROMOCION_PRODUCTO       WHERE idPromocion IN (SELECT idPromocion FROM @qaPromo)
                                                OR idProducto  IN (SELECT idProducto  FROM @qaProd);
    DELETE FROM dbo.PROMOCION                WHERE idPromocion IN (SELECT idPromocion FROM @qaPromo);
    DELETE FROM dbo.IMAGEN_PRODUCTO          WHERE idProducto IN (SELECT idProducto FROM @qaProd);
    DELETE FROM dbo.INVENTARIO               WHERE idProducto IN (SELECT idProducto FROM @qaProd);
    DELETE FROM dbo.PRODUCTO                 WHERE idProducto IN (SELECT idProducto FROM @qaProd);
    DELETE FROM dbo.MARCA                    WHERE nombreMarca     LIKE N'QA %';
    DELETE FROM dbo.CATEGORIA                WHERE nombreCategoria LIKE N'QA %';
    DELETE FROM dbo.DIRECCION                WHERE idCliente  IN (SELECT idCliente  FROM @qaCli);
    DELETE FROM dbo.USUARIO                  WHERE idUsuario  IN (SELECT idUsuario  FROM @qaUsr);
    DELETE FROM dbo.CLIENTE                  WHERE idCliente  IN (SELECT idCliente  FROM @qaCli);
    DELETE FROM dbo.TARIFA_ENVIO             WHERE idProvincia IN (SELECT idProvincia FROM dbo.PROVINCIA WHERE nombreProvincia LIKE N'QA %');
    DELETE FROM dbo.DISTRITO                 WHERE nombreDistrito  LIKE N'QA %';
    DELETE FROM dbo.CANTON                   WHERE nombreCanton    LIKE N'QA %';
    DELETE FROM dbo.PROVINCIA                WHERE nombreProvincia LIKE N'QA %';
    DELETE FROM dbo.PAIS                     WHERE nombrePais      LIKE N'QA %';

    COMMIT TRANSACTION;
    PRINT N'0.1 Limpieza QA completada.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT CONCAT(N'0.1 ERROR en la limpieza: ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH
GO

-- 0.2 Datos de referencia mínimos (solo se insertan si FALTAN) ----------------
-- Los ids son fijos por contrato del proyecto; por eso se usa IDENTITY_INSERT.
SET IDENTITY_INSERT dbo.ROL ON;
INSERT INTO dbo.ROL (idRol, nombreRol)
SELECT v.id, v.nombre FROM (VALUES (1, N'Administrador'), (2, N'Cliente')) AS v(id, nombre)
WHERE NOT EXISTS (SELECT 1 FROM dbo.ROL r WHERE r.idRol = v.id OR r.nombreRol = v.nombre);
SET IDENTITY_INSERT dbo.ROL OFF;

SET IDENTITY_INSERT dbo.ESTADO_PEDIDO ON;
INSERT INTO dbo.ESTADO_PEDIDO (idEstadoPedido, nombreEstado)
SELECT v.id, v.nombre FROM (VALUES (1, N'Pendiente'), (2, N'Confirmado'), (3, N'En preparación'),
                                   (4, N'Enviado'), (5, N'Entregado'), (6, N'Cancelado')) AS v(id, nombre)
WHERE NOT EXISTS (SELECT 1 FROM dbo.ESTADO_PEDIDO e WHERE e.idEstadoPedido = v.id OR e.nombreEstado = v.nombre);
SET IDENTITY_INSERT dbo.ESTADO_PEDIDO OFF;

SET IDENTITY_INSERT dbo.ESTADO_PAGO ON;
INSERT INTO dbo.ESTADO_PAGO (idEstadoPago, nombreEstado)
SELECT v.id, v.nombre FROM (VALUES (1, N'Pendiente'), (2, N'Aprobado'), (3, N'Rechazado'), (4, N'Reembolsado')) AS v(id, nombre)
WHERE NOT EXISTS (SELECT 1 FROM dbo.ESTADO_PAGO e WHERE e.idEstadoPago = v.id OR e.nombreEstado = v.nombre);
SET IDENTITY_INSERT dbo.ESTADO_PAGO OFF;

SET IDENTITY_INSERT dbo.ESTADO_CARRITO ON;
INSERT INTO dbo.ESTADO_CARRITO (idEstadoCarrito, nombreEstado)
SELECT v.id, v.nombre FROM (VALUES (1, N'Activo'), (2, N'Abandonado'), (3, N'Convertido')) AS v(id, nombre)
WHERE NOT EXISTS (SELECT 1 FROM dbo.ESTADO_CARRITO e WHERE e.idEstadoCarrito = v.id OR e.nombreEstado = v.nombre);
SET IDENTITY_INSERT dbo.ESTADO_CARRITO OFF;

SET IDENTITY_INSERT dbo.ESTADO_ENVIO ON;
INSERT INTO dbo.ESTADO_ENVIO (idEstadoEnvio, nombreEstado)
SELECT v.id, v.nombre FROM (VALUES (1, N'Pendiente')) AS v(id, nombre)
WHERE NOT EXISTS (SELECT 1 FROM dbo.ESTADO_ENVIO e WHERE e.idEstadoEnvio = v.id OR e.nombreEstado = v.nombre);
SET IDENTITY_INSERT dbo.ESTADO_ENVIO OFF;

SET IDENTITY_INSERT dbo.METODO_PAGO ON;
INSERT INTO dbo.METODO_PAGO (idMetodoPago, nombreMetodo, descripcionMetodo)
SELECT v.id, v.nombre, v.descripcion
FROM (VALUES (1, N'Tarjeta simulada', N'Pago simulado con tarjeta'),
             (2, N'SINPE simulado',    N'Pago simulado con SINPE Móvil'),
             (3, N'Contra entrega',    N'Pago al recibir el pedido')) AS v(id, nombre, descripcion)
WHERE NOT EXISTS (SELECT 1 FROM dbo.METODO_PAGO m WHERE m.idMetodoPago = v.id OR m.nombreMetodo = v.nombre);
SET IDENTITY_INSERT dbo.METODO_PAGO OFF;

-- Cadena válida de transiciones del pedido (solo las que falten)
INSERT INTO dbo.TRANSICION_ESTADO (idEstadoOrigen, idEstadoDestino)
SELECT v.o, v.d FROM (VALUES (1, 2), (2, 3), (3, 4), (4, 5)) AS v(o, d)
WHERE NOT EXISTS (SELECT 1 FROM dbo.TRANSICION_ESTADO t WHERE t.idEstadoOrigen = v.o AND t.idEstadoDestino = v.d);
GO

-- 0.3 Verificación de precondiciones ------------------------------------------
DECLARE @faltan NVARCHAR(MAX) = N'';

IF (SELECT COUNT(*) FROM dbo.ESTADO_PEDIDO  WHERE idEstadoPedido  BETWEEN 1 AND 6) <> 6 SET @faltan += N' ESTADO_PEDIDO(1-6)';
IF (SELECT COUNT(*) FROM dbo.ESTADO_PAGO    WHERE idEstadoPago    BETWEEN 1 AND 4) <> 4 SET @faltan += N' ESTADO_PAGO(1-4)';
IF (SELECT COUNT(*) FROM dbo.ESTADO_CARRITO WHERE idEstadoCarrito BETWEEN 1 AND 3) <> 3 SET @faltan += N' ESTADO_CARRITO(1-3)';
IF NOT EXISTS (SELECT 1 FROM dbo.ESTADO_ENVIO WHERE idEstadoEnvio = 1)                  SET @faltan += N' ESTADO_ENVIO(1)';
IF (SELECT COUNT(*) FROM dbo.METODO_PAGO    WHERE idMetodoPago    BETWEEN 1 AND 3) <> 3 SET @faltan += N' METODO_PAGO(1-3)';
IF (SELECT COUNT(*) FROM dbo.ROL            WHERE idRol           IN (1, 2))        <> 2 SET @faltan += N' ROL(1,2)';
IF (SELECT COUNT(*) FROM dbo.TRANSICION_ESTADO
     WHERE (idEstadoOrigen = 1 AND idEstadoDestino = 2) OR (idEstadoOrigen = 2 AND idEstadoDestino = 3)
        OR (idEstadoOrigen = 3 AND idEstadoDestino = 4)) <> 3                           SET @faltan += N' TRANSICION(1>2,2>3,3>4)';
IF EXISTS (SELECT 1 FROM dbo.TRANSICION_ESTADO WHERE idEstadoOrigen = 4 AND idEstadoDestino = 1)
                                                                                         SET @faltan += N' (la transición 4>1 NO debe existir: invalida la PRUEBA 5)';

SELECT @faltan += CONCAT(N' ', v.nombre)
FROM (VALUES (N'sp_Carrito_ObtenerIdActivo', N'P'),  (N'sp_Carrito_Obtener', N'P'),
             (N'sp_Carrito_AgregarProducto', N'P'),  (N'sp_Carrito_CambiarCantidad', N'P'),
             (N'sp_Carrito_EliminarLinea', N'P'),    (N'sp_Checkout_Resumen', N'P'),
             (N'sp_Pedido_Confirmar', N'P'),         (N'sp_Pedido_CambiarEstado', N'P'),
             (N'sp_Pedido_Cancelar', N'P'),          (N'sp_Pedido_ObtenerDetalle', N'P'),
             (N'sp_Inventario_RegistrarMovimiento', N'P'), (N'sp_Inventario_BajoMinimo', N'P'),
             (N'sp_Inventario_Movimientos', N'P'),
             (N'sp_Marca_Insertar', N'P'),           (N'sp_Categoria_Insertar', N'P'),
             (N'sp_Producto_Insertar', N'P'),        (N'sp_Promocion_Insertar', N'P'),
             (N'sp_Promocion_AsignarProducto', N'P'),
             (N'tr_PRODUCTO_AuditoriaPrecio', N'TR'), (N'tr_PEDIDO_AuditoriaEstado', N'TR')) AS v(nombre, tipo)
WHERE OBJECT_ID(N'dbo.' + v.nombre, v.tipo) IS NULL;

INSERT #Resultados (prueba, verificacion, resultado, detalle)
VALUES (N'PRE', N'Datos de referencia, SP y triggers necesarios existen',
        CASE WHEN @faltan = N'' THEN N'OK' ELSE N'FALLO' END,
        CASE WHEN @faltan = N'' THEN N'Todo presente' ELSE CONCAT(N'Falta o sobra:', @faltan) END);

IF @faltan <> N''
    PRINT CONCAT(N'*** PRECONDICIONES NO CUMPLIDAS:', @faltan, N' ***');
GO

-- 0.4 Datos de prueba (fixtures) -----------------------------------------------
DECLARE @idAdmin INT, @idCliA INT, @idMarca INT, @idCat INT, @idProd INT;
DECLARE @idPais INT, @idProv INT, @idCanton INT, @idDistrito INT;

-- Usuario administrador (rol 1 => idCliente NULL, CK_USUARIO_rolCliente)
INSERT INTO dbo.USUARIO (idCliente, idRol, nombreUsuario, passwordHash)
VALUES (NULL, 1, N'qa_admin', N'QA-HASH-NO-USAR');
SET @idAdmin = SCOPE_IDENTITY();

-- Clientes: A (compras generales), C1 y C2 (concurrencia)
INSERT INTO dbo.CLIENTE (nombreCliente, apellidoCliente, correoCliente, telefonoCliente)
VALUES (N'QA', N'Cliente A',  N'qa.cliente.a@test.local',  N'8888-0001'),
       (N'QA', N'Cliente C1', N'qa.cliente.c1@test.local', N'8888-0002'),
       (N'QA', N'Cliente C2', N'qa.cliente.c2@test.local', N'8888-0003');

SELECT @idCliA = idCliente FROM dbo.CLIENTE WHERE correoCliente = N'qa.cliente.a@test.local';

-- Usuario cliente (rol 2 => idCliente obligatorio)
INSERT INTO dbo.USUARIO (idCliente, idRol, nombreUsuario, passwordHash)
VALUES (@idCliA, 2, N'qa_cliente_a', N'QA-HASH-NO-USAR');

-- Geografía de prueba y tarifa de envío (2500)
INSERT INTO dbo.PAIS (nombrePais) VALUES (N'QA Pais');                 SET @idPais = SCOPE_IDENTITY();
INSERT INTO dbo.PROVINCIA (idPais, nombreProvincia) VALUES (@idPais, N'QA Provincia');   SET @idProv = SCOPE_IDENTITY();
INSERT INTO dbo.CANTON (idProvincia, nombreCanton) VALUES (@idProv, N'QA Canton');       SET @idCanton = SCOPE_IDENTITY();
INSERT INTO dbo.DISTRITO (idCanton, nombreDistrito) VALUES (@idCanton, N'QA Distrito');   SET @idDistrito = SCOPE_IDENTITY();
INSERT INTO dbo.TARIFA_ENVIO (idProvincia, costoEnvio, activa) VALUES (@idProv, 2500, 1);

-- Una dirección por cliente QA
INSERT INTO dbo.DIRECCION (idCliente, idDistrito, otrasReferencia)
SELECT c.idCliente, @idDistrito, N'QA direccion de prueba'
FROM dbo.CLIENTE AS c WHERE c.correoCliente LIKE N'qa.%@test.local';

-- Marca, categoría y productos (con los SP del catálogo: también prueban la ENTRADA inicial)
EXEC dbo.sp_Marca_Insertar     @nombreMarca = N'QA Marca',     @descripcionMarca = NULL,
                               @idUsuario = @idAdmin, @idMarca = @idMarca OUTPUT;
EXEC dbo.sp_Categoria_Insertar @nombreCategoria = N'QA Categoria', @descripcionCategoria = NULL,
                               @idUsuario = @idAdmin, @idCategoria = @idCat OUTPUT;

-- P1: precio 10000 / costo 6000 / stock 20
EXEC dbo.sp_Producto_Insertar @idMarca = @idMarca, @idCategoria = @idCat, @sku = N'QA-P1',
     @nombreProducto = N'QA Producto 1', @descripcionProducto = N'Producto de prueba 1',
     @precioProducto = 10000, @costoProducto = 6000, @stockMinimo = 5, @cantidadInicial = 20,
     @urlImagenPrincipal = NULL, @idUsuario = @idAdmin, @idProducto = @idProd OUTPUT;
-- P2: precio 5000 / costo 3000 / stock 20
EXEC dbo.sp_Producto_Insertar @idMarca = @idMarca, @idCategoria = @idCat, @sku = N'QA-P2',
     @nombreProducto = N'QA Producto 2', @descripcionProducto = N'Producto de prueba 2',
     @precioProducto = 5000, @costoProducto = 3000, @stockMinimo = 5, @cantidadInicial = 20,
     @urlImagenPrincipal = NULL, @idUsuario = @idAdmin, @idProducto = @idProd OUTPUT;
-- P3: precio 20000 / costo 12000 / stock 5  (PRUEBA 2)
EXEC dbo.sp_Producto_Insertar @idMarca = @idMarca, @idCategoria = @idCat, @sku = N'QA-P3',
     @nombreProducto = N'QA Producto 3', @descripcionProducto = N'Producto de prueba 3',
     @precioProducto = 20000, @costoProducto = 12000, @stockMinimo = 5, @cantidadInicial = 5,
     @urlImagenPrincipal = NULL, @idUsuario = @idAdmin, @idProducto = @idProd OUTPUT;
-- P4: precio 8000 / costo 4000 / stock 5  (PRUEBA 3)
EXEC dbo.sp_Producto_Insertar @idMarca = @idMarca, @idCategoria = @idCat, @sku = N'QA-P4',
     @nombreProducto = N'QA Producto 4', @descripcionProducto = N'Producto de prueba 4',
     @precioProducto = 8000, @costoProducto = 4000, @stockMinimo = 5, @cantidadInicial = 5,
     @urlImagenPrincipal = NULL, @idUsuario = @idAdmin, @idProducto = @idProd OUTPUT;
-- P5: stock 1  (PRUEBA 10B, concurrencia en 2 sesiones)
EXEC dbo.sp_Producto_Insertar @idMarca = @idMarca, @idCategoria = @idCat, @sku = N'QA-P5',
     @nombreProducto = N'QA Producto 5', @descripcionProducto = N'Ultima unidad (concurrencia)',
     @precioProducto = 15000, @costoProducto = 9000, @stockMinimo = 0, @cantidadInicial = 1,
     @urlImagenPrincipal = NULL, @idUsuario = @idAdmin, @idProducto = @idProd OUTPUT;
-- P6: stock 1  (PRUEBA 10A, última unidad en secuencia)
EXEC dbo.sp_Producto_Insertar @idMarca = @idMarca, @idCategoria = @idCat, @sku = N'QA-P6',
     @nombreProducto = N'QA Producto 6', @descripcionProducto = N'Ultima unidad (secuencial)',
     @precioProducto = 15000, @costoProducto = 9000, @stockMinimo = 0, @cantidadInicial = 1,
     @urlImagenPrincipal = NULL, @idUsuario = @idAdmin, @idProducto = @idProd OUTPUT;

-- Verificación de los fixtures
DECLARE @nProd INT = (SELECT COUNT(*) FROM dbo.PRODUCTO WHERE sku LIKE N'QA-%');
DECLARE @nCli  INT = (SELECT COUNT(*) FROM dbo.CLIENTE  WHERE correoCliente LIKE N'qa.%@test.local');
DECLARE @nDir  INT = (SELECT COUNT(*) FROM dbo.DIRECCION d INNER JOIN dbo.CLIENTE c ON c.idCliente = d.idCliente
                       WHERE c.correoCliente LIKE N'qa.%@test.local');
INSERT #Resultados (prueba, verificacion, resultado, detalle)
VALUES (N'PRE', N'Fixtures QA creados (6 productos, 3 clientes, 3 direcciones)',
        CASE WHEN @nProd = 6 AND @nCli = 3 AND @nDir = 3 THEN N'OK' ELSE N'FALLO' END,
        CONCAT(N'productos=', @nProd, N', clientes=', @nCli, N', direcciones=', @nDir));

PRINT N'0.4 Fixtures creados.';
GO

SELECT p.sku, p.nombreProducto, p.precioProducto, p.costoProducto, i.cantidadDisponible AS stockInicial
FROM dbo.PRODUCTO AS p INNER JOIN dbo.INVENTARIO AS i ON i.idProducto = p.idProducto
WHERE p.sku LIKE N'QA-%' ORDER BY p.sku;
GO


/* =============================================================================
   PRUEBA 1 - COMPRA CORRECTA
   1) DATOS INICIALES
        - Cliente A con carrito activo: P1 x2 (precio 10000) y P2 x1 (precio 5000).
        - Stock inicial: P1 = 20, P2 = 20. Envío de la provincia QA = 2500.
        - P2 tiene DOS promociones vigentes: 20 por ciento (descuenta 1000 por
          unidad) y monto fijo 300. Debe aplicarse SOLO la mayor (nunca se suman).
   2) QUÉ SE EJECUTA
        - sp_Pedido_Confirmar (cliente A, método 1 = Tarjeta simulada).
   3) QUÉ DEBERÍA PASAR
        - Stock: P1 = 18 y P2 = 19 (exactamente lo comprado).
        - PEDIDO en estado 2 (Confirmado): subtotal 25000, descuento 1000,
          envío 2500, total 26500 (= subtotal - descuento + envío).
        - DETALLE_PEDIDO con precio, costo y descuento de la línea históricos.
        - PAGO estado 2 (Aprobado) por 26500; ENVIO estado 1 (Pendiente).
        - HISTORIAL con los estados 1 y 2; movimientos SALIDA con idPedido.
        - CARRITO en estado 3 (Convertido).
        - Trigger: una fila en AUDITORIA_ESTADO_PEDIDO (1 -> 2).
   4) EVIDENCIA: las consultas al final del bloque.
   ============================================================================= */
PRINT N'>>> PRUEBA 1: compra correcta';

DECLARE @idAdmin INT = (SELECT idUsuario FROM dbo.USUARIO WHERE nombreUsuario = N'qa_admin');
DECLARE @idUsrA  INT = (SELECT idUsuario FROM dbo.USUARIO WHERE nombreUsuario = N'qa_cliente_a');
DECLARE @idCliA  INT = (SELECT idCliente FROM dbo.CLIENTE WHERE correoCliente = N'qa.cliente.a@test.local');
DECLARE @idDirA  INT = (SELECT TOP (1) idDireccion FROM dbo.DIRECCION WHERE idCliente = @idCliA);
DECLARE @p1 INT = (SELECT idProducto FROM dbo.PRODUCTO WHERE sku = N'QA-P1');
DECLARE @p2 INT = (SELECT idProducto FROM dbo.PRODUCTO WHERE sku = N'QA-P2');
DECLARE @ini DATETIME2 = DATEADD(DAY, -1, SYSDATETIME());
DECLARE @fin DATETIME2 = DATEADD(DAY,  1, SYSDATETIME());
DECLARE @idPromoA INT, @idPromoB INT, @ped1 INT;

-- Promociones sobre P2 (la de 20 por ciento descuenta 1000 por unidad; la de monto, 300)
EXEC dbo.sp_Promocion_Insertar @nombrePromocion = N'QA Promo P2 20 por ciento', @descripcionPromocion = NULL,
     @tipoDescuento = N'PORCENTAJE', @valorDescuento = 20, @fechaInicio = @ini, @fechaFin = @fin,
     @activa = 1, @idUsuario = @idAdmin, @idPromocion = @idPromoA OUTPUT;
EXEC dbo.sp_Promocion_Insertar @nombrePromocion = N'QA Promo P2 300 monto', @descripcionPromocion = NULL,
     @tipoDescuento = N'MONTO', @valorDescuento = 300, @fechaInicio = @ini, @fechaFin = @fin,
     @activa = 1, @idUsuario = @idAdmin, @idPromocion = @idPromoB OUTPUT;
EXEC dbo.sp_Promocion_AsignarProducto @idPromocion = @idPromoA, @idProducto = @p2, @idUsuario = @idAdmin;
EXEC dbo.sp_Promocion_AsignarProducto @idPromocion = @idPromoB, @idProducto = @p2, @idUsuario = @idAdmin;

-- Carrito
EXEC dbo.sp_Carrito_AgregarProducto @idCliente = @idCliA, @idProducto = @p1, @cantidad = 2;
EXEC dbo.sp_Carrito_AgregarProducto @idCliente = @idCliA, @idProducto = @p2, @cantidad = 1;

DECLARE @s1Antes INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p1);
DECLARE @s2Antes INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p2);

-- Ejecución
EXEC dbo.sp_Pedido_Confirmar @idCliente = @idCliA, @idDireccion = @idDirA, @idMetodoPago = 1,
                             @idUsuario = @idUsrA, @idPedido = @ped1 OUTPUT;
INSERT #QA (clave, valor) VALUES (N'pedido1', @ped1);

-- Valores obtenidos
DECLARE @s1Desp INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p1);
DECLARE @s2Desp INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p2);
DECLARE @estado INT, @sub DECIMAL(12,2), @desc DECIMAL(12,2), @env DECIMAL(12,2), @tot DECIMAL(12,2);
SELECT @estado = idEstadoPedido, @sub = subtotalPedido, @desc = descuentoPedido, @env = costoEnvio, @tot = totalPedido
FROM dbo.PEDIDO WHERE idPedido = @ped1;

INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'1', N'Se creó el pedido y el OUTPUT devolvió su id',
  CASE WHEN @ped1 IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.PEDIDO WHERE idPedido = @ped1) THEN N'OK' ELSE N'FALLO' END,
  CONCAT(N'idPedido=', @ped1)),
 (N'1', N'Stock P1 bajó exactamente 2',
  CASE WHEN @s1Desp = @s1Antes - 2 THEN N'OK' ELSE N'FALLO' END, CONCAT(N'antes=', @s1Antes, N' despues=', @s1Desp)),
 (N'1', N'Stock P2 bajó exactamente 1',
  CASE WHEN @s2Desp = @s2Antes - 1 THEN N'OK' ELSE N'FALLO' END, CONCAT(N'antes=', @s2Antes, N' despues=', @s2Desp)),
 (N'1', N'Pedido en estado 2 (Confirmado)',
  CASE WHEN @estado = 2 THEN N'OK' ELSE N'FALLO' END, CONCAT(N'estado=', @estado)),
 (N'1', N'Totales: subtotal 25000, descuento 1000 (solo la mayor promo), envío 2500, total 26500',
  CASE WHEN @sub = 25000 AND @desc = 1000 AND @env = 2500 AND @tot = 26500 THEN N'OK' ELSE N'FALLO' END,
  CONCAT(N'subtotal=', @sub, N' descuento=', @desc, N' envio=', @env, N' total=', @tot)),
 (N'1', N'total = subtotal - descuento + envío',
  CASE WHEN @tot = @sub - @desc + @env THEN N'OK' ELSE N'FALLO' END, NULL),
 (N'1', N'DETALLE: P1 x2, precio 10000, costo 6000, descuento 0, subtotal 20000',
  CASE WHEN EXISTS (SELECT 1 FROM dbo.DETALLE_PEDIDO WHERE idPedido = @ped1 AND idProducto = @p1 AND cantidad = 2
                       AND precioUnitario = 10000 AND costoUnitario = 6000 AND descuento = 0 AND subtotal = 20000)
       THEN N'OK' ELSE N'FALLO' END, NULL),
 (N'1', N'DETALLE: P2 x1, precio 5000, costo 3000, descuento 1000, subtotal 4000',
  CASE WHEN EXISTS (SELECT 1 FROM dbo.DETALLE_PEDIDO WHERE idPedido = @ped1 AND idProducto = @p2 AND cantidad = 1
                       AND precioUnitario = 5000 AND costoUnitario = 3000 AND descuento = 1000 AND subtotal = 4000)
       THEN N'OK' ELSE N'FALLO' END, NULL),
 (N'1', N'PAGO: 1 fila, estado 2 (Aprobado), método 1, monto 26500',
  CASE WHEN (SELECT COUNT(*) FROM dbo.PAGO WHERE idPedido = @ped1) = 1
        AND EXISTS (SELECT 1 FROM dbo.PAGO WHERE idPedido = @ped1 AND idEstadoPago = 2 AND idMetodoPago = 1 AND montoPago = 26500)
       THEN N'OK' ELSE N'FALLO' END, NULL),
 (N'1', N'ENVIO: 1 fila, estado 1 (Pendiente)',
  CASE WHEN (SELECT COUNT(*) FROM dbo.ENVIO WHERE idPedido = @ped1) = 1
        AND EXISTS (SELECT 1 FROM dbo.ENVIO WHERE idPedido = @ped1 AND idEstadoEnvio = 1)
       THEN N'OK' ELSE N'FALLO' END, NULL),
 (N'1', N'HISTORIAL: estados 1 y 2',
  CASE WHEN (SELECT COUNT(*) FROM dbo.HISTORIAL_ESTADO_PEDIDO WHERE idPedido = @ped1) = 2
        AND (SELECT COUNT(*) FROM dbo.HISTORIAL_ESTADO_PEDIDO WHERE idPedido = @ped1 AND idEstadoPedido IN (1, 2)) = 2
       THEN N'OK' ELSE N'FALLO' END, NULL),
 (N'1', N'MOVIMIENTO_INVENTARIO: 2 SALIDA con idPedido, 3 unidades en total',
  CASE WHEN (SELECT COUNT(*) FROM dbo.MOVIMIENTO_INVENTARIO WHERE idPedido = @ped1 AND tipoMovimiento = N'SALIDA') = 2
        AND (SELECT SUM(cantidad) FROM dbo.MOVIMIENTO_INVENTARIO WHERE idPedido = @ped1 AND tipoMovimiento = N'SALIDA') = 3
       THEN N'OK' ELSE N'FALLO' END, NULL),
 (N'1', N'CARRITO pasó a 3 (Convertido) y no queda carrito activo',
  CASE WHEN (SELECT TOP (1) idEstadoCarrito FROM dbo.CARRITO WHERE idCliente = @idCliA ORDER BY idCarrito DESC) = 3
        AND NOT EXISTS (SELECT 1 FROM dbo.CARRITO WHERE idCliente = @idCliA AND idEstadoCarrito = 1)
       THEN N'OK' ELSE N'FALLO' END, NULL),
 (N'1', N'Trigger: 1 fila de auditoría de estado (1 -> 2) con usuario registrado',
  CASE WHEN (SELECT COUNT(*) FROM dbo.AUDITORIA_ESTADO_PEDIDO WHERE idPedido = @ped1 AND idEstadoAnterior = 1 AND idEstadoNuevo = 2
                AND NULLIF(usuarioCambio, N'') IS NOT NULL) = 1
       THEN N'OK' ELSE N'FALLO' END, NULL);

-- 4) EVIDENCIA
SELECT N'PEDIDO' AS tabla, idPedido, idEstadoPedido, subtotalPedido, descuentoPedido, costoEnvio, totalPedido FROM dbo.PEDIDO WHERE idPedido = @ped1;
SELECT N'DETALLE_PEDIDO' AS tabla, idProducto, cantidad, precioUnitario, costoUnitario, descuento, subtotal FROM dbo.DETALLE_PEDIDO WHERE idPedido = @ped1;
SELECT N'PAGO' AS tabla, idMetodoPago, idEstadoPago, montoPago, referenciaSimulada FROM dbo.PAGO WHERE idPedido = @ped1;
SELECT N'ENVIO' AS tabla, idEstadoEnvio, empresaTransporte, codigoSeguimiento FROM dbo.ENVIO WHERE idPedido = @ped1;
SELECT N'HISTORIAL' AS tabla, idEstadoPedido, fechaCambio, observacion FROM dbo.HISTORIAL_ESTADO_PEDIDO WHERE idPedido = @ped1 ORDER BY idHistorial;
SELECT N'MOVIMIENTO' AS tabla, idInventario, tipoMovimiento, cantidad, idPedido, motivo FROM dbo.MOVIMIENTO_INVENTARIO WHERE idPedido = @ped1;
SELECT N'CARRITO' AS tabla, idCarrito, idEstadoCarrito FROM dbo.CARRITO WHERE idCliente = @idCliA;
SELECT N'AUDITORIA_ESTADO' AS tabla, idEstadoAnterior, idEstadoNuevo, fechaCambio, usuarioCambio FROM dbo.AUDITORIA_ESTADO_PEDIDO WHERE idPedido = @ped1;

-- Vista del catálogo (04_vistas.sql): P2 tiene 2 promociones vigentes; debe salir UNA
-- sola vez y con la mayor (20 por ciento: 5000 -> 4000), enOferta = 1.
INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'1', N'vw_CatalogoDisponible: P2 sale una sola vez aunque tenga 2 promociones vigentes',
  CASE WHEN (SELECT COUNT(*) FROM dbo.vw_CatalogoDisponible WHERE idProducto = @p2) = 1 THEN N'OK' ELSE N'FALLO' END, NULL),
 (N'1', N'vw_CatalogoDisponible: P2 con la mayor promoción (precioFinal 4000, enOferta = 1)',
  CASE WHEN EXISTS (SELECT 1 FROM dbo.vw_CatalogoDisponible WHERE idProducto = @p2 AND precioFinal = 4000 AND enOferta = 1)
       THEN N'OK' ELSE N'FALLO' END,
  (SELECT CONCAT(N'precioFinal=', precioFinal, N' enOferta=', enOferta) FROM dbo.vw_CatalogoDisponible WHERE idProducto = @p2));

-- Las promociones solo eran necesarias para esta prueba: se desactivan para
-- que las siguientes pruebas trabajen con precios sin descuento.
UPDATE dbo.PROMOCION SET activa = 0 WHERE nombrePromocion LIKE N'QA Promo%';

-- Sin promociones vigentes la vista vuelve al precio normal
INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'1', N'vw_CatalogoDisponible: sin promociones vigentes, P2 vuelve a 5000 (enOferta = 0)',
  CASE WHEN EXISTS (SELECT 1 FROM dbo.vw_CatalogoDisponible WHERE idProducto = @p2 AND precioFinal = 5000 AND enOferta = 0)
       THEN N'OK' ELSE N'FALLO' END, NULL);
GO


/* =============================================================================
   PRUEBA 2 - COMPRA SIN STOCK SUFICIENTE (ROLLBACK COMPLETO)
   1) DATOS INICIALES
        - Cliente A agrega P3 x3 al carrito (P3 tiene stock 5, por eso se permite).
        - Antes de pagar, el administrador registra un AJUSTE de -4 (merma / otra
          compra): P3 queda con stock 1 < 3 solicitadas.
        - Se toma una "huella" (conteos de PEDIDO, DETALLE, PAGO, ENVIO,
          HISTORIAL, MOVIMIENTO, AUDITORIA y stock total).
   2) QUÉ SE EJECUTA
        - sp_Pedido_Confirmar del cliente A.
   3) QUÉ DEBERÍA PASAR
        - Error 50205 "No hay suficiente stock de QA Producto 3...".
        - @idPedido queda NULL; la huella es idéntica (no se guardó nada).
        - Stock de P3 sigue en 1 y el carrito sigue Activo.
   4) EVIDENCIA: huella antes/después y estado del carrito.
   ============================================================================= */
PRINT N'>>> PRUEBA 2: compra sin stock suficiente';

DECLARE @idAdmin INT = (SELECT idUsuario FROM dbo.USUARIO WHERE nombreUsuario = N'qa_admin');
DECLARE @idUsrA  INT = (SELECT idUsuario FROM dbo.USUARIO WHERE nombreUsuario = N'qa_cliente_a');
DECLARE @idCliA  INT = (SELECT idCliente FROM dbo.CLIENTE WHERE correoCliente = N'qa.cliente.a@test.local');
DECLARE @idDirA  INT = (SELECT TOP (1) idDireccion FROM dbo.DIRECCION WHERE idCliente = @idCliA);
DECLARE @p3 INT = (SELECT idProducto FROM dbo.PRODUCTO WHERE sku = N'QA-P3');
DECLARE @ped2 INT, @err INT = NULL, @msg NVARCHAR(4000) = NULL;

EXEC dbo.sp_Carrito_AgregarProducto @idCliente = @idCliA, @idProducto = @p3, @cantidad = 3;
EXEC dbo.sp_Inventario_RegistrarMovimiento @idProducto = @p3, @tipoMovimiento = N'AJUSTE', @cantidad = -4,
     @motivo = N'QA: merma entre el carrito y el pago', @idUsuario = @idAdmin;

DECLARE @huellaAntes NVARCHAR(300), @huellaDesp NVARCHAR(300);
EXEC #Huella @huella = @huellaAntes OUTPUT;
DECLARE @stockAntes INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p3);

BEGIN TRY
    EXEC dbo.sp_Pedido_Confirmar @idCliente = @idCliA, @idDireccion = @idDirA, @idMetodoPago = 1,
                                 @idUsuario = @idUsrA, @idPedido = @ped2 OUTPUT;
END TRY
BEGIN CATCH
    SET @err = ERROR_NUMBER();  SET @msg = ERROR_MESSAGE();
END CATCH

EXEC #Huella @huella = @huellaDesp OUTPUT;
DECLARE @stockDesp INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p3);

INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'2', N'Lanzó el error 50205 (stock insuficiente)',
  CASE WHEN @err = 50205 THEN N'OK' ELSE N'FALLO' END, CONCAT(N'error=', @err, N' | ', @msg)),
 (N'2', N'El mensaje indica "No hay suficiente stock de ..."',
  CASE WHEN @msg LIKE N'No hay suficiente stock de%' THEN N'OK' ELSE N'FALLO' END, NULL),
 (N'2', N'@idPedido quedó NULL (no hay pedido)',
  CASE WHEN @ped2 IS NULL THEN N'OK' ELSE N'FALLO' END, CONCAT(N'idPedido=', ISNULL(CAST(@ped2 AS NVARCHAR(20)), N'NULL'))),
 (N'2', N'ROLLBACK total: la huella de tablas no cambió',
  CASE WHEN @huellaAntes = @huellaDesp THEN N'OK' ELSE N'FALLO' END, CONCAT(@huellaAntes, N'  vs  ', @huellaDesp)),
 (N'2', N'Stock de P3 sin cambios (1)',
  CASE WHEN @stockDesp = @stockAntes AND @stockDesp = 1 THEN N'OK' ELSE N'FALLO' END, CONCAT(N'antes=', @stockAntes, N' despues=', @stockDesp)),
 (N'2', N'El carrito sigue Activo (no se convirtió)',
  CASE WHEN EXISTS (SELECT 1 FROM dbo.CARRITO WHERE idCliente = @idCliA AND idEstadoCarrito = 1) THEN N'OK' ELSE N'FALLO' END, NULL);

-- 4) EVIDENCIA
SELECT @err AS codigoError, @msg AS mensajeError, @huellaAntes AS huellaAntes, @huellaDesp AS huellaDespues;
SELECT idCarrito, idEstadoCarrito FROM dbo.CARRITO WHERE idCliente = @idCliA ORDER BY idCarrito;

-- Limpieza de la prueba: se abandona el carrito para no contaminar la siguiente
UPDATE dbo.CARRITO SET idEstadoCarrito = 2 WHERE idCliente = @idCliA AND idEstadoCarrito = 1;
GO


/* =============================================================================
   PRUEBA 3 - DOS PRODUCTOS, UNO SIN STOCK: FALLA TODO
   1) DATOS INICIALES
        - Carrito del cliente A: P1 x2 (stock de sobra) y P4 x3 (stock 5).
        - El administrador ajusta P4 en -3: queda con stock 2 < 3.
   2) QUÉ SE EJECUTA
        - sp_Pedido_Confirmar.
   3) QUÉ DEBERÍA PASAR
        - Error 50205 mencionando P4. NO se descuenta stock de NINGUNO de los dos
          (ni siquiera de P1, que sí tenía stock); no se crea pedido, pago,
          envío, historial ni movimientos; el carrito sigue Activo.
   4) EVIDENCIA: stock de P1 y P4 antes/después y huella de tablas.
   ============================================================================= */
PRINT N'>>> PRUEBA 3: dos productos, uno sin stock';

DECLARE @idAdmin INT = (SELECT idUsuario FROM dbo.USUARIO WHERE nombreUsuario = N'qa_admin');
DECLARE @idUsrA  INT = (SELECT idUsuario FROM dbo.USUARIO WHERE nombreUsuario = N'qa_cliente_a');
DECLARE @idCliA  INT = (SELECT idCliente FROM dbo.CLIENTE WHERE correoCliente = N'qa.cliente.a@test.local');
DECLARE @idDirA  INT = (SELECT TOP (1) idDireccion FROM dbo.DIRECCION WHERE idCliente = @idCliA);
DECLARE @p1 INT = (SELECT idProducto FROM dbo.PRODUCTO WHERE sku = N'QA-P1');
DECLARE @p4 INT = (SELECT idProducto FROM dbo.PRODUCTO WHERE sku = N'QA-P4');
DECLARE @ped3 INT, @err INT = NULL, @msg NVARCHAR(4000) = NULL;

EXEC dbo.sp_Carrito_AgregarProducto @idCliente = @idCliA, @idProducto = @p1, @cantidad = 2;
EXEC dbo.sp_Carrito_AgregarProducto @idCliente = @idCliA, @idProducto = @p4, @cantidad = 3;
EXEC dbo.sp_Inventario_RegistrarMovimiento @idProducto = @p4, @tipoMovimiento = N'AJUSTE', @cantidad = -3,
     @motivo = N'QA: merma entre el carrito y el pago', @idUsuario = @idAdmin;

DECLARE @huellaAntes NVARCHAR(300), @huellaDesp NVARCHAR(300);
EXEC #Huella @huella = @huellaAntes OUTPUT;
DECLARE @s1Antes INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p1);
DECLARE @s4Antes INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p4);

BEGIN TRY
    EXEC dbo.sp_Pedido_Confirmar @idCliente = @idCliA, @idDireccion = @idDirA, @idMetodoPago = 1,
                                 @idUsuario = @idUsrA, @idPedido = @ped3 OUTPUT;
END TRY
BEGIN CATCH
    SET @err = ERROR_NUMBER();  SET @msg = ERROR_MESSAGE();
END CATCH

EXEC #Huella @huella = @huellaDesp OUTPUT;
DECLARE @s1Desp INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p1);
DECLARE @s4Desp INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p4);

INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'3', N'Lanzó el error 50205 y el mensaje nombra al producto sin stock (P4)',
  CASE WHEN @err = 50205 AND @msg LIKE N'%QA Producto 4%' THEN N'OK' ELSE N'FALLO' END, CONCAT(N'error=', @err, N' | ', @msg)),
 (N'3', N'Stock de P1 (que sí alcanzaba) NO cambió',
  CASE WHEN @s1Desp = @s1Antes THEN N'OK' ELSE N'FALLO' END, CONCAT(N'antes=', @s1Antes, N' despues=', @s1Desp)),
 (N'3', N'Stock de P4 NO cambió (2)',
  CASE WHEN @s4Desp = @s4Antes AND @s4Desp = 2 THEN N'OK' ELSE N'FALLO' END, CONCAT(N'antes=', @s4Antes, N' despues=', @s4Desp)),
 (N'3', N'@idPedido quedó NULL',
  CASE WHEN @ped3 IS NULL THEN N'OK' ELSE N'FALLO' END, NULL),
 (N'3', N'ROLLBACK total: la huella de tablas no cambió',
  CASE WHEN @huellaAntes = @huellaDesp THEN N'OK' ELSE N'FALLO' END, CONCAT(@huellaAntes, N'  vs  ', @huellaDesp)),
 (N'3', N'El carrito sigue Activo con sus 2 líneas',
  CASE WHEN (SELECT COUNT(*) FROM dbo.DETALLE_CARRITO dc INNER JOIN dbo.CARRITO c ON c.idCarrito = dc.idCarrito
              WHERE c.idCliente = @idCliA AND c.idEstadoCarrito = 1) = 2 THEN N'OK' ELSE N'FALLO' END, NULL);

-- 4) EVIDENCIA
SELECT @err AS codigoError, @msg AS mensajeError;
SELECT p.sku, i.cantidadDisponible AS stockActual
FROM dbo.PRODUCTO p INNER JOIN dbo.INVENTARIO i ON i.idProducto = p.idProducto WHERE p.sku IN (N'QA-P1', N'QA-P4');
SELECT @huellaAntes AS huellaAntes, @huellaDesp AS huellaDespues;

UPDATE dbo.CARRITO SET idEstadoCarrito = 2 WHERE idCliente = @idCliA AND idEstadoCarrito = 1;
GO


/* =============================================================================
   PRUEBA 4 - CANCELACIÓN (stock devuelto UNA sola vez)
   1) DATOS INICIALES
        - Cliente A compra P1 x3 y P2 x1 con método 2 (SINPE simulado).
        - Se registra el stock antes de comprar.
   2) QUÉ SE EJECUTA
        - sp_Pedido_Cancelar por el cliente dueño (qa_cliente_a).
        - Luego, un SEGUNDO intento de cancelar el mismo pedido.
   3) QUÉ DEBERÍA PASAR
        - 1.ª cancelación: el stock vuelve al valor inicial, pedido en 6
          (Cancelado), pago en 4 (Reembolsado), 2 movimientos DEVOLUCION con
          idPedido, historial con 1, 2 y 6, y 2 filas de auditoría (1->2, 2->6).
        - 2.ª cancelación: error 50224, sin tocar stock, pago ni movimientos.
   4) EVIDENCIA: movimientos, estados y stock después de cada intento.
   ============================================================================= */
PRINT N'>>> PRUEBA 4: cancelación';

DECLARE @idUsrA INT = (SELECT idUsuario FROM dbo.USUARIO WHERE nombreUsuario = N'qa_cliente_a');
DECLARE @idCliA INT = (SELECT idCliente FROM dbo.CLIENTE WHERE correoCliente = N'qa.cliente.a@test.local');
DECLARE @idDirA INT = (SELECT TOP (1) idDireccion FROM dbo.DIRECCION WHERE idCliente = @idCliA);
DECLARE @p1 INT = (SELECT idProducto FROM dbo.PRODUCTO WHERE sku = N'QA-P1');
DECLARE @p2 INT = (SELECT idProducto FROM dbo.PRODUCTO WHERE sku = N'QA-P2');
DECLARE @ped4 INT, @err INT = NULL, @msg NVARCHAR(4000) = NULL;

DECLARE @s1Inicial INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p1);
DECLARE @s2Inicial INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p2);

EXEC dbo.sp_Carrito_AgregarProducto @idCliente = @idCliA, @idProducto = @p1, @cantidad = 3;
EXEC dbo.sp_Carrito_AgregarProducto @idCliente = @idCliA, @idProducto = @p2, @cantidad = 1;
EXEC dbo.sp_Pedido_Confirmar @idCliente = @idCliA, @idDireccion = @idDirA, @idMetodoPago = 2,
                             @idUsuario = @idUsrA, @idPedido = @ped4 OUTPUT;
INSERT #QA (clave, valor) VALUES (N'pedido4', @ped4);

DECLARE @s1Compra INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p1);
DECLARE @s2Compra INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p2);

-- Primera cancelación
EXEC dbo.sp_Pedido_Cancelar @idPedido = @ped4, @idUsuario = @idUsrA, @motivo = N'QA: el cliente se arrepintió';

DECLARE @s1Cancel INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p1);
DECLARE @s2Cancel INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p2);
DECLARE @nDevol1 INT = (SELECT COUNT(*) FROM dbo.MOVIMIENTO_INVENTARIO WHERE idPedido = @ped4 AND tipoMovimiento = N'DEVOLUCION');

INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'4', N'La compra descontó 3 de P1 y 1 de P2',
  CASE WHEN @s1Compra = @s1Inicial - 3 AND @s2Compra = @s2Inicial - 1 THEN N'OK' ELSE N'FALLO' END,
  CONCAT(N'P1 ', @s1Inicial, N'->', @s1Compra, N' | P2 ', @s2Inicial, N'->', @s2Compra)),
 (N'4', N'Cancelación: el stock volvió exactamente al valor inicial',
  CASE WHEN @s1Cancel = @s1Inicial AND @s2Cancel = @s2Inicial THEN N'OK' ELSE N'FALLO' END,
  CONCAT(N'P1=', @s1Cancel, N' (ini ', @s1Inicial, N') | P2=', @s2Cancel, N' (ini ', @s2Inicial, N')')),
 (N'4', N'Pedido pasó a 6 (Cancelado)',
  CASE WHEN (SELECT idEstadoPedido FROM dbo.PEDIDO WHERE idPedido = @ped4) = 6 THEN N'OK' ELSE N'FALLO' END, NULL),
 (N'4', N'Pago pasó a 4 (Reembolsado)',
  CASE WHEN (SELECT idEstadoPago FROM dbo.PAGO WHERE idPedido = @ped4) = 4 THEN N'OK' ELSE N'FALLO' END, NULL),
 (N'4', N'2 movimientos DEVOLUCION con idPedido (4 unidades en total)',
  CASE WHEN @nDevol1 = 2 AND (SELECT SUM(cantidad) FROM dbo.MOVIMIENTO_INVENTARIO
                                WHERE idPedido = @ped4 AND tipoMovimiento = N'DEVOLUCION') = 4
       THEN N'OK' ELSE N'FALLO' END, CONCAT(N'devoluciones=', @nDevol1)),
 (N'4', N'Historial con estados 1, 2 y 6',
  CASE WHEN (SELECT COUNT(*) FROM dbo.HISTORIAL_ESTADO_PEDIDO WHERE idPedido = @ped4 AND idEstadoPedido IN (1, 2, 6)) = 3
        AND (SELECT COUNT(*) FROM dbo.HISTORIAL_ESTADO_PEDIDO WHERE idPedido = @ped4) = 3
       THEN N'OK' ELSE N'FALLO' END, NULL),
 (N'4', N'Trigger: auditoría 1->2 y 2->6',
  CASE WHEN (SELECT COUNT(*) FROM dbo.AUDITORIA_ESTADO_PEDIDO WHERE idPedido = @ped4) = 2
        AND EXISTS (SELECT 1 FROM dbo.AUDITORIA_ESTADO_PEDIDO WHERE idPedido = @ped4 AND idEstadoAnterior = 2 AND idEstadoNuevo = 6)
       THEN N'OK' ELSE N'FALLO' END, NULL);

-- Segunda cancelación (debe fallar)
BEGIN TRY
    EXEC dbo.sp_Pedido_Cancelar @idPedido = @ped4, @idUsuario = @idUsrA, @motivo = N'QA: segundo intento';
END TRY
BEGIN CATCH
    SET @err = ERROR_NUMBER();  SET @msg = ERROR_MESSAGE();
END CATCH

DECLARE @s1Doble INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p1);
DECLARE @s2Doble INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p2);

INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'4', N'2.ª cancelación: lanzó el error 50224',
  CASE WHEN @err = 50224 THEN N'OK' ELSE N'FALLO' END, CONCAT(N'error=', @err, N' | ', @msg)),
 (N'4', N'2.ª cancelación: el stock NO se duplicó',
  CASE WHEN @s1Doble = @s1Cancel AND @s2Doble = @s2Cancel THEN N'OK' ELSE N'FALLO' END,
  CONCAT(N'P1=', @s1Doble, N' | P2=', @s2Doble)),
 (N'4', N'2.ª cancelación: siguen 2 DEVOLUCION y el pago sigue Reembolsado',
  CASE WHEN (SELECT COUNT(*) FROM dbo.MOVIMIENTO_INVENTARIO WHERE idPedido = @ped4 AND tipoMovimiento = N'DEVOLUCION') = 2
        AND (SELECT idEstadoPago FROM dbo.PAGO WHERE idPedido = @ped4) = 4
       THEN N'OK' ELSE N'FALLO' END, NULL);

-- 4) EVIDENCIA
SELECT N'PEDIDO' AS tabla, idPedido, idEstadoPedido FROM dbo.PEDIDO WHERE idPedido = @ped4;
SELECT N'PAGO' AS tabla, idEstadoPago, montoPago FROM dbo.PAGO WHERE idPedido = @ped4;
SELECT N'MOVIMIENTOS' AS tabla, tipoMovimiento, cantidad, motivo FROM dbo.MOVIMIENTO_INVENTARIO WHERE idPedido = @ped4 ORDER BY idMovimiento;
SELECT N'HISTORIAL' AS tabla, idEstadoPedido, observacion FROM dbo.HISTORIAL_ESTADO_PEDIDO WHERE idPedido = @ped4 ORDER BY idHistorial;
SELECT N'AUDITORIA' AS tabla, idEstadoAnterior, idEstadoNuevo, usuarioCambio FROM dbo.AUDITORIA_ESTADO_PEDIDO WHERE idPedido = @ped4 ORDER BY idAuditoriaEstado;
SELECT @err AS errorSegundoIntento, @msg AS mensajeSegundoIntento;
GO


/* =============================================================================
   PRUEBA 5 - CAMBIO DE ESTADO NO PERMITIDO
   1) DATOS INICIALES
        - Pedido del cliente A (P2 x1) llevado a 4 (Enviado) con
          sp_Pedido_CambiarEstado (2 -> 3 -> 4) por el administrador.
        - Se registran el estado, el historial (4 filas: 1,2,3,4) y la auditoría
          (3 filas) del pedido.
   2) QUÉ SE EJECUTA
        5a) Enviado -> Pendiente (4 -> 1).
        5b) Cambiar a Cancelado con CambiarEstado (debe usarse sp_Pedido_Cancelar).
        5c) Un usuario cliente intenta cambiar el estado (solo el admin puede).
        5d) Cancelar un pedido ya Enviado.
   3) QUÉ DEBERÍA PASAR
        - 5a: error 50220 "No se puede pasar de Enviado a Pendiente."
        - 5b: error 50221.  5c: error 50213.  5d: error 50223 y sin devolver stock.
        - En todos: estado, historial y auditoría quedan EXACTAMENTE igual.
   4) EVIDENCIA: estado, historial y auditoría después de los intentos.
   ============================================================================= */
PRINT N'>>> PRUEBA 5: cambios de estado no permitidos';

DECLARE @idAdmin INT = (SELECT idUsuario FROM dbo.USUARIO WHERE nombreUsuario = N'qa_admin');
DECLARE @idUsrA  INT = (SELECT idUsuario FROM dbo.USUARIO WHERE nombreUsuario = N'qa_cliente_a');
DECLARE @idCliA  INT = (SELECT idCliente FROM dbo.CLIENTE WHERE correoCliente = N'qa.cliente.a@test.local');
DECLARE @idDirA  INT = (SELECT TOP (1) idDireccion FROM dbo.DIRECCION WHERE idCliente = @idCliA);
DECLARE @p2 INT = (SELECT idProducto FROM dbo.PRODUCTO WHERE sku = N'QA-P2');
DECLARE @ped5 INT;
DECLARE @err INT, @msg NVARCHAR(4000);

EXEC dbo.sp_Carrito_AgregarProducto @idCliente = @idCliA, @idProducto = @p2, @cantidad = 1;
EXEC dbo.sp_Pedido_Confirmar @idCliente = @idCliA, @idDireccion = @idDirA, @idMetodoPago = 1,
                             @idUsuario = @idUsrA, @idPedido = @ped5 OUTPUT;
INSERT #QA (clave, valor) VALUES (N'pedido5', @ped5);

EXEC dbo.sp_Pedido_CambiarEstado @idPedido = @ped5, @idEstadoNuevo = 3, @idUsuario = @idAdmin, @observacion = N'QA: en preparación';
EXEC dbo.sp_Pedido_CambiarEstado @idPedido = @ped5, @idEstadoNuevo = 4, @idUsuario = @idAdmin, @observacion = N'QA: despachado';

DECLARE @estadoAntes INT = (SELECT idEstadoPedido FROM dbo.PEDIDO WHERE idPedido = @ped5);
DECLARE @histAntes   INT = (SELECT COUNT(*) FROM dbo.HISTORIAL_ESTADO_PEDIDO WHERE idPedido = @ped5);
DECLARE @audAntes    INT = (SELECT COUNT(*) FROM dbo.AUDITORIA_ESTADO_PEDIDO WHERE idPedido = @ped5);
DECLARE @stockAntes  INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p2);

INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'5', N'Preparación: el pedido llegó a Enviado (4) con historial 1,2,3,4 y 3 filas de auditoría',
  CASE WHEN @estadoAntes = 4 AND @histAntes = 4 AND @audAntes = 3 THEN N'OK' ELSE N'FALLO' END,
  CONCAT(N'estado=', @estadoAntes, N' historial=', @histAntes, N' auditoria=', @audAntes));

-- 5a) Enviado -> Pendiente
SET @err = NULL; SET @msg = NULL;
BEGIN TRY
    EXEC dbo.sp_Pedido_CambiarEstado @idPedido = @ped5, @idEstadoNuevo = 1, @idUsuario = @idAdmin, @observacion = N'QA: intento inválido';
END TRY
BEGIN CATCH
    SET @err = ERROR_NUMBER();  SET @msg = ERROR_MESSAGE();
END CATCH
INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'5a', N'Enviado -> Pendiente lanza 50220 con mensaje claro',
  CASE WHEN @err = 50220 AND @msg LIKE N'No se puede pasar de%a%' THEN N'OK' ELSE N'FALLO' END, CONCAT(N'error=', @err, N' | ', @msg));

-- 5b) A Cancelado con CambiarEstado
SET @err = NULL; SET @msg = NULL;
BEGIN TRY
    EXEC dbo.sp_Pedido_CambiarEstado @idPedido = @ped5, @idEstadoNuevo = 6, @idUsuario = @idAdmin, @observacion = N'QA: cancelar sin devolver stock';
END TRY
BEGIN CATCH
    SET @err = ERROR_NUMBER();  SET @msg = ERROR_MESSAGE();
END CATCH
INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'5b', N'Cambiar a Cancelado desde CambiarEstado lanza 50221',
  CASE WHEN @err = 50221 THEN N'OK' ELSE N'FALLO' END, CONCAT(N'error=', @err, N' | ', @msg));

-- 5c) Usuario cliente intenta cambiar estado (4 -> 5 sería válido, pero no es admin)
SET @err = NULL; SET @msg = NULL;
BEGIN TRY
    EXEC dbo.sp_Pedido_CambiarEstado @idPedido = @ped5, @idEstadoNuevo = 5, @idUsuario = @idUsrA, @observacion = N'QA: sin permiso';
END TRY
BEGIN CATCH
    SET @err = ERROR_NUMBER();  SET @msg = ERROR_MESSAGE();
END CATCH
INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'5c', N'Un usuario cliente no puede cambiar estados (50213)',
  CASE WHEN @err = 50213 THEN N'OK' ELSE N'FALLO' END, CONCAT(N'error=', @err, N' | ', @msg));

-- 5d) Cancelar un pedido Enviado
SET @err = NULL; SET @msg = NULL;
BEGIN TRY
    EXEC dbo.sp_Pedido_Cancelar @idPedido = @ped5, @idUsuario = @idAdmin, @motivo = N'QA: ya fue enviado';
END TRY
BEGIN CATCH
    SET @err = ERROR_NUMBER();  SET @msg = ERROR_MESSAGE();
END CATCH
INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'5d', N'Cancelar un pedido Enviado lanza 50223',
  CASE WHEN @err = 50223 THEN N'OK' ELSE N'FALLO' END, CONCAT(N'error=', @err, N' | ', @msg));

-- Nada cambió tras los 4 intentos fallidos
DECLARE @estadoDesp INT = (SELECT idEstadoPedido FROM dbo.PEDIDO WHERE idPedido = @ped5);
DECLARE @histDesp   INT = (SELECT COUNT(*) FROM dbo.HISTORIAL_ESTADO_PEDIDO WHERE idPedido = @ped5);
DECLARE @audDesp    INT = (SELECT COUNT(*) FROM dbo.AUDITORIA_ESTADO_PEDIDO WHERE idPedido = @ped5);
DECLARE @stockDesp  INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p2);

INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'5', N'Tras los intentos fallidos: estado, historial, auditoría y stock sin cambios',
  CASE WHEN @estadoDesp = @estadoAntes AND @histDesp = @histAntes AND @audDesp = @audAntes AND @stockDesp = @stockAntes
       THEN N'OK' ELSE N'FALLO' END,
  CONCAT(N'estado=', @estadoDesp, N' historial=', @histDesp, N' auditoria=', @audDesp, N' stock=', @stockDesp));

-- 4) EVIDENCIA
SELECT idPedido, idEstadoPedido FROM dbo.PEDIDO WHERE idPedido = @ped5;
SELECT idEstadoPedido, fechaCambio, observacion FROM dbo.HISTORIAL_ESTADO_PEDIDO WHERE idPedido = @ped5 ORDER BY idHistorial;
SELECT idEstadoAnterior, idEstadoNuevo, usuarioCambio FROM dbo.AUDITORIA_ESTADO_PEDIDO WHERE idPedido = @ped5 ORDER BY idAuditoriaEstado;
GO


/* =============================================================================
   PRUEBA 6 - UN CAMBIO DE PRECIO NO ALTERA PEDIDOS YA CONFIRMADOS
   1) DATOS INICIALES
        - Pedido de la PRUEBA 1 (P1 x2 a precio 10000, total 26500).
        - Sesión identificada con el usuario qa_admin (SESSION_CONTEXT).
   2) QUÉ SE EJECUTA
        - UPDATE del precio de catálogo de P1: 10000 -> 12000.
   3) QUÉ DEBERÍA PASAR
        - PRODUCTO.precioProducto = 12000.
        - DETALLE_PEDIDO y PEDIDO del pedido 1 NO cambian (precio 10000, subtotal
          20000, total 26500).
        - El trigger registra el cambio en AUDITORIA_PRECIO (10000 -> 12000) con
          usuarioCambio = 'qa_admin'.
   4) EVIDENCIA: catálogo vs histórico del pedido y la fila de auditoría.
   ============================================================================= */
PRINT N'>>> PRUEBA 6: cambio de precio de catálogo';

DECLARE @idAdmin INT = (SELECT idUsuario FROM dbo.USUARIO WHERE nombreUsuario = N'qa_admin');
DECLARE @p1 INT = (SELECT idProducto FROM dbo.PRODUCTO WHERE sku = N'QA-P1');
DECLARE @ped1 INT = (SELECT valor FROM #QA WHERE clave = N'pedido1');

DECLARE @precioDetAntes DECIMAL(12,2), @subDetAntes DECIMAL(12,2), @totPedAntes DECIMAL(12,2);
SELECT @precioDetAntes = precioUnitario, @subDetAntes = subtotal FROM dbo.DETALLE_PEDIDO WHERE idPedido = @ped1 AND idProducto = @p1;
SELECT @totPedAntes = totalPedido FROM dbo.PEDIDO WHERE idPedido = @ped1;
DECLARE @maxAud INT = ISNULL((SELECT MAX(idAuditoriaPrecio) FROM dbo.AUDITORIA_PRECIO), 0);

EXEC sys.sp_set_session_context @key = N'idUsuario', @value = @idAdmin;
UPDATE dbo.PRODUCTO SET precioProducto = 12000 WHERE idProducto = @p1;
EXEC sys.sp_set_session_context @key = N'idUsuario', @value = NULL;

DECLARE @precioCatalogo DECIMAL(12,2) = (SELECT precioProducto FROM dbo.PRODUCTO WHERE idProducto = @p1);
DECLARE @precioDetDesp DECIMAL(12,2), @subDetDesp DECIMAL(12,2), @totPedDesp DECIMAL(12,2);
SELECT @precioDetDesp = precioUnitario, @subDetDesp = subtotal FROM dbo.DETALLE_PEDIDO WHERE idPedido = @ped1 AND idProducto = @p1;
SELECT @totPedDesp = totalPedido FROM dbo.PEDIDO WHERE idPedido = @ped1;

INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'6', N'El catálogo ahora muestra 12000',
  CASE WHEN @precioCatalogo = 12000 THEN N'OK' ELSE N'FALLO' END, CONCAT(N'precio=', @precioCatalogo)),
 (N'6', N'El detalle del pedido 1 conserva el precio histórico 10000 y subtotal 20000',
  CASE WHEN @precioDetAntes = 10000 AND @precioDetDesp = 10000 AND @subDetDesp = @subDetAntes AND @subDetDesp = 20000
       THEN N'OK' ELSE N'FALLO' END, CONCAT(N'precioDet=', @precioDetDesp, N' subtotalDet=', @subDetDesp)),
 (N'6', N'El total del pedido 1 no cambió (26500)',
  CASE WHEN @totPedDesp = @totPedAntes AND @totPedDesp = 26500 THEN N'OK' ELSE N'FALLO' END, CONCAT(N'total=', @totPedDesp)),
 (N'6', N'Trigger: auditoría 10000 -> 12000 con usuario qa_admin',
  CASE WHEN (SELECT COUNT(*) FROM dbo.AUDITORIA_PRECIO WHERE idAuditoriaPrecio > @maxAud AND idProducto = @p1
               AND precioAnterior = 10000 AND precioNuevo = 12000 AND usuarioCambio = N'qa_admin') = 1
       THEN N'OK' ELSE N'FALLO' END, NULL);

-- 4) EVIDENCIA
SELECT N'Catálogo' AS origen, precioProducto AS precio FROM dbo.PRODUCTO WHERE idProducto = @p1
UNION ALL
SELECT N'Pedido 1 (histórico)', precioUnitario FROM dbo.DETALLE_PEDIDO WHERE idPedido = @ped1 AND idProducto = @p1;
SELECT idProducto, precioAnterior, precioNuevo, fechaCambio, usuarioCambio FROM dbo.AUDITORIA_PRECIO WHERE idAuditoriaPrecio > @maxAud;
GO


/* =============================================================================
   PRUEBA 7 - DATOS DUPLICADOS RECHAZADOS POR UNIQUE
   1) DATOS INICIALES
        - Ya existen el SKU 'QA-P1' y el correo 'qa.cliente.a@test.local'.
   2) QUÉ SE EJECUTA
        7a) INSERT directo en PRODUCTO con el SKU repetido.
        7b) INSERT directo en CLIENTE con el correo repetido.
        7c) sp_Producto_Insertar con el SKU repetido (mensaje amigable del SP).
   3) QUÉ DEBERÍA PASAR
        - 7a y 7b: SQL Server rechaza con el error 2627 (violación de UNIQUE).
        - 7c: el SP lanza 50102 antes de llegar a la base.
        - No se inserta ninguna fila nueva.
   4) EVIDENCIA: conteos de filas por SKU y por correo.
   ============================================================================= */
PRINT N'>>> PRUEBA 7: duplicados';

DECLARE @idAdmin INT = (SELECT idUsuario FROM dbo.USUARIO WHERE nombreUsuario = N'qa_admin');
DECLARE @idMarca INT = (SELECT idMarca FROM dbo.PRODUCTO WHERE sku = N'QA-P1');
DECLARE @idCat   INT = (SELECT idCategoria FROM dbo.PRODUCTO WHERE sku = N'QA-P1');
DECLARE @err INT, @msg NVARCHAR(4000), @idNuevo INT;

-- 7a) SKU repetido (directo a la tabla)
SET @err = NULL; SET @msg = NULL;
BEGIN TRY
    INSERT INTO dbo.PRODUCTO (idMarca, idCategoria, sku, nombreProducto, precioProducto, costoProducto)
    VALUES (@idMarca, @idCat, N'QA-P1', N'QA Producto duplicado', 1000, 500);
END TRY
BEGIN CATCH
    SET @err = ERROR_NUMBER();  SET @msg = ERROR_MESSAGE();
END CATCH
INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'7a', N'SKU repetido rechazado por UNIQUE (2627 / 2601)',
  CASE WHEN @err IN (2627, 2601) THEN N'OK' ELSE N'FALLO' END, CONCAT(N'error=', @err, N' | ', @msg));

-- 7b) Correo repetido (directo a la tabla)
SET @err = NULL; SET @msg = NULL;
BEGIN TRY
    INSERT INTO dbo.CLIENTE (nombreCliente, apellidoCliente, correoCliente)
    VALUES (N'QA', N'Duplicado', N'qa.cliente.a@test.local');
END TRY
BEGIN CATCH
    SET @err = ERROR_NUMBER();  SET @msg = ERROR_MESSAGE();
END CATCH
INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'7b', N'Correo repetido rechazado por UNIQUE (2627 / 2601)',
  CASE WHEN @err IN (2627, 2601) THEN N'OK' ELSE N'FALLO' END, CONCAT(N'error=', @err, N' | ', @msg));

-- 7c) SKU repetido a través del SP
SET @err = NULL; SET @msg = NULL;
BEGIN TRY
    EXEC dbo.sp_Producto_Insertar @idMarca = @idMarca, @idCategoria = @idCat, @sku = N'QA-P1',
         @nombreProducto = N'QA Producto duplicado', @descripcionProducto = NULL,
         @precioProducto = 1000, @costoProducto = 500, @stockMinimo = 0, @cantidadInicial = 0,
         @urlImagenPrincipal = NULL, @idUsuario = @idAdmin, @idProducto = @idNuevo OUTPUT;
END TRY
BEGIN CATCH
    SET @err = ERROR_NUMBER();  SET @msg = ERROR_MESSAGE();
END CATCH
INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'7c', N'sp_Producto_Insertar con SKU repetido lanza 50102',
  CASE WHEN @err = 50102 THEN N'OK' ELSE N'FALLO' END, CONCAT(N'error=', @err, N' | ', @msg));

INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'7', N'No se insertó ninguna fila duplicada',
  CASE WHEN (SELECT COUNT(*) FROM dbo.PRODUCTO WHERE sku = N'QA-P1') = 1
        AND (SELECT COUNT(*) FROM dbo.CLIENTE WHERE correoCliente = N'qa.cliente.a@test.local') = 1
       THEN N'OK' ELSE N'FALLO' END, NULL);

-- 4) EVIDENCIA
SELECT N'Productos con SKU QA-P1' AS consulta, COUNT(*) AS filas FROM dbo.PRODUCTO WHERE sku = N'QA-P1'
UNION ALL
SELECT N'Clientes con correo qa.cliente.a@test.local', COUNT(*) FROM dbo.CLIENTE WHERE correoCliente = N'qa.cliente.a@test.local';
GO


/* =============================================================================
   PRUEBA 8 - TRIGGERS CON UPDATE MULTI-FILA
   1) DATOS INICIALES
        - Productos P1, P2, P4 y tres pedidos en estado 2 (el pedido 1 más dos
          pedidos nuevos de P2 creados aquí). Sesión identificada como qa_admin.
   2) QUÉ SE EJECUTA
        8a) UN update: precio + 500 en P1, P2 y P4.
        8b) UN update que deja el precio igual en las 3 filas.
        8c) UN update mixto: P1 igual, P2 y P4 cambian (+1).
        8d) UN update: estado 2 -> 3 en los 3 pedidos.
        8e) UN update que deja el estado igual en los 3 pedidos.
   3) QUÉ DEBERÍA PASAR
        - 8a: 3 filas de auditoría (una por producto, anterior/nuevo correctos).
        - 8b: 0 filas.  8c: 2 filas (P2 y P4; P1 no).
        - 8d: 3 filas (2 -> 3).  8e: 0 filas.
        - usuarioCambio = 'qa_admin' (SESSION_CONTEXT) en todas.
        (8d/8e son UPDATE directos para probar el trigger; no pasan por
         sp_Pedido_CambiarEstado, por eso no generan historial.)
   4) EVIDENCIA: las filas de auditoría generadas por cada update.
   ============================================================================= */
PRINT N'>>> PRUEBA 8: triggers multi-fila';

DECLARE @idAdmin INT = (SELECT idUsuario FROM dbo.USUARIO WHERE nombreUsuario = N'qa_admin');
DECLARE @idUsrA  INT = (SELECT idUsuario FROM dbo.USUARIO WHERE nombreUsuario = N'qa_cliente_a');
DECLARE @idCliA  INT = (SELECT idCliente FROM dbo.CLIENTE WHERE correoCliente = N'qa.cliente.a@test.local');
DECLARE @idDirA  INT = (SELECT TOP (1) idDireccion FROM dbo.DIRECCION WHERE idCliente = @idCliA);
DECLARE @p1 INT = (SELECT idProducto FROM dbo.PRODUCTO WHERE sku = N'QA-P1');
DECLARE @p2 INT = (SELECT idProducto FROM dbo.PRODUCTO WHERE sku = N'QA-P2');
DECLARE @p4 INT = (SELECT idProducto FROM dbo.PRODUCTO WHERE sku = N'QA-P4');
DECLARE @ped1 INT = (SELECT valor FROM #QA WHERE clave = N'pedido1');
DECLARE @pa INT, @pb INT, @max INT;

-- Dos pedidos nuevos (antes de tocar los precios, para que conserven precio 5000)
EXEC dbo.sp_Carrito_AgregarProducto @idCliente = @idCliA, @idProducto = @p2, @cantidad = 1;
EXEC dbo.sp_Pedido_Confirmar @idCliente = @idCliA, @idDireccion = @idDirA, @idMetodoPago = 1, @idUsuario = @idUsrA, @idPedido = @pa OUTPUT;
EXEC dbo.sp_Carrito_AgregarProducto @idCliente = @idCliA, @idProducto = @p2, @cantidad = 1;
EXEC dbo.sp_Pedido_Confirmar @idCliente = @idCliA, @idDireccion = @idDirA, @idMetodoPago = 1, @idUsuario = @idUsrA, @idPedido = @pb OUTPUT;
INSERT #QA (clave, valor) VALUES (N'pedido8a', @pa), (N'pedido8b', @pb);

EXEC sys.sp_set_session_context @key = N'idUsuario', @value = @idAdmin;

-- 8a) Precio +500 en 3 productos con UN solo UPDATE
SET @max = ISNULL((SELECT MAX(idAuditoriaPrecio) FROM dbo.AUDITORIA_PRECIO), 0);
UPDATE dbo.PRODUCTO SET precioProducto = precioProducto + 500 WHERE idProducto IN (@p1, @p2, @p4);
INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'8a', N'UN update de precio en 3 productos genera 3 filas de auditoría (+500, usuario qa_admin)',
  CASE WHEN (SELECT COUNT(*) FROM dbo.AUDITORIA_PRECIO WHERE idAuditoriaPrecio > @max AND idProducto IN (@p1, @p2, @p4)
               AND precioNuevo - precioAnterior = 500 AND usuarioCambio = N'qa_admin') = 3
       THEN N'OK' ELSE N'FALLO' END,
  CONCAT(N'filas nuevas=', (SELECT COUNT(*) FROM dbo.AUDITORIA_PRECIO WHERE idAuditoriaPrecio > @max)));
SELECT N'8a' AS prueba, idProducto, precioAnterior, precioNuevo, usuarioCambio FROM dbo.AUDITORIA_PRECIO WHERE idAuditoriaPrecio > @max ORDER BY idProducto;

-- 8b) Mismo precio en 3 filas: no debe auditar nada
SET @max = ISNULL((SELECT MAX(idAuditoriaPrecio) FROM dbo.AUDITORIA_PRECIO), 0);
UPDATE dbo.PRODUCTO SET precioProducto = precioProducto WHERE idProducto IN (@p1, @p2, @p4);
INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'8b', N'UPDATE que deja el precio igual no genera auditoría',
  CASE WHEN (SELECT COUNT(*) FROM dbo.AUDITORIA_PRECIO WHERE idAuditoriaPrecio > @max) = 0 THEN N'OK' ELSE N'FALLO' END, NULL);

-- 8c) Mixto: P1 igual; P2 y P4 +1  (solo se auditan las que cambian)
SET @max = ISNULL((SELECT MAX(idAuditoriaPrecio) FROM dbo.AUDITORIA_PRECIO), 0);
UPDATE dbo.PRODUCTO
   SET precioProducto = CASE WHEN idProducto = @p1 THEN precioProducto ELSE precioProducto + 1 END
 WHERE idProducto IN (@p1, @p2, @p4);
INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'8c', N'UPDATE mixto: solo se auditan P2 y P4 (2 filas), no P1',
  CASE WHEN (SELECT COUNT(*) FROM dbo.AUDITORIA_PRECIO WHERE idAuditoriaPrecio > @max) = 2
        AND NOT EXISTS (SELECT 1 FROM dbo.AUDITORIA_PRECIO WHERE idAuditoriaPrecio > @max AND idProducto = @p1)
       THEN N'OK' ELSE N'FALLO' END,
  CONCAT(N'filas nuevas=', (SELECT COUNT(*) FROM dbo.AUDITORIA_PRECIO WHERE idAuditoriaPrecio > @max)));
SELECT N'8c' AS prueba, idProducto, precioAnterior, precioNuevo FROM dbo.AUDITORIA_PRECIO WHERE idAuditoriaPrecio > @max ORDER BY idProducto;

-- 8d) Estado 2 -> 3 en 3 pedidos con UN solo UPDATE
DECLARE @maxE INT = ISNULL((SELECT MAX(idAuditoriaEstado) FROM dbo.AUDITORIA_ESTADO_PEDIDO), 0);
UPDATE dbo.PEDIDO SET idEstadoPedido = 3 WHERE idPedido IN (@ped1, @pa, @pb) AND idEstadoPedido = 2;
INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'8d', N'UN update de estado en 3 pedidos genera 3 filas de auditoría (2 -> 3, usuario qa_admin)',
  CASE WHEN (SELECT COUNT(*) FROM dbo.AUDITORIA_ESTADO_PEDIDO WHERE idAuditoriaEstado > @maxE AND idPedido IN (@ped1, @pa, @pb)
               AND idEstadoAnterior = 2 AND idEstadoNuevo = 3 AND usuarioCambio = N'qa_admin') = 3
       THEN N'OK' ELSE N'FALLO' END,
  CONCAT(N'filas nuevas=', (SELECT COUNT(*) FROM dbo.AUDITORIA_ESTADO_PEDIDO WHERE idAuditoriaEstado > @maxE)));
SELECT N'8d' AS prueba, idPedido, idEstadoAnterior, idEstadoNuevo, usuarioCambio FROM dbo.AUDITORIA_ESTADO_PEDIDO WHERE idAuditoriaEstado > @maxE ORDER BY idPedido;

-- 8e) Mismo estado: no debe auditar nada
SET @maxE = ISNULL((SELECT MAX(idAuditoriaEstado) FROM dbo.AUDITORIA_ESTADO_PEDIDO), 0);
UPDATE dbo.PEDIDO SET idEstadoPedido = idEstadoPedido WHERE idPedido IN (@ped1, @pa, @pb);
INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'8e', N'UPDATE que deja el estado igual no genera auditoría',
  CASE WHEN (SELECT COUNT(*) FROM dbo.AUDITORIA_ESTADO_PEDIDO WHERE idAuditoriaEstado > @maxE) = 0 THEN N'OK' ELSE N'FALLO' END, NULL);

EXEC sys.sp_set_session_context @key = N'idUsuario', @value = NULL;
GO


/* =============================================================================
   PRUEBA 9 - VISTAS Y REPORTES (04_vistas.sql, Persona 4)
   1) DATOS INICIALES
        - Los pedidos QA de las pruebas anteriores. El pedido 4 está cancelado
          (estado 6) y NO debe contar como venta.
        - Stock: P3 = 1 y P4 = 2 (mínimo 5 en ambos); P1 y P2 con stock de sobra;
          P5 y P6 con mínimo 0.
   2) QUÉ SE EJECUTA
        - 9a) Consulta "esperada" calculada directo de las tablas base.
        - 9c) Reporte real: vw_VentasDetalle agrupada por SKU.
        - 9d) vw_VentasDetalle: sin pedido cancelado y con costo histórico.
        - 9e) vw_ResumenComercial del mes actual contra su propia base.
        - 9b) sp_Inventario_BajoMinimo (lee vw_ExistenciasBajas).
   3) QUÉ DEBERÍA PASAR
        - Esperado: P1 = 2 unidades / 20000 (precio histórico, pedido cancelado
          excluido); P2 = 4 unidades / 19000.
        - La vista devuelve lo mismo (EXCEPT en ambos sentidos, 0 diferencias).
        - Pedido 1: utilidad P1 = 20000 - 2 x 6000 = 8000; P2 = 4000 - 3000 = 1000.
        - vw_ResumenComercial: ventas, pedidos y ticket promedio del mes coinciden
          con lo recalculado desde vw_VentasDetalle.
        - Entre los productos QA, sp_Inventario_BajoMinimo lista solo QA-P3
          (faltan 4) y QA-P4 (faltan 3).
   4) EVIDENCIA: esperado vs. real y las filas de existencias bajas QA.
   ============================================================================= */
PRINT N'>>> PRUEBA 9: vistas y reportes';

IF OBJECT_ID('tempdb..#Esperado') IS NOT NULL DROP TABLE #Esperado;
IF OBJECT_ID('tempdb..#ReporteReal') IS NOT NULL DROP TABLE #ReporteReal;
CREATE TABLE #Esperado    (sku NVARCHAR(30) PRIMARY KEY, unidades INT NOT NULL, ventaNeta DECIMAL(14,2) NOT NULL);
CREATE TABLE #ReporteReal (sku NVARCHAR(30) PRIMARY KEY, unidades INT NOT NULL, ventaNeta DECIMAL(14,2) NOT NULL);

DECLARE @ped1 INT = (SELECT valor FROM #QA WHERE clave = N'pedido1');
DECLARE @ped4 INT = (SELECT valor FROM #QA WHERE clave = N'pedido4');

-- 9a) Esperado: ventas netas por producto QA, sin pedidos cancelados (estado 6)
INSERT INTO #Esperado (sku, unidades, ventaNeta)
SELECT pr.sku, SUM(dp.cantidad), SUM(dp.subtotal)
FROM dbo.DETALLE_PEDIDO AS dp
INNER JOIN dbo.PEDIDO   AS pe ON pe.idPedido   = dp.idPedido
INNER JOIN dbo.PRODUCTO AS pr ON pr.idProducto = dp.idProducto
INNER JOIN dbo.CLIENTE  AS c  ON c.idCliente   = pe.idCliente
WHERE c.correoCliente LIKE N'qa.%@test.local'
  AND pe.idEstadoPedido <> 6
GROUP BY pr.sku;

SELECT N'ESPERADO (tablas base)' AS origen, sku, unidades, ventaNeta FROM #Esperado ORDER BY sku;

INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'9a', N'Esperado P1: 2 unidades y 20000 (precio histórico, sin el pedido cancelado)',
  CASE WHEN EXISTS (SELECT 1 FROM #Esperado WHERE sku = N'QA-P1' AND unidades = 2 AND ventaNeta = 20000) THEN N'OK' ELSE N'FALLO' END,
  (SELECT CONCAT(N'unidades=', unidades, N' venta=', ventaNeta) FROM #Esperado WHERE sku = N'QA-P1')),
 (N'9a', N'Esperado P2: 4 unidades y 19000 (4000 con promo + 3 x 5000)',
  CASE WHEN EXISTS (SELECT 1 FROM #Esperado WHERE sku = N'QA-P2' AND unidades = 4 AND ventaNeta = 19000) THEN N'OK' ELSE N'FALLO' END,
  (SELECT CONCAT(N'unidades=', unidades, N' venta=', ventaNeta) FROM #Esperado WHERE sku = N'QA-P2'));

-- 9c) Reporte real: vw_VentasDetalle (ingreso = subtotal de la línea, sin envío)
INSERT INTO #ReporteReal (sku, unidades, ventaNeta)
SELECT v.sku, SUM(v.cantidad), SUM(v.ingreso)
FROM dbo.vw_VentasDetalle AS v
WHERE v.sku LIKE N'QA-%'
GROUP BY v.sku;

SELECT N'REAL (vw_VentasDetalle)' AS origen, sku, unidades, ventaNeta FROM #ReporteReal ORDER BY sku;

DECLARE @difReporte INT =
    (SELECT COUNT(*) FROM (SELECT sku, unidades, ventaNeta FROM #Esperado
                           EXCEPT SELECT sku, unidades, ventaNeta FROM #ReporteReal) x)
  + (SELECT COUNT(*) FROM (SELECT sku, unidades, ventaNeta FROM #ReporteReal
                           EXCEPT SELECT sku, unidades, ventaNeta FROM #Esperado) y);

INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'9c', N'vw_VentasDetalle coincide con lo esperado (0 diferencias)',
  CASE WHEN @difReporte = 0 THEN N'OK' ELSE N'FALLO' END, CONCAT(N'diferencias=', @difReporte));

-- 9d) Sin pedidos cancelados y con costo/utilidad históricos (pedido 1)
INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'9d', N'vw_VentasDetalle no incluye el pedido cancelado (4)',
  CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.vw_VentasDetalle WHERE idPedido = @ped4) THEN N'OK' ELSE N'FALLO' END, NULL),
 (N'9d', N'vw_VentasDetalle pedido 1: P1 costo 12000 y utilidad 8000; P2 costo 3000 y utilidad 1000',
  CASE WHEN EXISTS (SELECT 1 FROM dbo.vw_VentasDetalle WHERE idPedido = @ped1 AND sku = N'QA-P1'
                       AND ingreso = 20000 AND costo = 12000 AND utilidad = 8000)
        AND EXISTS (SELECT 1 FROM dbo.vw_VentasDetalle WHERE idPedido = @ped1 AND sku = N'QA-P2'
                       AND ingreso = 4000 AND costo = 3000 AND utilidad = 1000)
       THEN N'OK' ELSE N'FALLO' END, NULL);

-- 9e) Resumen comercial del mes actual contra lo recalculado desde la vista base
DECLARE @anio INT = YEAR(SYSDATETIME()), @mes INT = MONTH(SYSDATETIME());
DECLARE @ventasVista DECIMAL(14,2), @pedidosVista INT, @ticketVista DECIMAL(12,2);
SELECT @ventasVista = ventas, @pedidosVista = cantidadPedidos, @ticketVista = ticketPromedio
FROM dbo.vw_ResumenComercial WHERE anio = @anio AND mes = @mes;
DECLARE @ventasBase DECIMAL(14,2), @pedidosBase INT;
SELECT @ventasBase = SUM(ingreso), @pedidosBase = COUNT(DISTINCT idPedido)
FROM dbo.vw_VentasDetalle WHERE YEAR(fechaPedido) = @anio AND MONTH(fechaPedido) = @mes;

INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'9e', N'vw_ResumenComercial del mes actual: ventas, pedidos y ticket promedio coinciden con vw_VentasDetalle',
  CASE WHEN @ventasVista = @ventasBase AND @pedidosVista = @pedidosBase
        AND @ticketVista = CAST(@ventasBase / NULLIF(@pedidosBase, 0) AS DECIMAL(12,2)) THEN N'OK' ELSE N'FALLO' END,
  CONCAT(N'ventas=', @ventasVista, N'/', @ventasBase, N' pedidos=', @pedidosVista, N'/', @pedidosBase, N' ticket=', @ticketVista));

SELECT N'vw_ResumenComercial (mes actual)' AS origen, anio, mes, ventas, cantidadPedidos, ticketPromedio
FROM dbo.vw_ResumenComercial WHERE anio = @anio AND mes = @mes;
GO

-- 9b) sp_Inventario_BajoMinimo (vw_ExistenciasBajas): QA-P3 (1 < 5, faltan 4) y QA-P4 (2 < 5, faltan 3)
IF OBJECT_ID('tempdb..#BajoMin') IS NOT NULL DROP TABLE #BajoMin;
CREATE TABLE #BajoMin (idProducto INT, sku NVARCHAR(30), nombreProducto NVARCHAR(150),
                       cantidadDisponible INT, stockMinimo INT, unidadesFaltantes INT);
DECLARE @errB INT = NULL, @msgB NVARCHAR(4000) = NULL;
BEGIN TRY
    INSERT INTO #BajoMin EXEC dbo.sp_Inventario_BajoMinimo;      -- falla si las columnas no coinciden (p. ej. si apareciera el costo)
END TRY
BEGIN CATCH
    SET @errB = ERROR_NUMBER();  SET @msgB = ERROR_MESSAGE();
END CATCH

INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'9b', N'sp_Inventario_BajoMinimo se ejecuta sin error y con las columnas esperadas (sin costo)',
  CASE WHEN @errB IS NULL THEN N'OK' ELSE N'FALLO' END, CONCAT(N'error=', ISNULL(CAST(@errB AS NVARCHAR(20)), N'ninguno'), N' | ', ISNULL(@msgB, N''))),
 (N'9b', N'Entre los productos QA solo aparecen QA-P3 (faltan 4) y QA-P4 (faltan 3)',
  CASE WHEN (SELECT COUNT(*) FROM #BajoMin WHERE sku LIKE N'QA-%') = 2
        AND EXISTS (SELECT 1 FROM #BajoMin WHERE sku = N'QA-P3' AND unidadesFaltantes = 4)
        AND EXISTS (SELECT 1 FROM #BajoMin WHERE sku = N'QA-P4' AND unidadesFaltantes = 3)
       THEN N'OK' ELSE N'FALLO' END,
  (SELECT CONCAT(N'productos QA bajo mínimo=', COUNT(*)) FROM #BajoMin WHERE sku LIKE N'QA-%'));

SELECT N'sp_Inventario_BajoMinimo (solo QA)' AS origen, * FROM #BajoMin WHERE sku LIKE N'QA-%' ORDER BY unidadesFaltantes DESC;
GO


/* =============================================================================
   PRUEBA 10 - CONCURRENCIA / PROTECCIÓN CONTRA SOBREVENTA
   10A (AUTOMÁTICA, una sola ventana): la última unidad se vende una sola vez.
     1) DATOS INICIALES: P6 con stock 1; clientes C1 y C2 con P6 x1 en su carrito
        (ambos carritos son válidos al agregar porque hay 1 unidad).
     2) QUÉ SE EJECUTA: sp_Pedido_Confirmar de C1 y luego de C2.
     3) QUÉ DEBERÍA PASAR: C1 compra; C2 falla con 50205; stock final 0 (nunca
        negativo); un solo pedido contiene a P6; una sola SALIDA.
     4) EVIDENCIA: stock, pedidos y movimientos de P6.
   10B (MANUAL, dos ventanas de SSMS): ver la guía más abajo.
   ============================================================================= */
PRINT N'>>> PRUEBA 10A: ultima unidad en secuencia';

DECLARE @idAdmin INT = (SELECT idUsuario FROM dbo.USUARIO WHERE nombreUsuario = N'qa_admin');
DECLARE @c1 INT = (SELECT idCliente FROM dbo.CLIENTE WHERE correoCliente = N'qa.cliente.c1@test.local');
DECLARE @c2 INT = (SELECT idCliente FROM dbo.CLIENTE WHERE correoCliente = N'qa.cliente.c2@test.local');
DECLARE @d1 INT = (SELECT TOP (1) idDireccion FROM dbo.DIRECCION WHERE idCliente = @c1);
DECLARE @d2 INT = (SELECT TOP (1) idDireccion FROM dbo.DIRECCION WHERE idCliente = @c2);
DECLARE @p6 INT = (SELECT idProducto FROM dbo.PRODUCTO WHERE sku = N'QA-P6');
DECLARE @pedC1 INT, @pedC2 INT, @err INT = NULL, @msg NVARCHAR(4000) = NULL;

EXEC dbo.sp_Carrito_AgregarProducto @idCliente = @c1, @idProducto = @p6, @cantidad = 1;
EXEC dbo.sp_Carrito_AgregarProducto @idCliente = @c2, @idProducto = @p6, @cantidad = 1;

-- Compra de C1 (debe funcionar)
EXEC dbo.sp_Pedido_Confirmar @idCliente = @c1, @idDireccion = @d1, @idMetodoPago = 1, @idUsuario = @idAdmin, @idPedido = @pedC1 OUTPUT;
INSERT #QA (clave, valor) VALUES (N'pedido10a', @pedC1);

-- Compra de C2 (debe fallar: ya no hay unidades)
BEGIN TRY
    EXEC dbo.sp_Pedido_Confirmar @idCliente = @c2, @idDireccion = @d2, @idMetodoPago = 1, @idUsuario = @idAdmin, @idPedido = @pedC2 OUTPUT;
END TRY
BEGIN CATCH
    SET @err = ERROR_NUMBER();  SET @msg = ERROR_MESSAGE();
END CATCH

DECLARE @stockP6 INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p6);
DECLARE @nPedidosP6 INT = (SELECT COUNT(DISTINCT dp.idPedido) FROM dbo.DETALLE_PEDIDO dp WHERE dp.idProducto = @p6);
DECLARE @nSalidasP6 INT = (SELECT COUNT(*) FROM dbo.MOVIMIENTO_INVENTARIO m INNER JOIN dbo.INVENTARIO i ON i.idInventario = m.idInventario
                            WHERE i.idProducto = @p6 AND m.tipoMovimiento = N'SALIDA');

INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'10A', N'La compra de C1 se completó',
  CASE WHEN @pedC1 IS NOT NULL THEN N'OK' ELSE N'FALLO' END, CONCAT(N'pedidoC1=', @pedC1)),
 (N'10A', N'La compra de C2 falló con 50205 y @idPedido quedó NULL',
  CASE WHEN @err = 50205 AND @pedC2 IS NULL THEN N'OK' ELSE N'FALLO' END, CONCAT(N'error=', @err, N' | ', @msg)),
 (N'10A', N'Sin sobreventa: stock final 0 (no negativo), 1 pedido y 1 SALIDA de P6',
  CASE WHEN @stockP6 = 0 AND @nPedidosP6 = 1 AND @nSalidasP6 = 1 THEN N'OK' ELSE N'FALLO' END,
  CONCAT(N'stock=', @stockP6, N' pedidos=', @nPedidosP6, N' salidas=', @nSalidasP6));

-- 4) EVIDENCIA
SELECT N'P6' AS producto, @stockP6 AS stockFinal, @nPedidosP6 AS pedidosConP6, @nSalidasP6 AS salidasP6, @err AS errorC2, @msg AS mensajeC2;

-- Limpieza de la prueba: el carrito fallido de C2 se abandona (queda libre para 10B)
UPDATE dbo.CARRITO SET idEstadoCarrito = 2 WHERE idCliente = @c2 AND idEstadoCarrito = 1;

-- Preparación de 10B: P5 (stock 1) en el carrito de C1 y de C2
DECLARE @p5 INT = (SELECT idProducto FROM dbo.PRODUCTO WHERE sku = N'QA-P5');
EXEC dbo.sp_Carrito_AgregarProducto @idCliente = @c1, @idProducto = @p5, @cantidad = 1;
EXEC dbo.sp_Carrito_AgregarProducto @idCliente = @c2, @idProducto = @p5, @cantidad = 1;
PRINT N'10B preparada: C1 y C2 tienen QA-P5 x1 en su carrito (stock de QA-P5 = 1). Siga la guía de abajo.';
GO

/* -----------------------------------------------------------------------------
   PRUEBA 10B - GUÍA DE EJECUCIÓN EN DOS SESIONES (SSMS)
   1) DATOS INICIALES
        - QA-P5 con stock 1; C1 y C2 tienen QA-P5 x1 en su carrito (preparado
          arriba). Dos compras simultáneas por la última unidad.
   2) QUÉ SE EJECUTA
        - Abra DOS ventanas nuevas de SSMS (Sesión 1 y Sesión 2), conectadas a
          tiendaDeportiva.
        - Pegue el script de la SESIÓN 1 y el de la SESIÓN 2 (abajo).
        - Ejecute la Sesión 1 y, MIENTRAS espera sus 10 segundos, ejecute la
          Sesión 2 (dentro de esos 10 s).
   3) QUÉ DEBERÍA PASAR
        - Sesión 1: la compra se completa; mantiene los bloqueos 10 segundos
          porque la transacción externa no se confirma hasta el COMMIT final.
        - Sesión 2: se QUEDA ESPERANDO (bloqueada en INVENTARIO por el UPDLOCK de
          la Sesión 1) hasta que la Sesión 1 hace COMMIT; entonces lee stock 0 y
          falla con 50205 "No hay suficiente stock de QA Producto 5...".
          La columna segundosEsperados debería ser cercana a 10.
        - Resultado final: solo UNA compra se completa; stock 0; sin sobreventa.
   4) EVIDENCIA
        - Consulta de verificación de la sección siguiente (ejecútela después).

   Por qué funciona la espera: sp_Pedido_Confirmar hace su propio
   BEGIN/COMMIT, pero al estar dentro de una transacción externa su COMMIT solo
   baja @@TRANCOUNT de 2 a 1: el commit real (y la liberación de bloqueos) ocurre
   en el COMMIT externo, después del WAITFOR.

   ===== SESIÓN 1 (pegar en la ventana 1) =====
   USE tiendaDeportiva;
   DECLARE @idAdmin INT = (SELECT idUsuario FROM dbo.USUARIO WHERE nombreUsuario = N'qa_admin');
   DECLARE @c1 INT = (SELECT idCliente FROM dbo.CLIENTE WHERE correoCliente = N'qa.cliente.c1@test.local');
   DECLARE @d1 INT = (SELECT TOP (1) idDireccion FROM dbo.DIRECCION WHERE idCliente = @c1);
   DECLARE @idPedido INT;

   BEGIN TRANSACTION;                                   -- transacción externa
   EXEC dbo.sp_Pedido_Confirmar @idCliente = @c1, @idDireccion = @d1, @idMetodoPago = 1,
                                @idUsuario = @idAdmin, @idPedido = @idPedido OUTPUT;
   SELECT @idPedido AS pedidoSesion1, SYSDATETIME() AS compraHechaAntesDelCommit;
   WAITFOR DELAY '00:00:10';                            -- ventana para lanzar la Sesión 2
   COMMIT TRANSACTION;
   SELECT SYSDATETIME() AS commitSesion1;

   ===== SESIÓN 2 (pegar en la ventana 2; ejecutar durante los 10 s) =====
   USE tiendaDeportiva;
   DECLARE @idAdmin INT = (SELECT idUsuario FROM dbo.USUARIO WHERE nombreUsuario = N'qa_admin');
   DECLARE @c2 INT = (SELECT idCliente FROM dbo.CLIENTE WHERE correoCliente = N'qa.cliente.c2@test.local');
   DECLARE @d2 INT = (SELECT TOP (1) idDireccion FROM dbo.DIRECCION WHERE idCliente = @c2);
   DECLARE @idPedido INT, @t0 DATETIME2 = SYSDATETIME();

   BEGIN TRY
       EXEC dbo.sp_Pedido_Confirmar @idCliente = @c2, @idDireccion = @d2, @idMetodoPago = 1,
                                    @idUsuario = @idAdmin, @idPedido = @idPedido OUTPUT;
       SELECT N'COMPRA COMPLETADA (inesperado si la Sesión 1 ya compró)' AS resultado, @idPedido AS pedidoSesion2;
   END TRY
   BEGIN CATCH
       SELECT N'COMPRA RECHAZADA' AS resultado, ERROR_NUMBER() AS codigoError, ERROR_MESSAGE() AS mensaje,
              DATEDIFF(SECOND, @t0, SYSDATETIME()) AS segundosEsperados;
   END CATCH
   ===== FIN DE LAS SESIONES =====

   Nota: gana la sesión que tome primero el bloqueo de INVENTARIO. Si inicia
   la Sesión 2 antes de que la 1 llegue al bloqueo, los papeles se invierten:
   lo importante es que solo una compra se complete.
   Si la Sesión 1 falla, su COMMIT final dará error "no hay BEGIN TRANSACTION
   correspondiente": es esperado (el SP ya hizo ROLLBACK).
   ----------------------------------------------------------------------------- */

-- 10B: verificación (ejecutar DESPUÉS de las dos sesiones)
DECLARE @p5 INT = (SELECT idProducto FROM dbo.PRODUCTO WHERE sku = N'QA-P5');
DECLARE @stockP5 INT = (SELECT cantidadDisponible FROM dbo.INVENTARIO WHERE idProducto = @p5);
DECLARE @nPedidosP5 INT = (SELECT COUNT(DISTINCT idPedido) FROM dbo.DETALLE_PEDIDO WHERE idProducto = @p5);
DECLARE @nSalidasP5 INT = (SELECT COUNT(*) FROM dbo.MOVIMIENTO_INVENTARIO m INNER JOIN dbo.INVENTARIO i ON i.idInventario = m.idInventario
                            WHERE i.idProducto = @p5 AND m.tipoMovimiento = N'SALIDA');

INSERT #Resultados (prueba, verificacion, resultado, detalle)
VALUES (N'10B', N'Dos sesiones simultáneas: solo una compra de QA-P5, stock 0, sin sobreventa',
        CASE WHEN @nPedidosP5 = 0 AND @stockP5 = 1 THEN N'PENDIENTE'          -- aún no se ejecutaron las sesiones
             WHEN @nPedidosP5 = 1 AND @stockP5 = 0 AND @nSalidasP5 = 1 THEN N'OK'
             ELSE N'FALLO' END,
        CONCAT(N'stock=', @stockP5, N' pedidosConP5=', @nPedidosP5, N' salidas=', @nSalidasP5,
               CASE WHEN @nPedidosP5 = 0 AND @stockP5 = 1 THEN N' (ejecute las 2 sesiones y vuelva a correr este bloque)' ELSE N'' END));

SELECT N'QA-P5' AS producto, @stockP5 AS stockFinal, @nPedidosP5 AS pedidosConP5, @nSalidasP5 AS salidasP5;
GO


/* =============================================================================
   CONCILIACIÓN FINAL DE INVENTARIO
   1) DATOS INICIALES: todos los productos QA con sus movimientos acumulados
      (ENTRADA inicial, SALIDA por compras, DEVOLUCION por cancelación, AJUSTE).
   2) QUÉ SE EJECUTA: para cada producto, stock según movimientos
        = ENTRADA + DEVOLUCION + AJUSTE (con signo) - SALIDA
      contra INVENTARIO.cantidadDisponible.
   3) QUÉ DEBERÍA PASAR: 0 filas con diferencia y ningún stock negativo.
   4) EVIDENCIA: tabla de conciliación y filas con diferencia (vacía si todo cuadra).

   Solo se concilian los productos QA: los productos reales pueden haberse
   cargado con stock directo, sin movimiento inicial, y mostrarían diferencias
   que no son errores.
   ============================================================================= */
PRINT N'>>> CONCILIACIÓN DE INVENTARIO';

IF OBJECT_ID('tempdb..#Conciliacion') IS NOT NULL DROP TABLE #Conciliacion;

SELECT  x.sku,
        x.stockActual,
        x.stockSegunMovimientos,
        x.stockActual - x.stockSegunMovimientos AS diferencia
INTO #Conciliacion
FROM (
    SELECT  p.sku,
            i.cantidadDisponible                                                    AS stockActual,
            ISNULL(SUM(CASE m.tipoMovimiento
                           WHEN N'ENTRADA'    THEN  m.cantidad
                           WHEN N'DEVOLUCION' THEN  m.cantidad
                           WHEN N'AJUSTE'     THEN  m.cantidad      -- puede ser negativo
                           WHEN N'SALIDA'     THEN -m.cantidad
                       END), 0)                                                     AS stockSegunMovimientos
    FROM dbo.PRODUCTO AS p
    INNER JOIN dbo.INVENTARIO AS i ON i.idProducto = p.idProducto
    LEFT  JOIN dbo.MOVIMIENTO_INVENTARIO AS m ON m.idInventario = i.idInventario
    WHERE p.sku LIKE N'QA-%'
    GROUP BY p.sku, i.cantidadDisponible
) AS x;

SELECT N'CONCILIACIÓN (todos los QA)' AS reporte, sku, stockActual, stockSegunMovimientos, diferencia
FROM #Conciliacion ORDER BY sku;

SELECT N'FILAS CON DIFERENCIA (debe estar vacío)' AS reporte, sku, stockActual, stockSegunMovimientos, diferencia
FROM #Conciliacion WHERE diferencia <> 0;

DECLARE @filasDif INT = (SELECT COUNT(*) FROM #Conciliacion WHERE diferencia <> 0);
DECLARE @negativos INT = (SELECT COUNT(*) FROM dbo.INVENTARIO i INNER JOIN dbo.PRODUCTO p ON p.idProducto = i.idProducto
                           WHERE p.sku LIKE N'QA-%' AND i.cantidadDisponible < 0);

INSERT #Resultados (prueba, verificacion, resultado, detalle) VALUES
 (N'CONC', N'Conciliación (consulta directa): 0 filas con diferencia',
  CASE WHEN @filasDif = 0 THEN N'OK' ELSE N'FALLO' END, CONCAT(N'filasConDiferencia=', @filasDif)),
 (N'CONC', N'Ningún producto QA con stock negativo',
  CASE WHEN @negativos = 0 THEN N'OK' ELSE N'FALLO' END, CONCAT(N'negativos=', @negativos));

-- NOTA: 04_vistas.sql no incluye una vista de conciliación de inventario, así que
-- la consulta directa de arriba es la conciliación oficial de este script. Si el
-- equipo crea una vista de conciliación, agregue aquí su consulta filtrada a QA-%
-- (debe devolver 0 filas con diferencia).
GO


/* =============================================================================
   RESUMEN FINAL
   OK = verificación cumplida | FALLO = revisar el detalle | PENDIENTE = solo
   la 10B, hasta que se ejecuten las 2 sesiones manuales.
   Para dejar la base limpia: vuelva a ejecutar la sección 0.1.
   ============================================================================= */
SELECT prueba, verificacion, resultado, detalle FROM #Resultados ORDER BY id;

SELECT resultado, COUNT(*) AS cantidad FROM #Resultados GROUP BY resultado ORDER BY resultado;
GO