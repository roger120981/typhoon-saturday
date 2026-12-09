defmodule TyphoonSaturdayWeb.ContentSecurityPolicyTest do
  # Changes the environment config/runtime.exs reads, so not async.
  use TyphoonSaturdayWeb.ConnCase, async: false

  @tiles "https://tiles.openfreemap.org"

  describe "the story page's policy" do
    setup %{conn: conn} do
      conn = get(conn, "/")
      [policy] = get_resp_header(conn, "content-security-policy")

      %{directives: directives(policy)}
    end

    test "runs only the scripts that carry the page's nonce, and what they load",
         %{directives: directives} do
      assert ["'nonce-" <> _nonce, "'strict-dynamic'" | _fallbacks] = directives["script-src"]
      assert directives["object-src"] == ["'none'"]
      assert directives["base-uri"] == ["'none'"]
    end

    test "loads everything else from the site itself", %{directives: directives} do
      assert directives["default-src"] == ["'self'"]
    end

    test "connects to the site and OpenFreeMap's tiles only", %{directives: directives} do
      assert directives["connect-src"] == ["'self'", @tiles]
    end

    test "starts MapLibre's worker from the site", %{directives: directives} do
      assert directives["worker-src"] == ["'self'"]
    end

    test "takes stylesheets from the site, and the style attributes of the map and the ratings",
         %{directives: directives} do
      assert ["'self'", "'nonce-" <> _nonce] = directives["style-src"]
      assert directives["style-src-attr"] == ["'unsafe-inline'"]
    end
  end

  describe "config/runtime.exs" do
    setup do
      previous =
        for name <- ~w(UMAMI_SCRIPT_URL UMAMI_WEBSITE_ID), do: {name, System.get_env(name)}

      on_exit(fn ->
        for {name, value} <- previous,
            do: if(value, do: System.put_env(name, value), else: System.delete_env(name))
      end)
    end

    defp runtime_connect_src do
      "config/runtime.exs"
      |> Config.Reader.read!(env: :dev)
      |> get_in([:hologram, :content_security_policy, :connect_src])
    end

    test "lets the visit counter's script send to the origin it is served from" do
      System.put_env("UMAMI_SCRIPT_URL", "https://counter.example.org/script.js")
      System.put_env("UMAMI_WEBSITE_ID", "00000000-0000-4000-8000-000000000000")
      assert runtime_connect_src() == [:self, @tiles, "https://counter.example.org"]

      System.put_env("UMAMI_SCRIPT_URL", "https://counter.example.org:8443/umami/script.js")
      assert runtime_connect_src() == [:self, @tiles, "https://counter.example.org:8443"]
    end

    test "names no other origin without a counter, or for one served from the site" do
      System.delete_env("UMAMI_SCRIPT_URL")
      System.delete_env("UMAMI_WEBSITE_ID")
      assert runtime_connect_src() == [:self, @tiles]

      System.put_env("UMAMI_SCRIPT_URL", "https://counter.example.org/script.js")
      assert runtime_connect_src() == [:self, @tiles]

      System.put_env("UMAMI_SCRIPT_URL", "/umami/script.js")
      System.put_env("UMAMI_WEBSITE_ID", "00000000-0000-4000-8000-000000000000")
      assert runtime_connect_src() == [:self, @tiles]
    end
  end

  defp directives(policy) do
    policy
    |> String.split(";", trim: true)
    |> Map.new(fn directive ->
      [name | sources] = String.split(directive)
      {name, sources}
    end)
  end
end
