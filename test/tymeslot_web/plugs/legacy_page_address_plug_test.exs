defmodule TymeslotWeb.Plugs.LegacyPageAddressPlugTest do
  @moduledoc """
  Fork-only: a link to a booking page's old top-level address (`/ger`) is
  sent on to the page's address under its owner's username.
  """
  use TymeslotWeb.ConnCase, async: true

  @moduletag :scheduling

  import Tymeslot.Factory

  alias Ecto.Changeset
  alias Tymeslot.Repo

  defp legacy_address(slug, page) do
    now = DateTime.utc_now(:second)

    Repo.insert_all("legacy_page_addresses", [
      %{
        slug: slug,
        profile_id: page.profile_id,
        booking_page_id: page.id,
        inserted_at: now,
        updated_at: now
      }
    ])
  end

  setup do
    profile = insert(:profile, username: "host-#{System.unique_integer([:positive])}")
    page = insert(:booking_page, profile: profile, slug: "ger")
    legacy_address("ger", page)

    %{profile: profile, page: page}
  end

  test "sends the old start page to the page under the username", %{conn: conn, profile: profile} do
    conn = get(conn, "/ger")

    assert conn.status == 301
    assert redirected_to(conn, 301) == "/#{profile.username}/ger"
  end

  test "keeps the rest of the path and the query string", %{conn: conn, profile: profile} do
    conn = get(conn, "/ger/intro/book?utm_source=newsletter&embed=1")

    assert redirected_to(conn, 301) ==
             "/#{profile.username}/ger/intro/book?utm_source=newsletter&embed=1"
  end

  test "matches the old address whatever its case", %{conn: conn, profile: profile} do
    assert redirected_to(get(conn, "/GER"), 301) == "/#{profile.username}/ger"
  end

  test "follows a page renamed since", %{conn: conn, profile: profile, page: page} do
    page |> Changeset.change(slug: "deutsch") |> Repo.update!()

    assert redirected_to(get(conn, "/ger/thank-you"), 301) ==
             "/#{profile.username}/deutsch/thank-you"
  end

  test "leads to the owner's own page once the page is deleted", %{
    conn: conn,
    profile: profile,
    page: page
  } do
    Repo.delete!(page)

    assert redirected_to(get(conn, "/ger/intro"), 301) == "/#{profile.username}"
  end

  test "leaves a username that is also an old address alone", %{conn: conn} do
    insert(:profile, username: "ger")

    refute get(conn, "/ger").status == 301
  end

  test "leaves an address no page ever had alone", %{conn: conn} do
    assert_error_sent 404, fn -> get(conn, "/nobody-here") end
  end
end
