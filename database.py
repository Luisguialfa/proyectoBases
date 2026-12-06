"""
Tarea realizada por:
Luis Guillermo Alfaro Chacón - 2025095704
Efran Matarrita Sanabria - 2025112541
Ian Alexander Valerio Steller - 2025085826
Federick Fernández Calderón - 2025107446
Sebastián Méndez Sanchéz- 2025136749
"""

import os
import pyodbc

# Esto se debe de configurar en cada compu, ya que es local :)
CONN_STR = os.getenv(
    "SQLSERVER_CONN",
    "DRIVER={ODBC Driver 18 for SQL Server};"
    "SERVER=LUISGUI;"
    "DATABASE=TEC_PELICULAS;"
    "Trusted_Connection=yes;"
    "TrustServerCertificate=yes;",
)

def get_connection():
    """Dependencia de FastAPI: abre una conexión por request y la cierra al final."""
    conn = pyodbc.connect(CONN_STR)
    try:
        yield conn
    finally:
        conn.close()

def rows_to_dicts(cursor) -> list[dict]:
    """Convierte el resultado del cursor en una lista de diccionarios."""
    if cursor.description is None:
        return []
    columnas = [col[0] for col in cursor.description]
    return [dict(zip(columnas, fila)) for fila in cursor.fetchall()]