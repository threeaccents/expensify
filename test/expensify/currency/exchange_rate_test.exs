defmodule Expensify.Currency.ExchangeRateTest do
  use Expensify.DataCase, async: true

  alias Expensify.Currency.ExchangeRate

  describe "changeset/2" do
    test "valid changeset" do
      changeset =
        ExchangeRate.changeset(%ExchangeRate{}, %{
          from_currency: "NIO",
          to_currency: "USD",
          rate: "0.027500",
          fetched_at: DateTime.utc_now()
        })

      assert changeset.valid?
    end

    test "rate of 0 returns error" do
      changeset =
        ExchangeRate.changeset(%ExchangeRate{}, %{
          from_currency: "NIO",
          to_currency: "USD",
          rate: "0",
          fetched_at: DateTime.utc_now()
        })

      refute changeset.valid?
      assert "must be greater than 0" in errors_on(changeset).rate
    end

    test "negative rate returns error" do
      changeset =
        ExchangeRate.changeset(%ExchangeRate{}, %{
          from_currency: "NIO",
          to_currency: "USD",
          rate: "-1.0",
          fetched_at: DateTime.utc_now()
        })

      refute changeset.valid?
      assert "must be greater than 0" in errors_on(changeset).rate
    end

    test "missing required fields returns errors" do
      changeset = ExchangeRate.changeset(%ExchangeRate{}, %{})
      refute changeset.valid?
      assert "can't be blank" in errors_on(changeset).from_currency
      assert "can't be blank" in errors_on(changeset).to_currency
      assert "can't be blank" in errors_on(changeset).rate
      assert "can't be blank" in errors_on(changeset).fetched_at
    end
  end
end
