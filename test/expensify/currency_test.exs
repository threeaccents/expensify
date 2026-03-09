defmodule Expensify.CurrencyTest do
  use Expensify.DataCase, async: true

  import ExpensifyTest.ContextFactory

  alias Expensify.Currency
  alias Expensify.Currency.ExchangeRate
  alias Expensify.Repo

  describe "current_rate/2 with cache hit" do
    setup ctx do
      ctx
      |> add_exchange_rate(:rate,
        from_currency: "NIO",
        to_currency: "USD",
        rate: Decimal.new("0.027"),
        fetched_at: DateTime.utc_now()
      )
    end

    test "returns cached rate without calling the API", ctx do
      assert {:ok, rate} = Currency.current_rate("NIO", "USD")
      assert Decimal.equal?(rate, ctx.rate.rate)

      rate_count = Repo.aggregate(ExchangeRate, :count, :id)
      assert rate_count == 1
    end
  end

  describe "current_rate/2 with stale cache" do
    setup ctx do
      stale_fetched_at = DateTime.add(DateTime.utc_now(), -(25 * 60 * 60), :second)

      ctx
      |> add_exchange_rate(:rate,
        from_currency: "NIO",
        to_currency: "USD",
        rate: Decimal.new("0.025"),
        fetched_at: stale_fetched_at
      )
    end

    test "fetches from API and inserts new rate record", ctx do
      api_response = %{
        "result" => "success",
        "conversion_rate" => 0.027
      }

      plug = fn conn ->
        Req.Test.json(conn, api_response)
      end

      Application.put_env(:expensify, :req_exchangerate_plug, plug)

      on_exit(fn -> Application.delete_env(:expensify, :req_exchangerate_plug) end)

      assert {:ok, rate} = Currency.current_rate("NIO", "USD")
      assert Decimal.equal?(rate, Decimal.new("0.027"))

      rate_count = Repo.aggregate(ExchangeRate, :count, :id)
      assert rate_count == 2

      _ = ctx
    end
  end

  describe "current_rate/2 with no cache" do
    test "fetches from API and inserts a rate record" do
      api_response = %{
        "result" => "success",
        "conversion_rate" => 36.5
      }

      plug = fn conn ->
        Req.Test.json(conn, api_response)
      end

      Application.put_env(:expensify, :req_exchangerate_plug, plug)

      on_exit(fn -> Application.delete_env(:expensify, :req_exchangerate_plug) end)

      assert {:ok, rate} = Currency.current_rate("USD", "NIO")
      assert Decimal.equal?(rate, Decimal.new("36.5"))

      rate_count = Repo.aggregate(ExchangeRate, :count, :id)
      assert rate_count == 1
    end
  end
end
