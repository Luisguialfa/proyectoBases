/*
==========================================================================================
 03_procedimientos.sql  —  Procedimientos almacenados de tiendaDeportiva

 Se ejecuta DESPUÉS de 01_esquema.sql y 02_datos.sql, y ANTES de 04_vistas.sql.
 Une en un solo script los procedimientos de cada integrante (los originales
 quedan como respaldo en sql/dev/):

   BLOQUE 1  Persona 2  Catálogos: MARCA, CATEGORIA, CLIENTE, DIRECCION, PRODUCTO,
                        PROMOCION y RESENA                  (sql/dev/03_p2_catalogos.sql)
   BLOQUE 2  Persona 5  Usuarios, login, R10 y sp_Producto_Listar
                                                            (sql/dev/03_p5_usuarios.sql)
   BLOQUE 3  Persona 3  Carrito, checkout, pedidos e inventario
                                                            (sql/dev/03_p3_compra.sql)

 Orden y dependencias:
   * Los únicos procedimientos que llaman a otros están dentro del mismo bloque y
     ya van después de lo que usan:
       sp_Cliente_Insertar / sp_Cliente_Desactivar  ->  sp_Cliente_ValidarUsuarioUnico
       sp_Carrito_Obtener / sp_Carrito_AgregarProducto  ->  sp_Carrito_ObtenerIdActivo
   * sp_Inventario_BajoMinimo lee dbo.vw_ExistenciasBajas, que se crea en 04_vistas.sql.
     SQL Server lo permite (resolución diferida de nombres): el procedimiento se crea
     sin error y la vista solo tiene que existir cuando se EJECUTE.
   * Cada CREATE OR ALTER PROCEDURE va en su propio lote (GO), así que el script
     se puede volver a correr sin borrar nada.

 Rangos de errores (THROW):
   50100 - 50199  Persona 2      50200 - 50399  Persona 3
   50400 - 50499  Persona 4 y R8 (06_reportes.sql)
   50500 - 50599  Persona 5
==========================================================================================
*/
USE tiendaDeportiva;
GO

/* ##########################################################################################
   BLOQUE 1 —  catálogos
   ########################################################################################## */
/*
================================================================================
Proyecto II - Tienda deportiva 
sql/dev/03_p2_catalogos.sql

SP de mantenimiento de catalogos: MARCA, CATEGORIA, CLIENTE, DIRECCION,
PRODUCTO, PROMOCION y RESENA.

Convenciones :
  - CREATE OR ALTER para poder volver a correr el script.
  - SET NOCOUNT ON para no enviar filas de "rows affected" a la API.
  - Validar primero y lanzar THROW con mensaje claro en espanol (la web lo muestra
    tal cual). Los numeros son 50100-50198; el 50199 lo reserva 02_datos.sql.
  - Todo SP que modifica datos recibe @idUsuario y usa TRY / BEGIN TRAN /
    COMMIT / CATCH con ROLLBACK.
  - No existe "Eliminar": se desactiva (activo = 0) para no perder el historial
    de pedidos ni de auditoria.

Errores usados:
  50101 Dato obligatorio vacio            50107 El distrito no existe
  50102 Registro duplicado                50108 La direccion no es del cliente
  50103 Registro no encontrado            50109 El cliente no recibio el producto
  50104 Parametro fuera de rango          50110 La imagen ya existe / no existe
  50105 Usuario no valido                 50111 La promocion ya esta asignada
  50106 Un cliente no puede tener 2 usuarios

Decisiones de diseno que hay que poder defender:
  1. sp_Producto_Buscar consulta PRODUCTO/MARCA/CATEGORIA/INVENTARIO directamente
     porque vw_CatalogoDisponible (Persona 4) todavia no existe. La consulta esta
     aislada en un solo SP: cuando la vista exista solo se cambia este SELECT.
  2. La promocion aplicable es la de mayor descuento entre las vigentes; no se
     suman (regla del equipo). Se calcula con OUTER APPLY + TOP 1 y se usa la
     misma formula en Buscar y en ObtenerDetalle. OPTION (RECOMPILE) evita que
     un plan generado para @idMarca = NULL sea malo para @idMarca = 5.
  3. "Una sola imagen principal por producto" no se puede poner como indice
     unico filtrado (el equipo decidio no usarlos), asi que lo garantizan los SP:
     antes de marcar una imagen como principal se bajan a 0 las demas.
  4. "Un cliente con un solo usuario" tampoco es una restriccion de la base.
     sp_Cliente_ValidarUsuarioUnico centraliza la regla: con @modo = 'CREAR' la
     debe llamar la Persona 5 desde sp_Usuario_Registrar ANTES de insertar el
     USUARIO; con @modo = 'VERIFICAR' la llaman los SP de CLIENTE de este archivo.
================================================================================
*/


-- ============================================================================
-- MARCA
-- ============================================================================

CREATE OR ALTER PROCEDURE sp_Marca_Insertar
    @nombreMarca NVARCHAR(100),
    @descripcionMarca NVARCHAR(255) = NULL,
    @idUsuario INT,
    @idMarca INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    -- Se recorta el texto para que " Nike " y "Nike" no sean dos marcas distintas.
    SET @nombreMarca = LTRIM(RTRIM(@nombreMarca));

    IF @nombreMarca IS NULL OR @nombreMarca = ''
        THROW 50101, N'El nombre de la marca es obligatorio.', 1;
    IF EXISTS (SELECT 1 FROM MARCA WHERE nombreMarca = @nombreMarca)
        THROW 50102, N'Ya existe una marca con ese nombre.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    BEGIN TRY
        BEGIN TRAN;
            INSERT INTO MARCA (nombreMarca, descripcionMarca)
            VALUES (@nombreMarca, @descripcionMarca);
            SET @idMarca = SCOPE_IDENTITY();
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Marca_Actualizar
    @idMarca INT,
    @nombreMarca NVARCHAR(100),
    @descripcionMarca NVARCHAR(255) = NULL,
    @idUsuario INT
AS
BEGIN
    SET NOCOUNT ON;

    SET @nombreMarca = LTRIM(RTRIM(@nombreMarca));

    IF @idMarca IS NULL OR NOT EXISTS (SELECT 1 FROM MARCA WHERE idMarca = @idMarca)
        THROW 50103, N'La marca no existe.', 1;
    IF @nombreMarca IS NULL OR @nombreMarca = ''
        THROW 50101, N'El nombre de la marca es obligatorio.', 1;
    IF EXISTS (SELECT 1 FROM MARCA WHERE nombreMarca = @nombreMarca AND idMarca <> @idMarca)
        THROW 50102, N'Ya existe otra marca con ese nombre.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    BEGIN TRY
        BEGIN TRAN;
            UPDATE MARCA
               SET nombreMarca = @nombreMarca,
                   descripcionMarca = @descripcionMarca
             WHERE idMarca = @idMarca;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Marca_Desactivar
    @idMarca INT,
    @idUsuario INT
AS
BEGIN
    SET NOCOUNT ON;

    IF @idMarca IS NULL OR NOT EXISTS (SELECT 1 FROM MARCA WHERE idMarca = @idMarca)
        THROW 50103, N'La marca no existe.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    -- Borrado logico: los pedidos antiguos siguen mostrando su marca.
    BEGIN TRY
        BEGIN TRAN;
            UPDATE MARCA SET activo = 0 WHERE idMarca = @idMarca;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Marca_Activar
    @idMarca INT,
    @idUsuario INT
AS
BEGIN
    SET NOCOUNT ON;

    IF @idMarca IS NULL OR NOT EXISTS (SELECT 1 FROM MARCA WHERE idMarca = @idMarca)
        THROW 50103, N'La marca no existe.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    BEGIN TRY
        BEGIN TRAN;
            UPDATE MARCA SET activo = 1 WHERE idMarca = @idMarca;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Marca_Listar
    @texto NVARCHAR(100) = NULL,
    @soloActivos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;

    -- @soloActivos = 1 (por defecto) muestra solo lo vendible; 0 o NULL muestra todo.
    SELECT idMarca, nombreMarca, descripcionMarca, activo
      FROM MARCA
     WHERE (@texto IS NULL OR nombreMarca LIKE N'%' + @texto + N'%')
       AND (@soloActivos IS NULL OR @soloActivos = 0 OR activo = 1)
     ORDER BY nombreMarca;
END
GO

-- ============================================================================
-- CATEGORIA (la misma logica que MARCA, con sus propios mensajes)
-- ============================================================================

CREATE OR ALTER PROCEDURE sp_Categoria_Insertar
    @nombreCategoria NVARCHAR(100),
    @descripcionCategoria NVARCHAR(255) = NULL,
    @idUsuario INT,
    @idCategoria INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    SET @nombreCategoria = LTRIM(RTRIM(@nombreCategoria));

    IF @nombreCategoria IS NULL OR @nombreCategoria = ''
        THROW 50101, N'El nombre de la categoria es obligatorio.', 1;
    IF EXISTS (SELECT 1 FROM CATEGORIA WHERE nombreCategoria = @nombreCategoria)
        THROW 50102, N'Ya existe una categoria con ese nombre.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    BEGIN TRY
        BEGIN TRAN;
            INSERT INTO CATEGORIA (nombreCategoria, descripcionCategoria)
            VALUES (@nombreCategoria, @descripcionCategoria);
            SET @idCategoria = SCOPE_IDENTITY();
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Categoria_Actualizar
    @idCategoria INT,
    @nombreCategoria NVARCHAR(100),
    @descripcionCategoria NVARCHAR(255) = NULL,
    @idUsuario INT
AS
BEGIN
    SET NOCOUNT ON;

    SET @nombreCategoria = LTRIM(RTRIM(@nombreCategoria));

    IF @idCategoria IS NULL OR NOT EXISTS (SELECT 1 FROM CATEGORIA WHERE idCategoria = @idCategoria)
        THROW 50103, N'La categoria no existe.', 1;
    IF @nombreCategoria IS NULL OR @nombreCategoria = ''
        THROW 50101, N'El nombre de la categoria es obligatorio.', 1;
    IF EXISTS (SELECT 1 FROM CATEGORIA WHERE nombreCategoria = @nombreCategoria AND idCategoria <> @idCategoria)
        THROW 50102, N'Ya existe otra categoria con ese nombre.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    BEGIN TRY
        BEGIN TRAN;
            UPDATE CATEGORIA
               SET nombreCategoria = @nombreCategoria,
                   descripcionCategoria = @descripcionCategoria
             WHERE idCategoria = @idCategoria;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Categoria_Desactivar
    @idCategoria INT,
    @idUsuario INT
AS
BEGIN
    SET NOCOUNT ON;

    IF @idCategoria IS NULL OR NOT EXISTS (SELECT 1 FROM CATEGORIA WHERE idCategoria = @idCategoria)
        THROW 50103, N'La categoria no existe.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    BEGIN TRY
        BEGIN TRAN;
            UPDATE CATEGORIA SET activo = 0 WHERE idCategoria = @idCategoria;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Categoria_Activar
    @idCategoria INT,
    @idUsuario INT
AS
BEGIN
    SET NOCOUNT ON;

    IF @idCategoria IS NULL OR NOT EXISTS (SELECT 1 FROM CATEGORIA WHERE idCategoria = @idCategoria)
        THROW 50103, N'La categoria no existe.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    BEGIN TRY
        BEGIN TRAN;
            UPDATE CATEGORIA SET activo = 1 WHERE idCategoria = @idCategoria;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Categoria_Listar
    @texto NVARCHAR(100) = NULL,
    @soloActivos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;

    SELECT idCategoria, nombreCategoria, descripcionCategoria, activo
      FROM CATEGORIA
     WHERE (@texto IS NULL OR nombreCategoria LIKE N'%' + @texto + N'%')
       AND (@soloActivos IS NULL OR @soloActivos = 0 OR activo = 1)
     ORDER BY nombreCategoria;
END
GO

-- ============================================================================
-- CLIENTE
-- ============================================================================

CREATE OR ALTER PROCEDURE sp_Cliente_ValidarUsuarioUnico
    @idCliente INT,
    @modo NVARCHAR(20) = N'CREAR'
AS
BEGIN
    SET NOCOUNT ON;

    /*
    Regla de negocio (no es una restriccion de la base): un cliente tiene un
    solo USUARIO. La PK de USUARIO es idUsuario, no idCliente, asi que la base
    no lo impide.

      @modo = 'CREAR'     -> lo llama la Persona 5 antes de sp_Usuario_Registrar:
                            si el cliente ya tiene usuario, no debe crear otro.
      @modo = 'VERIFICAR' -> lo llaman los SP de CLIENTE: si hay mas de uno,
                            hay una inconsistencia que hay que corregir.
    */
    DECLARE @cantidad INT;

    IF @idCliente IS NULL OR NOT EXISTS (SELECT 1 FROM CLIENTE WHERE idCliente = @idCliente)
        THROW 50103, N'El cliente no existe.', 1;

    SELECT @cantidad = COUNT(*) FROM USUARIO WHERE idCliente = @idCliente;

    IF @modo = N'CREAR' AND @cantidad >= 1
        THROW 50106, N'El cliente ya tiene un usuario; no se puede crear otro.', 1;
    IF @modo = N'VERIFICAR' AND @cantidad > 1
        THROW 50106, N'El cliente tiene mas de un usuario; hay que corregirlo antes de editarlo.', 1;
END
GO

CREATE OR ALTER PROCEDURE sp_Cliente_Insertar
    @nombreCliente NVARCHAR(50),
    @apellidoCliente NVARCHAR(50),
    @correoCliente NVARCHAR(100),
    @telefonoCliente NVARCHAR(20) = NULL,
    @idUsuario INT,
    @idCliente INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    SET @nombreCliente = LTRIM(RTRIM(@nombreCliente));
    SET @apellidoCliente = LTRIM(RTRIM(@apellidoCliente));
    SET @correoCliente = LTRIM(RTRIM(@correoCliente));

    IF @nombreCliente IS NULL OR @nombreCliente = ''
        THROW 50101, N'El nombre del cliente es obligatorio.', 1;
    IF @apellidoCliente IS NULL OR @apellidoCliente = ''
        THROW 50101, N'El apellido del cliente es obligatorio.', 1;
    -- La base ya tiene un CHECK con LIKE '%_@_%._%'; aqui damos un mensaje mas claro.
    IF @correoCliente IS NULL OR CHARINDEX(N'@', @correoCliente) = 0
       OR CHARINDEX(N'.', @correoCliente) = 0
        THROW 50104, N'El correo electronico debe tener @ y un dominio con punto.', 1;
    IF EXISTS (SELECT 1 FROM CLIENTE WHERE correoCliente = @correoCliente)
        THROW 50102, N'Ya existe un cliente con ese correo electronico.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    -- Aqui NO se crea USUARIO: esa es la responsabilidad de la Persona 5
    -- (sp_Usuario_Registrar, con el hash de la contrasena).
    BEGIN TRY
        BEGIN TRAN;
            INSERT INTO CLIENTE (nombreCliente, apellidoCliente, correoCliente, telefonoCliente)
            VALUES (@nombreCliente, @apellidoCliente, @correoCliente, @telefonoCliente);
            SET @idCliente = SCOPE_IDENTITY();
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Cliente_Actualizar
    @idCliente INT,
    @nombreCliente NVARCHAR(50),
    @apellidoCliente NVARCHAR(50),
    @correoCliente NVARCHAR(100),
    @telefonoCliente NVARCHAR(20) = NULL,
    @idUsuario INT
AS
BEGIN
    SET NOCOUNT ON;

    SET @nombreCliente = LTRIM(RTRIM(@nombreCliente));
    SET @apellidoCliente = LTRIM(RTRIM(@apellidoCliente));
    SET @correoCliente = LTRIM(RTRIM(@correoCliente));

    IF @idCliente IS NULL OR NOT EXISTS (SELECT 1 FROM CLIENTE WHERE idCliente = @idCliente)
        THROW 50103, N'El cliente no existe.', 1;
    IF @nombreCliente IS NULL OR @nombreCliente = ''
        THROW 50101, N'El nombre del cliente es obligatorio.', 1;
    IF @apellidoCliente IS NULL OR @apellidoCliente = ''
        THROW 50101, N'El apellido del cliente es obligatorio.', 1;
    IF @correoCliente IS NULL OR CHARINDEX(N'@', @correoCliente) = 0
       OR CHARINDEX(N'.', @correoCliente) = 0
        THROW 50104, N'El correo electronico debe tener @ y un dominio con punto.', 1;
    IF EXISTS (SELECT 1 FROM CLIENTE WHERE correoCliente = @correoCliente AND idCliente <> @idCliente)
        THROW 50102, N'Ya existe otro cliente con ese correo electronico.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    EXEC sp_Cliente_ValidarUsuarioUnico @idCliente, N'VERIFICAR';

    BEGIN TRY
        BEGIN TRAN;
            UPDATE CLIENTE
               SET nombreCliente = @nombreCliente,
                   apellidoCliente = @apellidoCliente,
                   correoCliente = @correoCliente,
                   telefonoCliente = @telefonoCliente
             WHERE idCliente = @idCliente;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Cliente_Desactivar
    @idCliente INT,
    @idUsuario INT
AS
BEGIN
    SET NOCOUNT ON;

    IF @idCliente IS NULL OR NOT EXISTS (SELECT 1 FROM CLIENTE WHERE idCliente = @idCliente)
        THROW 50103, N'El cliente no existe.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    EXEC sp_Cliente_ValidarUsuarioUnico @idCliente, N'VERIFICAR';

    BEGIN TRY
        BEGIN TRAN;
            UPDATE CLIENTE SET activo = 0 WHERE idCliente = @idCliente;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Cliente_Listar
    @texto NVARCHAR(150) = NULL,
    @soloActivos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;

    SELECT idCliente,
           nombreCliente,
           apellidoCliente,
           correoCliente,
           telefonoCliente,
           fechaRegistro,
           activo
      FROM CLIENTE
     WHERE (@texto IS NULL OR nombreCliente LIKE N'%' + @texto + N'%'
            OR apellidoCliente LIKE N'%' + @texto + N'%'
            OR correoCliente LIKE N'%' + @texto + N'%')
       AND (@soloActivos IS NULL OR @soloActivos = 0 OR activo = 1)
     ORDER BY apellidoCliente, nombreCliente;
END
GO

CREATE OR ALTER PROCEDURE sp_Cliente_ObtenerPorId
    @idCliente INT
AS
BEGIN
    SET NOCOUNT ON;

    -- Se trae el usuario asociado para que la pantalla de perfil pueda mostrarlo
    -- y para hacer visible la regla "un cliente, un usuario".
    SELECT c.idCliente,
           c.nombreCliente,
           c.apellidoCliente,
           c.correoCliente,
           c.telefonoCliente,
           c.fechaRegistro,
           c.activo,
           u.idUsuario,
           u.nombreUsuario
      FROM CLIENTE c
      LEFT JOIN USUARIO u ON u.idCliente = c.idCliente
     WHERE c.idCliente = @idCliente;
END
GO

-- ============================================================================
-- GEOGRAFIA Y DIRECCION
-- ============================================================================

CREATE OR ALTER PROCEDURE sp_Geografia_Listar
    @idProvincia INT = NULL,
    @idCanton INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    -- Tres conjuntos de resultados para los tres desplegables en cascada de la web.
    SELECT idProvincia, nombreProvincia
      FROM PROVINCIA
     WHERE @idProvincia IS NULL OR idProvincia = @idProvincia
     ORDER BY nombreProvincia;

    SELECT idCanton, idProvincia, nombreCanton
      FROM CANTON
     WHERE (@idProvincia IS NULL OR idProvincia = @idProvincia)
       AND (@idCanton IS NULL OR idCanton = @idCanton)
     ORDER BY nombreCanton;

    SELECT d.idDistrito, d.idCanton, c.idProvincia, d.nombreDistrito
      FROM DISTRITO d
      INNER JOIN CANTON c ON c.idCanton = d.idCanton
     WHERE (@idCanton IS NULL OR d.idCanton = @idCanton)
       AND (@idProvincia IS NULL OR c.idProvincia = @idProvincia)
     ORDER BY d.nombreDistrito;
END
GO

CREATE OR ALTER PROCEDURE sp_Direccion_Insertar
    @idCliente INT,
    @idDistrito INT,
    @otrasReferencia NVARCHAR(255),
    @idUsuario INT,
    @idDireccion INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    SET @otrasReferencia = LTRIM(RTRIM(@otrasReferencia));

    IF @idCliente IS NULL OR NOT EXISTS (SELECT 1 FROM CLIENTE WHERE idCliente = @idCliente)
        THROW 50103, N'El cliente no existe.', 1;
    -- La FK ya lo evita, pero el SP da un mensaje entendible antes de llegar a la base.
    IF @idDistrito IS NULL OR NOT EXISTS (SELECT 1 FROM DISTRITO WHERE idDistrito = @idDistrito)
        THROW 50107, N'El distrito indicado no existe.', 1;
    IF @otrasReferencia IS NULL OR @otrasReferencia = ''
        THROW 50101, N'La referencia de la direccion es obligatoria.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    BEGIN TRY
        BEGIN TRAN;
            INSERT INTO DIRECCION (idCliente, idDistrito, otrasReferencia)
            VALUES (@idCliente, @idDistrito, @otrasReferencia);
            SET @idDireccion = SCOPE_IDENTITY();
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Direccion_Actualizar
    @idDireccion INT,
    @idDistrito INT,
    @otrasReferencia NVARCHAR(255),
    @idUsuario INT
AS
BEGIN
    SET NOCOUNT ON;

    SET @otrasReferencia = LTRIM(RTRIM(@otrasReferencia));

    IF @idDireccion IS NULL OR NOT EXISTS (SELECT 1 FROM DIRECCION WHERE idDireccion = @idDireccion)
        THROW 50103, N'La direccion no existe.', 1;
    IF @idDistrito IS NULL OR NOT EXISTS (SELECT 1 FROM DISTRITO WHERE idDistrito = @idDistrito)
        THROW 50107, N'El distrito indicado no existe.', 1;
    IF @otrasReferencia IS NULL OR @otrasReferencia = ''
        THROW 50101, N'La referencia de la direccion es obligatoria.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    BEGIN TRY
        BEGIN TRAN;
            UPDATE DIRECCION
               SET idDistrito = @idDistrito,
                   otrasReferencia = @otrasReferencia
             WHERE idDireccion = @idDireccion;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Direccion_Desactivar
    @idDireccion INT,
    @idUsuario INT
AS
BEGIN
    SET NOCOUNT ON;

    IF @idDireccion IS NULL OR NOT EXISTS (SELECT 1 FROM DIRECCION WHERE idDireccion = @idDireccion)
        THROW 50103, N'La direccion no existe.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    -- Se mantiene la fila porque un pedido viejo apunta a esta direccion.
    BEGIN TRY
        BEGIN TRAN;
            UPDATE DIRECCION SET activa = 0 WHERE idDireccion = @idDireccion;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Direccion_Listar
    @idCliente INT,
    @soloActivas BIT = 1
AS
BEGIN
    SET NOCOUNT ON;

    SELECT d.idDireccion,
           d.idCliente,
           d.idDistrito,
           p.nombreProvincia,
           ca.nombreCanton,
           di.nombreDistrito,
           d.otrasReferencia,
           d.activa
      FROM DIRECCION d
      INNER JOIN DISTRITO di ON di.idDistrito = d.idDistrito
      INNER JOIN CANTON ca ON ca.idCanton = di.idCanton
      INNER JOIN PROVINCIA p ON p.idProvincia = ca.idProvincia
     WHERE d.idCliente = @idCliente
       AND (@soloActivas IS NULL OR @soloActivas = 0 OR d.activa = 1)
     ORDER BY d.activa DESC, d.idDireccion;
END
GO

-- ============================================================================
-- PRODUCTO
-- ============================================================================

CREATE OR ALTER PROCEDURE sp_Producto_Insertar
    @idMarca INT,
    @idCategoria INT,
    @sku NVARCHAR(30),
    @nombreProducto NVARCHAR(150),
    @descripcionProducto NVARCHAR(300) = NULL,
    @precioProducto DECIMAL(12,2),
    @costoProducto DECIMAL(12,2),
    @stockMinimo INT = 0,
    @cantidadInicial INT = 0,
    @urlImagenPrincipal NVARCHAR(500) = NULL,
    @idUsuario INT,
    @idProducto INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    SET @sku = LTRIM(RTRIM(@sku));
    SET @nombreProducto = LTRIM(RTRIM(@nombreProducto));

    IF @idMarca IS NULL OR NOT EXISTS (SELECT 1 FROM MARCA WHERE idMarca = @idMarca AND activo = 1)
        THROW 50103, N'La marca no existe o esta desactivada.', 1;
    IF @idCategoria IS NULL OR NOT EXISTS (SELECT 1 FROM CATEGORIA WHERE idCategoria = @idCategoria AND activo = 1)
        THROW 50103, N'La categoria no existe o esta desactivada.', 1;
    IF @sku IS NULL OR @sku = ''
        THROW 50101, N'El SKU del producto es obligatorio.', 1;
    IF @nombreProducto IS NULL OR @nombreProducto = ''
        THROW 50101, N'El nombre del producto es obligatorio.', 1;
    IF EXISTS (SELECT 1 FROM PRODUCTO WHERE sku = @sku)
        THROW 50102, N'Ya existe un producto con ese SKU.', 1;
    IF @precioProducto IS NULL OR @precioProducto <= 0
        THROW 50104, N'El precio del producto debe ser mayor que cero.', 1;
    IF @costoProducto IS NULL OR @costoProducto < 0
        THROW 50104, N'El costo del producto no puede ser negativo.', 1;
    IF @stockMinimo IS NULL OR @stockMinimo < 0
        THROW 50104, N'El stock minimo no puede ser negativo.', 1;
    IF @cantidadInicial IS NULL OR @cantidadInicial < 0
        THROW 50104, N'La cantidad inicial no puede ser negativa.', 1;
    -- El movimiento ENTRADA se escribe con idUsuario, por eso aqui si se valida
    -- que el usuario exista (las demas operaciones solo reciben el parametro).
    IF @idUsuario IS NULL OR NOT EXISTS (SELECT 1 FROM USUARIO WHERE idUsuario = @idUsuario)
        THROW 50105, N'El usuario que realiza el cambio no existe.', 1;

    -- PRODUCTO + INVENTARIO + ENTRADA son una sola unidad de trabajo: si falla
    -- el movimiento, no queda un producto sin existencias registradas.
    BEGIN TRY
        BEGIN TRAN;
            INSERT INTO PRODUCTO (idMarca, idCategoria, sku, nombreProducto,
                                  descripcionProducto, precioProducto, costoProducto, stockMinimo)
            VALUES (@idMarca, @idCategoria, @sku, @nombreProducto,
                    @descripcionProducto, @precioProducto, @costoProducto, @stockMinimo);
            SET @idProducto = SCOPE_IDENTITY();

            INSERT INTO INVENTARIO (idProducto, cantidadDisponible, cantidadReservada)
            VALUES (@idProducto, @cantidadInicial, 0);

            -- CK_MOVIMIENTO_cantidad exige cantidad > 0 para ENTRADA, asi que
            -- con stock inicial 0 simplemente no se registra movimiento.
            IF @cantidadInicial > 0
            BEGIN
                DECLARE @idInventarioNuevo INT = SCOPE_IDENTITY();

                INSERT INTO MOVIMIENTO_INVENTARIO (idInventario, idUsuario, tipoMovimiento, cantidad, motivo)
                VALUES (@idInventarioNuevo, @idUsuario, N'ENTRADA', @cantidadInicial,
                        N'Inventario inicial del producto nuevo');
            END

            -- Al crear el producto no puede haber otra imagen principal; se
            -- registra aqui para que el catalogo tenga foto desde el inicio.
            IF @urlImagenPrincipal IS NOT NULL AND LTRIM(RTRIM(@urlImagenPrincipal)) <> ''
                INSERT INTO IMAGEN_PRODUCTO (idProducto, urlImagen, esPrincipal)
                VALUES (@idProducto, LTRIM(RTRIM(@urlImagenPrincipal)), 1);
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Producto_Actualizar
    @idProducto INT,
    @idMarca INT,
    @idCategoria INT,
    @sku NVARCHAR(30),
    @nombreProducto NVARCHAR(150),
    @descripcionProducto NVARCHAR(300) = NULL,
    @precioProducto DECIMAL(12,2),
    @costoProducto DECIMAL(12,2),
    @stockMinimo INT = 0,
    @urlImagenPrincipal NVARCHAR(500) = NULL,
    @idUsuario INT
AS
BEGIN
    SET NOCOUNT ON;

    SET @sku = LTRIM(RTRIM(@sku));
    SET @nombreProducto = LTRIM(RTRIM(@nombreProducto));

    IF @idProducto IS NULL OR NOT EXISTS (SELECT 1 FROM PRODUCTO WHERE idProducto = @idProducto)
        THROW 50103, N'El producto no existe.', 1;
    IF @idMarca IS NULL OR NOT EXISTS (SELECT 1 FROM MARCA WHERE idMarca = @idMarca AND activo = 1)
        THROW 50103, N'La marca no existe o esta desactivada.', 1;
    IF @idCategoria IS NULL OR NOT EXISTS (SELECT 1 FROM CATEGORIA WHERE idCategoria = @idCategoria AND activo = 1)
        THROW 50103, N'La categoria no existe o esta desactivada.', 1;
    IF @sku IS NULL OR @sku = ''
        THROW 50101, N'El SKU del producto es obligatorio.', 1;
    IF @nombreProducto IS NULL OR @nombreProducto = ''
        THROW 50101, N'El nombre del producto es obligatorio.', 1;
    IF EXISTS (SELECT 1 FROM PRODUCTO WHERE sku = @sku AND idProducto <> @idProducto)
        THROW 50102, N'Ya existe otro producto con ese SKU.', 1;
    IF @precioProducto IS NULL OR @precioProducto <= 0
        THROW 50104, N'El precio del producto debe ser mayor que cero.', 1;
    IF @costoProducto IS NULL OR @costoProducto < 0
        THROW 50104, N'El costo del producto no puede ser negativo.', 1;
    IF @stockMinimo IS NULL OR @stockMinimo < 0
        THROW 50104, N'El stock minimo no puede ser negativo.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    BEGIN TRY
        BEGIN TRAN;
            -- Solo se cambia el precio actual. DETALLE_PEDIDO guarda el precio
            -- historico, por eso los pedidos viejos no se alteran.
            UPDATE PRODUCTO
               SET idMarca = @idMarca,
                   idCategoria = @idCategoria,
                   sku = @sku,
                   nombreProducto = @nombreProducto,
                   descripcionProducto = @descripcionProducto,
                   precioProducto = @precioProducto,
                   costoProducto = @costoProducto,
                   stockMinimo = @stockMinimo
             WHERE idProducto = @idProducto;

            IF @urlImagenPrincipal IS NOT NULL AND LTRIM(RTRIM(@urlImagenPrincipal)) <> ''
            BEGIN
                DECLARE @urlNueva NVARCHAR(500) = LTRIM(RTRIM(@urlImagenPrincipal));
                DECLARE @idImagenExistente INT;

                SELECT @idImagenExistente = idImagen
                  FROM IMAGEN_PRODUCTO
                 WHERE idProducto = @idProducto AND urlImagen = @urlNueva;

                IF @idImagenExistente IS NULL
                BEGIN
                    -- Regla "una sola imagen principal": primero se bajan las
                    -- demas y luego se inserta la nueva como principal.
                    UPDATE IMAGEN_PRODUCTO SET esPrincipal = 0
                     WHERE idProducto = @idProducto AND esPrincipal = 1;

                    INSERT INTO IMAGEN_PRODUCTO (idProducto, urlImagen, esPrincipal)
                    VALUES (@idProducto, @urlNueva, 1);
                END
                ELSE
                BEGIN
                    -- Si la URL ya era secundaria, solo se promueve y se baja
                    -- la principal anterior en el mismo UPDATE.
                    UPDATE IMAGEN_PRODUCTO
                       SET esPrincipal = CASE WHEN idImagen = @idImagenExistente THEN 1 ELSE 0 END
                     WHERE idProducto = @idProducto;
                END
            END
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Producto_Desactivar
    @idProducto INT,
    @idUsuario INT
AS
BEGIN
    SET NOCOUNT ON;

    IF @idProducto IS NULL OR NOT EXISTS (SELECT 1 FROM PRODUCTO WHERE idProducto = @idProducto)
        THROW 50103, N'El producto no existe.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    -- No se borra: si ya aparece en pedidos, borrarlo romperia el historial.
    BEGIN TRY
        BEGIN TRAN;
            UPDATE PRODUCTO SET activo = 0 WHERE idProducto = @idProducto;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Producto_Activar
    @idProducto INT,
    @idUsuario INT
AS
BEGIN
    SET NOCOUNT ON;

    IF @idProducto IS NULL OR NOT EXISTS (SELECT 1 FROM PRODUCTO WHERE idProducto = @idProducto)
        THROW 50103, N'El producto no existe.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    BEGIN TRY
        BEGIN TRAN;
            UPDATE PRODUCTO SET activo = 1 WHERE idProducto = @idProducto;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Producto_Buscar
    @texto NVARCHAR(150) = NULL,
    @idMarca INT = NULL,
    @idCategoria INT = NULL,
    @precioMin DECIMAL(12,2) = NULL,
    @precioMax DECIMAL(12,2) = NULL,
    @soloOfertas BIT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @texto IS NOT NULL AND LTRIM(RTRIM(@texto)) = '' SET @texto = NULL;

    /*
    Consulta directa porque vw_CatalogoDisponible (Persona 4) aun no existe.
    Filtros opcionales sin SQL dinamico: (@x IS NULL OR columna = @x).
    OPTION (RECOMPILE) permite que SQL Server simplifique la condicion segun
    los parametros que lleguen en cada llamada.
    */
    SELECT p.idProducto,
           p.sku,
           p.nombreProducto,
           m.nombreMarca,
           c.nombreCategoria,
           p.precioProducto,
           CAST(CASE WHEN oferta.descuento IS NULL THEN p.precioProducto
                     WHEN p.precioProducto - oferta.descuento < 0 THEN 0
                     ELSE p.precioProducto - oferta.descuento
                END AS DECIMAL(12,2)) AS precioFinal,
           i.cantidadDisponible,
           ISNULL(r.calificacionPromedio, 0) AS calificacionPromedio,
           ISNULL(img.urlImagen, imgCualquiera.urlImagen) AS urlImagenPrincipal
      FROM PRODUCTO p
      INNER JOIN MARCA m ON m.idMarca = p.idMarca
      INNER JOIN CATEGORIA c ON c.idCategoria = p.idCategoria
      INNER JOIN INVENTARIO i ON i.idProducto = p.idProducto
      LEFT JOIN (SELECT idProducto, AVG(CAST(calificacion AS DECIMAL(10,2))) AS calificacionPromedio
                   FROM RESENA GROUP BY idProducto) r ON r.idProducto = p.idProducto
      LEFT JOIN IMAGEN_PRODUCTO img ON img.idProducto = p.idProducto AND img.esPrincipal = 1
      LEFT JOIN IMAGEN_PRODUCTO imgCualquiera ON imgCualquiera.idProducto = p.idProducto
                                            AND imgCualquiera.idImagen = (SELECT MIN(idImagen)
                                                                            FROM IMAGEN_PRODUCTO
                                                                           WHERE idProducto = p.idProducto)
      -- Solo la mejor promocion vigente (porcentaje o monto), nunca la suma.
      OUTER APPLY (
          SELECT TOP (1) pr.idPromocion,
                         CASE WHEN pr.tipoDescuento = N'PORCENTAJE'
                              THEN ROUND(p.precioProducto * pr.valorDescuento / 100, 2)
                              ELSE pr.valorDescuento
                         END AS descuento
            FROM PROMOCION_PRODUCTO pp
            INNER JOIN PROMOCION pr ON pr.idPromocion = pp.idPromocion
           WHERE pp.idProducto = p.idProducto
             AND pr.activa = 1
             AND SYSDATETIME() BETWEEN pr.fechaInicio AND pr.fechaFin
           ORDER BY CASE WHEN pr.tipoDescuento = N'PORCENTAJE'
                         THEN ROUND(p.precioProducto * pr.valorDescuento / 100, 2)
                         ELSE pr.valorDescuento END DESC,
                    pr.idPromocion
      ) AS oferta
     WHERE p.activo = 1
       AND m.activo = 1
       AND c.activo = 1
       AND (@texto IS NULL OR p.nombreProducto LIKE N'%' + @texto + N'%'
            OR p.sku LIKE N'%' + @texto + N'%')
       AND (@idMarca IS NULL OR p.idMarca = @idMarca)
       AND (@idCategoria IS NULL OR p.idCategoria = @idCategoria)
       AND (@precioMin IS NULL OR p.precioProducto >= @precioMin)
       AND (@precioMax IS NULL OR p.precioProducto <= @precioMax)
       AND (@soloOfertas IS NULL OR @soloOfertas = 0 OR oferta.descuento IS NOT NULL)
     ORDER BY p.nombreProducto
     OPTION (RECOMPILE);
END
GO

CREATE OR ALTER PROCEDURE sp_Producto_ObtenerDetalle
    @idProducto INT
AS
BEGIN
    SET NOCOUNT ON;

    IF @idProducto IS NULL OR NOT EXISTS (SELECT 1 FROM PRODUCTO WHERE idProducto = @idProducto)
        THROW 50103, N'El producto no existe.', 1;

    -- Resultado 1: ficha del producto (datos + stock + calificacion + mejor oferta).
    SELECT p.idProducto,
           p.sku,
           p.nombreProducto,
           p.descripcionProducto,
           m.nombreMarca,
           c.nombreCategoria,
           p.precioProducto,
           p.costoProducto,
           p.stockMinimo,
           p.activo,
           i.cantidadDisponible,
           i.cantidadReservada,
           ISNULL(r.calificacionPromedio, 0) AS calificacionPromedio,
           ISNULL(img.urlImagen, imgCualquiera.urlImagen) AS urlImagenPrincipal,
           CASE WHEN oferta.descuento IS NULL THEN p.precioProducto
                WHEN p.precioProducto - oferta.descuento < 0 THEN 0
                ELSE p.precioProducto - oferta.descuento
           END AS precioFinal,
           oferta.idPromocion,
           oferta.nombrePromocion,
           oferta.tipoDescuento,
           oferta.valorDescuento,
           oferta.descuento AS descuentoAplicado,
           oferta.fechaInicio,
           oferta.fechaFin
      FROM PRODUCTO p
      INNER JOIN MARCA m ON m.idMarca = p.idMarca
      INNER JOIN CATEGORIA c ON c.idCategoria = p.idCategoria
      INNER JOIN INVENTARIO i ON i.idProducto = p.idProducto
      LEFT JOIN (SELECT idProducto, AVG(CAST(calificacion AS DECIMAL(10,2))) AS calificacionPromedio
                   FROM RESENA GROUP BY idProducto) r ON r.idProducto = p.idProducto
      LEFT JOIN IMAGEN_PRODUCTO img ON img.idProducto = p.idProducto AND img.esPrincipal = 1
      LEFT JOIN IMAGEN_PRODUCTO imgCualquiera ON imgCualquiera.idProducto = p.idProducto
                                            AND imgCualquiera.idImagen = (SELECT MIN(idImagen)
                                                                            FROM IMAGEN_PRODUCTO
                                                                           WHERE idProducto = p.idProducto)
      OUTER APPLY (
          SELECT TOP (1) pr.idPromocion,
                         pr.nombrePromocion,
                         pr.tipoDescuento,
                         pr.valorDescuento,
                         pr.fechaInicio,
                         pr.fechaFin,
                         CASE WHEN pr.tipoDescuento = N'PORCENTAJE'
                              THEN ROUND(p.precioProducto * pr.valorDescuento / 100, 2)
                              ELSE pr.valorDescuento
                         END AS descuento
            FROM PROMOCION_PRODUCTO pp
            INNER JOIN PROMOCION pr ON pr.idPromocion = pp.idPromocion
           WHERE pp.idProducto = p.idProducto
             AND pr.activa = 1
             AND SYSDATETIME() BETWEEN pr.fechaInicio AND pr.fechaFin
           ORDER BY CASE WHEN pr.tipoDescuento = N'PORCENTAJE'
                         THEN ROUND(p.precioProducto * pr.valorDescuento / 100, 2)
                         ELSE pr.valorDescuento END DESC,
                    pr.idPromocion
      ) AS oferta
     WHERE p.idProducto = @idProducto;

    -- Resultado 2: galeria de imagenes del producto.
    SELECT idImagen, urlImagen, esPrincipal
      FROM IMAGEN_PRODUCTO
     WHERE idProducto = @idProducto
     ORDER BY esPrincipal DESC, idImagen;
END
GO

CREATE OR ALTER PROCEDURE sp_Producto_Imagen_Agregar
    @idProducto INT,
    @urlImagen NVARCHAR(500),
    @esPrincipal BIT = 0,
    @idUsuario INT,
    @idImagen INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    SET @urlImagen = LTRIM(RTRIM(@urlImagen));

    IF @idProducto IS NULL OR NOT EXISTS (SELECT 1 FROM PRODUCTO WHERE idProducto = @idProducto)
        THROW 50103, N'El producto no existe.', 1;
    IF @urlImagen IS NULL OR @urlImagen = ''
        THROW 50101, N'La URL de la imagen es obligatoria.', 1;
    IF EXISTS (SELECT 1 FROM IMAGEN_PRODUCTO WHERE idProducto = @idProducto AND urlImagen = @urlImagen)
        THROW 50110, N'Ese producto ya tiene esa imagen.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    BEGIN TRY
        BEGIN TRAN;
            IF @esPrincipal = 1
                UPDATE IMAGEN_PRODUCTO SET esPrincipal = 0
                 WHERE idProducto = @idProducto AND esPrincipal = 1;

            INSERT INTO IMAGEN_PRODUCTO (idProducto, urlImagen, esPrincipal)
            VALUES (@idProducto, @urlImagen, @esPrincipal);
            SET @idImagen = SCOPE_IDENTITY();
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Producto_Imagen_EstablecerPrincipal
    @idImagen INT,
    @idUsuario INT
AS
BEGIN
    SET NOCOUNT ON;

    IF @idImagen IS NULL OR NOT EXISTS (SELECT 1 FROM IMAGEN_PRODUCTO WHERE idImagen = @idImagen)
        THROW 50110, N'La imagen no existe.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    DECLARE @idProductoImagen INT;
    SELECT @idProductoImagen = idProducto FROM IMAGEN_PRODUCTO WHERE idImagen = @idImagen;

    -- Un solo UPDATE garantiza que la imagen elegida sea la unica principal.
    BEGIN TRY
        BEGIN TRAN;
            UPDATE IMAGEN_PRODUCTO
               SET esPrincipal = CASE WHEN idImagen = @idImagen THEN 1 ELSE 0 END
             WHERE idProducto = @idProductoImagen;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

-- ============================================================================
-- PROMOCION
-- ============================================================================

CREATE OR ALTER PROCEDURE sp_Promocion_Insertar
    @nombrePromocion NVARCHAR(100),
    @descripcionPromocion NVARCHAR(255) = NULL,
    @tipoDescuento NVARCHAR(20),
    @valorDescuento DECIMAL(12,2),
    @fechaInicio DATETIME2,
    @fechaFin DATETIME2,
    @activa BIT = 1,
    @idUsuario INT,
    @idPromocion INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    SET @nombrePromocion = LTRIM(RTRIM(@nombrePromocion));
    SET @tipoDescuento = UPPER(LTRIM(RTRIM(@tipoDescuento)));

    IF @nombrePromocion IS NULL OR @nombrePromocion = ''
        THROW 50101, N'El nombre de la promocion es obligatorio.', 1;
    IF @tipoDescuento NOT IN (N'PORCENTAJE', N'MONTO')
        THROW 50104, N'El tipo de descuento debe ser PORCENTAJE o MONTO.', 1;
    IF @valorDescuento IS NULL OR @valorDescuento <= 0
        THROW 50104, N'El valor del descuento debe ser mayor que cero.', 1;
    IF @tipoDescuento = N'PORCENTAJE' AND @valorDescuento > 100
        THROW 50104, N'Un descuento por porcentaje no puede superar 100.', 1;
    IF @fechaInicio IS NULL OR @fechaFin IS NULL OR @fechaFin <= @fechaInicio
        THROW 50104, N'La fecha fin debe ser mayor que la fecha inicio.', 1;
    IF EXISTS (SELECT 1 FROM PROMOCION WHERE nombrePromocion = @nombrePromocion)
        THROW 50102, N'Ya existe una promocion con ese nombre.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    BEGIN TRY
        BEGIN TRAN;
            INSERT INTO PROMOCION (nombrePromocion, descripcionPromocion, tipoDescuento,
                                   valorDescuento, fechaInicio, fechaFin, activa)
            VALUES (@nombrePromocion, @descripcionPromocion, @tipoDescuento,
                    @valorDescuento, @fechaInicio, @fechaFin, @activa);
            SET @idPromocion = SCOPE_IDENTITY();
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Promocion_Actualizar
    @idPromocion INT,
    @nombrePromocion NVARCHAR(100),
    @descripcionPromocion NVARCHAR(255) = NULL,
    @tipoDescuento NVARCHAR(20),
    @valorDescuento DECIMAL(12,2),
    @fechaInicio DATETIME2,
    @fechaFin DATETIME2,
    @activa BIT = 1,
    @idUsuario INT
AS
BEGIN
    SET NOCOUNT ON;

    SET @nombrePromocion = LTRIM(RTRIM(@nombrePromocion));
    SET @tipoDescuento = UPPER(LTRIM(RTRIM(@tipoDescuento)));

    IF @idPromocion IS NULL OR NOT EXISTS (SELECT 1 FROM PROMOCION WHERE idPromocion = @idPromocion)
        THROW 50103, N'La promocion no existe.', 1;
    IF @nombrePromocion IS NULL OR @nombrePromocion = ''
        THROW 50101, N'El nombre de la promocion es obligatorio.', 1;
    IF @tipoDescuento NOT IN (N'PORCENTAJE', N'MONTO')
        THROW 50104, N'El tipo de descuento debe ser PORCENTAJE o MONTO.', 1;
    IF @valorDescuento IS NULL OR @valorDescuento <= 0
        THROW 50104, N'El valor del descuento debe ser mayor que cero.', 1;
    IF @tipoDescuento = N'PORCENTAJE' AND @valorDescuento > 100
        THROW 50104, N'Un descuento por porcentaje no puede superar 100.', 1;
    IF @fechaInicio IS NULL OR @fechaFin IS NULL OR @fechaFin <= @fechaInicio
        THROW 50104, N'La fecha fin debe ser mayor que la fecha inicio.', 1;
    IF EXISTS (SELECT 1 FROM PROMOCION WHERE nombrePromocion = @nombrePromocion AND idPromocion <> @idPromocion)
        THROW 50102, N'Ya existe otra promocion con ese nombre.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    BEGIN TRY
        BEGIN TRAN;
            UPDATE PROMOCION
               SET nombrePromocion = @nombrePromocion,
                   descripcionPromocion = @descripcionPromocion,
                   tipoDescuento = @tipoDescuento,
                   valorDescuento = @valorDescuento,
                   fechaInicio = @fechaInicio,
                   fechaFin = @fechaFin,
                   activa = @activa
             WHERE idPromocion = @idPromocion;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Promocion_AsignarProducto
    @idPromocion INT,
    @idProducto INT,
    @idUsuario INT
AS
BEGIN
    SET NOCOUNT ON;

    IF @idPromocion IS NULL OR NOT EXISTS (SELECT 1 FROM PROMOCION WHERE idPromocion = @idPromocion)
        THROW 50103, N'La promocion no existe.', 1;
    IF @idProducto IS NULL OR NOT EXISTS (SELECT 1 FROM PRODUCTO WHERE idProducto = @idProducto)
        THROW 50103, N'El producto no existe.', 1;
    IF EXISTS (SELECT 1 FROM PROMOCION_PRODUCTO
                WHERE idPromocion = @idPromocion AND idProducto = @idProducto)
        THROW 50111, N'La promocion ya esta asignada a ese producto.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    -- Puede haber varias promociones sobre el mismo producto: el buscador elige
    -- la de mayor descuento, por eso no se rechaza una segunda asignacion.
    BEGIN TRY
        BEGIN TRAN;
            INSERT INTO PROMOCION_PRODUCTO (idPromocion, idProducto)
            VALUES (@idPromocion, @idProducto);
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Promocion_Listar
    @texto NVARCHAR(100) = NULL,
    @idProducto INT = NULL,
    @soloVigentes BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    SELECT p.idPromocion,
           p.nombrePromocion,
           p.descripcionPromocion,
           p.tipoDescuento,
           p.valorDescuento,
           p.fechaInicio,
           p.fechaFin,
           p.activa,
           CASE WHEN p.activa = 1 AND SYSDATETIME() BETWEEN p.fechaInicio AND p.fechaFin
                THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END AS vigenteHoy,
           (SELECT COUNT(*) FROM PROMOCION_PRODUCTO pp WHERE pp.idPromocion = p.idPromocion) AS cantidadProductos
      FROM PROMOCION p
     WHERE (@texto IS NULL OR p.nombrePromocion LIKE N'%' + @texto + N'%')
       AND (@idProducto IS NULL OR EXISTS (SELECT 1 FROM PROMOCION_PRODUCTO pp
                                           WHERE pp.idPromocion = p.idPromocion
                                             AND pp.idProducto = @idProducto))
       AND (@soloVigentes IS NULL OR @soloVigentes = 0
            OR (p.activa = 1 AND SYSDATETIME() BETWEEN p.fechaInicio AND p.fechaFin))
     ORDER BY p.fechaInicio DESC, p.idPromocion;
END
GO

-- ============================================================================
-- RESENA
-- ============================================================================

CREATE OR ALTER PROCEDURE sp_Resena_Insertar
    @idCliente INT,
    @idProducto INT,
    @calificacion INT,
    @comentario NVARCHAR(500) = NULL,
    @idUsuario INT,
    @idResena INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    IF @idCliente IS NULL OR NOT EXISTS (SELECT 1 FROM CLIENTE WHERE idCliente = @idCliente)
        THROW 50103, N'El cliente no existe.', 1;
    IF @idProducto IS NULL OR NOT EXISTS (SELECT 1 FROM PRODUCTO WHERE idProducto = @idProducto)
        THROW 50103, N'El producto no existe.', 1;
    IF @calificacion IS NULL OR @calificacion < 1 OR @calificacion > 5
        THROW 50104, N'La calificacion debe estar entre 1 y 5.', 1;
    IF EXISTS (SELECT 1 FROM RESENA WHERE idCliente = @idCliente AND idProducto = @idProducto)
        THROW 50102, N'Ese cliente ya dejo una resena de este producto.', 1;
    IF @idUsuario IS NULL OR @idUsuario <= 0
        THROW 50105, N'El usuario que realiza el cambio es obligatorio.', 1;

    -- Regla del equipo: solo puede opinar quien recibio el producto. Se usa el
    -- DETALLE_PEDIDO (precio historico) y el estado 5 = Entregado.
    IF NOT EXISTS (SELECT 1
                     FROM DETALLE_PEDIDO dp
                     INNER JOIN PEDIDO p ON p.idPedido = dp.idPedido
                    WHERE dp.idProducto = @idProducto
                      AND p.idCliente = @idCliente
                      AND p.idEstadoPedido = 5)
        THROW 50109, N'Solo puede opinar un cliente que haya recibido este producto en un pedido entregado.', 1;

    BEGIN TRY
        BEGIN TRAN;
            INSERT INTO RESENA (idCliente, idProducto, calificacion, comentario)
            VALUES (@idCliente, @idProducto, @calificacion, @comentario);
            SET @idResena = SCOPE_IDENTITY();
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE sp_Resena_Listar
    @idProducto INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT r.idResena,
           r.idProducto,
           r.idCliente,
           c.nombreCliente + N' ' + c.apellidoCliente AS nombreCliente,
           r.calificacion,
           r.comentario,
           r.fechaResena
      FROM RESENA r
      INNER JOIN CLIENTE c ON c.idCliente = r.idCliente
     WHERE r.idProducto = @idProducto
     ORDER BY r.fechaResena DESC, r.idResena DESC;
END
GO

PRINT N'Persona 2: SP de catalogos creados/actualizados correctamente en ' + DB_NAME() + N'.';
GO

/* ##########################################################################################
   BLOQUE 2 — Persona 5: usuarios, login, R10 y sp_Producto_Listar
   ########################################################################################## */
-- =====================================================
-- usuarios, login y reporte R10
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


/* ##########################################################################################
   BLOQUE 3 — Persona 3: carrito, checkout, pedidos e inventario
   ########################################################################################## */
/* =============================================================================
   Archivo : sql/dev/03_p3_compra.sql
   Módulo  : Compra (Persona 3) - base de datos tiendaDeportiva (SQL Server)
   Contenido:
     0. sp_Carrito_ObtenerIdActivo   (auxiliar INTERNO, no es parte del API)
     1. sp_Carrito_Obtener
     2. sp_Carrito_AgregarProducto
     3. sp_Carrito_CambiarCantidad
     4. sp_Carrito_EliminarLinea
     5. sp_Checkout_Resumen
     6. sp_Pedido_Confirmar
     7. sp_Pedido_CambiarEstado
     8. sp_Pedido_Cancelar
     9. sp_Pedido_ObtenerDetalle
    10. sp_Inventario_RegistrarMovimiento
    11. sp_Inventario_BajoMinimo      (lee dbo.vw_ExistenciasBajas de 04_vistas.sql)
    12. sp_Inventario_Movimientos

   Rango de errores (THROW) de Persona 3: 50200 - 50399
     50200  Cliente no existe o está inactivo
     50201  Parámetro obligatorio nulo
     50202  La cantidad debe ser mayor que cero
     50203  El producto no existe
     50204  El producto está inactivo / no disponible
     50205  Stock insuficiente
     50206  La línea del carrito no existe
     50207  La línea pertenece a un carrito que ya no está activo
     50208  El cliente no tiene carrito activo o está vacío
     50209  Dirección inexistente, inactiva o de otro cliente
     50210  La provincia de la dirección no tiene tarifa de envío activa
     50211  Total calculado inconsistente (control de seguridad)
     50212  Método de pago inexistente o inactivo
     50213  Usuario inexistente, inactivo o no autorizado para ese cliente
     50214  Transición de estado Pendiente -> Confirmado no permitida / no aplicada
     50215  Total del pedido en cero (PAGO exige monto > 0)
     50216  No se pudo descontar el stock (control de concurrencia)
     50217  No se pudo marcar el carrito como convertido
     50218  El pedido no existe
     50219  El estado de destino no existe
     50220  Transición de estado no permitida / no aplicada
     50221  Cambiar a Cancelado debe hacerse con sp_Pedido_Cancelar
     50222  El pedido ya pasó por ese estado (UQ del historial)
     50223  El pedido no se puede cancelar por su estado (Enviado/Entregado)
     50224  El pedido ya está cancelado / el stock ya fue devuelto
     50225  Motivo obligatorio
     50226  Tipo de movimiento manual inválido (solo ENTRADA y AJUSTE)
     50227  Cantidad inválida (ENTRADA > 0, AJUSTE <> 0, tope de stock)
     50228  El movimiento dejaría el stock en negativo
     50229  El producto no tiene registro de inventario
     50230  No se pudo reintegrar el stock (control de seguridad)
     50298  No se pudo obtener el bloqueo del carrito (reintentar)
     50299  Uso incorrecto del procedimiento auxiliar interno

   Estados fijos:
     ESTADO_CARRITO : 1 = Activo, 2 = Abandonado, 3 = Convertido
     METODO_PAGO    : 1 = Tarjeta simulada, 2 = SINPE simulado, 3 = Contra entrega

   Supuestos documentados:
     - Stock vendible = INVENTARIO.cantidadDisponible (cantidadReservada se
       maneja aparte, al confirmar el pedido). Sin fila de inventario = stock 0.
     - Promoción tipo PORCENTAJE: % sobre el precio unitario.
       Promoción tipo MONTO: monto fijo de descuento POR UNIDAD.
     - Por producto se aplica SOLO la promoción vigente de mayor descuento
       (nunca se suman) y el precio unitario neto nunca baja de 0.
     - PEDIDO.subtotalPedido = suma(cantidad * precio) SIN descuento, de modo
       que total = subtotal - descuento + envío.
     - Los SP de línea (@idDetalleCarrito) no reciben idCliente, por lo que la
       verificación de que la línea pertenece al usuario logueado debe hacerse
       en la capa de aplicación.

   RECOMENDADO (no se crea aquí porque es DDL de otra persona): garantizar a
   nivel de BD un solo carrito activo por cliente:
     CREATE UNIQUE INDEX UX_CARRITO_activo_cliente
         ON CARRITO (idCliente) WHERE idEstadoCarrito = 1;
   ============================================================================= */


/* =============================================================================
   0. sp_Carrito_ObtenerIdActivo  (AUXILIAR INTERNO)
   Devuelve (OUTPUT) el id del carrito activo del cliente; si no tiene, lo crea
   con estado 1 (Activo). Debe ejecutarse dentro de una transacción: usa un
   applock por cliente para que dos peticiones simultáneas no creen dos
   carritos activos.
   ============================================================================= */
CREATE OR ALTER PROCEDURE dbo.sp_Carrito_ObtenerIdActivo
    @idCliente INT,
    @idCarrito INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    IF @@TRANCOUNT = 0
        THROW 50299, N'Uso interno: este procedimiento requiere una transacción abierta.', 1;

    IF @idCliente IS NULL
        THROW 50201, N'El identificador del cliente es obligatorio.', 1;

    -- El cliente debe existir y estar activo
    IF NOT EXISTS (SELECT 1 FROM dbo.CLIENTE WHERE idCliente = @idCliente AND activo = 1)
        THROW 50200, N'El cliente no existe o está inactivo.', 1;

    -- Serializa la creación/consulta del carrito por cliente (se libera al terminar la transacción)
    DECLARE @recurso NVARCHAR(100) = N'CARRITO_CLIENTE_' + CAST(@idCliente AS NVARCHAR(12));
    DECLARE @rc INT;

    EXEC @rc = sys.sp_getapplock
         @Resource    = @recurso,
         @LockMode    = 'Exclusive',
         @LockOwner   = 'Transaction',
         @LockTimeout = 5000;

    IF @rc < 0
        THROW 50298, N'No se pudo obtener el bloqueo del carrito. Intente de nuevo.', 1;

    SET @idCarrito = NULL;

    SELECT TOP (1) @idCarrito = c.idCarrito
    FROM dbo.CARRITO AS c
    WHERE c.idCliente = @idCliente
      AND c.idEstadoCarrito = 1            -- Activo
    ORDER BY c.idCarrito DESC;

    IF @idCarrito IS NULL
    BEGIN
        INSERT INTO dbo.CARRITO (idCliente, idEstadoCarrito)
        VALUES (@idCliente, 1);            -- fechaCreacion toma el DEFAULT

        SET @idCarrito = SCOPE_IDENTITY();
    END
END
GO

/* =============================================================================
   1. sp_Carrito_Obtener @idCliente
   Devuelve el carrito activo con sus productos. Si no tiene, le crea uno.
   Result set 1: encabezado del carrito.
   Result set 2: líneas (a precio de lista; las promociones se calculan en el
                 checkout).
   ============================================================================= */
CREATE OR ALTER PROCEDURE dbo.sp_Carrito_Obtener
    @idCliente INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @idCarrito INT;

        BEGIN TRANSACTION;
            EXEC dbo.sp_Carrito_ObtenerIdActivo
                 @idCliente = @idCliente,
                 @idCarrito = @idCarrito OUTPUT;
        COMMIT TRANSACTION;

        -- Result set 1: encabezado
        SELECT  c.idCarrito,
                c.idCliente,
                c.idEstadoCarrito,
                c.fechaCreacion,
                COUNT(dc.idDetalleCarrito)                           AS cantidadLineas,
                ISNULL(SUM(dc.cantidad), 0)                          AS cantidadArticulos,
                ISNULL(SUM(CAST(dc.cantidad AS DECIMAL(12,2)) * p.precioProducto), 0) AS subtotalReferencial
        FROM dbo.CARRITO AS c
        LEFT JOIN dbo.DETALLE_CARRITO AS dc ON dc.idCarrito  = c.idCarrito
        LEFT JOIN dbo.PRODUCTO        AS p  ON p.idProducto  = dc.idProducto
        WHERE c.idCarrito = @idCarrito
        GROUP BY c.idCarrito, c.idCliente, c.idEstadoCarrito, c.fechaCreacion;

        -- Result set 2: líneas
        SELECT  dc.idDetalleCarrito,
                dc.idProducto,
                p.sku,
                p.nombreProducto,
                img.urlImagen                                        AS imagenPrincipal,
                dc.cantidad,
                p.precioProducto                                     AS precioUnitario,
                CAST(dc.cantidad AS DECIMAL(12,2)) * p.precioProducto AS subtotalLinea,
                p.activo                                             AS productoActivo,
                ISNULL(i.cantidadDisponible, 0)                      AS stockDisponible
        FROM dbo.DETALLE_CARRITO AS dc
        INNER JOIN dbo.PRODUCTO  AS p ON p.idProducto = dc.idProducto
        LEFT  JOIN dbo.INVENTARIO AS i ON i.idProducto = dc.idProducto
        OUTER APPLY (
            SELECT TOP (1) ip.urlImagen
            FROM dbo.IMAGEN_PRODUCTO AS ip
            WHERE ip.idProducto = dc.idProducto AND ip.esPrincipal = 1
            ORDER BY ip.idImagen
        ) AS img
        WHERE dc.idCarrito = @idCarrito
        ORDER BY dc.idDetalleCarrito;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* =============================================================================
   2. sp_Carrito_AgregarProducto @idCliente, @idProducto, @cantidad
   Agrega el producto al carrito activo (lo crea si no existe). Si el producto
   ya estaba, suma la cantidad. Valida producto activo y stock.
   Devuelve la línea resultante.
   ============================================================================= */
CREATE OR ALTER PROCEDURE dbo.sp_Carrito_AgregarProducto
    @idCliente  INT,
    @idProducto INT,
    @cantidad   INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        -- Validación de parámetros
        IF @idCliente IS NULL OR @idProducto IS NULL OR @cantidad IS NULL
            THROW 50201, N'Cliente, producto y cantidad son obligatorios.', 1;

        IF @cantidad <= 0
            THROW 50202, N'La cantidad debe ser mayor que cero.', 1;

        -- Validación del producto
        DECLARE @nombreProducto NVARCHAR(150), @productoActivo BIT;

        SELECT @nombreProducto = p.nombreProducto,
               @productoActivo = p.activo
        FROM dbo.PRODUCTO AS p
        WHERE p.idProducto = @idProducto;

        IF @nombreProducto IS NULL
            THROW 50203, N'El producto indicado no existe.', 1;

        IF @productoActivo = 0
            THROW 50204, N'El producto está inactivo y no puede agregarse al carrito.', 1;

        DECLARE @idCarrito INT,
                @cantidadActual INT,
                @cantidadNueva BIGINT,
                @stock INT,
                @msg NVARCHAR(400);

        BEGIN TRANSACTION;

            -- Obtiene (o crea) el carrito activo; valida cliente y bloquea por cliente
            EXEC dbo.sp_Carrito_ObtenerIdActivo
                 @idCliente = @idCliente,
                 @idCarrito = @idCarrito OUTPUT;

            -- Cantidad que ya tenía de ese producto (NULL si no estaba)
            SELECT @cantidadActual = dc.cantidad
            FROM dbo.DETALLE_CARRITO AS dc WITH (UPDLOCK, HOLDLOCK)
            WHERE dc.idCarrito = @idCarrito AND dc.idProducto = @idProducto;

            SET @cantidadNueva = CAST(ISNULL(@cantidadActual, 0) AS BIGINT) + @cantidad;

            -- Validación de stock sobre la cantidad TOTAL resultante
            SELECT @stock = ISNULL(i.cantidadDisponible, 0)
            FROM (SELECT @idProducto AS idProducto) AS x
            LEFT JOIN dbo.INVENTARIO AS i ON i.idProducto = x.idProducto;

            IF @cantidadNueva > @stock
            BEGIN
                SET @msg = CONCAT(N'Stock insuficiente para "', @nombreProducto, N'": disponible ',
                                  @stock, N', solicitado en carrito ', @cantidadNueva, N'.');
                THROW 50205, @msg, 1;
            END

            IF @cantidadActual IS NULL
                INSERT INTO dbo.DETALLE_CARRITO (idCarrito, idProducto, cantidad)
                VALUES (@idCarrito, @idProducto, CAST(@cantidadNueva AS INT));
            ELSE
                UPDATE dbo.DETALLE_CARRITO
                   SET cantidad = CAST(@cantidadNueva AS INT)
                 WHERE idCarrito = @idCarrito AND idProducto = @idProducto;

        COMMIT TRANSACTION;

        -- Devuelve la línea resultante
        SELECT dc.idDetalleCarrito, dc.idCarrito, dc.idProducto, dc.cantidad
        FROM dbo.DETALLE_CARRITO AS dc
        WHERE dc.idCarrito = @idCarrito AND dc.idProducto = @idProducto;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* =============================================================================
   3. sp_Carrito_CambiarCantidad @idDetalleCarrito, @cantidad
   Fija la cantidad de una línea (valor absoluto, no suma). Debe ser > 0; para
   quitar el producto usar sp_Carrito_EliminarLinea.
   Valida que el carrito esté activo, que el producto esté activo y el stock.
   ============================================================================= */
CREATE OR ALTER PROCEDURE dbo.sp_Carrito_CambiarCantidad
    @idDetalleCarrito INT,
    @cantidad         INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        IF @idDetalleCarrito IS NULL OR @cantidad IS NULL
            THROW 50201, N'La línea del carrito y la cantidad son obligatorias.', 1;

        IF @cantidad <= 0
            THROW 50202, N'La cantidad debe ser mayor que cero. Para quitar el producto use la eliminación de línea.', 1;

        DECLARE @idProducto INT,
                @idEstadoCarrito INT,
                @nombreProducto NVARCHAR(150),
                @productoActivo BIT,
                @stock INT,
                @msg NVARCHAR(400);

        BEGIN TRANSACTION;

            -- Lee y bloquea la línea junto con el estado de su carrito
            SELECT @idProducto      = dc.idProducto,
                   @idEstadoCarrito = c.idEstadoCarrito
            FROM dbo.DETALLE_CARRITO AS dc WITH (UPDLOCK, HOLDLOCK)
            INNER JOIN dbo.CARRITO AS c ON c.idCarrito = dc.idCarrito
            WHERE dc.idDetalleCarrito = @idDetalleCarrito;

            IF @idProducto IS NULL
                THROW 50206, N'La línea del carrito indicada no existe.', 1;

            IF @idEstadoCarrito <> 1
                THROW 50207, N'La línea pertenece a un carrito que ya no está activo.', 1;

            SELECT @nombreProducto = p.nombreProducto,
                   @productoActivo = p.activo,
                   @stock          = ISNULL(i.cantidadDisponible, 0)
            FROM dbo.PRODUCTO AS p
            LEFT JOIN dbo.INVENTARIO AS i ON i.idProducto = p.idProducto
            WHERE p.idProducto = @idProducto;

            IF @productoActivo = 0
                THROW 50204, N'El producto está inactivo; elimine la línea del carrito.', 1;

            IF @cantidad > @stock
            BEGIN
                SET @msg = CONCAT(N'Stock insuficiente para "', @nombreProducto, N'": disponible ',
                                  @stock, N', solicitado ', @cantidad, N'.');
                THROW 50205, @msg, 1;
            END

            UPDATE dbo.DETALLE_CARRITO
               SET cantidad = @cantidad
             WHERE idDetalleCarrito = @idDetalleCarrito;

        COMMIT TRANSACTION;

        -- Devuelve la línea actualizada
        SELECT dc.idDetalleCarrito, dc.idCarrito, dc.idProducto, dc.cantidad
        FROM dbo.DETALLE_CARRITO AS dc
        WHERE dc.idDetalleCarrito = @idDetalleCarrito;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* =============================================================================
   4. sp_Carrito_EliminarLinea @idDetalleCarrito
   Quita un producto del carrito (solo si el carrito sigue activo).
   ============================================================================= */
CREATE OR ALTER PROCEDURE dbo.sp_Carrito_EliminarLinea
    @idDetalleCarrito INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        IF @idDetalleCarrito IS NULL
            THROW 50201, N'La línea del carrito es obligatoria.', 1;

        DECLARE @idEstadoCarrito INT;

        BEGIN TRANSACTION;

            SELECT @idEstadoCarrito = c.idEstadoCarrito
            FROM dbo.DETALLE_CARRITO AS dc WITH (UPDLOCK, HOLDLOCK)
            INNER JOIN dbo.CARRITO AS c ON c.idCarrito = dc.idCarrito
            WHERE dc.idDetalleCarrito = @idDetalleCarrito;

            IF @idEstadoCarrito IS NULL
                THROW 50206, N'La línea del carrito indicada no existe.', 1;

            IF @idEstadoCarrito <> 1
                THROW 50207, N'La línea pertenece a un carrito que ya no está activo.', 1;

            DELETE FROM dbo.DETALLE_CARRITO
             WHERE idDetalleCarrito = @idDetalleCarrito;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* =============================================================================
   5. sp_Checkout_Resumen @idCliente, @idDireccion
   Calcula subtotal, descuento, envío y total para mostrarlos ANTES de pagar.
   NO guarda nada (solo lectura).

   Reglas:
     - Promociones: activa=1 y vigente (fechaInicio <= ahora <= fechaFin).
       Por producto se aplica solo la de mayor descuento por unidad; el
       descuento unitario nunca supera el precio (el neto nunca baja de 0).
     - Envío: tarifa activa de la provincia de la dirección (dirección ->
       distrito -> cantón -> provincia -> TARIFA_ENVIO). Sin tarifa activa
       no se permite el envío.
     - total = subtotal - descuento + envío.
   Result set 1: resumen. Result set 2: detalle por línea.
   ============================================================================= */
CREATE OR ALTER PROCEDURE dbo.sp_Checkout_Resumen
    @idCliente   INT,
    @idDireccion INT
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        IF @idCliente IS NULL OR @idDireccion IS NULL
            THROW 50201, N'Cliente y dirección son obligatorios.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.CLIENTE WHERE idCliente = @idCliente AND activo = 1)
            THROW 50200, N'El cliente no existe o está inactivo.', 1;

        -- Carrito activo con al menos una línea
        DECLARE @idCarrito INT;

        SELECT TOP (1) @idCarrito = c.idCarrito
        FROM dbo.CARRITO AS c
        WHERE c.idCliente = @idCliente AND c.idEstadoCarrito = 1
        ORDER BY c.idCarrito DESC;

        IF @idCarrito IS NULL
           OR NOT EXISTS (SELECT 1 FROM dbo.DETALLE_CARRITO WHERE idCarrito = @idCarrito)
            THROW 50208, N'El cliente no tiene un carrito activo con productos.', 1;

        -- Dirección: debe ser del cliente y estar activa. Se obtiene su provincia.
        DECLARE @idProvincia INT, @nombreProvincia NVARCHAR(100);

        SELECT @idProvincia     = pv.idProvincia,
               @nombreProvincia = pv.nombreProvincia
        FROM dbo.DIRECCION AS d
        INNER JOIN dbo.DISTRITO  AS di ON di.idDistrito  = d.idDistrito
        INNER JOIN dbo.CANTON    AS ca ON ca.idCanton    = di.idCanton
        INNER JOIN dbo.PROVINCIA AS pv ON pv.idProvincia = ca.idProvincia
        WHERE d.idDireccion = @idDireccion
          AND d.idCliente   = @idCliente
          AND d.activa      = 1;

        IF @idProvincia IS NULL
            THROW 50209, N'La dirección no existe, está inactiva o no pertenece al cliente.', 1;

        -- Tarifa de envío activa y válida de esa provincia
        DECLARE @costoEnvio DECIMAL(12,2);

        SELECT @costoEnvio = t.costoEnvio
        FROM dbo.TARIFA_ENVIO AS t
        WHERE t.idProvincia = @idProvincia
          AND t.activa = 1
          AND t.costoEnvio >= 0;

        IF @costoEnvio IS NULL
            THROW 50210, N'La provincia de la dirección no tiene una tarifa de envío activa; no se permite el envío.', 1;

        -- Cálculo de líneas con la mejor promoción vigente por producto
        DECLARE @ahora DATETIME2 = SYSDATETIME();

        DECLARE @Lineas TABLE (
            idDetalleCarrito  INT           NOT NULL PRIMARY KEY,
            idProducto        INT           NOT NULL,
            sku               NVARCHAR(30)  NOT NULL,
            nombreProducto    NVARCHAR(150) NOT NULL,
            productoActivo    BIT           NOT NULL,
            stockDisponible   INT           NOT NULL,
            cantidad          INT           NOT NULL,
            precioUnitario    DECIMAL(12,2) NOT NULL,
            idPromocion       INT           NULL,
            nombrePromocion   NVARCHAR(100) NULL,
            descuentoUnitario DECIMAL(12,2) NOT NULL,
            descuentoLinea    DECIMAL(12,2) NOT NULL,
            subtotalLinea     DECIMAL(12,2) NOT NULL   -- neto: cantidad*precio - descuento
        );

        ;WITH PromoCalculada AS (
            SELECT  dc.idDetalleCarrito,
                    pm.idPromocion,
                    pm.nombrePromocion,
                    c.descUnit,
                    ROW_NUMBER() OVER (
                        PARTITION BY dc.idDetalleCarrito
                        ORDER BY c.descUnit DESC, pm.idPromocion      -- desempate estable
                    ) AS rn
            FROM dbo.DETALLE_CARRITO    AS dc
            INNER JOIN dbo.PRODUCTO     AS p  ON p.idProducto  = dc.idProducto
            INNER JOIN dbo.PROMOCION_PRODUCTO AS pp ON pp.idProducto = dc.idProducto
            INNER JOIN dbo.PROMOCION    AS pm ON pm.idPromocion = pp.idPromocion
            CROSS APPLY (
                SELECT CASE WHEN pm.tipoDescuento = 'PORCENTAJE'
                            THEN CAST(ROUND(p.precioProducto * pm.valorDescuento / 100.0, 2) AS DECIMAL(12,2))
                            ELSE pm.valorDescuento        -- MONTO: por unidad
                       END AS raw
            ) AS r
            CROSS APPLY (
                SELECT CASE WHEN r.raw > p.precioProducto THEN p.precioProducto ELSE r.raw END AS descUnit
            ) AS c                                         -- tope: el precio nunca baja de 0
            WHERE dc.idCarrito = @idCarrito
              AND pm.activa = 1
              AND @ahora >= pm.fechaInicio
              AND @ahora <= pm.fechaFin
        )
        INSERT INTO @Lineas
              (idDetalleCarrito, idProducto, sku, nombreProducto, productoActivo, stockDisponible,
               cantidad, precioUnitario, idPromocion, nombrePromocion,
               descuentoUnitario, descuentoLinea, subtotalLinea)
        SELECT  dc.idDetalleCarrito,
                dc.idProducto,
                p.sku,
                p.nombreProducto,
                p.activo,
                ISNULL(i.cantidadDisponible, 0),
                dc.cantidad,
                p.precioProducto,
                pc.idPromocion,
                pc.nombrePromocion,
                ISNULL(pc.descUnit, 0),
                CAST(dc.cantidad * ISNULL(pc.descUnit, 0) AS DECIMAL(12,2)),
                CAST(dc.cantidad * p.precioProducto - dc.cantidad * ISNULL(pc.descUnit, 0) AS DECIMAL(12,2))
        FROM dbo.DETALLE_CARRITO AS dc
        INNER JOIN dbo.PRODUCTO  AS p  ON p.idProducto = dc.idProducto
        LEFT  JOIN dbo.INVENTARIO AS i ON i.idProducto = dc.idProducto
        LEFT  JOIN PromoCalculada AS pc ON pc.idDetalleCarrito = dc.idDetalleCarrito AND pc.rn = 1
        WHERE dc.idCarrito = @idCarrito;

        -- El carrito debe seguir siendo comprable: productos activos y con stock
        DECLARE @problema NVARCHAR(150), @msg NVARCHAR(400);

        SELECT TOP (1) @problema = l.nombreProducto
        FROM @Lineas AS l WHERE l.productoActivo = 0
        ORDER BY l.idDetalleCarrito;

        IF @problema IS NOT NULL
        BEGIN
            SET @msg = CONCAT(N'El producto "', @problema, N'" ya no está disponible; elimínelo del carrito.');
            THROW 50204, @msg, 1;
        END

        SELECT TOP (1) @problema = l.nombreProducto
        FROM @Lineas AS l WHERE l.cantidad > l.stockDisponible
        ORDER BY l.idDetalleCarrito;

        IF @problema IS NOT NULL
        BEGIN
            SET @msg = CONCAT(N'Stock insuficiente para "', @problema, N'". Ajuste la cantidad en el carrito.');
            THROW 50205, @msg, 1;
        END

        -- Totales: total = subtotal - descuento + envío
        DECLARE @subtotal  DECIMAL(12,2),
                @descuento DECIMAL(12,2),
                @total     DECIMAL(12,2);

        SELECT @subtotal  = SUM(CAST(l.cantidad * l.precioUnitario AS DECIMAL(12,2))),
               @descuento = SUM(l.descuentoLinea)
        FROM @Lineas AS l;

        SET @total = @subtotal - @descuento + @costoEnvio;

        -- Control de seguridad (coherente con CK_PEDIDO_* de la tabla PEDIDO)
        IF @descuento > @subtotal OR @total < 0
            THROW 50211, N'El cálculo del total es inconsistente.', 1;

        -- Result set 1: resumen del checkout
        SELECT  @idCliente        AS idCliente,
                @idCarrito        AS idCarrito,
                @idDireccion      AS idDireccion,
                @nombreProvincia  AS provinciaEnvio,
                (SELECT SUM(cantidad) FROM @Lineas) AS cantidadArticulos,
                @subtotal         AS subtotalPedido,
                @descuento        AS descuentoPedido,
                @costoEnvio       AS costoEnvio,
                @total            AS totalPedido;

        -- Result set 2: detalle por línea
        SELECT  l.idDetalleCarrito,
                l.idProducto,
                l.sku,
                l.nombreProducto,
                l.cantidad,
                l.precioUnitario,
                -- OJO: costoProducto NUNCA se expone al cliente. Quien cree el pedido
                -- debe leer el costo directo de PRODUCTO al llenar DETALLE_PEDIDO.costoUnitario.
                l.idPromocion          AS promocionAplicada,
                l.nombrePromocion,
                l.descuentoUnitario,
                l.descuentoLinea       AS descuento,
                l.subtotalLinea        AS subtotal       -- cantidad*precio - descuento
        FROM @Lineas AS l
        ORDER BY l.idDetalleCarrito;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* =============================================================================
   6. sp_Pedido_Confirmar @idCliente, @idDireccion, @idMetodoPago, @idUsuario,
                          @idPedido OUTPUT
   Convierte el carrito activo del cliente en un pedido CONFIRMADO, en UNA sola
   transacción: o se completan los 9 pasos, o no queda nada (ROLLBACK total).

   Orden de los pasos dentro de la transacción:
     1. Validaciones: usuario, cliente, método de pago, transición 1->2,
        carrito activo con productos, dirección del cliente y tarifa de envío.
     2. Bloqueo de INVENTARIO (UPDLOCK, HOLDLOCK) de los productos del carrito,
        siempre en orden de idProducto para evitar deadlocks entre compras.
     3. Verificación de stock (error 50205 con el nombre del producto).
     4. INSERT en PEDIDO (estado 1 = Pendiente).
     5. INSERT en DETALLE_PEDIDO con precio, costo y descuento de ESE momento.
        (+ PEDIDO_PROMOCION con las promociones realmente aplicadas.)
     6. Descuento de stock y movimiento 'SALIDA' por producto.
     7. PAGO (estado 2 = Aprobado) y ENVIO (estado 1 = Pendiente).
     8. HISTORIAL_ESTADO_PEDIDO (1 Pendiente, 2 Confirmado) y PEDIDO -> estado 2.
     9. CARRITO -> estado 3 (Convertido).

   Notas de diseño:
     - Las reglas de precio/promoción son las mismas de sp_Checkout_Resumen
       (mejor promoción vigente por producto, nunca se suman, neto >= 0).
       Si se cambia una, hay que cambiar la otra.
     - El costo (PRODUCTO.costoProducto) se lee aquí, del lado del servidor, y
       solo se guarda en DETALLE_PEDIDO; nunca se devuelve al cliente.
     - Usa el mismo applock por cliente que sp_Carrito_ObtenerIdActivo, así que
       no puede correr a la vez que un "agregar al carrito" del mismo cliente ni
       confirmar dos veces el mismo carrito (doble clic).
     - Si el pedido falla, @idPedido queda en NULL.
   ============================================================================= */
CREATE OR ALTER PROCEDURE dbo.sp_Pedido_Confirmar
    @idCliente    INT,
    @idDireccion  INT,
    @idMetodoPago INT,
    @idUsuario    INT,
    @idPedido     INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @idPedido = NULL;

    BEGIN TRY
        BEGIN TRANSACTION;

        ------------------------------------------------------------------------
        -- Variables de trabajo
        ------------------------------------------------------------------------
        DECLARE @ahora           DATETIME2 = SYSDATETIME();
        DECLARE @recurso         NVARCHAR(100);
        DECLARE @rc              INT;
        DECLARE @msg             NVARCHAR(400);
        DECLARE @problema        NVARCHAR(150);
        DECLARE @stockProblema   INT;
        DECLARE @cantProblema    INT;

        DECLARE @rolUsuario      INT;
        DECLARE @idClienteUsuario INT;
        DECLARE @idCarrito       INT;
        DECLARE @idProvincia     INT;
        DECLARE @costoEnvio      DECIMAL(12,2);
        DECLARE @numLineas       INT;

        DECLARE @subtotal        DECIMAL(12,2);
        DECLARE @descuento       DECIMAL(12,2);
        DECLARE @total           DECIMAL(12,2);
        DECLARE @referencia      NVARCHAR(100);

        ------------------------------------------------------------------------
        -- PASO 1. Validaciones
        ------------------------------------------------------------------------
        IF @idCliente IS NULL OR @idDireccion IS NULL OR @idMetodoPago IS NULL OR @idUsuario IS NULL
            THROW 50201, N'Cliente, dirección, método de pago y usuario son obligatorios.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.CLIENTE WHERE idCliente = @idCliente AND activo = 1)
            THROW 50200, N'El cliente no existe o está inactivo.', 1;

        -- Usuario que ejecuta la operación (se registra en los movimientos de inventario).
        -- Un usuario cliente (rol 2) solo puede confirmar sus propias compras;
        -- un administrador (rol 1) puede confirmar en nombre de un cliente.
        SELECT @rolUsuario       = u.idRol,
               @idClienteUsuario = u.idCliente
        FROM dbo.USUARIO AS u
        WHERE u.idUsuario = @idUsuario AND u.activo = 1;

        IF @rolUsuario IS NULL
            THROW 50213, N'El usuario que confirma el pedido no existe o está inactivo.', 1;

        IF @rolUsuario = 2 AND @idClienteUsuario <> @idCliente
            THROW 50213, N'Un usuario cliente no puede confirmar pedidos de otro cliente.', 1;

        -- Método de pago existente y activo (1 Tarjeta simulada, 2 SINPE simulado, 3 Contra entrega)
        IF NOT EXISTS (SELECT 1 FROM dbo.METODO_PAGO WHERE idMetodoPago = @idMetodoPago AND activo = 1)
            THROW 50212, N'El método de pago no existe o está inactivo.', 1;

        -- La máquina de estados debe permitir Pendiente (1) -> Confirmado (2)
        IF NOT EXISTS (SELECT 1 FROM dbo.TRANSICION_ESTADO
                        WHERE idEstadoOrigen = 1 AND idEstadoDestino = 2)
            THROW 50214, N'La transición de estado Pendiente a Confirmado no está permitida.', 1;

        -- Serializa con otras operaciones sobre el carrito del mismo cliente
        -- (mismo recurso que sp_Carrito_ObtenerIdActivo); se libera al terminar.
        SET @recurso = N'CARRITO_CLIENTE_' + CAST(@idCliente AS NVARCHAR(12));

        EXEC @rc = sys.sp_getapplock
             @Resource    = @recurso,
             @LockMode    = 'Exclusive',
             @LockOwner   = 'Transaction',
             @LockTimeout = 5000;

        IF @rc < 0
            THROW 50298, N'No se pudo obtener el bloqueo del carrito. Intente de nuevo.', 1;

        -- Carrito activo (se bloquea la fila hasta el final de la transacción)
        SELECT TOP (1) @idCarrito = c.idCarrito
        FROM dbo.CARRITO AS c WITH (UPDLOCK, HOLDLOCK)
        WHERE c.idCliente = @idCliente
          AND c.idEstadoCarrito = 1                      -- Activo
        ORDER BY c.idCarrito DESC;

        IF @idCarrito IS NULL
           OR NOT EXISTS (SELECT 1 FROM dbo.DETALLE_CARRITO WHERE idCarrito = @idCarrito)
            THROW 50208, N'El cliente no tiene un carrito activo con productos.', 1;

        -- La dirección debe ser del cliente y estar activa; de ella sale la provincia
        SELECT @idProvincia = pv.idProvincia
        FROM dbo.DIRECCION AS d
        INNER JOIN dbo.DISTRITO  AS di ON di.idDistrito  = d.idDistrito
        INNER JOIN dbo.CANTON    AS ca ON ca.idCanton    = di.idCanton
        INNER JOIN dbo.PROVINCIA AS pv ON pv.idProvincia = ca.idProvincia
        WHERE d.idDireccion = @idDireccion
          AND d.idCliente   = @idCliente
          AND d.activa      = 1;

        IF @idProvincia IS NULL
            THROW 50209, N'La dirección no existe, está inactiva o no pertenece al cliente.', 1;

        -- Tarifa de envío activa y válida de esa provincia; sin ella no hay envío
        SELECT @costoEnvio = t.costoEnvio
        FROM dbo.TARIFA_ENVIO AS t
        WHERE t.idProvincia = @idProvincia
          AND t.activa = 1
          AND t.costoEnvio >= 0;

        IF @costoEnvio IS NULL
            THROW 50210, N'La provincia de la dirección no tiene una tarifa de envío activa; no se permite el envío.', 1;

        ------------------------------------------------------------------------
        -- PASO 2. Bloqueo de inventario + cálculo de líneas
        -- Se leen precio/costo/promoción y, en la misma sentencia, se bloquean
        -- las filas de INVENTARIO con UPDLOCK, HOLDLOCK. El ORDER BY idProducto
        -- fija un orden de bloqueo único para todas las compras (evita deadlocks).
        ------------------------------------------------------------------------
        DECLARE @Lineas TABLE (
            idProducto        INT           NOT NULL PRIMARY KEY,
            nombreProducto    NVARCHAR(150) NOT NULL,
            productoActivo    BIT           NOT NULL,
            idInventario      INT           NULL,
            stockDisponible   INT           NOT NULL,
            cantidad          INT           NOT NULL,
            precioUnitario    DECIMAL(12,2) NOT NULL,
            costoUnitario     DECIMAL(12,2) NOT NULL,   -- solo interno: va a DETALLE_PEDIDO
            idPromocion       INT           NULL,
            descuentoUnitario DECIMAL(12,2) NOT NULL,
            descuentoLinea    DECIMAL(12,2) NOT NULL
        );

        ;WITH PromoCalculada AS (
            SELECT  dc.idProducto,
                    pm.idPromocion,
                    c.descUnit,
                    ROW_NUMBER() OVER (
                        PARTITION BY dc.idProducto
                        ORDER BY c.descUnit DESC, pm.idPromocion      -- solo la mayor, desempate estable
                    ) AS rn
            FROM dbo.DETALLE_CARRITO AS dc
            INNER JOIN dbo.PRODUCTO           AS p  ON p.idProducto   = dc.idProducto
            INNER JOIN dbo.PROMOCION_PRODUCTO AS pp ON pp.idProducto  = dc.idProducto
            INNER JOIN dbo.PROMOCION          AS pm ON pm.idPromocion = pp.idPromocion
            CROSS APPLY (
                SELECT CASE WHEN pm.tipoDescuento = 'PORCENTAJE'
                            THEN CAST(ROUND(p.precioProducto * pm.valorDescuento / 100.0, 2) AS DECIMAL(12,2))
                            ELSE pm.valorDescuento                    -- MONTO: por unidad
                       END AS raw
            ) AS r
            CROSS APPLY (
                SELECT CASE WHEN r.raw > p.precioProducto THEN p.precioProducto ELSE r.raw END AS descUnit
            ) AS c                                                    -- el precio neto nunca baja de 0
            WHERE dc.idCarrito = @idCarrito
              AND pm.activa = 1
              AND @ahora >= pm.fechaInicio
              AND @ahora <= pm.fechaFin
        )
        INSERT INTO @Lineas
              (idProducto, nombreProducto, productoActivo, idInventario, stockDisponible,
               cantidad, precioUnitario, costoUnitario, idPromocion, descuentoUnitario, descuentoLinea)
        SELECT  dc.idProducto,
                p.nombreProducto,
                p.activo,
                i.idInventario,
                ISNULL(i.cantidadDisponible, 0),
                dc.cantidad,
                p.precioProducto,
                p.costoProducto,
                pc.idPromocion,
                ISNULL(pc.descUnit, 0),
                CAST(dc.cantidad * ISNULL(pc.descUnit, 0) AS DECIMAL(12,2))
        FROM dbo.DETALLE_CARRITO AS dc
        INNER JOIN dbo.PRODUCTO  AS p ON p.idProducto = dc.idProducto
        LEFT  JOIN dbo.INVENTARIO AS i WITH (UPDLOCK, HOLDLOCK) ON i.idProducto = dc.idProducto
        LEFT  JOIN PromoCalculada AS pc ON pc.idProducto = dc.idProducto AND pc.rn = 1
        WHERE dc.idCarrito = @idCarrito
        ORDER BY dc.idProducto;

        SELECT @numLineas = COUNT(*) FROM @Lineas;

        ------------------------------------------------------------------------
        -- PASO 3. Productos activos y stock suficiente (con el inventario ya bloqueado)
        ------------------------------------------------------------------------
        SELECT TOP (1) @problema = l.nombreProducto
        FROM @Lineas AS l
        WHERE l.productoActivo = 0
        ORDER BY l.idProducto;

        IF @problema IS NOT NULL
        BEGIN
            SET @msg = CONCAT(N'El producto "', @problema, N'" ya no está disponible; elimínelo del carrito.');
            THROW 50204, @msg, 1;
        END

        SELECT TOP (1) @problema      = l.nombreProducto,
                       @stockProblema = l.stockDisponible,
                       @cantProblema  = l.cantidad
        FROM @Lineas AS l
        WHERE l.cantidad > l.stockDisponible
        ORDER BY l.idProducto;

        IF @problema IS NOT NULL
        BEGIN
            SET @msg = CONCAT(N'No hay suficiente stock de ', @problema,
                              N'. Disponible: ', @stockProblema, N', solicitado: ', @cantProblema, N'.');
            THROW 50205, @msg, 1;
        END

        -- Totales: total = subtotal - descuento + envío
        SELECT @subtotal  = SUM(CAST(l.cantidad * l.precioUnitario AS DECIMAL(12,2))),
               @descuento = SUM(l.descuentoLinea)
        FROM @Lineas AS l;

        SET @total = @subtotal - @descuento + @costoEnvio;

        IF @descuento > @subtotal OR @total < 0
            THROW 50211, N'El cálculo del total es inconsistente.', 1;

        -- PAGO exige montoPago > 0 (CK_PAGO_monto)
        IF @total = 0
            THROW 50215, N'El total del pedido es cero; no se puede registrar un pago por ese monto.', 1;

        ------------------------------------------------------------------------
        -- PASO 4. Encabezado del pedido (inicia en 1 = Pendiente)
        ------------------------------------------------------------------------
        INSERT INTO dbo.PEDIDO
              (idCliente, idDireccion, idEstadoPedido, subtotalPedido, descuentoPedido, costoEnvio, totalPedido)
        VALUES (@idCliente, @idDireccion, 1, @subtotal, @descuento, @costoEnvio, @total);

        SET @idPedido = SCOPE_IDENTITY();

        ------------------------------------------------------------------------
        -- PASO 5. Detalle del pedido: valores históricos de la compra
        --   subtotal = cantidad * precioUnitario - descuento   (CK_DETALLE_PEDIDO_subtotal)
        ------------------------------------------------------------------------
        INSERT INTO dbo.DETALLE_PEDIDO
              (idPedido, idProducto, cantidad, precioUnitario, costoUnitario, descuento, subtotal)
        SELECT  @idPedido,
                l.idProducto,
                l.cantidad,
                l.precioUnitario,
                l.costoUnitario,
                l.descuentoLinea,
                CAST(l.cantidad * l.precioUnitario - l.descuentoLinea AS DECIMAL(12,2))
        FROM @Lineas AS l;

        -- Trazabilidad: promociones que realmente se aplicaron en este pedido
        INSERT INTO dbo.PEDIDO_PROMOCION (idPedido, idPromocion)
        SELECT DISTINCT @idPedido, l.idPromocion
        FROM @Lineas AS l
        WHERE l.idPromocion IS NOT NULL AND l.descuentoLinea > 0;

        ------------------------------------------------------------------------
        -- PASO 6. Descuento de stock + movimiento 'SALIDA' por producto
        -- El filtro cantidadDisponible >= cantidad es una segunda defensa
        -- (además de CK_INVENTARIO_disponible) contra el stock negativo.
        ------------------------------------------------------------------------
        UPDATE i
           SET i.cantidadDisponible  = i.cantidadDisponible - l.cantidad,
               i.ultimaActualizacion = SYSDATETIME()
        FROM dbo.INVENTARIO AS i
        INNER JOIN @Lineas AS l ON l.idInventario = i.idInventario
        WHERE i.cantidadDisponible >= l.cantidad;

        IF @@ROWCOUNT <> @numLineas
            THROW 50216, N'No se pudo descontar el stock de todos los productos; se canceló el pedido.', 1;

        INSERT INTO dbo.MOVIMIENTO_INVENTARIO
              (idInventario, idUsuario, idPedido, tipoMovimiento, cantidad, motivo)
        SELECT  l.idInventario,
                @idUsuario,
                @idPedido,
                N'SALIDA',
                l.cantidad,
                CONCAT(N'Venta - Pedido #', @idPedido)
        FROM @Lineas AS l;

        ------------------------------------------------------------------------
        -- PASO 7. Pago (2 = Aprobado) y envío (1 = Pendiente)
        -- Pago simulado: la referencia es solo un identificador interno.
        ------------------------------------------------------------------------
        SET @referencia = CONCAT(N'SIM-', @idMetodoPago, N'-', @idPedido, N'-',
                                 UPPER(LEFT(REPLACE(CONVERT(NVARCHAR(36), NEWID()), N'-', N''), 8)));

        INSERT INTO dbo.PAGO
              (idPedido, idMetodoPago, idEstadoPago, montoPago, referenciaSimulada)
        VALUES (@idPedido, @idMetodoPago, 2, @total, @referencia);

        -- La empresa de transporte, el código de seguimiento y las fechas se
        -- completan después, cuando el pedido se despacha.
        INSERT INTO dbo.ENVIO (idPedido, idEstadoEnvio)
        VALUES (@idPedido, 1);

        ------------------------------------------------------------------------
        -- PASO 8. Historial de estados y paso del pedido a 2 = Confirmado
        ------------------------------------------------------------------------
        INSERT INTO dbo.HISTORIAL_ESTADO_PEDIDO (idPedido, idEstadoPedido, observacion)
        VALUES (@idPedido, 1, N'Pedido creado a partir del carrito.');

        UPDATE dbo.PEDIDO
           SET idEstadoPedido = 2
         WHERE idPedido = @idPedido
           AND idEstadoPedido = 1;

        IF @@ROWCOUNT <> 1
            THROW 50214, N'No se pudo pasar el pedido a estado Confirmado.', 1;

        INSERT INTO dbo.HISTORIAL_ESTADO_PEDIDO (idPedido, idEstadoPedido, observacion)
        VALUES (@idPedido, 2, N'Pedido confirmado: pago aprobado y stock descontado.');

        ------------------------------------------------------------------------
        -- PASO 9. Carrito -> 3 = Convertido
        ------------------------------------------------------------------------
        UPDATE dbo.CARRITO
           SET idEstadoCarrito = 3
         WHERE idCarrito = @idCarrito
           AND idEstadoCarrito = 1;

        IF @@ROWCOUNT <> 1
            THROW 50217, N'No se pudo marcar el carrito como convertido.', 1;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        -- El pedido se deshizo: que nadie reciba un id que ya no existe
        SET @idPedido = NULL;

        THROW;
    END CATCH
END
GO

/* =============================================================================
   7. sp_Pedido_CambiarEstado @idPedido, @idEstadoNuevo, @idUsuario,
                              @observacion = NULL
   Cambia el estado de un pedido siguiendo la máquina de estados
   (TRANSICION_ESTADO) y deja constancia en HISTORIAL_ESTADO_PEDIDO.

   Reglas:
     - Solo un administrador activo (rol 1) puede cambiar estados a mano.
     - Pasar a 6 (Cancelado) NO se permite aquí: la cancelación devuelve stock
       y reembolsa el pago, y eso solo lo hace sp_Pedido_Cancelar.
     - HISTORIAL_ESTADO_PEDIDO no tiene columna de usuario, así que el id del
       usuario se agrega al final de la observación: "... [usuario #N]".
   ============================================================================= */
CREATE OR ALTER PROCEDURE dbo.sp_Pedido_CambiarEstado
    @idPedido      INT,
    @idEstadoNuevo INT,
    @idUsuario     INT,
    @observacion   NVARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @rolUsuario   INT;
        DECLARE @estadoActual INT;
        DECLARE @nomActual    NVARCHAR(50);
        DECLARE @nomNuevo     NVARCHAR(50);
        DECLARE @etiqueta     NVARCHAR(40);
        DECLARE @obsFinal     NVARCHAR(255);
        DECLARE @msg          NVARCHAR(400);

        IF @idPedido IS NULL OR @idEstadoNuevo IS NULL OR @idUsuario IS NULL
            THROW 50201, N'Pedido, estado nuevo y usuario son obligatorios.', 1;

        SET @observacion = NULLIF(LTRIM(RTRIM(@observacion)), N'');

        -- Usuario: debe existir, estar activo y ser administrador
        SELECT @rolUsuario = u.idRol
        FROM dbo.USUARIO AS u
        WHERE u.idUsuario = @idUsuario AND u.activo = 1;

        IF @rolUsuario IS NULL OR @rolUsuario <> 1
            THROW 50213, N'Solo un administrador activo puede cambiar el estado de un pedido.', 1;

        -- Estado destino existente
        SELECT @nomNuevo = e.nombreEstado
        FROM dbo.ESTADO_PEDIDO AS e
        WHERE e.idEstadoPedido = @idEstadoNuevo;

        IF @nomNuevo IS NULL
            THROW 50219, N'El estado de destino no existe.', 1;

        -- La cancelación tiene su propio procedimiento (devuelve stock y reembolsa)
        IF @idEstadoNuevo = 6
            THROW 50221, N'Para cancelar un pedido use sp_Pedido_Cancelar; no se puede cambiar a Cancelado desde aquí.', 1;

        -- Lee y bloquea el pedido para que dos cambios simultáneos no se pisen
        SELECT @estadoActual = p.idEstadoPedido
        FROM dbo.PEDIDO AS p WITH (UPDLOCK, HOLDLOCK)
        WHERE p.idPedido = @idPedido;

        IF @estadoActual IS NULL
            THROW 50218, N'El pedido no existe.', 1;

        SELECT @nomActual = e.nombreEstado
        FROM dbo.ESTADO_PEDIDO AS e
        WHERE e.idEstadoPedido = @estadoActual;

        -- ¿La máquina de estados permite este cambio?
        IF NOT EXISTS (SELECT 1 FROM dbo.TRANSICION_ESTADO
                        WHERE idEstadoOrigen = @estadoActual AND idEstadoDestino = @idEstadoNuevo)
        BEGIN
            SET @msg = CONCAT(N'No se puede pasar de ', @nomActual, N' a ', @nomNuevo, N'.');
            THROW 50220, @msg, 1;
        END

        -- HISTORIAL_ESTADO_PEDIDO tiene UNIQUE (idPedido, idEstadoPedido)
        IF EXISTS (SELECT 1 FROM dbo.HISTORIAL_ESTADO_PEDIDO
                    WHERE idPedido = @idPedido AND idEstadoPedido = @idEstadoNuevo)
        BEGIN
            SET @msg = CONCAT(N'El pedido ya pasó por el estado ', @nomNuevo, N'; no puede repetirse.');
            THROW 50222, @msg, 1;
        END

        UPDATE dbo.PEDIDO
           SET idEstadoPedido = @idEstadoNuevo
         WHERE idPedido = @idPedido
           AND idEstadoPedido = @estadoActual;

        IF @@ROWCOUNT <> 1
            THROW 50220, N'No se pudo actualizar el estado del pedido; intente de nuevo.', 1;

        -- Observación con el usuario al final (se recorta el texto, nunca la etiqueta)
        SET @etiqueta = CONCAT(N' [usuario #', @idUsuario, N']');
        SET @obsFinal = CONCAT(
                            LEFT(ISNULL(@observacion, CONCAT(N'Cambio de estado: ', @nomActual, N' a ', @nomNuevo)),
                                 255 - LEN(@etiqueta)),
                            @etiqueta);

        INSERT INTO dbo.HISTORIAL_ESTADO_PEDIDO (idPedido, idEstadoPedido, observacion)
        VALUES (@idPedido, @idEstadoNuevo, @obsFinal);      -- fechaCambio toma el DEFAULT

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* =============================================================================
   8. sp_Pedido_Cancelar @idPedido, @idUsuario, @motivo
   Cancela un pedido en estado 1 (Pendiente), 2 (Confirmado) o 3 (En
   preparación) en UNA transacción:
     - reintegra el stock a INVENTARIO y registra un movimiento 'DEVOLUCION'
       (con idPedido) por cada línea,
     - pasa el pedido a 6 (Cancelado),
     - pasa a 4 (Reembolsado) los pagos que estaban en 2 (Aprobado),
     - registra el cambio en HISTORIAL_ESTADO_PEDIDO.
   Un pedido Enviado/Entregado no se puede cancelar, y uno ya Cancelado no
   devuelve stock por segunda vez (se verifica el estado y, además, que no
   exista ya una DEVOLUCION de ese pedido).

   Quién puede cancelar: un administrador (rol 1) o el cliente dueño del pedido
   (usuario rol 2 cuyo idCliente coincide con el del pedido).
   Los pagos que no estaban Aprobados (Pendiente o Rechazado) no se reembolsan.
   ============================================================================= */
CREATE OR ALTER PROCEDURE dbo.sp_Pedido_Cancelar
    @idPedido  INT,
    @idUsuario INT,
    @motivo    NVARCHAR(255)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @rolUsuario       INT;
        DECLARE @idClienteUsuario INT;
        DECLARE @estadoActual     INT;
        DECLARE @idClientePedido  INT;
        DECLARE @nomActual        NVARCHAR(50);
        DECLARE @numLineas        INT;
        DECLARE @etiqueta         NVARCHAR(40);
        DECLARE @obsFinal         NVARCHAR(255);
        DECLARE @msg              NVARCHAR(400);

        IF @idPedido IS NULL OR @idUsuario IS NULL
            THROW 50201, N'El pedido y el usuario son obligatorios.', 1;

        SET @motivo = LTRIM(RTRIM(@motivo));
        IF @motivo IS NULL OR @motivo = N''
            THROW 50225, N'El motivo de la cancelación es obligatorio.', 1;

        -- Usuario: existente y activo
        SELECT @rolUsuario       = u.idRol,
               @idClienteUsuario = u.idCliente
        FROM dbo.USUARIO AS u
        WHERE u.idUsuario = @idUsuario AND u.activo = 1;

        IF @rolUsuario IS NULL
            THROW 50213, N'El usuario no existe o está inactivo.', 1;

        -- Lee y bloquea el pedido: dos cancelaciones simultáneas se serializan
        SELECT @estadoActual    = p.idEstadoPedido,
               @idClientePedido = p.idCliente
        FROM dbo.PEDIDO AS p WITH (UPDLOCK, HOLDLOCK)
        WHERE p.idPedido = @idPedido;

        IF @estadoActual IS NULL
            THROW 50218, N'El pedido no existe.', 1;

        IF @rolUsuario = 2 AND @idClienteUsuario <> @idClientePedido
            THROW 50213, N'Un usuario cliente no puede cancelar pedidos de otro cliente.', 1;

        -- Ya cancelado: no se devuelve stock dos veces
        IF @estadoActual = 6
            THROW 50224, N'El pedido ya está cancelado; el stock ya fue devuelto.', 1;

        -- Solo Pendiente, Confirmado o En preparación
        IF @estadoActual NOT IN (1, 2, 3)
        BEGIN
            SELECT @nomActual = e.nombreEstado
            FROM dbo.ESTADO_PEDIDO AS e
            WHERE e.idEstadoPedido = @estadoActual;

            SET @msg = CONCAT(N'No se puede cancelar un pedido en estado ', @nomActual, N'.');
            THROW 50223, @msg, 1;
        END

        -- Segunda defensa contra devolver dos veces
        IF EXISTS (SELECT 1 FROM dbo.MOVIMIENTO_INVENTARIO
                    WHERE idPedido = @idPedido AND tipoMovimiento = N'DEVOLUCION')
            THROW 50224, N'El stock de este pedido ya fue devuelto anteriormente.', 1;

        ------------------------------------------------------------------------
        -- Reintegro de stock: se bloquean las filas de INVENTARIO de las líneas
        ------------------------------------------------------------------------
        DECLARE @Lineas TABLE (
            idInventario INT NOT NULL PRIMARY KEY,
            idProducto   INT NOT NULL,
            cantidad     INT NOT NULL
        );

        INSERT INTO @Lineas (idInventario, idProducto, cantidad)
        SELECT  i.idInventario, dp.idProducto, dp.cantidad
        FROM dbo.DETALLE_PEDIDO AS dp
        INNER JOIN dbo.INVENTARIO AS i WITH (UPDLOCK, HOLDLOCK) ON i.idProducto = dp.idProducto
        WHERE dp.idPedido = @idPedido
        ORDER BY dp.idProducto;

        SELECT @numLineas = COUNT(*) FROM dbo.DETALLE_PEDIDO WHERE idPedido = @idPedido;

        -- Toda línea debe tener su fila de inventario
        IF (SELECT COUNT(*) FROM @Lineas) <> @numLineas
            THROW 50229, N'Algún producto del pedido no tiene registro de inventario; no se puede devolver el stock.', 1;

        UPDATE i
           SET i.cantidadDisponible  = i.cantidadDisponible + l.cantidad,
               i.ultimaActualizacion = SYSDATETIME()
        FROM dbo.INVENTARIO AS i
        INNER JOIN @Lineas AS l ON l.idInventario = i.idInventario;

        IF @@ROWCOUNT <> @numLineas
            THROW 50230, N'No se pudo reintegrar el stock de todos los productos; se canceló la operación.', 1;

        -- Un movimiento DEVOLUCION por línea (SALIDA/DEVOLUCION exigen idPedido)
        INSERT INTO dbo.MOVIMIENTO_INVENTARIO
              (idInventario, idUsuario, idPedido, tipoMovimiento, cantidad, motivo)
        SELECT  l.idInventario,
                @idUsuario,
                @idPedido,
                N'DEVOLUCION',
                l.cantidad,
                LEFT(CONCAT(N'Cancelación del pedido #', @idPedido, N': ', @motivo), 255)
        FROM @Lineas AS l;

        ------------------------------------------------------------------------
        -- Pedido -> 6 (Cancelado)
        ------------------------------------------------------------------------
        UPDATE dbo.PEDIDO
           SET idEstadoPedido = 6
         WHERE idPedido = @idPedido
           AND idEstadoPedido = @estadoActual;

        IF @@ROWCOUNT <> 1
            THROW 50220, N'No se pudo cambiar el pedido a Cancelado; intente de nuevo.', 1;

        ------------------------------------------------------------------------
        -- Pagos aprobados -> 4 (Reembolsado)
        ------------------------------------------------------------------------
        UPDATE dbo.PAGO
           SET idEstadoPago = 4
         WHERE idPedido = @idPedido
           AND idEstadoPago = 2;

        ------------------------------------------------------------------------
        -- Historial (el usuario va al final de la observación)
        ------------------------------------------------------------------------
        SET @etiqueta = CONCAT(N' [usuario #', @idUsuario, N']');
        SET @obsFinal = CONCAT(LEFT(CONCAT(N'Cancelado: ', @motivo), 255 - LEN(@etiqueta)), @etiqueta);

        INSERT INTO dbo.HISTORIAL_ESTADO_PEDIDO (idPedido, idEstadoPedido, observacion)
        VALUES (@idPedido, 6, @obsFinal);

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* =============================================================================
   9. sp_Pedido_ObtenerDetalle @idPedido
   Solo lectura. Dos result sets:
     1. Cabecera: pedido, cliente, estado, totales, dirección de entrega,
        último pago y envío.
     2. Líneas con los precios y descuentos HISTÓRICOS del momento de la compra.
   NO devuelve costoUnitario (es información interna de la tienda).
   Este SP no recibe idCliente: que el pedido pertenezca al usuario que lo
   consulta debe verificarse en la capa de aplicación.
   ============================================================================= */
CREATE OR ALTER PROCEDURE dbo.sp_Pedido_ObtenerDetalle
    @idPedido INT
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        IF @idPedido IS NULL
            THROW 50201, N'El pedido es obligatorio.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.PEDIDO WHERE idPedido = @idPedido)
            THROW 50218, N'El pedido no existe.', 1;

        -- Result set 1: cabecera
        SELECT  p.idPedido,
                p.fechaPedido,
                p.idEstadoPedido,
                ep.nombreEstado                              AS estadoPedido,
                -- cliente
                c.idCliente,
                c.nombreCliente + N' ' + c.apellidoCliente   AS nombreCliente,
                c.correoCliente,
                c.telefonoCliente,
                -- entrega
                d.idDireccion,
                pv.nombreProvincia,
                ca.nombreCanton,
                di.nombreDistrito,
                d.otrasReferencia,
                -- totales
                p.subtotalPedido,
                p.descuentoPedido,
                p.costoEnvio,
                p.totalPedido,
                -- pago (el más reciente)
                pg.idPago,
                mp.nombreMetodo                              AS metodoPago,
                epg.nombreEstado                             AS estadoPago,
                pg.montoPago,
                pg.fechaPago,
                pg.referenciaSimulada,
                -- envío
                ev.idEnvio,
                ev.empresaTransporte,
                ev.codigoSeguimiento,
                ev.fechaEnvio,
                ev.fechaEntrega,
                een.nombreEstado                             AS estadoEnvio
        FROM dbo.PEDIDO AS p
        INNER JOIN dbo.ESTADO_PEDIDO AS ep  ON ep.idEstadoPedido = p.idEstadoPedido
        INNER JOIN dbo.CLIENTE       AS c   ON c.idCliente       = p.idCliente
        INNER JOIN dbo.DIRECCION     AS d   ON d.idDireccion     = p.idDireccion
        INNER JOIN dbo.DISTRITO      AS di  ON di.idDistrito     = d.idDistrito
        INNER JOIN dbo.CANTON        AS ca  ON ca.idCanton       = di.idCanton
        INNER JOIN dbo.PROVINCIA     AS pv  ON pv.idProvincia    = ca.idProvincia
        OUTER APPLY (
            SELECT TOP (1) x.idPago, x.idMetodoPago, x.idEstadoPago,
                           x.montoPago, x.fechaPago, x.referenciaSimulada
            FROM dbo.PAGO AS x
            WHERE x.idPedido = p.idPedido
            ORDER BY x.idPago DESC
        ) AS pg
        LEFT JOIN dbo.METODO_PAGO  AS mp  ON mp.idMetodoPago  = pg.idMetodoPago
        LEFT JOIN dbo.ESTADO_PAGO  AS epg ON epg.idEstadoPago = pg.idEstadoPago
        LEFT JOIN dbo.ENVIO        AS ev  ON ev.idPedido      = p.idPedido
        LEFT JOIN dbo.ESTADO_ENVIO AS een ON een.idEstadoEnvio = ev.idEstadoEnvio
        WHERE p.idPedido = @idPedido;

        -- Result set 2: líneas con valores históricos (sin costo)
        SELECT  dp.idDetallePedido,
                dp.idProducto,
                pr.sku,
                pr.nombreProducto,
                dp.cantidad,
                dp.precioUnitario,
                dp.descuento,
                dp.subtotal                                  -- cantidad * precioUnitario - descuento
        FROM dbo.DETALLE_PEDIDO AS dp
        INNER JOIN dbo.PRODUCTO AS pr ON pr.idProducto = dp.idProducto
        WHERE dp.idPedido = @idPedido
        ORDER BY dp.idDetallePedido;
    END TRY
    BEGIN CATCH
        THROW;
    END CATCH
END
GO

/* =============================================================================
   10. sp_Inventario_RegistrarMovimiento @idProducto, @tipoMovimiento,
                                         @cantidad, @motivo, @idUsuario
   Movimientos MANUALES de inventario. Solo 'ENTRADA' y 'AJUSTE':
     - ENTRADA: cantidad > 0, suma al stock (compras a proveedor, reposición).
     - AJUSTE : cantidad <> 0; puede ser negativa (merma, daño, conteo físico).
     - SALIDA y DEVOLUCION los genera el flujo de pedidos (llevan idPedido),
       por eso aquí se rechazan; ENTRADA y AJUSTE nunca llevan idPedido.
     - El motivo es obligatorio en ambos tipos.
     - Nunca puede quedar stock negativo.
   Solo un administrador activo (rol 1) puede registrar movimientos manuales.
   Devuelve una fila con el stock anterior y el nuevo.
   ============================================================================= */
CREATE OR ALTER PROCEDURE dbo.sp_Inventario_RegistrarMovimiento
    @idProducto     INT,
    @tipoMovimiento NVARCHAR(20),
    @cantidad       INT,
    @motivo         NVARCHAR(255),
    @idUsuario      INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @rolUsuario    INT;
        DECLARE @idInventario  INT;
        DECLARE @stockActual   INT;
        DECLARE @stockNuevo    BIGINT;
        DECLARE @idMovimiento  INT;
        DECLARE @msg           NVARCHAR(400);

        IF @idProducto IS NULL OR @tipoMovimiento IS NULL OR @cantidad IS NULL OR @idUsuario IS NULL
            THROW 50201, N'Producto, tipo de movimiento, cantidad y usuario son obligatorios.', 1;

        SET @tipoMovimiento = UPPER(LTRIM(RTRIM(@tipoMovimiento)));
        SET @motivo         = LTRIM(RTRIM(@motivo));

        IF @tipoMovimiento NOT IN (N'ENTRADA', N'AJUSTE')
            THROW 50226, N'Solo se pueden registrar manualmente movimientos de tipo ENTRADA o AJUSTE.', 1;

        IF @motivo IS NULL OR @motivo = N''
            THROW 50225, N'El motivo del movimiento es obligatorio.', 1;

        IF @tipoMovimiento = N'ENTRADA' AND @cantidad <= 0
            THROW 50227, N'La cantidad de una ENTRADA debe ser mayor que cero.', 1;

        IF @tipoMovimiento = N'AJUSTE' AND @cantidad = 0
            THROW 50227, N'La cantidad de un AJUSTE no puede ser cero (use negativo para mermas o daños).', 1;

        -- Usuario administrador activo
        SELECT @rolUsuario = u.idRol
        FROM dbo.USUARIO AS u
        WHERE u.idUsuario = @idUsuario AND u.activo = 1;

        IF @rolUsuario IS NULL OR @rolUsuario <> 1
            THROW 50213, N'Solo un administrador activo puede registrar movimientos de inventario.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.PRODUCTO WHERE idProducto = @idProducto)
            THROW 50203, N'El producto indicado no existe.', 1;

        -- Bloquea la fila de inventario: dos movimientos simultáneos se serializan
        SELECT @idInventario = i.idInventario,
               @stockActual  = i.cantidadDisponible
        FROM dbo.INVENTARIO AS i WITH (UPDLOCK, HOLDLOCK)
        WHERE i.idProducto = @idProducto;

        IF @idInventario IS NULL
            THROW 50229, N'El producto no tiene registro de inventario.', 1;

        -- Stock resultante (BIGINT para detectar desbordes y negativos)
        SET @stockNuevo = CAST(@stockActual AS BIGINT) + @cantidad;

        IF @stockNuevo < 0
        BEGIN
            SET @msg = CONCAT(N'El movimiento dejaría el stock en negativo (disponible: ',
                              @stockActual, N', movimiento: ', @cantidad, N').');
            THROW 50228, @msg, 1;
        END

        IF @stockNuevo > 2147483647
            THROW 50227, N'La cantidad resultante excede el máximo de stock permitido.', 1;

        UPDATE dbo.INVENTARIO
           SET cantidadDisponible  = CAST(@stockNuevo AS INT),
               ultimaActualizacion = SYSDATETIME()
         WHERE idInventario = @idInventario;

        -- ENTRADA y AJUSTE no llevan idPedido (CK_MOVIMIENTO_pedido)
        INSERT INTO dbo.MOVIMIENTO_INVENTARIO
              (idInventario, idUsuario, idPedido, tipoMovimiento, cantidad, motivo)
        VALUES (@idInventario, @idUsuario, NULL, @tipoMovimiento, @cantidad, @motivo);

        SET @idMovimiento = SCOPE_IDENTITY();

        COMMIT TRANSACTION;

        SELECT  @idMovimiento                AS idMovimiento,
                @idProducto                  AS idProducto,
                @tipoMovimiento              AS tipoMovimiento,
                @cantidad                    AS cantidad,
                @stockActual                 AS stockAnterior,
                CAST(@stockNuevo AS INT)     AS stockNuevo;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* =============================================================================
   11. sp_Inventario_BajoMinimo
   Devuelve los productos ACTIVOS cuyo stock está por debajo de su mínimo
   (cantidadDisponible < stockMinimo), leyendo dbo.vw_ExistenciasBajas
   (04_vistas.sql). La vista no expone costoProducto. Primero van los que
   más unidades les faltan.
   ============================================================================= */
CREATE OR ALTER PROCEDURE dbo.sp_Inventario_BajoMinimo
AS
BEGIN
    SET NOCOUNT ON;

    SELECT  idProducto,
            sku,
            nombreProducto,
            cantidadDisponible,
            stockMinimo,
            unidadesFaltantes
    FROM dbo.vw_ExistenciasBajas
    ORDER BY unidadesFaltantes DESC, idProducto;
END
GO

/* =============================================================================
   12. sp_Inventario_Movimientos @idProducto
   Historial de movimientos de inventario de un producto (el más reciente
   primero), con el usuario que lo hizo y el pedido asociado si lo hay.
   ============================================================================= */
CREATE OR ALTER PROCEDURE dbo.sp_Inventario_Movimientos
    @idProducto INT
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        IF @idProducto IS NULL
            THROW 50201, N'El producto es obligatorio.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.PRODUCTO WHERE idProducto = @idProducto)
            THROW 50203, N'El producto indicado no existe.', 1;

        SELECT  m.idMovimiento,
                m.fechaMovimiento,
                m.tipoMovimiento,
                m.cantidad,
                m.motivo,
                m.idPedido,
                u.idUsuario,
                u.nombreUsuario
        FROM dbo.MOVIMIENTO_INVENTARIO AS m
        INNER JOIN dbo.INVENTARIO AS i ON i.idInventario = m.idInventario
        INNER JOIN dbo.USUARIO    AS u ON u.idUsuario    = m.idUsuario
        WHERE i.idProducto = @idProducto
        ORDER BY m.fechaMovimiento DESC, m.idMovimiento DESC;
    END TRY
    BEGIN CATCH
        THROW;
    END CATCH
END
GO

/* =============================================================================
   Pruebas rápidas (comentadas). Ajuste los ids a datos existentes.
   -----------------------------------------------------------------------------
   EXEC dbo.sp_Carrito_Obtener           @idCliente = 1;
   EXEC dbo.sp_Carrito_AgregarProducto   @idCliente = 1, @idProducto = 1, @cantidad = 2;
   EXEC dbo.sp_Carrito_CambiarCantidad   @idDetalleCarrito = 1, @cantidad = 3;
   EXEC dbo.sp_Checkout_Resumen          @idCliente = 1, @idDireccion = 1;
   EXEC dbo.sp_Carrito_EliminarLinea     @idDetalleCarrito = 1;
   EXEC dbo.sp_Pedido_CambiarEstado      @idPedido = 1, @idEstadoNuevo = 3, @idUsuario = 1, @observacion = N'En bodega';
   EXEC dbo.sp_Pedido_Cancelar           @idPedido = 1, @idUsuario = 1, @motivo = N'Solicitud del cliente';
   EXEC dbo.sp_Pedido_ObtenerDetalle     @idPedido = 1;
   EXEC dbo.sp_Inventario_RegistrarMovimiento @idProducto = 1, @tipoMovimiento = N'ENTRADA', @cantidad = 10, @motivo = N'Compra a proveedor', @idUsuario = 1;
   EXEC dbo.sp_Inventario_RegistrarMovimiento @idProducto = 1, @tipoMovimiento = N'AJUSTE',  @cantidad = -2, @motivo = N'Merma por daño', @idUsuario = 1;
   EXEC dbo.sp_Inventario_BajoMinimo;
   EXEC dbo.sp_Inventario_Movimientos    @idProducto = 1;
   DECLARE @idPedido INT;
   EXEC dbo.sp_Pedido_Confirmar @idCliente = 1, @idDireccion = 1, @idMetodoPago = 1,
                                @idUsuario = 2, @idPedido = @idPedido OUTPUT;
   SELECT @idPedido AS idPedido;
   ============================================================================= */
