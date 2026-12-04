/* =============================================================================
   Archivo : sql/05_triggers.sql
   Proyecto: tiendaDeportiva (SQL Server)
   Contenido:
     1. tr_PRODUCTO_AuditoriaPrecio   -> AUDITORIA_PRECIO
     2. tr_PEDIDO_AuditoriaEstado     -> AUDITORIA_ESTADO_PEDIDO

   Cómo se obtiene el usuario que hace el cambio (columna usuarioCambio):
     1) SESSION_CONTEXT(N'idUsuario'), si la aplicación lo fijó en la conexión.
        Se busca ese id en USUARIO y se guarda el nombreUsuario; si el id no
        corresponde a ningún usuario, se guarda el valor tal cual, como texto.
     2) Si no hay contexto de sesión: SUSER_SNAME() (login de SQL Server).

   La aplicación debe fijar el usuario al abrir la conexión (o antes de cada
   operación), por ejemplo:
       EXEC sys.sp_set_session_context @key = N'idUsuario', @value = 5;
   Sin eso, la auditoría registrará la cuenta de servicio de la aplicación.
   (SESSION_CONTEXT requiere SQL Server 2016 o superior; CREATE OR ALTER
    TRIGGER requiere 2016 SP1 o superior.)

   Alcance: son triggers AFTER UPDATE. Auditan CAMBIOS, no altas: el INSERT
   inicial de un producto o de un pedido no genera fila de auditoría.
   Ambos soportan UPDATE de varias filas a la vez: comparan inserted contra
   deleted por la clave primaria y solo registran las filas cuyo valor cambió.
   ============================================================================= */

USE tiendaDeportiva;
GO

/* =============================================================================
   1. tr_PRODUCTO_AuditoriaPrecio
   Registra en AUDITORIA_PRECIO cada producto cuyo precioProducto cambió.
   AUDITORIA_PRECIO exige precioAnterior <> precioNuevo (CK), por eso el filtro
   de cambio real no es opcional: un UPDATE que deja el precio igual no registra
   nada.
   ============================================================================= */
CREATE OR ALTER TRIGGER dbo.tr_PRODUCTO_AuditoriaPrecio
ON dbo.PRODUCTO
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Salida rápida: el UPDATE ni siquiera tocó la columna del precio,
    -- o no afectó ninguna fila (el trigger se dispara igual con 0 filas).
    IF NOT UPDATE(precioProducto)
        RETURN;

    IF NOT EXISTS (SELECT 1 FROM inserted)
        RETURN;

    -- Quién y cuándo (se calcula una sola vez: es el mismo para todas las filas)
    DECLARE @fecha     DATETIME2(7)  = SYSDATETIME();
    DECLARE @idCtx     INT           = TRY_CONVERT(INT, SESSION_CONTEXT(N'idUsuario'));
    DECLARE @usuario   NVARCHAR(128);

    IF @idCtx IS NOT NULL
        SELECT @usuario = u.nombreUsuario
        FROM dbo.USUARIO AS u
        WHERE u.idUsuario = @idCtx;

    SET @usuario = LEFT(
                       COALESCE(@usuario,
                                CONVERT(NVARCHAR(128), SESSION_CONTEXT(N'idUsuario')),
                                SUSER_SNAME()),
                       128);

    -- Solo las filas donde el precio realmente cambió (varias filas a la vez)
    INSERT INTO dbo.AUDITORIA_PRECIO
          (idProducto, precioAnterior, precioNuevo, fechaCambio, usuarioCambio)
    SELECT  i.idProducto,
            d.precioProducto,          -- valor anterior (deleted)
            i.precioProducto,          -- valor nuevo    (inserted)
            @fecha,
            @usuario
    FROM inserted AS i
    INNER JOIN deleted AS d
            ON d.idProducto = i.idProducto
    WHERE i.precioProducto <> d.precioProducto;
END
GO

/* =============================================================================
   2. tr_PEDIDO_AuditoriaEstado
   Registra en AUDITORIA_ESTADO_PEDIDO cada pedido cuyo idEstadoPedido cambió.
   AUDITORIA_ESTADO_PEDIDO exige idEstadoAnterior <> idEstadoNuevo (CK), por eso
   se filtra el cambio real.
   Se dispara también con los cambios que hacen sp_Pedido_Confirmar,
   sp_Pedido_CambiarEstado y sp_Pedido_Cancelar; forma parte de la misma
   transacción, así que si el SP hace ROLLBACK, la auditoría se deshace también.
   ============================================================================= */
CREATE OR ALTER TRIGGER dbo.tr_PEDIDO_AuditoriaEstado
ON dbo.PEDIDO
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT UPDATE(idEstadoPedido)
        RETURN;

    IF NOT EXISTS (SELECT 1 FROM inserted)
        RETURN;

    DECLARE @fecha     DATETIME2(7)  = SYSDATETIME();
    DECLARE @idCtx     INT           = TRY_CONVERT(INT, SESSION_CONTEXT(N'idUsuario'));
    DECLARE @usuario   NVARCHAR(128);

    IF @idCtx IS NOT NULL
        SELECT @usuario = u.nombreUsuario
        FROM dbo.USUARIO AS u
        WHERE u.idUsuario = @idCtx;

    SET @usuario = LEFT(
                       COALESCE(@usuario,
                                CONVERT(NVARCHAR(128), SESSION_CONTEXT(N'idUsuario')),
                                SUSER_SNAME()),
                       128);

    INSERT INTO dbo.AUDITORIA_ESTADO_PEDIDO
          (idPedido, idEstadoAnterior, idEstadoNuevo, fechaCambio, usuarioCambio)
    SELECT  i.idPedido,
            d.idEstadoPedido,          -- estado anterior (deleted)
            i.idEstadoPedido,          -- estado nuevo    (inserted)
            @fecha,
            @usuario
    FROM inserted AS i
    INNER JOIN deleted AS d
            ON d.idPedido = i.idPedido
    WHERE i.idEstadoPedido <> d.idEstadoPedido;
END
GO

/* =============================================================================
   Pruebas rápidas (comentadas). Ajuste los ids a datos existentes.
   -----------------------------------------------------------------------------
   -- Simula al usuario 1 de la aplicación
   EXEC sys.sp_set_session_context @key = N'idUsuario', @value = 1;

   -- Cambio de precio de dos productos a la vez: genera 2 filas
   UPDATE dbo.PRODUCTO SET precioProducto = precioProducto + 100 WHERE idProducto IN (1, 2);
   -- Mismo precio: no genera nada
   UPDATE dbo.PRODUCTO SET precioProducto = precioProducto WHERE idProducto = 1;
   SELECT TOP (10) * FROM dbo.AUDITORIA_PRECIO ORDER BY idAuditoriaPrecio DESC;

   -- Cambio de estado de varios pedidos a la vez
   UPDATE dbo.PEDIDO SET idEstadoPedido = 3 WHERE idPedido IN (1, 2, 38) AND idEstadoPedido = 2;
   SELECT TOP (10) * FROM dbo.AUDITORIA_ESTADO_PEDIDO ORDER BY idAuditoriaEstado DESC;
   ============================================================================= */