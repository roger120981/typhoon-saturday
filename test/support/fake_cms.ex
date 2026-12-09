defmodule TyphoonSaturday.FakeCMS do
  @moduledoc """
  An in-memory stand-in for the headless CMS's public REST API (`/api/v1`),
  covering what the loader and the reader use: content types and fields,
  listing, creating, updating and publishing entries, API key scopes and a
  per-request rate limit.

  Use it as a Req plug: `Req.new(plug: TyphoonSaturday.FakeCMS.plug(fake))`.
  Keys: `"cms_admin_test"` (admin), `"cms_write_test"` (publish) and
  `"cms_read_test"` (read). Shapes follow `CmsWeb.ApiSerializer` in the CMS
  repository; relations come back as `[%{"id", "status"}]` (depth 0) and
  only point at published entries, as for real API keys.
  """

  import Plug.Conn

  @scopes ~w(read preview write publish admin)
  @keys %{
    "cms_admin_test" => "admin",
    "cms_write_test" => "publish",
    "cms_read_test" => "read"
  }

  @doc """
  Starts a fake CMS. Options: `throttle: n` answers every n-th request with
  429 and `Retry-After: 1`.
  """
  def start(opts \\ []) do
    {:ok, pid} =
      Agent.start_link(fn ->
        %{
          types: %{},
          entries: %{},
          requests: [],
          next_id: 1,
          throttle: Keyword.get(opts, :throttle)
        }
      end)

    pid
  end

  @doc "A function plug serving the fake's API."
  def plug(fake), do: fn conn -> call(fake, conn) end

  @doc "The requests served so far, oldest first, as `{method, path}`."
  def requests(fake), do: fake |> Agent.get(& &1.requests) |> Enum.reverse()

  @doc "Forgets the request log."
  def reset_requests(fake), do: Agent.update(fake, &%{&1 | requests: []})

  @doc "All entries of a content type."
  def entries(fake, type) do
    Agent.get(fake, fn state ->
      state.entries
      |> Map.values()
      |> Enum.filter(&(&1["type"] == type))
      |> Enum.sort_by(& &1["id"])
    end)
  end

  @doc "The content types, by api id."
  def types(fake), do: Agent.get(fake, & &1.types)

  @doc "Changes an entry's stored data, as an editor would in the admin."
  def edit(fake, id, data) do
    Agent.update(fake, fn state ->
      update_in(state, [:entries, id, "data"], &Map.merge(&1, data))
    end)
  end

  # -- dispatch ---------------------------------------------------------------

  defp call(fake, conn) do
    conn = fetch_query_params(conn)
    {:ok, raw, conn} = read_body(conn)
    body = if raw == "", do: %{}, else: Jason.decode!(raw)

    Agent.get_and_update(fake, fn state ->
      state = %{state | requests: [{conn.method, conn.request_path} | state.requests]}

      cond do
        throttled?(state) ->
          {{429,
            %{
              "error" => %{
                "message" => "Rate limit exceeded",
                "status" => 429,
                "retry_after" => 1
              }
            }, [{"retry-after", "1"}]}, state}

        scope = scope(conn) ->
          {status, payload, state} =
            route(conn.method, conn.path_info, conn.query_params, body, scope, state)

          {{status, payload, []}, state}

        true ->
          {{401, error("Invalid or missing API key", 401), []}, state}
      end
    end)
    |> then(fn {status, payload, headers} ->
      conn
      |> merge_resp_headers([
        {"x-ratelimit-limit", "600"},
        {"x-ratelimit-remaining", "500"} | headers
      ])
      |> put_resp_content_type("application/json")
      |> send_resp(status, Jason.encode!(payload))
    end)
  end

  defp throttled?(%{throttle: n, requests: requests}) when is_integer(n),
    do: rem(length(requests), n) == 0

  defp throttled?(_state), do: false

  defp scope(conn) do
    with ["Bearer " <> key] <- get_req_header(conn, "authorization"), do: @keys[key]
  end

  defp route("GET", ~w(api v1 content-types), _params, _body, _scope, state) do
    {200, %{"data" => state.types |> Map.values() |> Enum.sort_by(& &1["id"])}, state}
  end

  defp route("POST", ~w(api v1 content-types), _params, body, scope, state) do
    with :ok <- need_scope(scope, "admin") do
      if Map.has_key?(state.types, body["api_id"]) do
        {422, error("api_id has already been taken", 422), state}
      else
        {id, state} = next_id(state, "ct")
        type = Map.merge(body, %{"id" => id, "fields" => []})
        {201, %{"data" => type}, put_in(state, [:types, body["api_id"]], type)}
      end
    end
    |> respond(state)
  end

  defp route(
         "POST",
         ["api", "v1", "content-types", api_id, "fields"],
         _params,
         body,
         scope,
         state
       ) do
    with :ok <- need_scope(scope, "admin"),
         {:ok, type} <- fetch_type(state, api_id),
         :ok <- unique_field(type, body["name"]),
         :ok <- relation_target(state, body) do
      {id, state} = next_id(state, "field")
      field = Map.put(body, "id", id)
      {201, %{"data" => field}, update_in(state, [:types, api_id, "fields"], &(&1 ++ [field]))}
    end
    |> respond(state)
  end

  defp route(
         "GET",
         ["api", "v1", "content-types", api_id, "entries"],
         params,
         _body,
         scope,
         state
       ) do
    status = params["status"] || "published"

    with :ok <- if(status == "published", do: :ok, else: need_scope(scope, "preview")),
         {:ok, _type} <- fetch_type(state, api_id) do
      page = String.to_integer(params["page"] || "1")
      size = min(String.to_integer(params["page_size"] || "25"), 100)
      fields = if f = params["fields"], do: String.split(f, ",")

      matching =
        state.entries
        |> Map.values()
        |> Enum.filter(&(&1["type"] == api_id and &1["status"] == status))
        |> Enum.sort_by(& &1["id"])

      data =
        matching
        |> Enum.drop((page - 1) * size)
        |> Enum.take(size)
        |> Enum.map(&serialize(&1, state, fields))

      meta = %{
        "total" => length(matching),
        "page" => page,
        "page_size" => size,
        "total_pages" => max(ceil(length(matching) / size), 1)
      }

      {200, %{"data" => data, "meta" => meta}, state}
    end
    |> respond(state)
  end

  defp route(
         "POST",
         ["api", "v1", "content-types", api_id, "entries"],
         _params,
         body,
         scope,
         state
       ) do
    with :ok <- need_scope(scope, "write"),
         {:ok, type} <- fetch_type(state, api_id),
         {:ok, data, relations} <- split(type, body["data"] || %{}, body["relations"] || %{}),
         :ok <- unique_key(state, api_id, data["key"], nil) do
      {id, state} = next_id(state, "entry")

      entry = %{
        "id" => id,
        "type" => api_id,
        "status" => "draft",
        "data" => data,
        "relations" => relations
      }

      {201, %{"data" => serialize(entry, state, nil)}, put_in(state, [:entries, id], entry)}
    end
    |> respond(state)
  end

  defp route(
         "PATCH",
         ["api", "v1", "content-types", api_id, "entries", id],
         _params,
         body,
         scope,
         state
       ) do
    with :ok <- need_scope(scope, "write"),
         {:ok, type} <- fetch_type(state, api_id),
         {:ok, entry} <- fetch_entry(state, api_id, id),
         merged = entry["data"] |> Map.merge(body["data"] || %{}) |> reject_nils(),
         {:ok, data, relations} <- split(type, merged, body["relations"] || %{}),
         :ok <- unique_key(state, api_id, data["key"], id) do
      entry = %{entry | "data" => data, "relations" => Map.merge(entry["relations"], relations)}
      {200, %{"data" => serialize(entry, state, nil)}, put_in(state, [:entries, id], entry)}
    end
    |> respond(state)
  end

  defp route(
         "POST",
         ["api", "v1", "content-types", api_id, "entries", id, "publish"],
         _,
         _,
         scope,
         state
       ) do
    with :ok <- need_scope(scope, "publish"),
         {:ok, type} <- fetch_type(state, api_id),
         {:ok, entry} <- fetch_entry(state, api_id, id),
         :ok <- required_present(type, entry["data"]) do
      entry = %{entry | "status" => "published"}
      {200, %{"data" => serialize(entry, state, nil)}, put_in(state, [:entries, id], entry)}
    end
    |> respond(state)
  end

  defp route(_method, _path, _params, _body, _scope, state),
    do: {404, error("Endpoint not found", 404), state}

  # -- helpers ------------------------------------------------------------------

  defp respond({:error, status, message}, state), do: {status, error(message, status), state}

  defp respond({status, payload, state}, _old) when is_integer(status),
    do: {status, payload, state}

  defp need_scope(scope, needed) do
    if Enum.find_index(@scopes, &(&1 == scope)) >= Enum.find_index(@scopes, &(&1 == needed)),
      do: :ok,
      else: {:error, 403, "Forbidden: this action requires the #{needed} scope"}
  end

  defp fetch_type(state, api_id) do
    case Map.fetch(state.types, api_id) do
      {:ok, type} -> {:ok, type}
      :error -> {:error, 404, "Content type '#{api_id}' not found"}
    end
  end

  defp fetch_entry(state, api_id, id) do
    case Map.fetch(state.entries, id) do
      {:ok, %{"type" => ^api_id} = entry} -> {:ok, entry}
      _ -> {:error, 404, "Entry not found"}
    end
  end

  defp unique_field(type, name) do
    if Enum.any?(type["fields"], &(&1["name"] == name)),
      do: {:error, 422, "name has already been taken"},
      else: :ok
  end

  defp relation_target(state, %{"field_type" => "relation", "config" => config}) do
    ids = state.types |> Map.values() |> Enum.map(& &1["id"])

    if config["targetContentTypeId"] in ids,
      do: :ok,
      else: {:error, 422, "config.targetContentTypeId is not a content type"}
  end

  defp relation_target(_state, _body), do: :ok

  defp split(type, data, relations) do
    names = Enum.map(type["fields"], & &1["name"])
    relation_names = for f <- type["fields"], f["field_type"] == "relation", do: f["name"]

    case Map.keys(data) -- names do
      [] ->
        relations = Map.merge(Map.take(data, relation_names), relations)

        {:ok, Map.drop(data, relation_names),
         Map.new(relations, fn {k, v} -> {k, List.wrap(v)} end)}

      [unknown | _] ->
        {:error, 422, "#{unknown} is not a field of #{type["api_id"]}"}
    end
  end

  defp unique_key(state, api_id, key, own_id) do
    taken? =
      Enum.any?(Map.values(state.entries), fn e ->
        e["type"] == api_id and e["data"]["key"] == key and e["id"] != own_id
      end)

    if taken?, do: {:error, 422, "key has already been taken"}, else: :ok
  end

  defp required_present(type, data) do
    case for(f <- type["fields"], f["required"], data[f["name"]] in [nil, ""], do: f["name"]) do
      [] -> :ok
      [name | _] -> {:error, 422, "#{name} is required"}
    end
  end

  defp serialize(entry, state, fields) do
    data = if fields, do: Map.take(entry["data"], fields), else: entry["data"]

    relations =
      Map.new(entry["relations"], fn {field, ids} ->
        related =
          for id <- ids,
              target = state.entries[id],
              target["status"] == "published",
              do: %{"id" => id, "status" => "published"}

        {field, related}
      end)

    %{"id" => entry["id"], "status" => entry["status"], "data" => data, "relations" => relations}
  end

  defp reject_nils(map), do: map |> Enum.reject(fn {_k, v} -> is_nil(v) end) |> Map.new()

  defp next_id(state, prefix) do
    {"#{prefix}-#{String.pad_leading(Integer.to_string(state.next_id), 4, "0")}",
     %{state | next_id: state.next_id + 1}}
  end

  defp error(message, status), do: %{"error" => %{"message" => message, "status" => status}}
end
