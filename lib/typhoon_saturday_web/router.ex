defmodule TyphoonSaturdayWeb.Router do
  @moduledoc """
  Phoenix routes. The story page is routed by `Hologram.Router`, which the
  endpoint plugs in before this router; `/healthz` and the CMS's webhook at
  `POST /cms/refresh` are answered by plugs before either of them.
  """

  use TyphoonSaturdayWeb, :router

  get "/data/:file", TyphoonSaturdayWeb.DataController, :show
end
