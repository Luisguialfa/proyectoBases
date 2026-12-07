USE tiendaDeportiva
GO

-- =====================================================
-- Efran MS: usuarios, login y reporte R10
-- Errores propios: 50500 - 50599
-- =====================================================

-- 1. Registrar un cliente nuevo con su usuario (rol 2 = Cliente)
CREATE OR ALTER PROCEDURE sp_Usuario_Registrar
    @nombreCliente NVARCHAR(50),
    @apellidoCliente NVARCHAR(50),
    @correoCliente NVARCHAR(100),
    @telefonoCliente NVARCHAR(20) = NULL,
    @nombreUsuario NVARCHAR(50),
    @passwordHash NVARCHAR(255),
    @idUsuario INT OUTPUT,
    @idCliente INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    -- 1. Revisar los datos que llegan
    IF @nombreCliente IS NULL OR LTRIM(RTRIM(@nombreCliente)) = ''
        THROW 50500, 'El nombre es obligatorio.', 1;
    IF @apellidoCliente IS NULL OR LTRIM(RTRIM(@apellidoCliente)) = ''
        THROW 50501, 'El apellido es obligatorio.', 1;
    IF @correoCliente IS NULL OR @correoCliente NOT LIKE '%_@_%._%'
        THROW 50502, 'El correo no es válido.', 1;
    IF @nombreUsuario IS NULL OR LTRIM(RTRIM(@nombreUsuario)) = ''
        THROW 50503, 'El nombre de usuario es obligatorio.', 1;
    IF @passwordHash IS NULL OR LTRIM(RTRIM(@passwordHash)) = ''
        THROW 50504, 'La contraseña es obligatoria.', 1;
    IF EXISTS (SELECT 1 FROM CLIENTE WHERE correoCliente = @correoCliente)
        THROW 50505, 'Ya existe un cliente con ese correo.', 1;
    IF EXISTS (SELECT 1 FROM USUARIO WHERE nombreUsuario = @nombreUsuario)
        THROW 50506, 'Ese nombre de usuario ya está en uso.', 1;

    -- 2. Crear cliente y usuario en una sola transacción
    BEGIN TRY
        BEGIN TRAN;

        INSERT INTO CLIENTE (nombreCliente, apellidoCliente, correoCliente, telefonoCliente)
        VALUES (@nombreCliente, @apellidoCliente, @correoCliente, @telefonoCliente);
        SET @idCliente = SCOPE_IDENTITY();

        INSERT INTO USUARIO (idCliente, idRol, nombreUsuario, passwordHash)
        VALUES (@idCliente, 2, @nombreUsuario, @passwordHash);
        SET @idUsuario = SCOPE_IDENTITY();

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

-- 2. Datos para iniciar sesión (la API compara el hash con bcrypt)
CREATE OR ALTER PROCEDURE sp_Usuario_ObtenerParaLogin
    @nombreUsuario NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;

    IF @nombreUsuario IS NULL OR LTRIM(RTRIM(@nombreUsuario)) = ''
        THROW 50507, 'El nombre de usuario es obligatorio.', 1;

    SELECT idUsuario, idCliente, idRol, nombreUsuario, passwordHash
    FROM USUARIO
    WHERE nombreUsuario = @nombreUsuario
      AND activo = 1;
END
GO

-- 3. Reporte R10: resumen de pedidos con filtros opcionales
CREATE OR ALTER PROCEDURE sp_Reporte_R10_ResumenPedidos
    @idCliente INT = NULL,
    @idEstado INT = NULL,
    @fechaInicio DATE = NULL,
    @fechaFin DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @fechaInicio IS NOT NULL AND @fechaFin IS NOT NULL AND @fechaFin < @fechaInicio
        THROW 50508, 'La fecha final no puede ser anterior a la inicial.', 1;

    SELECT p.idPedido,
           p.fechaPedido,
           c.nombreCliente + ' ' + c.apellidoCliente AS cliente,
           e.nombreEstado AS estado,
           (SELECT COUNT(*) FROM DETALLE_PEDIDO d WHERE d.idPedido = p.idPedido) AS numeroLineas,
           p.totalPedido
    FROM PEDIDO p
    JOIN CLIENTE c ON c.idCliente = p.idCliente
    JOIN ESTADO_PEDIDO e ON e.idEstadoPedido = p.idEstadoPedido
    WHERE (@idCliente IS NULL OR p.idCliente = @idCliente)
      AND (@idEstado IS NULL OR p.idEstadoPedido = @idEstado)
      AND (@fechaInicio IS NULL OR p.fechaPedido >= @fechaInicio)
      AND (@fechaFin IS NULL OR p.fechaPedido < DATEADD(DAY, 1, @fechaFin))
    ORDER BY p.fechaPedido DESC;
END
GO

--Creacion de producto listar, para el admin
CREATE OR ALTER PROCEDURE sp_Producto_Listar
    @texto NVARCHAR(150) = NULL,
    @soloActivos BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    SELECT p.idProducto,
           p.idMarca,
           p.idCategoria,
           p.sku,
           p.nombreProducto,
           p.descripcionProducto,
           m.nombreMarca,
           c.nombreCategoria,
           p.precioProducto,
           p.costoProducto,
           p.stockMinimo,
           p.activo,
           ISNULL(i.cantidadDisponible, 0) AS cantidadDisponible,
           (SELECT TOP (1) im.urlImagen
              FROM IMAGEN_PRODUCTO im
             WHERE im.idProducto = p.idProducto
             ORDER BY im.esPrincipal DESC, im.idImagen) AS urlImagenPrincipal
      FROM PRODUCTO p
      INNER JOIN MARCA m ON m.idMarca = p.idMarca
      INNER JOIN CATEGORIA c ON c.idCategoria = p.idCategoria
      LEFT JOIN INVENTARIO i ON i.idProducto = p.idProducto
     WHERE (@texto IS NULL OR p.nombreProducto LIKE N'%' + @texto + N'%'
            OR p.sku LIKE N'%' + @texto + N'%')
       AND (@soloActivos IS NULL OR @soloActivos = 0 OR p.activo = 1)
     ORDER BY p.nombreProducto;
END
GO