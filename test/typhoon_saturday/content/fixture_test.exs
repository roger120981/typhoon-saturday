defmodule TyphoonSaturday.Content.FixtureTest do
  use ExUnit.Case, async: true

  import TyphoonSaturday.ContentContract

  alias TyphoonSaturday.Content
  alias TyphoonSaturday.Content.Fixture

  test "implements the content behaviour" do
    behaviours = Fixture.module_info(:attributes) |> Keyword.get_values(:behaviour)

    assert [Content] in behaviours
  end

  test "its story satisfies the content contract" do
    assert_valid_story(Fixture.story())
  end

  test "is the adapter the content boundary reads from" do
    assert Content.story() == Fixture.story()
  end
end
