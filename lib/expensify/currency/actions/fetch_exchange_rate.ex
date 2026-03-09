defmodule Expensify.Currency.Actions.FetchExchangeRate do
  use Banzai

  import Ecto.Query

  alias Expensify.Currency.ExchangeRate
  alias Expensify.Repo

  @primary_key false
  embedded_schema do
    field :from_currency, :string
    field :to_currency, :string
    field :rate, :decimal
    field :fetched_at, :utc_datetime
    field :from_cache, :boolean, default: false
  end

  def perform(params) do
    %__MODULE__{}
    |> new(params)
    |> step(&check_cache/1)
    |> step(&fetch_from_api/1)
    |> step(&persist_rate/1)
    |> step(&return_rate/1)
    |> run()
  end

  defp check_cache(token) do
    cutoff = DateTime.add(DateTime.utc_now(), -24 * 60 * 60, :second)

    query =
      ExchangeRate.base_query()
      |> ExchangeRate.for_scope(%{})
      |> where([exchange_rate: er], er.from_currency == ^token.from_currency)
      |> where([exchange_rate: er], er.to_currency == ^token.to_currency)
      |> where([exchange_rate: er], er.fetched_at >= ^cutoff)
      |> order_by([exchange_rate: er], desc: er.fetched_at)
      |> limit(1)

    case Repo.one(query) do
      nil ->
        {:ok, token}

      cached ->
        {:ok, %{token | rate: cached.rate, fetched_at: cached.fetched_at, from_cache: true}}
    end
  end

  defp fetch_from_api(%{from_cache: true} = token) do
    {:ok, token}
  end

  defp fetch_from_api(token) do
    api_key = Application.get_env(:expensify, :exchangerate)[:api_key]

    url =
      "https://v6.exchangerate-api.com/v6/#{api_key}/pair/#{token.from_currency}/#{token.to_currency}"

    req_opts =
      case Application.get_env(:expensify, :req_exchangerate_plug) do
        nil -> []
        plug -> [plug: plug]
      end

    case Req.get(url, req_opts) do
      {:ok, %{status: 200, body: %{"result" => "success", "conversion_rate" => rate}}} ->
        {:ok, %{token | rate: Decimal.new("#{rate}"), fetched_at: DateTime.utc_now()}}

      {:ok, %{status: _, body: body}} ->
        {:error, {:api_error, body}}

      {:error, reason} ->
        {:error, {:http_error, reason}}
    end
  end

  defp persist_rate(%{from_cache: true} = token) do
    {:ok, token}
  end

  defp persist_rate(token) do
    changeset =
      ExchangeRate.changeset(%ExchangeRate{}, %{
        from_currency: token.from_currency,
        to_currency: token.to_currency,
        rate: token.rate,
        fetched_at: token.fetched_at
      })

    case Repo.insert(changeset) do
      {:ok, _exchange_rate} -> {:ok, token}
      {:error, changeset} -> {:error, changeset}
    end
  end

  defp return_rate(token) do
    {:ok, token}
  end
end
