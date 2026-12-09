defmodule Mix.Tasks.Cms.Load do
  @shortdoc "Loads the story's content model and entries into the CMS"

  @moduledoc """
  Puts the story into the headless CMS: its content model, the datasets in
  `data/out`, the chapter copy in `priv/cms/seed/story.json` and the
  narration transcripts, every entry published.

      $ CMS_URL=https://cms.example.org CMS_WRITE_KEY=... mix cms.load
      $ mix cms.load --dry-run

  It is configured only by the environment:

    * `CMS_URL` - the CMS's base URL;
    * `CMS_WRITE_KEY` - an API key of the story's organization with the
      `write` and `publish` scopes (and `admin` while the content model
      still has to be created).

  Options:

    * `--dry-run` - print what would change and write nothing. Without
      `CMS_URL` it plans against an empty CMS, offline;
    * `--force` - update every entry, even those that did not change;
    * `--interval-ms` - pause before each request (default 200), to stay
      well inside the key's rate limit.

  Running it again only writes what changed. See
  `TyphoonSaturday.CMS.Loader` and `docs/content-model.md`.
  """

  use Mix.Task

  alias TyphoonSaturday.CMS.Client
  alias TyphoonSaturday.CMS.Loader
  alias TyphoonSaturday.CMS.Seed

  @requirements ["app.config"]
  @switches [dry_run: :boolean, force: :boolean, interval_ms: :integer]

  @impl Mix.Task
  def run(args) do
    {:ok, _} = Application.ensure_all_started(:req)
    main(args, System.get_env(), [])
  end

  @doc false
  # The task with its environment and extra client options passed in (tests).
  def main(args, env, client_opts) do
    {opts, _rest} = OptionParser.parse!(args, strict: @switches)
    dry_run? = Keyword.get(opts, :dry_run, false)
    shell = Mix.shell()
    entries = Seed.entries()

    case {present(env["CMS_URL"]), present(env["CMS_WRITE_KEY"]), dry_run?} do
      {nil, _key, true} ->
        shell.info("No CMS_URL set: planning against an empty CMS.")
        shell.info(Loader.summary(Loader.plan_offline(entries), true))

      {nil, _key, false} ->
        Mix.raise(
          "Set CMS_URL and CMS_WRITE_KEY to load the story into the CMS (or use --dry-run)."
        )

      {_url, nil, _dry_run?} ->
        Mix.raise("Set CMS_WRITE_KEY to an API key of the story's organization.")

      {url, key, dry_run?} ->
        interval = Keyword.get(opts, :interval_ms, 200)
        client = Client.new(url, key, [interval_ms: interval] ++ client_opts)

        shell.info(
          "#{if dry_run?, do: "Planning against", else: "Loading into"} #{URI.parse(url).host}"
        )

        loader_opts = [
          entries: entries,
          dry_run: dry_run?,
          force: Keyword.get(opts, :force, false),
          say: &shell.info/1
        ]

        case Loader.run(client, loader_opts) do
          {:ok, _report} -> :ok
          {:error, message} -> Mix.raise(message)
        end
    end
  end

  defp present(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp present(_value), do: nil
end
