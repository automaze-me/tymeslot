defmodule TymeslotWeb.Dashboard.Calendar.CalendarSurfaceTravelTest do
  @moduledoc """
  Fork-only: while a travel period covers today, the host's own calendar
  reads every time in the trip's zone (`Travel.dashboard_timezone/1`), and
  the rail's zone link names that zone. Without a trip covering today it
  reads exactly as upstream's does, in the profile's own zone.
  """

  use TymeslotWeb.LiveCase, async: true

  @moduletag :calendar
  @moduletag :availability
  @moduletag :live

  import Tymeslot.Factory
  import TymeslotWeb.CalendarSurfaceHelpers

  alias Tymeslot.Availability.Travel
  alias Tymeslot.Clock
  alias Tymeslot.Profiles

  defp zone(lv, id) do
    lv
    |> element("##{id} [data-testid='timezone-display']")
    |> render()
    |> Floki.parse_fragment!()
    |> Floki.text()
    |> String.trim()
  end

  defp trip(profile, from_offset, to_offset) do
    today = Clock.utc_today()

    {:ok, trip} =
      Travel.create_period(profile, %{
        label: "Berlin trip",
        start_date: Date.add(today, from_offset),
        end_date: Date.add(today, to_offset),
        timezone: "Europe/Berlin"
      })

    trip
  end

  describe "the calendar surface" do
    test "reads times in the trip's zone while a trip covers today", %{conn: conn} do
      %{conn: conn, user: user} = owner(conn, timezone: "America/New_York")
      trip(Profiles.get_profile(user.id), -1, 5)

      {:ok, lv, _html} = live(conn, ~p"/dashboard/calendar")

      assert zone(lv, "calendar-rail-timezone") == "Berlin, Germany"
    end

    test "keeps the home zone when the only trip starts later", %{conn: conn} do
      %{conn: conn, user: user} = owner(conn, timezone: "America/New_York")
      trip(Profiles.get_profile(user.id), 30, 44)

      {:ok, lv, _html} = live(conn, ~p"/dashboard/calendar")

      assert zone(lv, "calendar-rail-timezone") == "New York, United States"
    end
  end

  describe "Travel.dashboard_timezone/1" do
    test "is the trip's zone while a trip covers today" do
      profile = insert(:profile, timezone: "America/New_York")
      trip(profile, 0, 0)

      assert Travel.dashboard_timezone(profile) == "Europe/Berlin"
    end

    test "is the profile's zone when no trip covers today" do
      profile = insert(:profile, timezone: "America/New_York")
      trip(profile, -10, -1)

      assert Travel.dashboard_timezone(profile) == "America/New_York"
    end

    test "falls back as Profiles.timezone/1 does without a saved profile" do
      assert Travel.dashboard_timezone(nil) == Profiles.timezone(nil)
      assert Travel.dashboard_timezone(%{timezone: "Asia/Tokyo"}) == "Asia/Tokyo"
    end
  end
end
