defmodule TymeslotWeb.Live.Dashboard.Availability.ScheduleFailureMessage do
  @moduledoc """
  Turns a `Travel` write's failure reason into the text a host sees in a
  flash message (fork-only), with the same wording
  `TymeslotWeb.Dashboard.ScheduleSettingsComponent` uses for a schedule's.

  Used by `TymeslotWeb.Live.Dashboard.Availability.DeleteModalHandler`, which
  sits outside that component and so cannot reach its private mapping.
  """
  use Gettext, backend: TymeslotWeb.Gettext

  alias Ecto.Changeset
  alias Tymeslot.Availability.Schedules
  alias TymeslotWeb.Helpers.FormErrors

  @spec for_reason(Changeset.t() | atom() | String.t()) :: String.t()
  def for_reason(%Changeset{} = changeset) do
    case FormErrors.first(changeset, %{name: dgettext("dashboard_availability", "Schedule name")}) do
      nil -> for_reason(:unknown)
      message -> message
    end
  end

  def for_reason(message) when is_binary(message), do: message

  def for_reason(:schedule_limit_reached) do
    dgettext(
      "dashboard_availability",
      "You have reached the limit of %{count} schedules. Delete one to add another.",
      count: Schedules.max_schedules()
    )
  end

  def for_reason(_reason),
    do: dgettext("dashboard_availability", "Something went wrong. Please try again.")
end
