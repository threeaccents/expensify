defmodule ExpensifyTest.ModelFactory do
  use ExMachina.Ecto, repo: Expensify.Repo

  def authorized_user_factory do
    %Expensify.Accounts.AuthorizedUser{
      name: sequence("User"),
      phone_number: sequence(:phone_number, &"+1555000#{String.pad_leading("#{&1}", 4, "0")}"),
      role: "member",
      is_active: true
    }
  end

  def exchange_rate_factory do
    %Expensify.Currency.ExchangeRate{
      from_currency: "NIO",
      to_currency: "USD",
      rate: Decimal.new("0.027"),
      fetched_at: DateTime.utc_now()
    }
  end
end
