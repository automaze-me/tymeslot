defmodule Tymeslot.Repo.Migrations.DropLegacyPageAddressesPageKey do
  @moduledoc """
  Fork-only (automaze-me/tymeslot): lets upstream's `CreateBookingPages`
  (`20261029120000`) roll back on its own again.

  `CreateLegacyPageAddresses` (`20261029120001`) gave
  `legacy_page_addresses.booking_page_id` a foreign key to `booking_pages`,
  and Postgres refuses to drop a table another table's key points at.
  Upstream's migration test rolls `CreateBookingPages` back by itself, so the
  key broke the nightly migrations suite.

  The column stays, as a plain id. `LegacyAddressQueries.target/1` left-joins
  it, so an id whose page is gone reads exactly like the NULL the key would
  have set, and booking page ids are never reused.
  """
  use Ecto.Migration

  # down/0 puts the key back, after clearing the ids whose page is gone,
  # which the key would refuse.
  # excellent_migrations:safety-assured-for-this-file raw_sql_executed
  # excellent_migrations:safety-assured-for-this-file operation_update

  def up do
    drop_if_exists constraint(:legacy_page_addresses, :legacy_page_addresses_booking_page_id_fkey)
  end

  def down do
    execute("""
    UPDATE legacy_page_addresses l
    SET booking_page_id = NULL
    WHERE booking_page_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM booking_pages bp WHERE bp.id = l.booking_page_id)
    """)

    execute("""
    ALTER TABLE legacy_page_addresses
    ADD CONSTRAINT legacy_page_addresses_booking_page_id_fkey
    FOREIGN KEY (booking_page_id) REFERENCES booking_pages (id) ON DELETE SET NULL
    """)
  end
end
