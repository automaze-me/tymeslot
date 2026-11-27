defmodule Tymeslot.BookingPages.LegacyAddressQueries do
  @moduledoc """
  Fork-only (automaze-me/tymeslot): the top-level addresses booking pages had
  before the fork adopted upstream's booking pages, which serve a page under
  its owner's username instead (`/ger` became `/<username>/ger`).

  The addresses were recorded once, by the migration that created
  `legacy_page_addresses`; nothing adds to them since. Reached through
  `Tymeslot.BookingPages.LegacyAddresses`.
  """

  import Ecto.Query, warn: false

  alias Tymeslot.Repo

  @doc """
  Where an old top-level page address now leads: the owner's username and
  the page's current slug, or `nil` for the slug when the page has since been
  deleted (the visitor then belongs on the profile's own page). `:none` when
  `address` was never a page's.
  """
  @spec target(String.t()) :: {:ok, String.t(), String.t() | nil} | :none
  def target(address) when is_binary(address) do
    query =
      from(l in "legacy_page_addresses",
        join: p in "profiles",
        on: p.id == l.profile_id,
        left_join: bp in "booking_pages",
        on: bp.id == l.booking_page_id,
        where: l.slug == ^String.downcase(address) and not is_nil(p.username),
        select: {p.username, bp.slug}
      )

    case Repo.one(query) do
      {username, page_slug} -> {:ok, username, page_slug}
      nil -> :none
    end
  end
end
