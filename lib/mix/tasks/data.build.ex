defmodule Mix.Tasks.Data.Build do
  @shortdoc "Builds the prepared data files in data/out from data/raw"

  @moduledoc """
  Builds the story's prepared data files from the raw inputs.

      $ mix data.build
      $ mix data.build --raw data/raw --out data/out

  Every file in `--out` (default `data/out`) is rewritten; see
  `TyphoonSaturday.Data.Build` for what each one holds. The build is
  deterministic, so running it twice leaves the files unchanged.
  """

  use Mix.Task

  alias TyphoonSaturday.Data.Build

  @requirements ["compile"]
  @switches [raw: :string, out: :string]

  @impl Mix.Task
  def run(args) do
    {opts, _rest} = OptionParser.parse!(args, strict: @switches)
    raw = Keyword.get(opts, :raw, "data/raw")
    out = Keyword.get(opts, :out, "data/out")

    for {file, bytes} <- Build.write!(raw, out) do
      Mix.shell().info(String.pad_trailing(Path.join(out, file), 44) <> " #{bytes} bytes")
    end
  end
end
