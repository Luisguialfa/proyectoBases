/*
Tarea realizada por:
Luis Guillermo Alfaro Chacón - 2025095704
Efran Matarrita Sanabria - 2025112541
Ian Alexander Valerio Steller - 2025085826
Federick Fernández Calderón - 2025107446
Sebastián Méndez Sanchéz- 2025136749
*/
-- SP Peliculas

/* ---------- CREATE ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Pelicula_Insertar
    @IdPelicula   INT,
    @Nombre       NCHAR(50) = NULL,
    @Genero       INT       = NULL,
    @Director     INT       = NULL,
    @Anio         INT       = NULL,
    @Calificacion INT       = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM dbo.PELICULA WHERE IdPelicula = @IdPelicula)
        THROW 50001, 'Ya existe una película con ese IdPelicula.', 1;

    INSERT INTO dbo.PELICULA (IdPelicula, Nombre, Genero, Director, [Año], Calificacion)
    VALUES (@IdPelicula, @Nombre, @Genero, @Director, @Anio, @Calificacion);

    SELECT IdPelicula, RTRIM(Nombre) AS Nombre, Genero, Director, [Año] AS Anio, Calificacion
    FROM dbo.PELICULA
    WHERE IdPelicula = @IdPelicula;
END
GO

/* ---------- READ (todas) ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Pelicula_ObtenerTodas
AS
BEGIN
    SET NOCOUNT ON;

    SELECT IdPelicula, RTRIM(Nombre) AS Nombre, Genero, Director, [Año] AS Anio, Calificacion
    FROM dbo.PELICULA
    ORDER BY IdPelicula;
END
GO

/* ---------- READ (por Id) ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Pelicula_ObtenerPorId
    @IdPelicula INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT IdPelicula, RTRIM(Nombre) AS Nombre, Genero, Director, [Año] AS Anio, Calificacion
    FROM dbo.PELICULA
    WHERE IdPelicula = @IdPelicula;
END
GO

/* ---------- UPDATE ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Pelicula_Actualizar
    @IdPelicula   INT,
    @Nombre       NCHAR(50) = NULL,
    @Genero       INT       = NULL,
    @Director     INT       = NULL,
    @Anio         INT       = NULL,
    @Calificacion INT       = NULL
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE dbo.PELICULA
    SET Nombre       = @Nombre,
        Genero       = @Genero,
        Director     = @Director,
        [Año]        = @Anio,
        Calificacion = @Calificacion
    WHERE IdPelicula = @IdPelicula;

    IF @@ROWCOUNT = 0
        THROW 50002, 'No existe una película con ese IdPelicula.', 1;

    SELECT IdPelicula, RTRIM(Nombre) AS Nombre, Genero, Director, [Año] AS Anio, Calificacion
    FROM dbo.PELICULA
    WHERE IdPelicula = @IdPelicula;
END
GO

/* ---------- DELETE ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Pelicula_Eliminar
    @IdPelicula INT
AS
BEGIN
    SET NOCOUNT ON;

    DELETE FROM dbo.PELICULA
    WHERE IdPelicula = @IdPelicula;

    IF @@ROWCOUNT = 0
        THROW 50002, 'No existe una película con ese IdPelicula.', 1;
END
GO

-- SP Reparto

/* ---------- CREATE ---------- */ 
CREATE OR ALTER PROCEDURE dbo.sp_Reparto_Insertar
    @IdPelicula   INT,
    @IdActor      INT,
    @Personaje    NCHAR(50) = NULL,
    @Calificacion INT       = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.PELICULA WHERE IdPelicula = @IdPelicula)
        THROW 50013, 'La película indicada no existe.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.ACTOR WHERE IdActor = @IdActor)
        THROW 50014, 'El actor indicado no existe.', 1;

    IF EXISTS (SELECT 1 FROM dbo.REPARTO WHERE IdPelicula = @IdPelicula AND IdActor = @IdActor)
        THROW 50011, 'Ese actor ya está en el reparto de esa película.', 1;

    INSERT INTO dbo.REPARTO (IdPelicula, IdActor, Personaje, Calificacion)
    VALUES (@IdPelicula, @IdActor, @Personaje, @Calificacion);

    SELECT IdPelicula, IdActor, RTRIM(Personaje) AS Personaje, Calificacion
    FROM dbo.REPARTO
    WHERE IdPelicula = @IdPelicula AND IdActor = @IdActor;
END
GO

/* ---------- READ (todos) ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Reparto_ObtenerTodos
AS
BEGIN
    SET NOCOUNT ON;

    SELECT IdPelicula, IdActor, RTRIM(Personaje) AS Personaje, Calificacion
    FROM dbo.REPARTO
    ORDER BY IdPelicula, IdActor;
END
GO

/* ---------- READ (por película) ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Reparto_ObtenerPorPelicula
    @IdPelicula INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT IdPelicula, IdActor, RTRIM(Personaje) AS Personaje, Calificacion
    FROM dbo.REPARTO
    WHERE IdPelicula = @IdPelicula
    ORDER BY IdActor;
END
GO

/* ---------- READ (por llave) ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Reparto_ObtenerPorId
    @IdPelicula INT,
    @IdActor    INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT IdPelicula, IdActor, RTRIM(Personaje) AS Personaje, Calificacion
    FROM dbo.REPARTO
    WHERE IdPelicula = @IdPelicula AND IdActor = @IdActor;
END
GO

/* ---------- UPDATE ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Reparto_Actualizar
    @IdPelicula   INT,
    @IdActor      INT,
    @Personaje    NCHAR(50) = NULL,
    @Calificacion INT       = NULL
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE dbo.REPARTO
    SET Personaje    = @Personaje,
        Calificacion = @Calificacion
    WHERE IdPelicula = @IdPelicula AND IdActor = @IdActor;

    IF @@ROWCOUNT = 0
        THROW 50012, 'No existe ese registro de reparto.', 1;

    SELECT IdPelicula, IdActor, RTRIM(Personaje) AS Personaje, Calificacion
    FROM dbo.REPARTO
    WHERE IdPelicula = @IdPelicula AND IdActor = @IdActor;
END
GO

/* ---------- DELETE ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Reparto_Eliminar
    @IdPelicula INT,
    @IdActor    INT
AS
BEGIN
    SET NOCOUNT ON;

    DELETE FROM dbo.REPARTO
    WHERE IdPelicula = @IdPelicula AND IdActor = @IdActor;

    IF @@ROWCOUNT = 0
        THROW 50012, 'No existe ese registro de reparto.', 1;
END
GO

--SP Genero

/* ---------- CREATE ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Genero_Insertar
    @IdGenero INT,
    @Nombre   NCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM dbo.GENERO WHERE IdGenero = @IdGenero)
        THROW 50021, 'Ya existe un género con ese IdGenero.', 1;

    INSERT INTO dbo.GENERO (IdGenero, Nombre)
    VALUES (@IdGenero, @Nombre);

    SELECT IdGenero, RTRIM(Nombre) AS Nombre
    FROM dbo.GENERO
    WHERE IdGenero = @IdGenero;
END
GO

/* ---------- READ (todos) ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Genero_ObtenerTodos
AS
BEGIN
    SET NOCOUNT ON;

    SELECT IdGenero, RTRIM(Nombre) AS Nombre
    FROM dbo.GENERO
    ORDER BY IdGenero;
END
GO

/* ---------- READ (por Id) ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Genero_ObtenerPorId
    @IdGenero INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT IdGenero, RTRIM(Nombre) AS Nombre
    FROM dbo.GENERO
    WHERE IdGenero = @IdGenero;
END
GO

/* ---------- UPDATE ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Genero_Actualizar
    @IdGenero INT,
    @Nombre   NCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE dbo.GENERO
    SET Nombre = @Nombre
    WHERE IdGenero = @IdGenero;

    IF @@ROWCOUNT = 0
        THROW 50022, 'No existe un género con ese IdGenero.', 1;

    SELECT IdGenero, RTRIM(Nombre) AS Nombre
    FROM dbo.GENERO
    WHERE IdGenero = @IdGenero;
END
GO

/* ---------- DELETE ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Genero_Eliminar
    @IdGenero INT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM dbo.PELICULA WHERE Genero = @IdGenero)
        THROW 50023, 'No se puede eliminar: hay películas con ese género.', 1;

    DELETE FROM dbo.GENERO
    WHERE IdGenero = @IdGenero;

    IF @@ROWCOUNT = 0
        THROW 50022, 'No existe un género con ese IdGenero.', 1;
END
GO

-- SP Director

/* ---------- CREATE ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Director_Insertar
    @IdDirector INT,
    @Nombre     NVARCHAR(50) = NULL,
    @Pais       NVARCHAR(50) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM dbo.DIRECTOR WHERE IdDirector = @IdDirector)
        THROW 50031, 'Ya existe un director con ese IdDirector.', 1;

    INSERT INTO dbo.DIRECTOR (IdDirector, Nombre, Pais)
    VALUES (@IdDirector, @Nombre, @Pais);

    SELECT IdDirector, Nombre, Pais
    FROM dbo.DIRECTOR
    WHERE IdDirector = @IdDirector;
END
GO

/* ---------- READ (todos) ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Director_ObtenerTodos
AS
BEGIN
    SET NOCOUNT ON;

    SELECT IdDirector, Nombre, Pais
    FROM dbo.DIRECTOR
    ORDER BY IdDirector;
END
GO

/* ---------- READ (por Id) ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Director_ObtenerPorId
    @IdDirector INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT IdDirector, Nombre, Pais
    FROM dbo.DIRECTOR
    WHERE IdDirector = @IdDirector;
END
GO

/* ---------- UPDATE ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Director_Actualizar
    @IdDirector INT,
    @Nombre     NVARCHAR(50) = NULL,
    @Pais       NVARCHAR(50) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE dbo.DIRECTOR
    SET Nombre = @Nombre,
        Pais   = @Pais
    WHERE IdDirector = @IdDirector;

    IF @@ROWCOUNT = 0
        THROW 50032, 'No existe un director con ese IdDirector.', 1;

    SELECT IdDirector, Nombre, Pais
    FROM dbo.DIRECTOR
    WHERE IdDirector = @IdDirector;
END
GO

/* ---------- DELETE ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Director_Eliminar
    @IdDirector INT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM dbo.PELICULA WHERE Director = @IdDirector)
        THROW 50033, 'No se puede eliminar: hay películas con ese director.', 1;

    DELETE FROM dbo.DIRECTOR
    WHERE IdDirector = @IdDirector;

    IF @@ROWCOUNT = 0
        THROW 50032, 'No existe un director con ese IdDirector.', 1;
END
GO

-- SP ACTORES

/* ---------- CREATE ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Actor_Insertar
    @IdActor    INT,
    @Nombre     NCHAR(50) = NULL,
    @Pais       NCHAR(50) = NULL,
    @Nacimiento INT       = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM dbo.ACTOR WHERE IdActor = @IdActor)
        THROW 50041, 'Ya existe un actor con ese IdActor.', 1;

    INSERT INTO dbo.ACTOR (IdActor, Nombre, Pais, Nacimiento)
    VALUES (@IdActor, @Nombre, @Pais, @Nacimiento);

    SELECT IdActor, RTRIM(Nombre) AS Nombre, RTRIM(Pais) AS Pais, Nacimiento
    FROM dbo.ACTOR
    WHERE IdActor = @IdActor;
END
GO

/* ---------- READ (todos) ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Actor_ObtenerTodos
AS
BEGIN
    SET NOCOUNT ON;

    SELECT IdActor, RTRIM(Nombre) AS Nombre, RTRIM(Pais) AS Pais, Nacimiento
    FROM dbo.ACTOR
    ORDER BY IdActor;
END
GO

/* ---------- READ (por Id) ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Actor_ObtenerPorId
    @IdActor INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT IdActor, RTRIM(Nombre) AS Nombre, RTRIM(Pais) AS Pais, Nacimiento
    FROM dbo.ACTOR
    WHERE IdActor = @IdActor;
END
GO

/* ---------- UPDATE ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Actor_Actualizar
    @IdActor    INT,
    @Nombre     NCHAR(50) = NULL,
    @Pais       NCHAR(50) = NULL,
    @Nacimiento INT       = NULL
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE dbo.ACTOR
    SET Nombre     = @Nombre,
        Pais       = @Pais,
        Nacimiento = @Nacimiento
    WHERE IdActor = @IdActor;

    IF @@ROWCOUNT = 0
        THROW 50042, 'No existe un actor con ese IdActor.', 1;

    SELECT IdActor, RTRIM(Nombre) AS Nombre, RTRIM(Pais) AS Pais, Nacimiento
    FROM dbo.ACTOR
    WHERE IdActor = @IdActor;
END
GO

/* ---------- DELETE ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Actor_Eliminar
    @IdActor INT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM dbo.REPARTO WHERE IdActor = @IdActor)
        THROW 50043, 'No se puede eliminar: el actor está en el reparto de alguna película.', 1;

    DELETE FROM dbo.ACTOR
    WHERE IdActor = @IdActor;

    IF @@ROWCOUNT = 0
        THROW 50042, 'No existe un actor con ese IdActor.', 1;
END
GO