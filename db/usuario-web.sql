-- ==================================================
-- PRACTICA 3 - USUARIO DE LA APLICACION WEB
-- ==================================================

-- Obtener la contraseña desde Kubernetes Secrets.
\getenv clave_web APP_DB_PASSWORD

-- Crear el usuario de Flask.
CREATE ROLE inazuma_web LOGIN PASSWORD :'clave_web';

-- Permitir la conexión a la base de datos.
GRANT CONNECT ON DATABASE inazuma TO inazuma_web;

-- Permitir el acceso al esquema público.
GRANT USAGE ON SCHEMA public TO inazuma_web;

-- Permitir consultar jugadores y equipos.
GRANT SELECT ON TABLE players, teams TO inazuma_web;
