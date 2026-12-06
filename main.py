"""
Tarea realizada por:
Luis Guillermo Alfaro Chacón - 2025095704
Efran Matarrita Sanabria - 2025112541
Ian Alexander Valerio Steller - 2025085826
Federick Fernández Calderón - 2025107446
Sebastián Méndez Sanchéz- 2025136749
"""

import pyodbc
from fastapi import APIRouter, Depends, FastAPI, HTTPException, Response, status
from database import get_connection, rows_to_dicts
from schemas import Pelicula, PeliculaActualizar, PeliculaCrear, Reparto, RepartoActualizar, RepartoCrear,  Genero, GeneroActualizar, GeneroCrear, Director, DirectorActualizar, DirectorCrear, Actor, ActorActualizar, ActorCrear

app = FastAPI(title="API TEC PELICULAS")

# API Peliculas
appPeliculas = APIRouter(tags=["Películas"])
def manejar_error_sql(e: pyodbc.Error):
    """Traduce los THROW de los SP a códigos HTTP."""
    mensaje = str(e)
    if "50001" in mensaje:
        raise HTTPException(status.HTTP_409_CONFLICT, "Ya existe una película con ese IdPelicula.")
    if "50002" in mensaje:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No existe una película con ese IdPelicula.")
    raise HTTPException(status.HTTP_500_INTERNAL_SERVER_ERROR, f"Error de base de datos: {mensaje}")

# ---------- GET /peliculas ----------
@appPeliculas.get("/peliculas", response_model=list[Pelicula])
def obtener_peliculas(conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute("EXEC dbo.sp_Pelicula_ObtenerTodas")
        return rows_to_dicts(cursor)
    except pyodbc.Error as e:
        manejar_error_sql(e)

# ---------- GET /peliculas/{id} ----------
@appPeliculas.get("/peliculas/{id_pelicula}", response_model=Pelicula)
def obtener_pelicula(id_pelicula: int, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute("EXEC dbo.sp_Pelicula_ObtenerPorId @IdPelicula = ?", id_pelicula)
        filas = rows_to_dicts(cursor)
    except pyodbc.Error as e:
        manejar_error_sql(e)

    if not filas:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No existe una película con ese IdPelicula.")
    return filas[0]

# ---------- POST /peliculas ----------
@appPeliculas.post("/peliculas", response_model=Pelicula, status_code=status.HTTP_201_CREATED)
def crear_pelicula(pelicula: PeliculaCrear, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute(
            """EXEC dbo.sp_Pelicula_Insertar
                   @IdPelicula = ?, @Nombre = ?, @Genero = ?,
                   @Director = ?, @Anio = ?, @Calificacion = ?""",
            pelicula.IdPelicula, pelicula.Nombre, pelicula.Genero,
            pelicula.Director, pelicula.Anio, pelicula.Calificacion,
        )
        filas = rows_to_dicts(cursor)
        conn.commit()
        return filas[0]
    except pyodbc.Error as e:
        conn.rollback()
        manejar_error_sql(e)

# ---------- PUT /peliculas/{id} ----------
@appPeliculas.put("/peliculas/{id_pelicula}", response_model=Pelicula)
def actualizar_pelicula(id_pelicula: int, pelicula: PeliculaActualizar, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute(
            """EXEC dbo.sp_Pelicula_Actualizar
                   @IdPelicula = ?, @Nombre = ?, @Genero = ?,
                   @Director = ?, @Anio = ?, @Calificacion = ?""",
            id_pelicula, pelicula.Nombre, pelicula.Genero,
            pelicula.Director, pelicula.Anio, pelicula.Calificacion,
        )
        filas = rows_to_dicts(cursor)
        conn.commit()
        return filas[0]
    except pyodbc.Error as e:
        conn.rollback()
        manejar_error_sql(e)

# ---------- DELETE /peliculas/{id} ----------
@appPeliculas.delete("/peliculas/{id_pelicula}", status_code=status.HTTP_204_NO_CONTENT)
def eliminar_pelicula(id_pelicula: int, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute("EXEC dbo.sp_Pelicula_Eliminar @IdPelicula = ?", id_pelicula)
        conn.commit()
        return Response(status_code=status.HTTP_204_NO_CONTENT)
    except pyodbc.Error as e:
        conn.rollback()
        manejar_error_sql(e)

# API Reparto
appReparto = APIRouter(tags=["Reparto"])
def manejar_error_reparto(e: pyodbc.Error):
    mensaje = str(e)
    if "50011" in mensaje:
        raise HTTPException(status.HTTP_409_CONFLICT, "Ese actor ya está en el reparto de esa película.")
    if "50012" in mensaje:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No existe ese registro de reparto.")
    if "50013" in mensaje:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "La película indicada no existe.")
    if "50014" in mensaje:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "El actor indicado no existe.")
    raise HTTPException(status.HTTP_500_INTERNAL_SERVER_ERROR, f"Error de base de datos: {mensaje}")

# ---------- GET /repartos ----------
@appReparto.get("/repartos", response_model=list[Reparto])
def obtener_repartos(conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute("EXEC dbo.sp_Reparto_ObtenerTodos")
        return rows_to_dicts(cursor)
    except pyodbc.Error as e:
        manejar_error_reparto(e)

# ---------- GET /repartos/pelicula/{id_pelicula} ----------
@appReparto.get("/repartos/pelicula/{id_pelicula}", response_model=list[Reparto])
def obtener_reparto_por_pelicula(id_pelicula: int, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute("EXEC dbo.sp_Reparto_ObtenerPorPelicula @IdPelicula = ?", id_pelicula)
        return rows_to_dicts(cursor)
    except pyodbc.Error as e:
        manejar_error_reparto(e)

# ---------- GET /repartos/{id_pelicula}/{id_actor} ----------
@appReparto.get("/repartos/{id_pelicula}/{id_actor}", response_model=Reparto)
def obtener_reparto(id_pelicula: int, id_actor: int, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute(
            "EXEC dbo.sp_Reparto_ObtenerPorId @IdPelicula = ?, @IdActor = ?",
            id_pelicula, id_actor,
        )
        filas = rows_to_dicts(cursor)
    except pyodbc.Error as e:
        manejar_error_reparto(e)

    if not filas:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No existe ese registro de reparto.")
    return filas[0]

# ---------- POST /repartos ----------
@appReparto.post("/repartos", response_model=Reparto, status_code=status.HTTP_201_CREATED)
def crear_reparto(reparto: RepartoCrear, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute(
            """EXEC dbo.sp_Reparto_Insertar
                   @IdPelicula = ?, @IdActor = ?, @Personaje = ?, @Calificacion = ?""",
            reparto.IdPelicula, reparto.IdActor, reparto.Personaje, reparto.Calificacion,
        )
        filas = rows_to_dicts(cursor)
        conn.commit()
        return filas[0]
    except pyodbc.Error as e:
        conn.rollback()
        manejar_error_reparto(e)

# ---------- PUT /repartos/{id_pelicula}/{id_actor} ----------
@appReparto.put("/repartos/{id_pelicula}/{id_actor}", response_model=Reparto)
def actualizar_reparto(id_pelicula: int, id_actor: int, reparto: RepartoActualizar, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute(
            """EXEC dbo.sp_Reparto_Actualizar
                   @IdPelicula = ?, @IdActor = ?, @Personaje = ?, @Calificacion = ?""",
            id_pelicula, id_actor, reparto.Personaje, reparto.Calificacion,
        )
        filas = rows_to_dicts(cursor)
        conn.commit()
        return filas[0]
    except pyodbc.Error as e:
        conn.rollback()
        manejar_error_reparto(e)

# ---------- DELETE /repartos/{id_pelicula}/{id_actor} ----------
@appReparto.delete("/repartos/{id_pelicula}/{id_actor}", status_code=status.HTTP_204_NO_CONTENT)
def eliminar_reparto(id_pelicula: int, id_actor: int, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute(
            "EXEC dbo.sp_Reparto_Eliminar @IdPelicula = ?, @IdActor = ?",
            id_pelicula, id_actor,
        )
        conn.commit()
        return Response(status_code=status.HTTP_204_NO_CONTENT)
    except pyodbc.Error as e:
        conn.rollback()
        manejar_error_reparto(e)

# API Genero
appGenero = APIRouter(tags=["Género"])

def manejar_error_genero(e: pyodbc.Error):
    mensaje = str(e)
    if "50021" in mensaje:
        raise HTTPException(status.HTTP_409_CONFLICT, "Ya existe un género con ese IdGenero.")
    if "50022" in mensaje:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No existe un género con ese IdGenero.")
    if "50023" in mensaje:
        raise HTTPException(status.HTTP_409_CONFLICT, "No se puede eliminar: hay películas con ese género.")
    raise HTTPException(status.HTTP_500_INTERNAL_SERVER_ERROR, f"Error de base de datos: {mensaje}")

# ---------- GET /generos ----------
@appGenero.get("/generos", response_model=list[Genero])
def obtener_generos(conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute("EXEC dbo.sp_Genero_ObtenerTodos")
        return rows_to_dicts(cursor)
    except pyodbc.Error as e:
        manejar_error_genero(e)

# ---------- GET /generos/{id} ----------
@appGenero.get("/generos/{id_genero}", response_model=Genero)
def obtener_genero(id_genero: int, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute("EXEC dbo.sp_Genero_ObtenerPorId @IdGenero = ?", id_genero)
        filas = rows_to_dicts(cursor)
    except pyodbc.Error as e:
        manejar_error_genero(e)

    if not filas:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No existe un género con ese IdGenero.")
    return filas[0]

# ---------- POST /generos ----------
@appGenero.post("/generos", response_model=Genero, status_code=status.HTTP_201_CREATED)
def crear_genero(genero: GeneroCrear, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute(
            "EXEC dbo.sp_Genero_Insertar @IdGenero = ?, @Nombre = ?",
            genero.IdGenero, genero.Nombre,
        )
        filas = rows_to_dicts(cursor)
        conn.commit()
        return filas[0]
    except pyodbc.Error as e:
        conn.rollback()
        manejar_error_genero(e)

# ---------- PUT /generos/{id} ----------
@appGenero.put("/generos/{id_genero}", response_model=Genero)
def actualizar_genero(id_genero: int, genero: GeneroActualizar, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute(
            "EXEC dbo.sp_Genero_Actualizar @IdGenero = ?, @Nombre = ?",
            id_genero, genero.Nombre,
        )
        filas = rows_to_dicts(cursor)
        conn.commit()
        return filas[0]
    except pyodbc.Error as e:
        conn.rollback()
        manejar_error_genero(e)

# ---------- DELETE /generos/{id} ----------
@appGenero.delete("/generos/{id_genero}", status_code=status.HTTP_204_NO_CONTENT)
def eliminar_genero(id_genero: int, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute("EXEC dbo.sp_Genero_Eliminar @IdGenero = ?", id_genero)
        conn.commit()
        return Response(status_code=status.HTTP_204_NO_CONTENT)
    except pyodbc.Error as e:
        conn.rollback()
        manejar_error_genero(e)

# API Director
appDirector = APIRouter(tags=["Director"])

def manejar_error_director(e: pyodbc.Error):
    mensaje = str(e)
    if "50031" in mensaje:
        raise HTTPException(status.HTTP_409_CONFLICT, "Ya existe un director con ese IdDirector.")
    if "50032" in mensaje:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No existe un director con ese IdDirector.")
    if "50033" in mensaje:
        raise HTTPException(status.HTTP_409_CONFLICT, "No se puede eliminar: hay películas con ese director.")
    raise HTTPException(status.HTTP_500_INTERNAL_SERVER_ERROR, f"Error de base de datos: {mensaje}")

# ---------- GET /directores ----------
@appDirector.get("/directores", response_model=list[Director])
def obtener_directores(conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute("EXEC dbo.sp_Director_ObtenerTodos")
        return rows_to_dicts(cursor)
    except pyodbc.Error as e:
        manejar_error_director(e)

# ---------- GET /directores/{id} ----------
@appDirector.get("/directores/{id_director}", response_model=Director)
def obtener_director(id_director: int, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute("EXEC dbo.sp_Director_ObtenerPorId @IdDirector = ?", id_director)
        filas = rows_to_dicts(cursor)
    except pyodbc.Error as e:
        manejar_error_director(e)

    if not filas:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No existe un director con ese IdDirector.")
    return filas[0]

# ---------- POST /directores ----------
@appDirector.post("/directores", response_model=Director, status_code=status.HTTP_201_CREATED)
def crear_director(director: DirectorCrear, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute(
            "EXEC dbo.sp_Director_Insertar @IdDirector = ?, @Nombre = ?, @Pais = ?",
            director.IdDirector, director.Nombre, director.Pais,
        )
        filas = rows_to_dicts(cursor)
        conn.commit()
        return filas[0]
    except pyodbc.Error as e:
        conn.rollback()
        manejar_error_director(e)

# ---------- PUT /directores/{id} ----------
@appDirector.put("/directores/{id_director}", response_model=Director)
def actualizar_director(id_director: int, director: DirectorActualizar, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute(
            "EXEC dbo.sp_Director_Actualizar @IdDirector = ?, @Nombre = ?, @Pais = ?",
            id_director, director.Nombre, director.Pais,
        )
        filas = rows_to_dicts(cursor)
        conn.commit()
        return filas[0]
    except pyodbc.Error as e:
        conn.rollback()
        manejar_error_director(e)

# ---------- DELETE /directores/{id} ----------
@appDirector.delete("/directores/{id_director}", status_code=status.HTTP_204_NO_CONTENT)
def eliminar_director(id_director: int, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute("EXEC dbo.sp_Director_Eliminar @IdDirector = ?", id_director)
        conn.commit()
        return Response(status_code=status.HTTP_204_NO_CONTENT)
    except pyodbc.Error as e:
        conn.rollback()
        manejar_error_director(e)

# API Actor
appActor = APIRouter(tags=["Actor"])

def manejar_error_actor(e: pyodbc.Error):
    mensaje = str(e)
    if "50041" in mensaje:
        raise HTTPException(status.HTTP_409_CONFLICT, "Ya existe un actor con ese IdActor.")
    if "50042" in mensaje:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No existe un actor con ese IdActor.")
    if "50043" in mensaje:
        raise HTTPException(status.HTTP_409_CONFLICT, "No se puede eliminar: el actor está en el reparto de alguna película.")
    raise HTTPException(status.HTTP_500_INTERNAL_SERVER_ERROR, f"Error de base de datos: {mensaje}")

# ---------- GET /actores ----------
@appActor.get("/actores", response_model=list[Actor])
def obtener_actores(conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute("EXEC dbo.sp_Actor_ObtenerTodos")
        return rows_to_dicts(cursor)
    except pyodbc.Error as e:
        manejar_error_actor(e)

# ---------- GET /actores/{id} ----------
@appActor.get("/actores/{id_actor}", response_model=Actor)
def obtener_actor(id_actor: int, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute("EXEC dbo.sp_Actor_ObtenerPorId @IdActor = ?", id_actor)
        filas = rows_to_dicts(cursor)
    except pyodbc.Error as e:
        manejar_error_actor(e)

    if not filas:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No existe un actor con ese IdActor.")
    return filas[0]

# ---------- POST /actores ----------
@appActor.post("/actores", response_model=Actor, status_code=status.HTTP_201_CREATED)
def crear_actor(actor: ActorCrear, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute(
            "EXEC dbo.sp_Actor_Insertar @IdActor = ?, @Nombre = ?, @Pais = ?, @Nacimiento = ?",
            actor.IdActor, actor.Nombre, actor.Pais, actor.Nacimiento,
        )
        filas = rows_to_dicts(cursor)
        conn.commit()
        return filas[0]
    except pyodbc.Error as e:
        conn.rollback()
        manejar_error_actor(e)

# ---------- PUT /actores/{id} ----------
@appActor.put("/actores/{id_actor}", response_model=Actor)
def actualizar_actor(id_actor: int, actor: ActorActualizar, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute(
            "EXEC dbo.sp_Actor_Actualizar @IdActor = ?, @Nombre = ?, @Pais = ?, @Nacimiento = ?",
            id_actor, actor.Nombre, actor.Pais, actor.Nacimiento,
        )
        filas = rows_to_dicts(cursor)
        conn.commit()
        return filas[0]
    except pyodbc.Error as e:
        conn.rollback()
        manejar_error_actor(e)

# ---------- DELETE /actores/{id} ----------
@appActor.delete("/actores/{id_actor}", status_code=status.HTTP_204_NO_CONTENT)
def eliminar_actor(id_actor: int, conn=Depends(get_connection)):
    cursor = conn.cursor()
    try:
        cursor.execute("EXEC dbo.sp_Actor_Eliminar @IdActor = ?", id_actor)
        conn.commit()
        return Response(status_code=status.HTTP_204_NO_CONTENT)
    except pyodbc.Error as e:
        conn.rollback()
        manejar_error_actor(e)

# Registrar las secciones en la app principal
app.include_router(appActor)
app.include_router(appDirector)
app.include_router(appGenero)
app.include_router(appPeliculas)
app.include_router(appReparto)