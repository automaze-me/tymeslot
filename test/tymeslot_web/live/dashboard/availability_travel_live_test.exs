defmodule TymeslotWeb.Dashboard.AvailabilityTravelLiveTest do
  @moduledoc """
  End-to-end coverage for the Travel section of the availability page: the
  trip list, and the add/edit form wired in Task 12.

  Split out of `AvailabilityLiveTest` (rather than folded in there) purely to
  keep each test module a reasonable size — the travel surface is large
  enough, and independent enough of the weekly schedule editor, to stand on
  its own.
  """
  use TymeslotWeb.LiveCase, async: false

  @moduletag :availability
  @moduletag :live

  import Tymeslot.DashboardTestHelpers
  import Tymeslot.Factory

  alias Tymeslot.Availability.Travel
  alias Tymeslot.Infrastructure.AvailabilityCache

  setup %{conn: conn} do
    AvailabilityCache.clear_all()
    {:ok, ctx} = setup_dashboard_user(%{conn: conn})
    ctx
  end

  # The travel form's zone picker is `TimezoneDropdown`: a hidden field that
  # LiveViewTest (rightly) refuses to override directly, since no real user
  # can type into it. Selecting a zone means clicking through the dropdown
  # the same way a host would.
  defp select_travel_timezone(view, timezone) do
    view
    |> element("[phx-click='toggle_timezone_dropdown']")
    |> render_click()

    view
    |> element("[phx-click='change_timezone'][phx-value-timezone='#{timezone}']")
    |> render_click()
  end

  describe "the travel section" do
    test "lists a trip with its label, dates and zone", %{conn: conn, profile: profile} do
      insert(:travel_period,
        profile: profile,
        label: "Lisbon retreat",
        start_date: ~D[2027-05-01],
        end_date: ~D[2027-05-10],
        timezone: "Europe/Lisbon"
      )

      {:ok, _view, html} = live(conn, ~p"/dashboard/availability")

      assert html =~ "Lisbon retreat"
      assert html =~ "Europe/Lisbon"
    end

    test "shows the empty state when there are no trips", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/dashboard/availability")

      assert html =~ "No trips yet."
    end

    test "deletes a trip via the confirmation modal", %{conn: conn, profile: profile} do
      period =
        insert(:travel_period,
          profile: profile,
          label: "Lisbon retreat",
          start_date: ~D[2027-05-01],
          end_date: ~D[2027-05-10],
          timezone: "Europe/Lisbon"
        )

      {:ok, view, _html} = live(conn, ~p"/dashboard/availability")

      view
      |> element("button[phx-click='show_delete_travel_modal'][phx-value-id='#{period.id}']")
      |> render_click()

      html = render(view)
      assert html =~ "Lisbon retreat"

      view
      |> element("#delete-travel-period-modal button", "Delete Trip")
      |> render_click()

      assert render(view) =~ "Trip deleted"
      refute Enum.any?(Travel.list_for_profile(profile.id), &(&1.id == period.id))
    end

    test "opens the add-trip form", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/dashboard/availability")

      html =
        view
        |> element("button[phx-click='show_travel_form']", "Add a trip")
        |> render_click()

      assert html =~ "New trip"
      assert has_element?(view, "#travel-form-modal form input[name='label']")
    end

    test "opens the edit-trip form pre-filled with the trip's data", %{
      conn: conn,
      profile: profile
    } do
      period =
        insert(:travel_period,
          profile: profile,
          label: "Lisbon retreat",
          start_date: ~D[2027-05-01],
          end_date: ~D[2027-05-10],
          timezone: "Europe/Lisbon"
        )

      {:ok, view, _html} = live(conn, ~p"/dashboard/availability")

      html =
        view
        |> element("button[phx-click='show_travel_form'][phx-value-id='#{period.id}']")
        |> render_click()

      assert html =~ "Edit trip"
      assert html =~ "Lisbon retreat"
      assert html =~ "2027-05-01"
      assert html =~ "2027-05-10"
    end

    test "creates a trip end to end", %{conn: conn, profile: profile} do
      {:ok, view, _html} = live(conn, ~p"/dashboard/availability")

      view
      |> element("button[phx-click='show_travel_form']", "Add a trip")
      |> render_click()

      select_travel_timezone(view, "Europe/Madrid")

      view
      |> form("#travel-form-modal form", %{})
      |> render_submit(%{
        "label" => "Ibiza retreat",
        "start_date" => "2027-06-01",
        "end_date" => "2027-06-14"
      })

      assert [period] = Travel.list_for_profile(profile.id)
      assert period.label == "Ibiza retreat"
      assert period.start_date == ~D[2027-06-01]
      assert period.end_date == ~D[2027-06-14]
      assert period.timezone == "Europe/Madrid"
    end

    test "updates an existing trip end to end", %{conn: conn, profile: profile} do
      period =
        insert(:travel_period,
          profile: profile,
          label: "Lisbon retreat",
          start_date: ~D[2027-05-01],
          end_date: ~D[2027-05-10],
          timezone: "Europe/Lisbon"
        )

      {:ok, view, _html} = live(conn, ~p"/dashboard/availability")

      view
      |> element("button[phx-click='show_travel_form'][phx-value-id='#{period.id}']")
      |> render_click()

      view
      |> form("#travel-form-modal form", %{})
      |> render_submit(%{
        "label" => "Lisbon retreat, extended",
        "start_date" => "2027-05-01",
        "end_date" => "2027-05-20",
        "timezone" => "Europe/Lisbon"
      })

      assert [updated] = Travel.list_for_profile(profile.id)
      assert updated.id == period.id
      assert updated.label == "Lisbon retreat, extended"
      assert updated.end_date == ~D[2027-05-20]
    end

    test "saves weekly bookable hours for a trip", %{conn: conn, profile: profile} do
      {:ok, view, _html} = live(conn, ~p"/dashboard/availability")

      view
      |> element("button[phx-click='show_travel_form']", "Add a trip")
      |> render_click()

      select_travel_timezone(view, "Europe/Berlin")

      view
      |> form("#travel-form-modal form", %{})
      |> render_submit(%{
        "label" => "Berlin sprint",
        "start_date" => "2027-07-01",
        "end_date" => "2027-07-14",
        "days" => %{
          "1" => %{"is_available" => "true", "start_time" => "10:00", "end_time" => "16:00"},
          "2" => %{"is_available" => "false"},
          "3" => %{"is_available" => "false"},
          "4" => %{"is_available" => "false"},
          "5" => %{"is_available" => "false"},
          "6" => %{"is_available" => "false"},
          "7" => %{"is_available" => "false"}
        }
      })

      assert [period] = Travel.list_for_profile(profile.id)
      monday = Enum.find(period.days, &(&1.day_of_week == 1))

      assert monday.is_available == true
      assert monday.start_time == ~T[10:00:00]
      assert monday.end_time == ~T[16:00:00]
      refute Enum.any?(period.days, &(&1.day_of_week != 1 and &1.is_available))
    end

    test "shows the overlap error instead of creating a conflicting trip", %{
      conn: conn,
      profile: profile
    } do
      insert(:travel_period,
        profile: profile,
        label: "Existing trip",
        start_date: ~D[2027-08-01],
        end_date: ~D[2027-08-15],
        timezone: "Europe/Berlin"
      )

      {:ok, view, _html} = live(conn, ~p"/dashboard/availability")

      view
      |> element("button[phx-click='show_travel_form']", "Add a trip")
      |> render_click()

      select_travel_timezone(view, "Europe/Berlin")

      html =
        view
        |> form("#travel-form-modal form", %{})
        |> render_submit(%{
          "label" => "Overlapping trip",
          "start_date" => "2027-08-10",
          "end_date" => "2027-08-20"
        })

      assert html =~ "overlaps an existing trip"
      assert length(Travel.list_for_profile(profile.id)) == 1
      assert Process.alive?(view.pid)
    end

    test "preserves the submitted label, dates and hours when an overlap is rejected", %{
      conn: conn,
      profile: profile
    } do
      insert(:travel_period,
        profile: profile,
        label: "Existing trip",
        start_date: ~D[2027-08-01],
        end_date: ~D[2027-08-15],
        timezone: "Europe/Berlin"
      )

      {:ok, view, _html} = live(conn, ~p"/dashboard/availability")

      view
      |> element("button[phx-click='show_travel_form']", "Add a trip")
      |> render_click()

      select_travel_timezone(view, "Europe/Berlin")

      html =
        view
        |> form("#travel-form-modal form", %{})
        |> render_submit(%{
          "label" => "Overlapping trip",
          "start_date" => "2027-08-10",
          "end_date" => "2027-08-20",
          "days" => %{
            "1" => %{"is_available" => "true", "start_time" => "09:00", "end_time" => "17:30"}
          }
        })

      assert html =~ "overlaps an existing trip"
      # The rejected submission must still be on screen — not a blank form —
      # so the host does not have to retype the label, dates and the one
      # day's hours they had already set.
      assert html =~ ~s(name="label" value="Overlapping trip")
      assert html =~ ~s(name="start_date" value="2027-08-10")
      assert html =~ ~s(name="end_date" value="2027-08-20")
      assert html =~ ~s(name="days[1][is_available]" value="true" checked)
      assert html =~ ~s(name="days[1][start_time]" value="09:00")
      assert html =~ ~s(name="days[1][end_time]" value="17:30")
    end

    test "does not crash when a malformed days payload accompanies an overlap failure", %{
      conn: conn,
      profile: profile
    } do
      insert(:travel_period,
        profile: profile,
        label: "Existing trip",
        start_date: ~D[2027-08-01],
        end_date: ~D[2027-08-15],
        timezone: "Europe/Berlin"
      )

      {:ok, view, _html} = live(conn, ~p"/dashboard/availability")

      view
      |> element("button[phx-click='show_travel_form']", "Add a trip")
      |> render_click()

      select_travel_timezone(view, "Europe/Berlin")

      # `days[abc][...]` (a non-numeric key) and `days[1]` (a non-map value)
      # are both crafted-or-buggy shapes no real browser form can produce, so
      # this goes straight to the form element rather than through `form/3`,
      # which would refuse a payload shaped unlike the rendered inputs.
      # Paired with an overlapping range, the rejected submit re-renders from
      # these very params.
      html =
        view
        |> element("#travel-form-modal form")
        |> render_submit(%{
          "label" => "Overlapping trip",
          "start_date" => "2027-08-10",
          "end_date" => "2027-08-20",
          "timezone" => "Europe/Berlin",
          "days" => %{
            "abc" => %{"is_available" => "true"},
            "1" => "not-a-map"
          }
        })

      assert Process.alive?(view.pid)
      assert html =~ "overlaps an existing trip"
      assert length(Travel.list_for_profile(profile.id)) == 1
    end

    test "an unknown trip id does not reset an in-progress edit to a blank add form", %{
      conn: conn,
      profile: profile
    } do
      period =
        insert(:travel_period,
          profile: profile,
          label: "Lisbon retreat",
          start_date: ~D[2027-05-01],
          end_date: ~D[2027-05-10],
          timezone: "Europe/Lisbon"
        )

      {:ok, view, _html} = live(conn, ~p"/dashboard/availability")

      view
      |> element("button[phx-click='show_travel_form'][phx-value-id='#{period.id}']")
      |> render_click()

      html =
        view
        |> element("button[phx-click='show_travel_form']", "Add a trip")
        |> render_click(%{"id" => "999999"})

      assert html =~ "Edit trip"
      assert html =~ "Lisbon retreat"
      refute html =~ "New trip"
    end

    test "warns on the trip list when a trip has no bookable hours", %{
      conn: conn,
      profile: profile
    } do
      insert(:travel_period,
        profile: profile,
        label: "Silent trip",
        start_date: ~D[2027-09-01],
        end_date: ~D[2027-09-10],
        timezone: "Europe/Berlin"
      )

      {:ok, _view, html} = live(conn, ~p"/dashboard/availability")

      assert html =~ "Silent trip"
      assert html =~ "No bookable hours set"
    end

    test "the no-bookable-hours warning disappears once a day gets hours", %{
      conn: conn,
      profile: profile
    } do
      period =
        insert(:travel_period,
          profile: profile,
          label: "Transitioning trip",
          start_date: ~D[2027-09-15],
          end_date: ~D[2027-09-20],
          timezone: "Europe/Berlin"
        )

      {:ok, view, html} = live(conn, ~p"/dashboard/availability")

      # A single test asserting both states, rather than one asserting only
      # the absence of the warning: a `refute` alone would still pass
      # against a deleted warning feature, since "never shown" and
      # "correctly suppressed" render identically. Seeing the warning
      # actually appear first is what makes the later `refute` meaningful.
      assert html =~ "Transitioning trip"
      assert html =~ "No bookable hours set"

      view
      |> element("button[phx-click='show_travel_form'][phx-value-id='#{period.id}']")
      |> render_click()

      html =
        view
        |> form("#travel-form-modal form", %{})
        |> render_submit(%{
          "label" => "Transitioning trip",
          "start_date" => "2027-09-15",
          "end_date" => "2027-09-20",
          "timezone" => "Europe/Berlin",
          "days" => %{
            "1" => %{"is_available" => "true", "start_time" => "09:00", "end_time" => "17:00"}
          }
        })

      assert html =~ "Transitioning trip"
      refute html =~ "No bookable hours set"

      [saved] = Travel.list_for_profile(profile.id)
      assert Enum.any?(saved.days, &(&1.day_of_week == 1 and &1.is_available))
    end
  end
end
