defmodule TyphoonSaturday.CMS.Client do
  @moduledoc """
  A small client for the headless CMS's REST API (`<url>/api/v1`), shared by
  the loader and the reader.

  The API key goes in the `Authorization` header and nowhere else: it is
  hidden from `inspect/1`, and errors carry the method, path, status and the
  CMS's message, never the request.

  It is gentle with the CMS's per-key rate limit: requests can be spaced by
  `interval_ms`; a 429 waits as long as `Retry-After` says and tries again;
  when `x-ratelimit-remaining` reaches 0 it waits for `x-ratelimit-reset`.
  Reads are also retried after a 5xx or a transport error; writes are not,
  since they may have been applied.
  """

  defmodule Error do
    @moduledoc "A failed CMS request."
    defexception [:method, :path, :status, :reason, :detail]

    @impl true
    def message(%__MODULE__{status: status} = e) when is_integer(status) do
      "#{e.method} #{e.path} answered #{status}" <> if(e.detail, do: ": #{e.detail}", else: "")
    end

    def message(%__MODULE__{} = e), do: "#{e.method} #{e.path} failed: #{inspect(e.reason)}"
  end

  @derive {Inspect, except: [:key]}
  @enforce_keys [:base_url, :key]
  defstruct [
    :base_url,
    :key,
    req_options: [],
    interval_ms: 0,
    max_retries: 5,
    max_wait_ms: 60_000,
    sleep: &Process.sleep/1,
    now_s: &__MODULE__.system_now_s/0
  ]

  @type t :: %__MODULE__{}

  @page_size 100

  @doc """
  A client for the CMS at `url` (`https://cms.example.org`) with an API key.

  Options: `:interval_ms` (pause before each request, default 0),
  `:max_retries` (default 5), `:req_options` (extra `Req` options) and, for
  tests, `:sleep` and `:now_s`.
  """
  @spec new(String.t(), String.t(), keyword()) :: t()
  def new(url, key, opts \\ []) do
    base_url = validate_url!(url)

    unless is_binary(key) and String.trim(key) != "",
      do: raise(ArgumentError, "a CMS API key is required")

    struct!(%__MODULE__{base_url: base_url, key: key}, opts)
  end

  @doc "GET `path` (under `/api/v1`) with query `params`; returns the decoded body."
  @spec get(t(), String.t(), keyword() | map()) :: {:ok, term()} | {:error, Error.t()}
  def get(client, path, params \\ []), do: request(client, :get, path, params: params)

  @doc "POST a JSON body."
  @spec post(t(), String.t(), map()) :: {:ok, term()} | {:error, Error.t()}
  def post(client, path, body), do: request(client, :post, path, json: body)

  @doc "PATCH a JSON body."
  @spec patch(t(), String.t(), map()) :: {:ok, term()} | {:error, Error.t()}
  def patch(client, path, body), do: request(client, :patch, path, json: body)

  @doc "Every item of a paginated collection (`data` of each page, in order)."
  @spec list(t(), String.t(), keyword()) :: {:ok, [term()]} | {:error, Error.t()}
  def list(client, path, params \\ []), do: list_from(client, path, params, 1, [])

  defp list_from(client, path, params, page, acc) do
    with {:ok, body} <-
           get(client, path, Keyword.merge(params, page: page, page_size: @page_size)) do
      acc = [Map.get(body, "data", []) | acc]

      if page < (get_in(body, ["meta", "total_pages"]) || 1),
        do: list_from(client, path, params, page + 1, acc),
        else: {:ok, acc |> Enum.reverse() |> Enum.concat()}
    end
  end

  # -- requests -----------------------------------------------------------------

  defp request(client, method, path, opts), do: attempt(client, method, path, opts, 0)

  defp attempt(client, method, path, opts, tries) do
    if client.interval_ms > 0, do: client.sleep.(client.interval_ms)

    req =
      Req.new(
        [
          method: method,
          url: client.base_url <> "/api/v1" <> path,
          headers: [{"authorization", "Bearer " <> client.key}, {"accept", "application/json"}],
          retry: false,
          receive_timeout: 30_000
        ] ++ client.req_options
      )

    case Req.request(req, opts) do
      {:ok, %Req.Response{status: status} = resp} when status in 200..299 ->
        pause_if_exhausted(client, resp)
        {:ok, resp.body}

      {:ok, %Req.Response{status: 429} = resp} when tries < client.max_retries ->
        client.sleep.(retry_after_ms(client, resp))
        attempt(client, method, path, opts, tries + 1)

      {:ok, %Req.Response{status: status}}
      when status >= 500 and method == :get and tries < client.max_retries ->
        client.sleep.(backoff_ms(client, tries))
        attempt(client, method, path, opts, tries + 1)

      {:ok, %Req.Response{status: status} = resp} ->
        {:error,
         %Error{method: verb(method), path: path, status: status, detail: detail(resp.body)}}

      {:error, _exception} when method == :get and tries < client.max_retries ->
        client.sleep.(backoff_ms(client, tries))
        attempt(client, method, path, opts, tries + 1)

      {:error, exception} ->
        {:error, %Error{method: verb(method), path: path, reason: reason(exception)}}
    end
  end

  defp pause_if_exhausted(client, resp) do
    with ["0" | _] <- Req.Response.get_header(resp, "x-ratelimit-remaining"),
         [reset | _] <- Req.Response.get_header(resp, "x-ratelimit-reset"),
         {reset_s, ""} <- Integer.parse(reset) do
      client.sleep.(clamp(client, (reset_s - client.now_s.()) * 1000))
    end
  end

  defp retry_after_ms(client, resp) do
    seconds =
      with [value | _] <- Req.Response.get_header(resp, "retry-after"),
           {s, ""} <- Integer.parse(value) do
        s
      else
        _ -> get_in(error_body(resp.body), ["retry_after"]) || 1
      end

    clamp(client, seconds * 1000)
  end

  defp backoff_ms(client, tries), do: clamp(client, 1000 * Integer.pow(2, tries))

  defp clamp(client, ms), do: ms |> max(1000) |> min(client.max_wait_ms)

  defp detail(body) do
    case error_body(body) do
      %{"message" => message} when is_binary(message) -> message
      _ -> nil
    end
  end

  defp error_body(%{"error" => %{} = error}), do: error
  defp error_body(_body), do: %{}

  defp reason(%{reason: reason}), do: reason
  defp reason(exception), do: exception.__struct__

  defp verb(method), do: method |> Atom.to_string() |> String.upcase()

  defp validate_url!(url) do
    case is_binary(url) && URI.parse(url) do
      %URI{scheme: scheme, host: host}
      when scheme in ["http", "https"] and host not in [nil, ""] ->
        String.trim_trailing(url, "/")

      _ ->
        raise ArgumentError, "the CMS URL must be an http(s) URL"
    end
  end

  @doc false
  def system_now_s, do: System.os_time(:second)
end
