defmodule Expensify.Merchants.Merchant do
  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query

  alias Expensify.Expenses.Category

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "merchants" do
    field :name, :string
    field :times_seen, :integer, default: 0
    field :last_seen_at, :utc_datetime

    belongs_to :category, Category

    timestamps(type: :utc_datetime)
  end

  def changeset(merchant, attrs) do
    attrs = normalize_name(attrs)

    merchant
    |> cast(attrs, [:name, :category_id, :times_seen, :last_seen_at])
    |> validate_required([:name])
    |> unique_constraint(:name)
  end

  defp normalize_name(%{"name" => name} = attrs) when is_binary(name) do
    Map.put(attrs, "name", name |> String.trim() |> String.downcase())
  end

  defp normalize_name(%{name: name} = attrs) when is_binary(name) do
    Map.put(attrs, :name, name |> String.trim() |> String.downcase())
  end

  defp normalize_name(attrs), do: attrs

  def base_query do
    from m in __MODULE__, as: :merchant
  end

  def for_scope(query, _scope) do
    query
  end
end
