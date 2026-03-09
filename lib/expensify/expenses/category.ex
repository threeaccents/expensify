defmodule Expensify.Expenses.Category do
  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "categories" do
    field :name, :string
    field :emoji, :string
    field :color, :string
    field :is_system, :boolean, default: false

    timestamps(type: :utc_datetime)
  end

  def changeset(category, attrs) do
    category
    |> cast(attrs, [:name, :emoji, :color, :is_system])
    |> validate_required([:name])
    |> unique_constraint(:name)
  end

  def base_query do
    from c in __MODULE__, as: :category
  end

  def for_scope(query, _scope) do
    query
  end
end
