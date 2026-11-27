defmodule TymeslotWeb.Plugs.LegacyPageAddressPlug do
  @moduledoc """
  Fork-only (automaze-me/tymeslot): sends a link to a booking page's old
  top-level address on to where upstream serves the page now.

  The fork served booking pages at their own address, through upstream's
  `/:username` routes: `/ger`, `/ger/<type>`, `/ger/<type>/book`,
  `/ger/thank-you`. Upstream serves them under the owner's username, so
  each of those answers `301 Moved Permanently` to the same path below
  `/<username>/<page>`, query string included (UTM parameters, embed
  flags). Once the page is deleted, the old address leads to the owner's
  own page instead, as upstream's own former page addresses do.

  Only addresses recorded when the fork adopted upstream's booking pages
  are followed (`Tymeslot.BookingPages.LegacyAddresses`), and a username
  always wins: a profile that takes an old address as its username keeps
  its own page there.

  Runs in the username scheduling scope only, on a plain page request;
  LiveView navigation inside a page never reaches it.
  """

  @behaviour Plug

  import Plug.Conn

  alias Phoenix.Controller
  alias Tymeslot.BookingPages.LegacyAddresses
  alias Tymeslot.Profiles

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%Plug.Conn{method: method, path_info: [address | rest]} = conn, _opts)
      when method in ["GET", "HEAD"] do
    with {:ok, username, page_slug} <- LegacyAddresses.target(address),
         nil <- Profiles.get_profile_by_username(address) do
      conn
      |> put_status(:moved_permanently)
      |> Controller.redirect(to: new_path(username, page_slug, rest, conn.query_string))
      |> halt()
    else
      _not_an_old_address -> conn
    end
  end

  def call(conn, _opts), do: conn

  defp new_path(username, nil, _rest, query), do: build([username], query)
  defp new_path(username, page_slug, rest, query), do: build([username, page_slug | rest], query)

  defp build(segments, query) do
    path = "/" <> Enum.map_join(segments, "/", &encode_segment/1)
    if query == "", do: path, else: path <> "?" <> query
  end

  defp encode_segment(segment), do: URI.encode(segment, &URI.char_unreserved?/1)
end
