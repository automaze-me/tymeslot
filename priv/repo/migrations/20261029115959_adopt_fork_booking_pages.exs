defmodule Tymeslot.Repo.Migrations.AdoptForkBookingPages do
  @moduledoc """
  Fork-only (automaze-me/tymeslot): hands a database that already carries the
  fork's booking pages over to upstream's `CreateBookingPages`
  (`20261029120000`).

  Booking pages shipped in the fork first, under migration `20261009120000`,
  and went upstream later as `20261029120000`. A fork database therefore has
  the tables already, and upstream's migration would fail creating them. The
  two schemas differ in two places only:

    * the fork kept page addresses unique across all profiles
      (`booking_pages_slug_index` on `lower(slug)`, plus an index on
      `profile_id`); upstream scopes them to the profile
      (`booking_pages_profile_id_slug_index` on `profile_id, lower(slug)`),
      because pages live under `/<username>/<page>`;
    * upstream adds `booking_page_redirects`, a profile's former page
      addresses.

  When `booking_pages` exists, this migration makes those two changes and
  records `20261029120000` as run. `Ecto.Migrator` reads `schema_migrations`
  afresh before each migration, so upstream's create is then skipped. On a
  database without the fork's tables (a fresh install, the test database) it
  does nothing, and upstream's migration creates everything as usual.

  `down/0` does nothing: rolling back past this point rolls back
  `20261029120000` first, whose `down/0` drops every booking page table.
  """
  use Ecto.Migration

  # The existence check and the `schema_migrations` row are raw SQL by
  # nature. The index replaces one on a table of a handful of rows.
  # excellent_migrations:safety-assured-for-this-file raw_sql_executed
  # excellent_migrations:safety-assured-for-this-file index_not_concurrently
  # excellent_migrations:safety-assured-for-this-file column_reference_added
  # excellent_migrations:safety-assured-for-this-file operation_update

  @upstream_version 20_261_029_120_000

  def up do
    if fork_tables?() do
      drop_if_exists index(:booking_pages, ["lower(slug)"], name: :booking_pages_slug_index)
      drop_if_exists index(:booking_pages, [:profile_id])

      # The fork's index kept addresses unique across all profiles, which
      # implies upstream's per-profile uniqueness; should a database lack it,
      # a later page sharing an address within its profile is renamed rather
      # than left to fail the index.
      execute("""
      UPDATE booking_pages bp
      SET slug = bp.slug || '-' || bp.id, updated_at = now() AT TIME ZONE 'UTC'
      FROM (
        SELECT id, row_number() OVER (PARTITION BY profile_id, lower(slug) ORDER BY id) AS n
        FROM booking_pages
      ) ranked
      WHERE ranked.id = bp.id AND ranked.n > 1
      """)

      create unique_index(:booking_pages, [:profile_id, "lower(slug)"],
               name: :booking_pages_profile_id_slug_index
             )

      create table(:booking_page_redirects) do
        add :profile_id, references(:profiles, on_delete: :delete_all), null: false
        add :slug, :string, null: false
        add :booking_page_id, references(:booking_pages, on_delete: :nilify_all)

        timestamps(type: :utc_datetime)
      end

      create unique_index(:booking_page_redirects, [:profile_id, :slug])
      create index(:booking_page_redirects, [:booking_page_id])

      execute("""
      INSERT INTO schema_migrations (version, inserted_at)
      VALUES (#{@upstream_version}, now() AT TIME ZONE 'UTC')
      ON CONFLICT (version) DO NOTHING
      """)
    end
  end

  def down, do: :ok

  defp fork_tables? do
    %{rows: [[exists?]]} = repo().query!("SELECT to_regclass('public.booking_pages') IS NOT NULL")
    exists?
  end
end
