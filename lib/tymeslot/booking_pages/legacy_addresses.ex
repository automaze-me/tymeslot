defmodule Tymeslot.BookingPages.LegacyAddresses do
  @moduledoc """
  Fork-only (automaze-me/tymeslot): the entry point for the booking page
  addresses the fork used before it adopted upstream's booking pages, which
  live under the username (`/ger` became `/<username>/ger`).

  `TymeslotWeb.Plugs.LegacyPageAddressPlug` sends an old link on through
  `target/1`; the addresses themselves are read by
  `Tymeslot.BookingPages.LegacyAddressQueries`.
  """

  alias Tymeslot.BookingPages.LegacyAddressQueries

  @doc """
  Where an old top-level page address now leads: the owner's username and the
  page's current slug, `nil` for the slug once the page is deleted, or
  `:none` for an address no page ever had.
  """
  @spec target(String.t()) :: {:ok, String.t(), String.t() | nil} | :none
  defdelegate target(address), to: LegacyAddressQueries
end
