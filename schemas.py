"""
Tarea realizada por:
Luis Guillermo Alfaro Chacón - 2025095704
Efran Matarrita Sanabria - 2025112541
Ian Alexander Valerio Steller - 2025085826
Federick Fernández Calderón - 2025107446
Sebastián Méndez Sanchéz- 2025136749
"""

from typing import Optional
from pydantic import BaseModel, Field

# API Peliculas
class PeliculaBase(BaseModel):
    Nombre: Optional[str] = Field(None, max_length=50)
    Genero: Optional[int] = None
    Director: Optional[int] = None
    Anio: Optional[int] = Field(None, description="Columna [Año] en la tabla")
    Calificacion: Optional[int] = None

class PeliculaCrear(PeliculaBase):
    IdPelicula: int

class PeliculaActualizar(PeliculaBase):
    pass

class Pelicula(PeliculaBase):
    IdPelicula: int

# API Reparto
class RepartoBase(BaseModel):
    Personaje: Optional[str] = Field(None, max_length=50)
    Calificacion: Optional[int] = None

class RepartoCrear(RepartoBase):
    IdPelicula: int
    IdActor: int

class RepartoActualizar(RepartoBase):
    pass

class Reparto(RepartoBase):
    IdPelicula: int
    IdActor: int
    
# API Genero
class GeneroBase(BaseModel):
    Nombre: str = Field(..., min_length=1, max_length=50)

class GeneroCrear(GeneroBase):
    IdGenero: int

class GeneroActualizar(GeneroBase):
    pass

class Genero(GeneroBase):
    IdGenero: int

# API Director
class DirectorBase(BaseModel):
    Nombre: Optional[str] = Field(None, max_length=50)
    Pais: Optional[str] = Field(None, max_length=50)

class DirectorCrear(DirectorBase):
    IdDirector: int

class DirectorActualizar(DirectorBase):
    pass

class Director(DirectorBase):
    IdDirector: int
    
#API ACTORES
class ActorBase(BaseModel):
    Nombre: Optional[str] = Field(None, max_length=50)
    Pais: Optional[str] = Field(None, max_length=50)
    Nacimiento: Optional[int] = Field(None, description="Año de nacimiento")

class ActorCrear(ActorBase):
    IdActor: int

class ActorActualizar(ActorBase):
    pass

class Actor(ActorBase):
    IdActor: int