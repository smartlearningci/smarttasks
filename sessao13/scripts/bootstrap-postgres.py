"""Cria apenas o utilizador aplicacional no PostgreSQL do laboratório."""
import os
import certifi
import psycopg
from psycopg import sql

with psycopg.connect(sslmode="verify-full", sslrootcert=certifi.where(), connect_timeout=15) as conn:
    role = "smarttasksapp"
    exists = conn.execute("SELECT 1 FROM pg_roles WHERE rolname=%s", (role,)).fetchone()
    action = sql.SQL("ALTER ROLE {} LOGIN PASSWORD {}") if exists else sql.SQL("CREATE ROLE {} LOGIN PASSWORD {}")
    conn.execute(action.format(sql.Identifier(role), sql.Literal(os.environ["SMARTTASKS_APP_PASSWORD"])))
    conn.execute(sql.SQL("GRANT CONNECT ON DATABASE smarttasks TO {}").format(sql.Identifier(role)))
    conn.execute(sql.SQL("GRANT USAGE, CREATE ON SCHEMA public TO {}").format(sql.Identifier(role)))
    print("Utilizador aplicacional configurado; TLS:", conn.execute(
        "SELECT version FROM pg_stat_ssl WHERE pid=pg_backend_pid()"
    ).fetchone()[0])
