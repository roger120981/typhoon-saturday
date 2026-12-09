defmodule TyphoonSaturday.UnitsTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.Units

  doctest TyphoonSaturday.Units

  # The same cases run against assets/js/units.js (assets/js/test/units.test.js),
  # so the server-rendered copy and the browser's chart labels agree.
  @cases "test/fixtures/units/figures.json" |> File.read!() |> Jason.decode!()

  describe "figure/2" do
    for %{"value" => value, "unit" => unit} = expected <- @cases["figures"] do
      test "#{value} #{unit}" do
        expected = unquote(Macro.escape(expected))
        figure = Units.figure(expected["value"], expected["unit"])

        assert figure.original == expected["original"]
        assert figure.us == expected["us"]
        assert figure.metric == expected["metric"]
        assert figure.unit == expected["unit"]
      end
    end

    test "keeps the measured value as a number" do
      assert Units.figure("1,250", "km").value == 1250
      assert Units.figure("922.5", "mm").value == 922.5
    end

    test "refuses a unit it does not know" do
      assert_raise ArgumentError, fn -> Units.figure("12", "furlong") end
    end
  end

  describe "decimal_places/1" do
    test "counts the decimal places as written" do
      assert Units.decimal_places("190") == 0
      assert Units.decimal_places("0.50") == 2
      assert Units.decimal_places("12.46") == 2
      assert Units.decimal_places("1,250.5") == 1
    end
  end

  describe "display/2" do
    for %{"value" => value, "unit" => unit, "system" => system} = expected <- @cases["displays"] do
      test "#{value} #{unit} in #{system} units" do
        expected = unquote(Macro.escape(expected))
        figure = Units.figure(expected["value"], expected["unit"])

        assert Units.display(figure, expected["system"]) == expected["text"]
      end
    end
  end

  describe "convert/3" do
    for %{"value" => value, "from" => from, "to" => to} = expected <- @cases["conversions"] do
      test "#{value} #{from} to #{to} and back" do
        %{"value" => value, "from" => from, "to" => to, "result" => result} =
          unquote(Macro.escape(expected))

        assert_in_delta Units.convert(value, from, to), result, 1.0e-9
        assert_in_delta Units.convert(result, to, from), value, 1.0e-9
      end
    end

    test "refuses to convert across dimensions" do
      assert_raise ArgumentError, fn -> Units.convert(1, "mm", "hPa") end
    end
  end
end
