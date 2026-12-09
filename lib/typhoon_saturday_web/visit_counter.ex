defmodule TyphoonSaturdayWeb.VisitCounter do
  @moduledoc """
  The visit counter: an Umami script that counts visits without cookies and
  collects no personal data.

  The deployment configures it (`config/runtime.exs`, from
  `UMAMI_SCRIPT_URL` and `UMAMI_WEBSITE_ID`); the page loads the script only
  when both are set, so development and tests load nothing.
  """

  @doc """
  The script's URL and the site's ID, or `nil` unless both are configured.
  """
  def script(config \\ Application.get_env(:typhoon_saturday, :visit_counter, [])) do
    with src when is_binary(src) and src != "" <- config[:script_url],
         id when is_binary(id) and id != "" <- config[:website_id] do
      %{src: src, website_id: id}
    else
      _missing -> nil
    end
  end
end
