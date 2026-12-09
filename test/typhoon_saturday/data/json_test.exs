defmodule TyphoonSaturday.Data.JsonTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.Data.Json

  test "sorts keys, indents objects and keeps arrays of scalars on one line" do
    value = %{"b" => [1, 2.5, nil], "a" => %{"y" => true, "x" => "é"}, "c" => [[1, 2], [3, 4]]}

    assert Json.encode!(value) == """
           {
             "a": {
               "x": "é",
               "y": true
             },
             "b": [1, 2.5, null],
             "c": [
               [1, 2],
               [3, 4]
             ]
           }
           """
  end

  test "writes whole floats without an exponent and never a negative zero" do
    assert Json.encode!([1000.0, -0.0, 87064.0, 0.001]) == "[1000.0, 0.0, 87064.0, 0.001]\n"
  end

  test "round-trips through Jason" do
    value = %{"points" => [["2019-10-12T09:50:00Z", 982.8], ["2019-10-12T10:00:00Z", nil]]}
    assert value |> Json.encode!() |> Jason.decode!() == value
  end

  test "empty containers" do
    assert Json.encode!(%{"a" => [], "b" => %{}}) == ~s({\n  "a": [],\n  "b": {}\n}\n)
  end
end
