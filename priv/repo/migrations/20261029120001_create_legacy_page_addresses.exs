defmodule Tymeslot.Repo.Migrations.CreateLegacyPageAddresses do
  @moduledoc """
  Fork-only (automaze-me/tymeslot): keeps the fork's old booking page
  addresses working.

  The fork served booking pages at their own top-level address (`/ger`);
  upstream serves them under the username (`/<username>/ger`). This records
  the address every page had when the fork adopted upstream's booking pages,
  so `TymeslotWeb.Plugs.LegacyPageAddressPlug` can send an old link to the
  page's new address.

  It runs straight after upstream's `CreateBookingPages`
  (`20261029120000`): on a fork database those pages are the ones the fork
  created, all at top-level addresses; on a fresh install there are none yet,
  so the table starts empty and stays so. Pages created afterwards live
  under the username only, as upstream intends.

  A row keeps its page by id, so a later rename is followed, and outlives a
  deleted page, which then sends the visitor to the profile's own page, as
  upstream's `booking_page_redirects` do. The foreign key this creates on
  `booking_page_id` is dropped again by `DropLegacyPageAddressesPageKey`
  (`20261128034212`): it kept upstream's `CreateBookingPages` from rolling
  back on its own.
  """
  use Ecto.Migration

  # A new table, filled from an existing one: copying the addresses is the
  # point of the migration, and its indexes and references are on the new,
  # still unread table.
  # excellent_migrations:safety-assured-for-this-file raw_sql_executed
  # excellent_migrations:safety-assured-for-this-file column_reference_added
  # excellent_migrations:safety-assured-for-this-file index_not_concurrently
  # excellent_migrations:safety-assured-for-this-file table_dropped

  def up do
    create table(:legacy_page_addresses) do
      add :slug, :string, null: false
      add :profile_id, references(:profiles, on_delete: :delete_all), null: false
      add :booking_page_id, references(:booking_pages, on_delete: :nilify_all)

      timestamps(type: :utc_datetime)
    end

    create unique_index(:legacy_page_addresses, ["lower(slug)"],
             name: :legacy_page_addresses_slug_index
           )

    create index(:legacy_page_addresses, [:profile_id])
    create index(:legacy_page_addresses, [:booking_page_id])

    execute("""
    INSERT INTO legacy_page_addresses (slug, profile_id, booking_page_id, inserted_at, updated_at)
    SELECT lower(slug), profile_id, id, now() AT TIME ZONE 'UTC', now() AT TIME ZONE 'UTC'
    FROM booking_pages
    ON CONFLICT DO NOTHING
    """)
  end

  def down do
    drop table(:legacy_page_addresses)
  end
end
