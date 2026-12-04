defmodule Mapo.Repo.Migrations.CrearPostgis do
  use Ecto.Migration

  # Las anotaciones y las capas usan geometrías. Hasta el 2026-12-04 la extensión solo la
  # creaba mapo_core en la base compartida, y una base limpia (la del CI) no la tenía. Va
  # antes de la primera migración que la usa; donde ya existe no hace nada.
  def change do
    execute "CREATE EXTENSION IF NOT EXISTS postgis", ""
  end
end
