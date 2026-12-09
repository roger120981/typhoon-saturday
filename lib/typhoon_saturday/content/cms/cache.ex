defmodule TyphoonSaturday.Content.CMS.Cache do
  @moduledoc """
  Holds the CMS's content in an ETS table that requests read directly, and
  refreshes it in the background.

    * It starts with the bundled snapshot, so the page renders before (and
      without) the CMS, and fetches from the CMS straight away.
    * A read of content older than `:ttl_ms` asks for a refresh and is
      answered with what the cache holds (stale-while-revalidate).
    * A failed fetch, or content that does not map, is logged and the last
      good content stays; the next attempt waits `:retry_ms`
      (stale-while-error).
    * `refresh/1` (the CMS's webhook) fetches after `:debounce_ms`, so a
      burst of changes makes one fetch, and never sooner than
      `:min_interval_ms` after the previous one.

  Only one fetch runs at a time, in its own process.

  Options: `:name` (also the table's name), `:fetch` (a function returning
  `{:ok, bundle}` or `{:error, reason}`), `:initial` (default: the
  snapshot), `:ttl_ms` (300 000), `:retry_ms` (30 000), `:debounce_ms`
  (2 000), `:min_interval_ms` (5 000).
  """

  use GenServer

  require Logger

  alias TyphoonSaturday.Content.Mapper.Bundle
  alias TyphoonSaturday.Content.Snapshot

  @defaults [ttl_ms: 300_000, retry_ms: 30_000, debounce_ms: 2_000, min_interval_ms: 5_000]

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: Keyword.fetch!(opts, :name))
  end

  @doc "The cached story."
  def story(name) do
    case lookup(name, :story) do
      {:ok, story} -> story
      :error -> Snapshot.story()
    end
  end

  @doc "A cached dataset."
  def dataset(name, key) do
    case lookup(name, {:dataset, key}) do
      {:ok, dataset} -> {:ok, dataset}
      :error -> if table?(name), do: :error, else: Snapshot.dataset(key)
    end
  end

  @doc "Asks for fresh content, without waiting for it."
  def refresh(name) do
    GenServer.cast(name, :refresh)
  end

  defp lookup(name, key) do
    if table?(name) do
      check_freshness(name)

      case :ets.lookup(name, key) do
        [{^key, value}] -> {:ok, value}
        [] -> :error
      end
    else
      :error
    end
  end

  defp table?(name), do: :ets.whereis(name) != :undefined

  defp check_freshness(name) do
    case :ets.lookup(name, :fresh_until) do
      [{:fresh_until, until}] -> if now() >= until, do: GenServer.cast(name, :stale)
      [] -> :ok
    end
  end

  # -- server ---------------------------------------------------------------------

  @impl GenServer
  def init(opts) do
    opts = Keyword.merge(@defaults, opts)
    name = Keyword.fetch!(opts, :name)
    :ets.new(name, [:named_table, :protected, :set, read_concurrency: true])

    state = %{
      name: name,
      fetch: Keyword.fetch!(opts, :fetch),
      ttl_ms: opts[:ttl_ms],
      retry_ms: opts[:retry_ms],
      debounce_ms: opts[:debounce_ms],
      min_interval_ms: opts[:min_interval_ms],
      fetching: nil,
      retry_timer: nil,
      debounce_timer: nil,
      requested?: false,
      last_started: nil
    }

    # Stale from the start: the first fetch replaces it.
    put_bundle(state, Keyword.get_lazy(opts, :initial, &Snapshot.bundle/0), now())
    {:ok, state, {:continue, :fetch}}
  end

  @impl GenServer
  def handle_continue(:fetch, state), do: {:noreply, start_fetch(state)}

  @impl GenServer
  # A stale read: fetch now, unless a fetch is running or an error is cooling down.
  def handle_cast(:stale, %{fetching: nil, retry_timer: nil} = state),
    do: {:noreply, start_fetch(state)}

  def handle_cast(:stale, state), do: {:noreply, state}

  def handle_cast(:refresh, %{debounce_timer: nil} = state) do
    {:noreply,
     %{state | debounce_timer: Process.send_after(self(), :debounced, state.debounce_ms)}}
  end

  def handle_cast(:refresh, state), do: {:noreply, state}

  @impl GenServer
  def handle_info(:debounced, state) do
    state = %{state | debounce_timer: nil}

    wait =
      case since_last_start(state) do
        :infinity -> 0
        elapsed -> state.min_interval_ms - elapsed
      end

    cond do
      state.fetching != nil ->
        {:noreply, %{state | requested?: true}}

      wait > 0 ->
        {:noreply, %{state | debounce_timer: Process.send_after(self(), :debounced, wait)}}

      true ->
        {:noreply, start_fetch(cancel_retry(state))}
    end
  end

  def handle_info(:retry, state), do: {:noreply, start_fetch(%{state | retry_timer: nil})}

  def handle_info({:DOWN, ref, :process, _pid, reason}, %{fetching: ref} = state) do
    state = %{state | fetching: nil}

    result =
      case reason do
        {:shutdown, {:fetched, result}} -> result
        other -> {:error, "the fetch crashed: #{Exception.format_exit(other)}"}
      end

    state =
      case result do
        {:ok, %Bundle{} = bundle} ->
          put_bundle(state, bundle, now() + state.ttl_ms)
          cancel_retry(state)

        {:error, reason} ->
          Logger.warning("CMS content not refreshed, serving the last good content: #{reason}")
          %{cancel_retry(state) | retry_timer: Process.send_after(self(), :retry, state.retry_ms)}

        other ->
          Logger.warning("CMS content not refreshed: unexpected fetch result #{inspect(other)}")
          %{cancel_retry(state) | retry_timer: Process.send_after(self(), :retry, state.retry_ms)}
      end

    if state.requested?, do: send(self(), :debounced)
    {:noreply, %{state | requested?: false}}
  end

  def handle_info(_message, state), do: {:noreply, state}

  defp start_fetch(%{fetching: nil} = state) do
    fetch = state.fetch
    {_pid, ref} = spawn_monitor(fn -> exit({:shutdown, {:fetched, fetch.()}}) end)
    %{state | fetching: ref, last_started: now()}
  end

  defp start_fetch(state), do: state

  defp put_bundle(state, %Bundle{story: story, datasets: datasets}, fresh_until) do
    old_keys = :ets.match(state.name, {{:dataset, :"$1"}, :_}) |> List.flatten()

    :ets.insert(state.name, [
      {:story, story} | Enum.map(datasets, fn {k, d} -> {{:dataset, k}, d} end)
    ])

    for key <- old_keys -- Map.keys(datasets), do: :ets.delete(state.name, {:dataset, key})
    :ets.insert(state.name, {:fresh_until, fresh_until})
    state
  end

  defp cancel_retry(%{retry_timer: nil} = state), do: state

  defp cancel_retry(state) do
    Process.cancel_timer(state.retry_timer)
    %{state | retry_timer: nil}
  end

  defp since_last_start(%{last_started: nil}), do: :infinity
  defp since_last_start(%{last_started: t}), do: now() - t

  defp now, do: System.monotonic_time(:millisecond)
end
