#!/bin/sh
set -eu

: "${APP_PASSWORD:?APP_PASSWORD is required}"

psql --no-psqlrc --set=ON_ERROR_STOP=1 \
  --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" \
  --set=app_password="$APP_PASSWORD" <<'SQL'
CREATE ROLE clubcast WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD :'app_password';
CREATE DATABASE clubcast OWNER clubcast;
REVOKE ALL ON DATABASE clubcast FROM PUBLIC;
SQL
