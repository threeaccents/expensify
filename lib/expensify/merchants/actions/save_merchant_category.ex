defmodule Expensify.Merchants.Actions.SaveMerchantCategory do
  use Banzai

  import Ecto.Query

  alias Expensify.Expenses.Category
  alias Expensify.Merchants.Merchant
  alias Expensify.Repo

  @primary_key false
  embedded_schema do
    field :merchant_name, :string
    field :category_name, :string
    field :normalized_name, :string
    field :category, :map
    field :merchant, :map
  end

  def perform(params) do
    %__MODULE__{}
    |> new(params)
    |> step(&normalize_name/1)
    |> step(&upsert_category/1)
    |> step(&upsert_merchant/1)
    |> run()
  end

  defp normalize_name(token) do
    normalized = token.merchant_name |> String.trim() |> String.downcase()
    {:ok, %{token | normalized_name: normalized}}
  end

  defp upsert_category(token) do
    query =
      Category.base_query()
      |> Category.for_scope(%{})
      |> where([category: c], c.name == ^token.category_name)

    case Repo.one(query) do
      nil ->
        changeset = Category.changeset(%Category{}, %{name: token.category_name})

        case Repo.insert(changeset) do
          {:ok, category} -> {:ok, %{token | category: category}}
          {:error, changeset} -> {:error, changeset}
        end

      existing ->
        {:ok, %{token | category: existing}}
    end
  end

  defp upsert_merchant(token) do
    query =
      Merchant.base_query()
      |> Merchant.for_scope(%{})
      |> where([merchant: m], m.name == ^token.normalized_name)

    case Repo.one(query) do
      nil ->
        changeset =
          Merchant.changeset(%Merchant{}, %{
            name: token.normalized_name,
            category_id: token.category.id
          })

        case Repo.insert(changeset) do
          {:ok, merchant} -> {:ok, %{token | merchant: merchant}}
          {:error, changeset} -> {:error, changeset}
        end

      existing ->
        changeset = Merchant.changeset(existing, %{category_id: token.category.id})

        case Repo.update(changeset) do
          {:ok, merchant} -> {:ok, %{token | merchant: merchant}}
          {:error, changeset} -> {:error, changeset}
        end
    end
  end
end
