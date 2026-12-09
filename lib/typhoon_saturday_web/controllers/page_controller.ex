defmodule TyphoonSaturdayWeb.PageController do
  use TyphoonSaturdayWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
