defmodule ExpensifyWeb.Forms.EditExpenseForm do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key false
  embedded_schema do
    field :amount_usd, :decimal
    field :category_id, :string
  end

  def changeset(form, attrs) do
    form
    |> cast(attrs, [:amount_usd, :category_id])
    |> validate_required([:amount_usd])
    |> validate_number(:amount_usd, greater_than: 0)
  end
end
