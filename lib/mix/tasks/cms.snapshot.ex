defmodule Mix.Tasks.Cms.Snapshot do
  @shortdoc "Writes the bundled content snapshot, priv/cms/snapshot.json"

  @moduledoc """
  Writes `priv/cms/snapshot.json`, the content the app serves without a CMS
  and until the CMS answers (`TyphoonSaturday.Content.Snapshot`).

      $ mix cms.snapshot
      $ CMS_URL=https://cms.example.org CMS_READ_KEY=... mix cms.snapshot --from-cms

  By default it is built from the seed, the same entries `mix cms.load`
  puts in the CMS, so run it after changing the seed. With `--from-cms` it
  holds the CMS's published entries instead, edits made in the admin
  included; it needs `CMS_URL` and `CMS_READ_KEY`. The output is
  deterministic.
  """

  use Mix.Task

  alias TyphoonSaturday.CMS.Client
  alias TyphoonSaturday.CMS.Seed
  alias TyphoonSaturday.Content.CMS
  alias TyphoonSaturday.Content.Mapper
  alias TyphoonSaturday.Content.Snapshot

  @requirements ["app.config"]
  @switches [from_cms: :boolean, out: :string]

  @impl Mix.Task
  def run(args) do
    {opts, _rest} = OptionParser.parse!(args, strict: @switches)
    out = Keyword.get(opts, :out, "priv/cms/snapshot.json")

    snapshot =
      if opts[:from_cms] do
        {:ok, _} = Application.ensure_all_started(:req)
        from_cms(System.get_env())
      else
        Snapshot.from_seed(Seed.entries())
      end

    case Mapper.bundle(snapshot["entries"]) do
      {:ok, _bundle} -> :ok
      {:error, message} -> Mix.raise("The content is not valid for the page: #{message}")
    end

    encoded = Snapshot.encode(snapshot)
    File.mkdir_p!(Path.dirname(out))
    File.write!(out, encoded)
    Mix.shell().info("#{out} #{byte_size(encoded)} bytes (from the #{snapshot["source"]})")
  end

  defp from_cms(env) do
    url = env["CMS_URL"]
    key = env["CMS_READ_KEY"]

    if url in [nil, ""] or key in [nil, ""],
      do: Mix.raise("Set CMS_URL and CMS_READ_KEY to snapshot the CMS's content.")

    case CMS.fetch_entries(Client.new(url, key)) do
      {:ok, entries} -> Snapshot.from_cms(entries)
      {:error, message} -> Mix.raise(message)
    end
  end
end
