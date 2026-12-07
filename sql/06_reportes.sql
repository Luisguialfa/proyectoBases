/*
==========================================================================================
 06_reportes.sql  —  Reportes de tiendaDeportiva (Persona 4: vistas y reportes)

 Se ejecuta DESPUÉS de 04_vistas.sql: todos los reportes leen de esas vistas.
 Usa CREATE OR ALTER, así que se puede volver a correr.

 Contenido:
   R1  sp_Reporte_R1_TopClientes        @anio INT = NULL
   R2  sp_Reporte_R2_ClienteCategoria   @anio INT = NULL   (año actual si es NULL)
   R3  sp_Reporte_R3_VentasMarcaMes     @anio INT = NULL   (año actual si es NULL)
   R4  sp_Reporte_R4_EvolucionMensual   @anio INT = NULL   (año actual si es NULL)
   R5  sp_Reporte_R5_MasVendidos        @top INT = 10
   R6  sp_Reporte_R6_InventarioCritico  @fechaCorte DATE = NULL (hoy si es NULL)
   R7  sp_Reporte_R7_Rentabilidad       @agrupar VARCHAR(10) = 'PRODUCTO'
   R8  sp_Reporte_R8_ClientesSinCompras @fechaInicio DATE = NULL, @fechaFin DATE = NULL  (Persona 1)
   R9  sp_Reporte_R9_MesContraMes       @anio INT = NULL   (año actual si es NULL)

 Reglas comunes:
   * Ningún reporte cuenta pedidos cancelados. Las ventas salen de vw_VentasDetalle,
     que ya los excluye.
   * "Ventas" = suma de ingreso de las líneas (con descuento aplicado, sin envío).
   * Filtro por año: fechaPedido >= 1-ene-@anio AND fechaPedido < 1-ene-(@anio + 1).
     Se compara la columna directamente (en vez de YEAR(fechaPedido) = @anio) para que
     SQL Server pueda usar un índice sobre fechaPedido si algún día se crea.

 Errores (THROW) de la Persona 4: 50400 - 50499
   50401  El año debe estar entre 2000 y 2100
   50402  @top debe estar entre 1 y 100
   50403  @agrupar debe ser 'PRODUCTO' o 'CATEGORIA'
   50404  La fecha de corte no puede ser posterior a hoy
==========================================================================================
*/
USE tiendaDeportiva;
GO

/* ==========================================================================================
   R1. sp_Reporte_R1_TopClientes
   Los 5 clientes que más dinero han gastado.
   - @anio NULL = todos los años; con año = solo los pedidos de ese año.
   - Técnica: GROUP BY por cliente sobre vw_VentasDetalle y TOP (5) con ORDER BY.
     * montoComprado      = SUM(ingreso).
     * cantidadPedidos    = COUNT(DISTINCT idPedido): un pedido tiene varias líneas,
                            sin DISTINCT se contarían líneas y no pedidos.
     * productosDistintos = COUNT(DISTINCT idProducto): cuántos productos diferentes.
   - Se agrupa por idCliente (no solo por el nombre) para no juntar a dos clientes
     que se llamen igual. Empates: más pedidos primero y luego por nombre.
   ========================================================================================== */
CREATE OR ALTER PROCEDURE dbo.sp_Reporte_R1_TopClientes
    @anio INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @anio IS NOT NULL AND (@anio < 2000 OR @anio > 2100)
        THROW 50401, N'El año debe estar entre 2000 y 2100.', 1;

    SELECT TOP (5)
           v.nombreCliente                AS cliente,
           SUM(v.ingreso)                 AS montoComprado,
           COUNT(DISTINCT v.idPedido)     AS cantidadPedidos,
           COUNT(DISTINCT v.idProducto)   AS productosDistintos
    FROM dbo.vw_VentasDetalle AS v
    WHERE @anio IS NULL
       OR (v.fechaPedido >= DATEFROMPARTS(@anio, 1, 1)
           AND v.fechaPedido < DATEFROMPARTS(@anio + 1, 1, 1))
    GROUP BY v.idCliente, v.nombreCliente
    ORDER BY montoComprado DESC, cantidadPedidos DESC, cliente;
END
GO

/* ==========================================================================================
   R2. sp_Reporte_R2_ClienteCategoria
   Matriz: una fila por cliente y una columna por categoría con lo que compró en ella.
   - @anio NULL = año actual.
   - Técnica: PIVOT, que convierte los valores de una columna (nombreCategoria) en
     columnas. PIVOT exige escribir los nombres de las columnas en la consulta; como
     las categorías se pueden agregar desde la web (sp_Categoria_Insertar), la lista
     se arma en tiempo de ejecución (SQL dinámico):
       1. STRING_AGG + QUOTENAME arma la lista "[Calzado],[Ropa],..." a partir de la
          tabla CATEGORIA. QUOTENAME pone corchetes y escapa el nombre, así un nombre
          con espacios o caracteres raros no rompe la consulta ni permite inyección.
       2. Se arma el texto del SELECT ... PIVOT y se ejecuta con sp_executesql,
          pasando @anio como parámetro (no pegado al texto).
     ISNULL(columna, 0): PIVOT deja NULL donde el cliente no compró; se muestra 0.
   - Solo aparecen clientes que compraron algo en el año. Salen todas las categorías,
     aunque nadie haya comprado en ellas (columna toda en 0).
   - WITH EXECUTE AS OWNER: el SQL dinámico de sp_executesql rompe el "ownership
     chaining", así que SQL Server revisaría el permiso SELECT de app_tienda sobre
     vw_VentasDetalle (que no tiene: solo EXECUTE). Con EXECUTE AS OWNER el lote
     dinámico corre con los permisos del dueño del esquema y la app sigue sin poder
     leer tablas ni vistas directamente.
   ========================================================================================== */
CREATE OR ALTER PROCEDURE dbo.sp_Reporte_R2_ClienteCategoria
    @anio INT = NULL
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;

    IF @anio IS NULL SET @anio = YEAR(SYSDATETIME());
    IF @anio < 2000 OR @anio > 2100
        THROW 50401, N'El año debe estar entre 2000 y 2100.', 1;

    DECLARE @columnas NVARCHAR(MAX),     -- [Calzado],[Ropa],...
            @columnasSelect NVARCHAR(MAX),  -- ISNULL([Calzado], 0) AS [Calzado],...
            @sql NVARCHAR(MAX);

    SELECT @columnas = STRING_AGG(CAST(QUOTENAME(nombreCategoria) AS NVARCHAR(MAX)), N',')
                           WITHIN GROUP (ORDER BY nombreCategoria),
           @columnasSelect = STRING_AGG(CAST(N'ISNULL(' + QUOTENAME(nombreCategoria) + N', 0) AS '
                                             + QUOTENAME(nombreCategoria) AS NVARCHAR(MAX)), N', ')
                           WITHIN GROUP (ORDER BY nombreCategoria)
    FROM dbo.CATEGORIA;

    SET @sql = N'
        SELECT cliente, ' + @columnasSelect + N'
        FROM (
            SELECT v.idCliente, v.nombreCliente AS cliente, v.nombreCategoria, v.ingreso
            FROM dbo.vw_VentasDetalle AS v
            WHERE v.fechaPedido >= DATEFROMPARTS(@anio, 1, 1)
              AND v.fechaPedido <  DATEFROMPARTS(@anio + 1, 1, 1)
        ) AS origen
        PIVOT (SUM(ingreso) FOR nombreCategoria IN (' + @columnas + N')) AS matriz
        ORDER BY cliente;';

    EXEC sys.sp_executesql @sql, N'@anio INT', @anio = @anio;
END
GO

/* ==========================================================================================
   R3. sp_Reporte_R3_VentasMarcaMes
   Ventas de cada marca en cada mes del año, incluyendo los meses sin ventas.
   - @anio NULL = año actual.
   - Técnica:
       * meses: tabla de los 12 meses escrita con VALUES (1), (2) ... (12).
       * CROSS JOIN MARCA x meses: todas las combinaciones marca-mes (10 x 12 = 120).
       * LEFT JOIN con las ventas agrupadas por marca y mes: si una marca no vendió
         en un mes, el LEFT JOIN deja NULL y ISNULL lo convierte en 0. Con un JOIN
         normal esos meses desaparecerían del reporte.
   - Incluye todas las marcas (también las inactivas o sin ventas, que salen en 0).
   ========================================================================================== */
CREATE OR ALTER PROCEDURE dbo.sp_Reporte_R3_VentasMarcaMes
    @anio INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @anio IS NULL SET @anio = YEAR(SYSDATETIME());
    IF @anio < 2000 OR @anio > 2100
        THROW 50401, N'El año debe estar entre 2000 y 2100.', 1;

    WITH meses AS (
        SELECT mes FROM (VALUES (1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),(12)) AS m(mes)
    ),
    ventas AS (
        SELECT v.idMarca, MONTH(v.fechaPedido) AS mes, SUM(v.ingreso) AS total
        FROM dbo.vw_VentasDetalle AS v
        WHERE v.fechaPedido >= DATEFROMPARTS(@anio, 1, 1)
          AND v.fechaPedido <  DATEFROMPARTS(@anio + 1, 1, 1)
        GROUP BY v.idMarca, MONTH(v.fechaPedido)
    )
    SELECT ma.nombreMarca                           AS marca,
           me.mes,
           CAST(ISNULL(ve.total, 0) AS DECIMAL(12,2)) AS totalVentas
    FROM dbo.MARCA AS ma
    CROSS JOIN meses AS me
    LEFT JOIN ventas AS ve ON ve.idMarca = ma.idMarca AND ve.mes = me.mes
    ORDER BY ma.nombreMarca, me.mes;
END
GO

/* ==========================================================================================
   R4. sp_Reporte_R4_EvolucionMensual
   Cómo se movieron las ventas mes a mes durante un año.
   - @anio NULL = año actual.
   - Técnica: lee vw_ResumenComercial (que ya agrupa por año y mes) y la une con la
     tabla de 12 meses mediante LEFT JOIN, para que los meses sin ventas salgan en 0.
   - ticketPromedio = ventas / pedidos (lo calcula la vista; 0 si no hubo pedidos).
   ========================================================================================== */
CREATE OR ALTER PROCEDURE dbo.sp_Reporte_R4_EvolucionMensual
    @anio INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @anio IS NULL SET @anio = YEAR(SYSDATETIME());
    IF @anio < 2000 OR @anio > 2100
        THROW 50401, N'El año debe estar entre 2000 y 2100.', 1;

    SELECT me.mes,
           CAST(ISNULL(rc.ventas, 0) AS DECIMAL(12,2))         AS ventas,
           ISNULL(rc.cantidadPedidos, 0)                       AS cantidadPedidos,
           CAST(ISNULL(rc.ticketPromedio, 0) AS DECIMAL(12,2)) AS ticketPromedio
    FROM (VALUES (1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),(12)) AS me(mes)
    LEFT JOIN dbo.vw_ResumenComercial AS rc
           ON rc.anio = @anio AND rc.mes = me.mes
    ORDER BY me.mes;
END
GO

/* ==========================================================================================
   R5. sp_Reporte_R5_MasVendidos
   Productos más vendidos, medidos de dos formas a la vez: por unidades y por dinero.
   - @top = cuántos puestos mostrar (1 a 100).
   - Técnica: funciones de ventana RANK() OVER (ORDER BY ... DESC).
       * Primero un GROUP BY por producto suma unidades e ingresos (CTE "totales").
       * rankUnidades e rankIngresos numeran los productos sin juntar filas. RANK da el
         mismo puesto a los empates y salta los siguientes (1, 2, 2, 4).
       * Como no se puede usar un RANK en el WHERE de la misma consulta, se calcula en
         una CTE ("ranking") y se filtra afuera: sale el producto si está entre los
         @top en unidades O en ingresos. Por eso pueden salir más de @top filas.
   - Todos los años; incluye productos hoy inactivos (sí se vendieron).
   ========================================================================================== */
CREATE OR ALTER PROCEDURE dbo.sp_Reporte_R5_MasVendidos
    @top INT = 10
AS
BEGIN
    SET NOCOUNT ON;

    IF @top IS NULL OR @top < 1 OR @top > 100
        THROW 50402, N'La cantidad de productos (@top) debe estar entre 1 y 100.', 1;

    WITH totales AS (
        SELECT v.idProducto, v.nombreProducto, v.nombreCategoria, v.nombreMarca,
               SUM(v.cantidad) AS unidades,
               SUM(v.ingreso)  AS ingresos
        FROM dbo.vw_VentasDetalle AS v
        GROUP BY v.idProducto, v.nombreProducto, v.nombreCategoria, v.nombreMarca
    ),
    ranking AS (
        SELECT t.*,
               RANK() OVER (ORDER BY t.unidades DESC) AS rankUnidades,
               RANK() OVER (ORDER BY t.ingresos DESC) AS rankIngresos
        FROM totales AS t
    )
    SELECT r.nombreProducto  AS producto,
           r.nombreCategoria AS categoria,
           r.nombreMarca     AS marca,
           r.unidades,
           r.ingresos,
           r.rankUnidades,
           r.rankIngresos
    FROM ranking AS r
    WHERE r.rankUnidades <= @top OR r.rankIngresos <= @top
    ORDER BY r.rankUnidades, r.rankIngresos, r.nombreProducto;
END
GO

/* ==========================================================================================
   R6. sp_Reporte_R6_InventarioCritico
   Productos bajo el mínimo y cuánto conviene pedir al proveedor.
   - @fechaCorte = último día que se toma en cuenta (NULL = hoy). No puede ser futura.
   - Base: vw_ExistenciasBajas (productos activos con existencia < stockMinimo). La
     existencia es la de HOY; @fechaCorte solo cambia la ventana de ventas.
   - promedioSalidasDiarias: unidades vendidas por día en los 30 días que terminan en
     @fechaCorte.
       * Ventana: 30 días completos, desde @fechaCorte - 29 a las 00:00 hasta el final
         de @fechaCorte (fechaMovimiento < @fechaCorte + 1 día). Se compara con < del
         día siguiente porque fechaMovimiento tiene hora: con <= @fechaCorte se perderían
         los movimientos de ese día después de medianoche.
       * Solo movimientos SALIDA (ventas) de MOVIMIENTO_INVENTARIO dentro de esa ventana.
       * Se excluyen las SALIDA de pedidos cancelados: esa mercadería volvió (tiene su
         DEVOLUCION), así que no es demanda real.
       * Se divide entre 30.0 (con decimal) para no hacer división entera.
       * MOVIMIENTO_INVENTARIO no tiene idProducto: se llega por INVENTARIO.
       * LEFT JOIN: un producto sin ventas recientes queda con promedio 0.
   - reposicionSugerida = lo que falta para llegar al mínimo + lo que se espera vender
     en los próximos 30 días. Esa demanda es promedio diario x 30, que es igual a las
     unidades vendidas en la ventana; se usan las unidades (número entero) y no el
     promedio ya redondeado a 2 decimales, porque 0,07 x 30 = 2,1 pediría 3 unidades
     cuando en realidad se vendieron 2.
   ========================================================================================== */
CREATE OR ALTER PROCEDURE dbo.sp_Reporte_R6_InventarioCritico
    @fechaCorte DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @fechaCorte IS NULL SET @fechaCorte = CAST(SYSDATETIME() AS DATE);
    IF @fechaCorte > CAST(SYSDATETIME() AS DATE)
        THROW 50404, N'La fecha de corte no puede ser posterior a hoy.', 1;

    DECLARE @dias INT = 30;
    DECLARE @desde DATETIME2 = DATEADD(DAY, -(@dias - 1), @fechaCorte);  -- 00:00 del primer día
    DECLARE @hasta DATETIME2 = DATEADD(DAY, 1, @fechaCorte);             -- 00:00 del día siguiente

    WITH salidas AS (
        SELECT i.idProducto, SUM(mv.cantidad) AS unidadesVendidas
        FROM dbo.MOVIMIENTO_INVENTARIO AS mv
        INNER JOIN dbo.INVENTARIO AS i  ON i.idInventario = mv.idInventario
        INNER JOIN dbo.PEDIDO     AS pe ON pe.idPedido    = mv.idPedido
        WHERE mv.tipoMovimiento = 'SALIDA'
          AND mv.fechaMovimiento >= @desde
          AND mv.fechaMovimiento <  @hasta
          AND pe.idEstadoPedido <> 6
        GROUP BY i.idProducto
    ),
    calculo AS (
        SELECT eb.sku,
               eb.nombreProducto,
               eb.cantidadDisponible,
               eb.stockMinimo,
               eb.unidadesFaltantes,
               ISNULL(s.unidadesVendidas, 0) AS unidadesVendidas,
               CAST(ISNULL(s.unidadesVendidas, 0) / CAST(@dias AS DECIMAL(10,2)) AS DECIMAL(10,2)) AS promedio
        FROM dbo.vw_ExistenciasBajas AS eb
        LEFT JOIN salidas AS s ON s.idProducto = eb.idProducto
    )
    SELECT c.sku,
           c.nombreProducto      AS producto,
           c.cantidadDisponible  AS existencia,
           c.stockMinimo,
           c.unidadesFaltantes   AS faltantes,
           c.promedio            AS promedioSalidasDiarias,
           c.unidadesFaltantes + c.unidadesVendidas AS reposicionSugerida
    FROM calculo AS c
    ORDER BY reposicionSugerida DESC, c.sku;
END
GO

/* ==========================================================================================
   R7. sp_Reporte_R7_Rentabilidad
   Cuánto se ganó, por producto o por categoría.
   - @agrupar = 'PRODUCTO' o 'CATEGORIA' (no importan mayúsculas ni espacios).
   - Técnica: GROUP BY + HAVING.
       * GROUP BY junta las líneas de vw_VentasDetalle por producto o por categoría y
         suma ingreso, costo y utilidad.
       * HAVING filtra GRUPOS (el WHERE filtra filas antes de agrupar): se dejan solo
         los grupos con ingresos > 0. Así margenPorcentaje nunca divide entre cero.
       * margenPorcentaje = utilidad / ingresos x 100.
     Se usa IF / ELSE con dos consultas porque cada agrupación usa columnas distintas.
   - Todos los años. Ordenado de mayor a menor utilidad.
   ========================================================================================== */
CREATE OR ALTER PROCEDURE dbo.sp_Reporte_R7_Rentabilidad
    @agrupar VARCHAR(10) = 'PRODUCTO'
AS
BEGIN
    SET NOCOUNT ON;

    SET @agrupar = UPPER(LTRIM(RTRIM(@agrupar)));
    IF @agrupar IS NULL OR @agrupar NOT IN ('PRODUCTO', 'CATEGORIA')
        THROW 50403, N'El parámetro @agrupar debe ser ''PRODUCTO'' o ''CATEGORIA''.', 1;

    IF @agrupar = 'PRODUCTO'
        SELECT v.nombreProducto      AS nombre,
               SUM(v.ingreso)        AS ingresos,
               SUM(v.costo)          AS costo,
               SUM(v.utilidad)       AS utilidadBruta,
               CAST(SUM(v.utilidad) * 100 / SUM(v.ingreso) AS DECIMAL(6,2)) AS margenPorcentaje
        FROM dbo.vw_VentasDetalle AS v
        GROUP BY v.idProducto, v.nombreProducto
        HAVING SUM(v.ingreso) > 0
        ORDER BY utilidadBruta DESC, nombre;
    ELSE
        SELECT v.nombreCategoria     AS nombre,
               SUM(v.ingreso)        AS ingresos,
               SUM(v.costo)          AS costo,
               SUM(v.utilidad)       AS utilidadBruta,
               CAST(SUM(v.utilidad) * 100 / SUM(v.ingreso) AS DECIMAL(6,2)) AS margenPorcentaje
        FROM dbo.vw_VentasDetalle AS v
        GROUP BY v.idCategoria, v.nombreCategoria
        HAVING SUM(v.ingreso) > 0
        ORDER BY utilidadBruta DESC, nombre;
END
GO

/* ==========================================================================================
   R8. sp_Reporte_R8_ClientesSinCompras                      (Persona 1)
   Clientes que nunca han comprado, o que no compraron en un rango de fechas.
   - Sin fechas            = clientes que NUNCA han hecho un pedido válido.
   - Solo @fechaInicio     = no compraron desde esa fecha en adelante.
   - Solo @fechaFin        = no compraron hasta esa fecha (inclusive).
   - Con las dos           = no compraron dentro del rango (ambas fechas inclusive).
   - Solo clientes activos. Un pedido cancelado (idEstadoPedido = 6) NO cuenta como compra.
   - Técnica: NOT EXISTS. Para cada cliente se pregunta "¿existe algún pedido no cancelado
     suyo dentro del rango?"; si no existe, el cliente sale en el reporte.
     Se prefiere NOT EXISTS sobre NOT IN porque no tiene problemas con valores NULL y
     SQL Server deja de buscar en cuanto encuentra el primer pedido.
   - ultimaCompra (subconsulta): fecha de su último pedido válido en cualquier fecha,
     o NULL si nunca ha comprado. Sirve para saber si es un cliente perdido o uno nuevo.
   - @fechaFin se compara con "< día siguiente" para incluir todo ese día, porque
     fechaPedido guarda también la hora.

   Errores:
     50451  La fecha de inicio no puede ser posterior a la fecha de fin
   ========================================================================================== */
CREATE OR ALTER PROCEDURE dbo.sp_Reporte_R8_ClientesSinCompras
    @fechaInicio DATE = NULL,
    @fechaFin    DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @fechaInicio IS NOT NULL AND @fechaFin IS NOT NULL AND @fechaInicio > @fechaFin
        THROW 50451, N'La fecha de inicio no puede ser posterior a la fecha de fin.', 1;

    SELECT c.idCliente,
           c.nombreCliente + N' ' + c.apellidoCliente AS nombreCompleto,
           c.correoCliente,
           c.fechaRegistro,
           (SELECT MAX(p2.fechaPedido)
              FROM dbo.PEDIDO AS p2
             WHERE p2.idCliente = c.idCliente
               AND p2.idEstadoPedido <> 6)            AS ultimaCompra
    FROM dbo.CLIENTE AS c
    WHERE c.activo = 1
      AND NOT EXISTS (
            SELECT 1
            FROM dbo.PEDIDO AS p
            WHERE p.idCliente = c.idCliente
              AND p.idEstadoPedido <> 6
              AND (@fechaInicio IS NULL OR p.fechaPedido >= @fechaInicio)
              AND (@fechaFin    IS NULL OR p.fechaPedido <  DATEADD(DAY, 1, @fechaFin))
          )
    ORDER BY c.apellidoCliente, c.nombreCliente;
END
GO

/* ==========================================================================================
   R9. sp_Reporte_R9_MesContraMes
   Compara las ventas de cada mes con las del mes anterior.
   - @anio NULL = año actual. Si es el año en curso, llega solo hasta el ÚLTIMO MES
     COMPLETO (el anterior al actual): el mes en curso todavía está a medias y saldría
     con una caída falsa (por ejemplo -100 % el día 1). En enero del año en curso no
     hay meses completos y no devuelve filas. Años anteriores: los 12 meses.
   - Técnica: función de ventana LAG(ventas) OVER (ORDER BY anio, mes), que trae el
     valor de la fila anterior sin hacer un self-join.
       * Se arma un calendario de 24 meses (año anterior + año pedido) con LEFT JOIN a
         vw_ResumenComercial (meses sin ventas = 0). Así enero se compara con
         diciembre del año anterior y no queda vacío.
       * Después se filtra el año pedido (el LAG se calcula ANTES de filtrar, en una
         CTE; si se filtrara primero, enero perdería a diciembre).
       * variacionAbsoluta   = ventas - ventasMesAnterior.
       * variacionPorcentual = variación / ventasMesAnterior x 100. NULLIF(x, 0) cambia
         el 0 por NULL: dividir entre NULL da NULL en vez de error, así que si el mes
         anterior no tuvo ventas la variación porcentual sale NULL (no se puede calcular).
   ========================================================================================== */
CREATE OR ALTER PROCEDURE dbo.sp_Reporte_R9_MesContraMes
    @anio INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @anio IS NULL SET @anio = YEAR(SYSDATETIME());
    IF @anio < 2000 OR @anio > 2100
        THROW 50401, N'El año debe estar entre 2000 y 2100.', 1;

    -- Último mes a mostrar: el último mes completo si es el año en curso (mes actual - 1);
    -- diciembre si es un año pasado; ninguno si es un año futuro.
    DECLARE @ultimoMes INT = CASE WHEN @anio = YEAR(SYSDATETIME()) THEN MONTH(SYSDATETIME()) - 1
                                  WHEN @anio > YEAR(SYSDATETIME()) THEN 0
                                  ELSE 12 END;

    WITH calendario AS (
        SELECT a.anio, m.mes
        FROM (VALUES (@anio - 1), (@anio)) AS a(anio)
        CROSS JOIN (VALUES (1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),(12)) AS m(mes)
    ),
    mensual AS (
        SELECT c.anio, c.mes,
               CAST(ISNULL(rc.ventas, 0) AS DECIMAL(12,2)) AS ventas
        FROM calendario AS c
        LEFT JOIN dbo.vw_ResumenComercial AS rc ON rc.anio = c.anio AND rc.mes = c.mes
    ),
    comparado AS (
        SELECT anio, mes, ventas,
               LAG(ventas) OVER (ORDER BY anio, mes) AS ventasMesAnterior
        FROM mensual
    )
    SELECT mes,
           ventas,
           ventasMesAnterior,
           ventas - ventasMesAnterior AS variacionAbsoluta,
           CAST((ventas - ventasMesAnterior) * 100 / NULLIF(ventasMesAnterior, 0) AS DECIMAL(9,2)) AS variacionPorcentual
    FROM comparado
    WHERE anio = @anio
      AND mes <= @ultimoMes
    ORDER BY mes;
END
GO

/* ==========================================================================================
   PRUEBAS RÁPIDAS (comentadas; copiar y ejecutar en una consulta aparte)
   ------------------------------------------------------------------------------------------
   EXEC dbo.sp_Reporte_R1_TopClientes;                       -- todos los años
   EXEC dbo.sp_Reporte_R1_TopClientes      @anio = 2026;
   EXEC dbo.sp_Reporte_R2_ClienteCategoria;                  -- año actual
   EXEC dbo.sp_Reporte_R3_VentasMarcaMes   @anio = 2026;
   EXEC dbo.sp_Reporte_R4_EvolucionMensual @anio = 2026;     -- suma de ventas = 11 318 486
   EXEC dbo.sp_Reporte_R5_MasVendidos      @top = 5;
   EXEC dbo.sp_Reporte_R6_InventarioCritico;                 -- últimos 30 días hasta hoy
   EXEC dbo.sp_Reporte_R6_InventarioCritico @fechaCorte = '2026-11-30';
   EXEC dbo.sp_Reporte_R7_Rentabilidad     @agrupar = 'CATEGORIA';
   EXEC dbo.sp_Reporte_R9_MesContraMes     @anio = 2026;     -- hasta el último mes completo
   -- Errores esperados:
   EXEC dbo.sp_Reporte_R4_EvolucionMensual @anio = 1999;     -- 50401
   EXEC dbo.sp_Reporte_R5_MasVendidos      @top = 0;         -- 50402
   EXEC dbo.sp_Reporte_R7_Rentabilidad     @agrupar = 'MARCA'; -- 50403
   EXEC dbo.sp_Reporte_R6_InventarioCritico @fechaCorte = '2100-01-01'; -- 50404
   ========================================================================================== */